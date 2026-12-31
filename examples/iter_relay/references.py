"""Differential checks against the pinned patham9/iter branches, without checking them out."""
from contextlib import closing
import itertools
import json
from pathlib import Path
import subprocess
import sys
import tempfile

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
    return "\n".join(program), arrivals, batches


def check_decisions(engine, text, ask):
    program, arrivals, batches = events_and_batches(text)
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
    for a, b in itertools.zip_longest(reference, expected):
        if a != b:
            raise AssertionError(("upstream MeTTa", a, "Relay", b))
    print("Matched 8 input decisions and 24 post-step boundaries at 19, 20, 49 and 50.", flush=True)
    return list(zip(batches, observed))


def compare_defaults(repo, observations):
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
        observations = check_decisions(engine, text, ask)
        requests = relay_prompts(ask)
    if compare_python:
        compare_defaults(repo, observations)
    output = petta(engine, upstream.prompt(text, requests))
    if output[-1:] != ['(Trial true (("id" nop "{}")) ((user "goal")))']:
        raise AssertionError(("LLMLoop", output[-2:]))
    print("Matched the three LLMLoop requests, retained nop and original history.")
