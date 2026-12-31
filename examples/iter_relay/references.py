"""Differential checks against the pinned patham9/iter branches, without checking them out."""
import ast
from contextlib import closing
import hashlib
import itertools
import json
from pathlib import Path
import subprocess
import sys
import tempfile
from types import SimpleNamespace

import bridge

sys.path.insert(0, str(bridge.NATIVE))
sys.path.insert(0, str(bridge.RULES.parents[1] / "conformance"))
import check_iter_theory as upstream
import compare
import host


def python(engine, repo):
    print(f"Python Iter {compare.PIN[:10]} · scripted streaming provider", flush=True)
    compare.compare(repo, [bridge.HERE / "bridge.py", engine])


def petta(engine, source):
    with tempfile.TemporaryDirectory() as work:
        script = Path(work) / "reference.metta"
        script.write_text(source, encoding="utf-8")
        return subprocess.check_output(
            [engine, "--quiet", "--lang", "petta", "--profile", "extended", script],
            cwd=work, env=bridge.environment(engine), text=True).splitlines()


def events_and_batches(text):
    """Cut only at the two observations. Keep both upstream decisions intact."""
    start = text.index("(if (not (empty-string (get-state &event_append)))")
    poll = text[start:text.index("\n         (change-state! &history_checkpoint", start)]
    start = text.index("(let $called_nop ")
    tick = text[text.rindex("(change-state! &autonomous_steps", 0, start):start]
    finish = text[start:text.index("\n         ok))))", start)]
    program = [upstream.equation(text, key) for key in
               ("MAX_FAST_STEPS)", "MAX_TOOL_CALLS)", "take ", "snoc ", "push! ")]
    states = "event_append new_burst post_task_mode base_temporary_message autonomous_steps " \
             "experience pending_event_append tool_calls"
    program += [f"!(bind! &{slot} (new-state ()))" for slot in states.split()]
    program += ['(= (empty-string $s) (== $s ""))', '(= (step $s) $s)',
                '(= (tui_status $s) ok)', '(= (tui_incoming $s) ok)',
                '(= (save_experience) ok)', '(= (slow_wait_for_input) Waited)',
                '!(Limits (MAX_TOOL_CALLS) (MAX_FAST_STEPS))']
    arrivals = list(itertools.product(("", "task"), (False, True), (False, True)))
    for i, (message, fresh, auto) in enumerate(arrivals):
        program.append(f"""!(progn
   (change-state! &event_append "{message}")
   (change-state! &new_burst {str(fresh).lower()})
   (change-state! &post_task_mode {str(auto).lower()})
   (change-state! &autonomous_steps 7)
   {poll}
   (Route {i} (get-state &post_task_mode) (get-state &new_burst)
             (get-state &autonomous_steps) (get-state &base_temporary_message)))""")
    # At the tenth position nop survives the cap. At the eleventh it does not.
    names = [("read",), ("nop",), ("nop", "read"), ("read", "nop"),
             ("read",) * 9 + ("nop", "read"), ("read",) * 10 + ("nop",)]
    batches = list(itertools.product(names, [19, 20, 49, 50]))
    for i, (batch, count) in enumerate(batches):
        calls = " ".join(f"({j} {name} args)" for j, name in enumerate(batch))
        program.append(f"""!(progn
   (change-state! &tool_calls (take (MAX_TOOL_CALLS) ({calls})))
   (change-state! &new_burst false)
   (change-state! &autonomous_steps {count})
   (change-state! &pending_event_append Awake)
   {finish}
   (Result {i} (get-state &pending_event_append) (get-state &new_burst)
               (get-state &autonomous_steps)))""")
    # Keep both halves of these turns together with the original clock update.
    # A user resets the old counter but does not mask a later retained nop.
    turns = list(itertools.product(("", "task"), ("read", "nop"), (7, 49)))
    for i, (message, name, prior) in enumerate(turns):
        program.append(f"""!(progn
   (change-state! &event_append "{message}")
   (change-state! &new_burst false)
   (change-state! &post_task_mode true)
   (change-state! &autonomous_steps {prior})
   (change-state! &pending_event_append "")
   {poll}
   (change-state! &tool_calls ((0 {name} args)))
   {tick}
   {finish}
   (Turn {i} (== (get-state &pending_event_append) Waited) (get-state &new_burst)
             (get-state &post_task_mode) (get-state &autonomous_steps)))""")
    return "\n".join(program), arrivals, batches, turns


def check_decisions(engine, text, ask):
    program, arrivals, batches, turns = events_and_batches(text)
    outputs = petta(engine, program)
    if outputs[:9] != ["true"] * 8 + ["(Limits 10 50)"]:
        raise AssertionError(outputs[:9])
    reference = outputs[8:]
    expected = [reference[0]]
    initial = '!(include "MeTTaInputs.metta")\n'
    for i, (message, fresh, auto) in enumerate(arrivals):
        start = "Auto" if auto else "Focus"
        query = f'!(arrival "{message}" {"On" if fresh else "Off"} {start})'
        _, _, phase, clock, notes = ask(initial + query, {"Prepared"})
        initial = ""
        base = host.render(notes, {**host.WORDS, "ChannelErrors": ""})
        words = " ".join(f'({m["role"]} {json.dumps(m["content"])})' for m in base)
        expected.append(f'(Route {i} {str(phase == "Auto").lower()} false '
                        f'{0 if clock == "Reset" else 7} ({words}))')
    observed = []
    for i, (batch, count) in enumerate(batches):
        names = " ".join("Nop" if name == "nop" else "Other" for name in batch)
        query = f"!(at-count 10 50 ({names}) {count})"
        _, pace, burst, reset = ask(query, {"Boundary"})
        observed.append((pace == "Rest", burst == "On", 0 if reset == "On" else count))
        expected.append(f'(Result {i} {"Waited" if pace == "Rest" else "Awake"} '
                        f'{str(burst == "On").lower()} {0 if reset == "On" else count})')
    coupled = []
    for i, (message, name, prior) in enumerate(turns):
        signal, call = ("User" if message else "Quiet"), ("Nop" if name == "nop" else "Other")
        query = f"!(whole-turn {signal} {call} {prior} 50)"
        _, speed, burst, phase, clock, direction = ask(query, {"Turn"})
        post, fresh, wait = phase == "Auto", burst == "On", speed == "Rest"
        count = 0 if clock == "Reset" else prior + 1
        expected.append(f'(Turn {i} {str(wait).lower()} {str(fresh).lower()} '
                        f'{str(post).lower()} {count})')
        next_goal = "Select" if fresh else ("Explore" if post else "Continue")
        if direction != next_goal:
            raise AssertionError((message, name, prior, direction, next_goal))
        coupled.append((post, count, fresh, wait, direction))
    for a, b in itertools.zip_longest(reference, expected):
        if a != b:
            raise AssertionError(("upstream MeTTa", a, "Relay", b))
    print("Matched 8 input decisions and 24 post-step boundaries at 19, 20, 49 and 50.", flush=True)
    print("Matched 8 joined input/call turns, including user + nop, with Relay and DTT.", flush=True)
    return list(zip(batches, observed)), list(zip(turns, coupled))


def compare_defaults(repo, observations, turns):
    """Run the pinned Python decision again with its own limit and with MeTTa's."""
    import check_iter

    program, defaults, _, _ = check_iter.reference(repo)
    differences = []
    for (batch, count), metta in observations:
        for limit in (defaults["MAX_FAST_STEPS"], 50):
            settings = dict(defaults, MAX_FAST_STEPS=limit)
            row = check_iter.expected(program, settings, None, False, False, count - 1, list(batch))
            if (row[4], row[3], row[2]) != metta:
                if limit == 50:
                    raise AssertionError(("different even at 50", batch, count))
                differences.append((len(batch), count))
    if sorted(differences) != [(1, 20), (1, 49), (11, 20), (11, 49)]:
        raise AssertionError(("unexpected pacing differences", differences))
    print("Default pacing differs in 4 of 24 cases. At 50 the same 24 cases agree.", flush=True)
    settings = dict(defaults, MAX_FAST_STEPS=50)
    for (message, name, prior), wanted in turns:
        event = dict(message=message, user_task=True) if message else None
        row = check_iter.expected(program, settings, event, False, True, prior, [name], installed=True)
        next_row = check_iter.expected(program, settings, None, row[3], row[1], row[2], ["read"])
        got = (*row[1:5], check_iter.direction(next_row[0]))
        if got != wanted:
            raise AssertionError((message, name, prior, got, wanted))
    print("Python at 50 also matched the 8 turns and their next quiet prompts.", flush=True)


def check_windows(engine, text, ask, repo):
    """Compare the count cut once it fires, with occurrences numbered before the cut."""
    import check_iter

    _, _, trim, _ = check_iter.reference(repo)
    # The third column lists the surviving positions, in order.
    cases = [("uuuu", 0, []), ("uuuu", 1, [3]), ("uuuu", 2, [2, 3]),
             ("attu", 2, [3]), ("uatt", 2, []), ("uatt", 3, [1, 2, 3])]
    names = {"u": "user", "a": "assistant", "t": "tool"}

    def history(roles, indices):
        term = "(End Nat)"
        for i in reversed(indices):
            tag = "Result" if roles[i] == "t" else "Message"
            term = f"({tag} Nat {i} {term})"
        return term

    def rows(roles, indices):
        return "(" + " ".join(f"(tool {i} ok)" if roles[i] == "t" else f"({names[roles[i]]} {i})"
                              for i in indices) + ")"

    initial = '!(include "../../proofs/Window.metta")\n'
    program = [upstream.equation(text, key) for key in ("drop ", "drop_leading_tool_messages ")]
    outputs = []
    for roles, keep, wanted in cases:
        indices = list(range(len(roles)))
        source = rows(roles, indices)
        program.append(f"!(let $xs {source} (Window (drop_leading_tool_messages "
                       f"(drop (- (size-atom $xs) {keep}) $xs))))")
        outputs.append(f"(Window {rows(roles, wanted)})")
        result = history(roles, wanted)
        query = (f"!(case (type:check (Refl {result}) (Id (History Nat) "
                 f"(Ref trim Nat {keep} {history(roles, indices)}) {result})) "
                 "(((Checked $_) (Agrees)) ($_ (Disagrees))))")
        ask(initial + query, {"Agrees"})
        initial = ""
        env = dict(MAX_EXPERIENCE_SIZE=4, RETAIN_EXPERIENCE_SIZE=keep, MAX_EXPERIENCE_CHARS=1000000,
                   IMAGE_PRESERVE_MESSAGES=10, RETURN_VALUE_PRESERVE_MESSAGES=10, cleanup_bucket=-1,
                   cleanup_interval=4 - keep, json=json,
                   experience=[dict(role=names[roles[i]], content=str(i)) for i in indices])
        exec(trim, env)
        actual = [int(row["content"]) for row in env["experience"]]
        # At zero the pinned Python source takes [-0:], the entire list.
        target = indices if keep == 0 else wanted
        if actual != target or env["history_checkpoint"] != len(target):
            raise AssertionError((roles, keep, actual, target))
    metta = petta(engine, "\n".join(program))
    if metta != outputs:
        raise AssertionError(("window", metta, outputs))
    print("Matched 6 cuts in MeTTa and DTT. Python matched the 5 positive cuts. "
          "At retention 0, Python kept all 4 user rows.", flush=True)


def provider(repo, pin, digest):
    """Keep the original classifier and try/except. Supply only the transport."""
    src = subprocess.check_output(["git", "-C", repo, "show", f"{pin}:utils.py"])
    if hashlib.sha256(src).hexdigest() != digest:
        raise ValueError(f"{pin}: changed provider source")
    names = {"is_refusal", "_with_provider", "chat_completion"} if pin == compare.PIN else {
        "is_refusal", "create_with_backup"}
    defs = [node for node in ast.parse(src).body
            if isinstance(node, ast.FunctionDef) and node.name in names]
    env = dict(PROVIDER="auto", BACKUP_PROVIDER="auto", MAX_TOKENS=20000, TOOL_CHOICE="auto",
               _stream_completion=lambda client, **kwargs: client.chat.completions.create(**kwargs))
    exec(compile(ast.Module(body=defs, type_ignores=[]), pin, "exec"), env)
    return env["chat_completion" if pin == compare.PIN else "create_with_backup"]


def provider_answer(call, backup, primary_kind, backup_kind):
    calls = []

    def create(*, model, **kwargs):
        calls.append(model)
        kind = primary_kind if len(calls) == 1 else backup_kind
        if kind == "Unavailable":
            raise RuntimeError(model)
        msg = SimpleNamespace(content="answer" if kind == "AnsweredRequest" else "")
        choice = SimpleNamespace(message=msg, finish_reason="stop")
        return SimpleNamespace(choices=[choice], kind=kind)

    client = SimpleNamespace(chat=SimpleNamespace(completions=SimpleNamespace(create=create)))
    try:
        answer, used = call(client, "primary", backup)
        kind = answer.kind
    except RuntimeError as err:
        used, = err.args
        kind = "Unavailable"
    if calls == ["primary"] and used == "primary":
        return ["Primary", "Bit", kind, "Off"]
    if calls == ["primary", "other"]:
        if used == "other":
            return ["Secondary", "Bit", kind, "On"]
        if used == "primary" and kind == "Unavailable":
            return ["FirstError", "Bit", "Off"]
    raise AssertionError((used, calls, kind))


def check_providers(ask, repo, compare_python):
    """All response pairs with an absent, identical or distinct backup."""
    _, groups = ask('!(include "Providers.metta")\n!(providers)', {"Providers"})
    branches = [(upstream.REV, "a608c3358670381d46fe1adfac3c418be2e0046f434e36f1cbe7c9415b9d5866")]
    if compare_python:
        from prepare import DIGESTS
        branches.append((compare.PIN, DIGESTS["utils.py"]))
    kinds = ["AnsweredRequest", "Declined", "Unavailable"]
    for pin, digest in branches:
        call = provider(repo, pin, digest)
        count = 0
        for route, group in zip(("Last", "Spare"), groups, strict=True):
            for p, row in zip(kinds, group, strict=True):
                if row[:3] != ["Row", route, p] or len(row) != 5:
                    raise AssertionError(("rule and type disagree", route, p, row))
                for b, prediction in zip(kinds, row[4], strict=True):
                    for backup in (("", "primary") if route == "Last" else ("other",)):
                        got = provider_answer(call, backup, p, b)
                        if got != prediction:
                            raise AssertionError((pin, backup, p, b, prediction, got))
                        count += 1
        print(f"Matched {count} provider outcomes in {pin[:10]}, including both errors.", flush=True)


def relay_prompts(ask):
    """Supply the same three attempts as modes/conformance/iter_ports.metta."""
    def user(text):
        return {"role": "user", "content": text}

    words = host.WORDS
    with closing(bridge.tickets(ask)) as port:
        def reply(data, expected):
            action = next(port) if data is None else port.send(data)
            if action[0] != expected:
                raise AssertionError((expected, action))
            return action[1:]

        reply(None, "Prune")
        reply("", "Sleep")
        reply("", "Read")
        phase, clock, notes = reply('("User") ("On") ("Focus")', "Capture")
        if (phase, clock) != ("Focus", "Reset"):
            raise AssertionError((phase, clock))
        base = host.render(notes, {"ChannelErrors": "base"})
        requests = []
        hint = ""
        for memory, result in [("čaj", "Length"), ("čaj!", "Empty"), ("čaj!", "Calls")]:
            over = len(memory) - 3
            observations = host.bit(over > 0) + ' ("Plugin" ("Plugin" ("NoEdits")))'
            sections, temp, before, after = reply(observations, "AssemblePrompt")
            # This branch has neither a channel list nor a skills section.
            fields = dict(Project="", Skills="", Channels="", PromptFile=words["PromptFile"].format("Explore."),
                          Descriptions=words["Descriptions"].format("rotate"),
                          Names="\n\n" + words["Names"] + "memory/note",
                          Contents="\n\n" + words["Contents"].format(-over) + "memory/note:\n" + memory)
            header = "".join(fields[key] for _, key in host.fields(sections, "EndSections"))
            temporary = host.render(temp, dict(Base=base, Hint=hint, ToolErrors="bad tool",
                                    ToolLimit=words["ToolLimit"].format(1), TransformLimit="",
                                    MemoryLimit=words["MemoryLimit"].format(over), SkillLimit=""))
            rows = host.render(before, dict(Header=header, History=[user("goal")], Temporary=temporary))
            for ok, decision in [(True, "Install"), (False, "Keep")]:
                reply("", "TransformNext")
                if reply(host.bit(ok), "Disposition") != [decision]:
                    raise AssertionError("incorrect edit disposition")
            reply("", "AskProvider")
            requests.append(host.render(after, dict(Edited=rows + [user("edited")], Routing="",
                                                    EditErrors="edit failed")))
            if result == "Calls":
                reply('("Calls")', "RunTools")
            else:
                key, = reply(f'("{result}")', "Recapture")
                hint = words[key].format("None")
        reply('("Retained" ("On") ("Done")) ("Off")', "Invoke")
        if reply("", "Save") != ["Rest", "On", "On"]:
            raise AssertionError("the retained nop did not start a fresh burst")
        return requests


def metta(engine, repo, *, compare_python=False):
    text = upstream.upstream_text(repo)
    print(f"MeTTa Iter {upstream.REV[:10]} · text input, 10 retained calls, 50 fast steps", flush=True)
    with bridge.session(engine) as ask:
        observations, turns = check_decisions(engine, text, ask)
        check_providers(ask, repo, compare_python)
        if compare_python:
            check_windows(engine, text, ask, repo)
        requests = relay_prompts(ask)
    if compare_python:
        compare_defaults(repo, observations, turns)
    output = petta(engine, upstream.prompt(text, requests))
    if output[-1:] != ['(Trial true (("id" nop "{}")) ((user "goal")))']:
        raise AssertionError(("LLMLoop", output[-2:]))
    print("Matched the three LLMLoop requests, retained nop and original history.")
