"""Compare GSLT and plain MeTTa through one host against the pinned Iter branches.

Only the reference check needs Python. The upstream module is never imported.
"""
import argparse
import ast
import copy
import hashlib
import itertools
import json
import os
import random
from pathlib import Path
import subprocess
import tempfile
from types import SimpleNamespace


HERE = Path(__file__).resolve().parent


def reference(repo):
    manifest = json.loads((HERE.parent / "iter/upstream-manifest.json").read_text())
    pin = manifest["commit"]
    expected = next(row["sha256"] for row in manifest["files"] if row["path"] == "iter.py")
    source = subprocess.check_output(["git", "-C", repo, "show", f"{pin}:iter.py"])
    if hashlib.sha256(source).hexdigest() != expected:
        raise ValueError("the upstream source differs from the recorded pin")
    # Execute the direction, call cap, tool refusal and final pace branches.
    # Its only optional tool is a nop that returns normally.
    module = ast.parse(source)
    defaults = {
        node.targets[0].id: int(node.value.args[0].args[1].value)
        for node in module.body if isinstance(node, ast.Assign)
        and isinstance(node.targets[0], ast.Name)
        and node.targets[0].id in {"MAX_FAST_STEPS", "MAX_TOOL_CALLS", "MAX_TOOL_OUTPUT_CHARS"}
    }
    loop = module.body[-1]
    if not isinstance(loop, ast.While) or not isinstance(loop.body[-1], ast.Try):
        raise ValueError("unexpected upstream loop structure")
    body = loop.body[-1].body
    direction, = [node for node in body if isinstance(node, ast.If)
                  and isinstance(node.test, ast.Name) and node.test.id == "user_task"]
    cap, = [node for node in ast.walk(loop) if isinstance(node, ast.Assign)
            and ast.unparse(node.targets[0]) == "message.tool_calls"]
    dispatch, = [node for node in body if isinstance(node, ast.For)
                 and ast.unparse(node.target) == "tool_call"]
    statements = [direction, cap, dispatch, *body[-4:-1]]
    if [node.lineno for node in statements] != [343, 396, 405, 436, 437, 438]:
        raise ValueError("review the changed decision boundaries")
    cleanup = loop.body[:-1]
    if (cleanup[0].lineno, cleanup[-1].lineno) != (302, 329):
        raise ValueError("review the changed cleanup boundary")
    program = compile(ast.Module(body=statements, type_ignores=[]), pin, "exec")
    trim = compile(ast.Module(body=cleanup, type_ignores=[]), pin, "exec")
    # Keep the pinned while, its break and the original retry text. Supply
    # recorded replies in place of transport and observe each retry.
    ask, = [node for node in body if isinstance(node, ast.While)]
    if [node.lineno for node in ask.body[-4:]] != [392, 393, 395, 398]:
        raise ValueError("review the changed request loop")
    ask.body = (ast.parse("response = next(replies)").body + ask.body[-4:]
                + ast.parse("hints.append(retry_message[0]['content'])").body)
    replies = compile(ast.Module(body=[ask], type_ignores=[]), pin, "exec")
    return program, defaults, trim, replies


def compare_retries(cetta, program, defaults):
    inputs, expected = [], []
    for count in (0, 1, 3, 12):
        answers = [dict(finish="length" if i % 4 == 2 else "stop",
                        message=dict(content=["say 'hi'\nλ", None, "cut", 'a "quote"'][i % 4]))
                   for i in range(count)]
        answers.append(dict(finish="length", message=dict(content="", tool_calls=[dict(id="1")])))
        choices = [SimpleNamespace(finish_reason=row["finish"], message=SimpleNamespace(
            content=row["message"]["content"], tool_calls=row["message"].get("tool_calls")))
            for row in answers]
        hints = []
        exec(program, dict(replies=(SimpleNamespace(choices=[x]) for x in choices),
                           hints=hints, tui=SimpleNamespace(retry=lambda _: None), **defaults))
        inputs.append([answers])
        expected.append(hints)
    compare(cetta, "request loops including exact retry hints", inputs, expected, {})


def expected(program, defaults, event, burst, post, steps, names, arguments="{}", *, installed=False):
    waits, results = [], []
    calls = [SimpleNamespace(id=str(i), function=SimpleNamespace(name=name, arguments=arguments))
             for i, name in enumerate(names)]

    def report(name, args, text, failed):
        if installed and name == "nop" and arguments == "{}":
            if failed or text != "SUCCESS":
                raise AssertionError((name, text, failed))
        else:
            reason = "Unknown tool:" if arguments == "{}" else "Invalid tool arguments from model:"
            if not failed or not text.startswith(reason):
                raise AssertionError((name, text, failed))
        results.append(name)

    context = dict(
        user_task=bool(event) and event["user_task"], new_burst=burst,
        post_task_mode=post, autonomous_steps=steps, **defaults,
        message=SimpleNamespace(tool_calls=calls), get_current_time=lambda: "time",
        tui=SimpleNamespace(status=lambda *_: None, tool_call=report),
        experience=[], channel_errors=[], INOPS={"nop": ("nop",)} if installed else {}, json=json,
        invoke_dynamic=lambda *_: {"ok": True, "result": "SUCCESS"},
        slow_wait_for_input=lambda *_: waits.append(True) or ([], False),
        __builtins__=dict(any=any, len=len, str=str, isinstance=isinstance, dict=dict, Exception=Exception),
    )
    exec(program, context)
    if results != names[:defaults["MAX_TOOL_CALLS"]]:
        raise AssertionError((names, results))
    return [context["base_temporary_message"], context["post_task_mode"],
            context["autonomous_steps"], context["new_burst"], bool(waits),
            [call.function.name for call in context["message"].tool_calls]]


def compare_zero(cetta, program, defaults):
    # A zero cap can discard even a successful nop. A zero pace limit
    # pauses even on a new task, whose counter has just been reset.
    cases = [({"message": "go", "user_task": True}, False, False, 7, [name])
             for name in ("nop", "other")]
    for key in ("MAX_FAST_STEPS", "MAX_TOOL_CALLS"):
        settings = {key: 0, "ITER_FIXTURE_NOP": 1}
        wanted = [expected(program, defaults | settings, *case, installed=True) for case in cases]
        compare(cetta, key + "=0", cases, wanted, settings)


def same_json(a, b):
    # Python equates True with 1 and False with 0. Keep tags and counters distinct.
    return json.dumps(a, sort_keys=True) == json.dumps(b, sort_keys=True)


def direction(messages):
    """Classify the observed upstream prompt without repeating its branch conditions."""
    if not messages:
        return "Direct"
    message, = messages
    for prefix, label in [("TASK COMPLETED.", "Select"),
                          ("NO NEW USER INPUT.", "Explore"),
                          ("NO ADDITIONAL USER INPUT.", "Continue")]:
        if message["content"].startswith("Step time: [" + prefix):
            return label
    raise ValueError(f"unrecognized Iter prompt: {message!r}")


def compare_trace(cetta, rules, defaults, cases, wanted, installed):
    """Replay distinct observation streams without the MeTTa host."""
    def bit(b):
        return '("On")' if b else '("Off")'

    def phase(post):
        return '("Auto")' if post else '("Focus")'

    streams = {}
    for (event, burst, post, steps, calls), result in zip(cases, wanted, strict=True):
        signal = "Quiet" if event is None else "User" if event["user_task"] else "Notice"
        used = 0 if signal == "User" else steps + 1
        tape = f'("LimitReached" {bit(used >= defaults["MAX_FAST_STEPS"])} ("End"))'
        # This fixture can issue only installed nop calls. Rejected proposals
        # consume their slot but supply no tool result to the controller.
        for name in reversed(calls[:defaults["MAX_TOOL_CALLS"]]):
            if installed and name == "nop":
                tape = f'("Result" ("On") ("Returned") {tape})'
        tape = f'("Reply" ("Length") ("Reply" ("Empty") ("Reply" ("Calls") {tape})))'
        start = f'("Ready" {bit(burst)} {phase(post)} ("Input" ("{signal}") {tape}))'
        prompt, after, _, fresh, rest, _ = result
        pace = "Rest" if rest else "Fast"
        expected = (f'(state ("Seen" ("Prompt" ("{direction(prompt)}") {phase(after)}',
                    f'(state ("Saved" {phase(after)} ("Boundary" ("{pace}") {bit(fresh)} {bit(rest)}) ("End")))',
                    f'(state ("Ready" {bit(fresh)} {phase(after)} ("End")))')
        if streams.setdefault(start, expected) != expected:
            raise AssertionError(("indistinguishable inputs require different decisions", start))
    with tempfile.TemporaryDirectory() as work:
        path = Path(work) / "turn.tcalc"
        for start, (prompt, saved, ready) in streams.items():
            path.write_text(f"{rules}\n{start}\n")
            rows = subprocess.check_output(
                [cetta.resolve(), "--lang", "tcalc", "--profile", "observe=run", path],
                cwd=work, env={"PATH": "", "HOME": work}, text=True).splitlines()
            if (not rows[2].startswith(prompt) or rows[-3:-1] != [saved, ready]
                    or "(finished true) (cycle false)" not in rows[-1]):
                raise AssertionError((start, prompt, saved, ready, rows))
    print(f"tcalc matched {len(streams)} distinct streams from {len(cases)} cycles")


def compare_lean(project, defaults, cases, pinned, corrected, installed):
    samples = [dict(userTask=None if event is None else event["user_task"],
                    burst=burst, post=post, count=steps, names=names)
               for event, burst, post, steps, names in cases]
    batch = dict(limit=defaults["MAX_FAST_STEPS"], cap=defaults["MAX_TOOL_CALLS"],
                 samples=samples, installed=installed)
    result = subprocess.run(["lean", "--run", str(HERE / "IterCycles.lean")],
                            cwd=project, input=json.dumps(batch) + "\n",
                            text=True, stdout=subprocess.PIPE)
    if result.returncode:
        raise RuntimeError(result.stdout)
    observed = [json.loads(line) for line in result.stdout.splitlines()]
    for case, old, new, actual in zip(cases, pinned, corrected, observed, strict=True):
        prediction = [[direction(messages), *fields] for messages, *fields in (old, new)]
        if not same_json(actual, prediction):
            raise AssertionError((case, prediction, actual))
    print(f"{len(observed)} matching pairs in Lean (pinned and corrected)")


def example_message(rng):
    role = rng.choice(["user", "tool", "user", "assistant", "tool"])
    text = 'quotes " hej 🪶 hello!\n λ 👀' * rng.choice([0, 1, 1, 2, 4, 10])
    row = dict(role=role, content=text)
    if role == "user" and rng.randrange(2):
        row["content"] = [dict(type="text", text=text),
                          dict(type="image_url", image_url={"url": "data:image/png;base64,abc"})]
    if role == "tool":
        row["tool_call_id"] = "id" + str(rng.randrange(30))
    if role == "assistant":
        row.update(reasoning="old", reasoning_details=[{"type": "blob", "data": "abc"}],
                   reasoning_content="older")
    return row


def cleanups(program):
    rng = random.Random(3101)
    for size, keep, chars, keep_results, images, text in [
            (13, 5, 832, 2, 3, 44), (25, 10, 200000, 6, 1, 20),
            (100, 30, 1000000, 10, 10, 100100), (50, 20, 0, 1, 0, 0),
            (7, 0, 200000, 2, 1, 80)]:
        settings = dict(MAX_EXPERIENCE_SIZE=size, RETAIN_EXPERIENCE_SIZE=keep,
                        MAX_EXPERIENCE_CHARS=chars, RETURN_VALUE_PRESERVE_MESSAGES=keep_results,
                        IMAGE_PRESERVE_MESSAGES=images, RETURN_VALUE_PRESERVE=text)
        lengths = [0, 1, 2, size - keep, size - 1, size, size + 1]
        lengths.extend(rng.randrange(2 * size) for _ in range(5 if size == 100 else 29))
        inputs, outputs = [], []
        for count in lengths:
            bucket = rng.choice([-1, 0, 2])
            rows = [example_message(rng) for _ in range(count)]
            inputs.append((bucket, rows))
            state = dict(settings, experience=copy.deepcopy(rows), cleanup_interval=size - keep,
                         cleanup_bucket=bucket, json=json,
                         __builtins__=dict(len=len, isinstance=isinstance, list=list,
                                           dict=dict, enumerate=enumerate, sum=sum))
            exec(program, state)
            outputs.append([state["cleanup_bucket"], state["experience"]])
        yield f"history cleanups at size {size}", inputs, outputs, settings


def compare(cetta, label, cases, wanted, settings):
    with tempfile.TemporaryDirectory() as work:
        path = Path(work) / "rows.jsonl"
        path.write_text("".join(json.dumps(case) + "\n" for case in cases))
        env = {"HOME": work, "PATH": os.environ["PATH"], "LANG": "C.UTF-8"}
        env.update({key: str(value) for key, value in settings.items()})
        for kind, workers in itertools.product(("GSLT", "plain MeTTa"), (1, 4)):
            reference = [str(HERE / "iter_plain_host.metta")] if kind == "plain MeTTa" else []
            argv = [str(cetta.resolve()), "--lang", "petta", "--profile", "extended",
                    "--import-mode", "ancestor-walk", "--num-threads", str(workers),
                    "--no-results", *reference, str(HERE / "iter_boundaries.metta"), str(path)]
            result = subprocess.run(argv, cwd=work, capture_output=True, text=True, check=True,
                                    env=env)
            got = [json.loads(line) for line in result.stdout.splitlines()]
            if len(got) != len(wanted):
                raise AssertionError((kind, len(wanted), len(got), result.stderr))
            for case, before, after in zip(cases, wanted, got):
                if not same_json(before, after):
                    raise AssertionError((kind, case, before, after))
            print(f"{kind} matched {len(got)} {label} on {workers} worker(s)")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--upstream", required=True, help="local Git checkout of patham9/iter")
    parser.add_argument("--cetta", required=True, type=Path)
    parser.add_argument("--trace", type=Path, help="also run the compiled Replay theory under --lang tcalc")
    parser.add_argument("--lean-project", type=Path,
                        help="also replay in Lean using this project's toolchain and LEAN_PATH")
    args = parser.parse_args()
    program, defaults, trim, replies = reference(args.upstream)
    compare_retries(args.cetta, replies, defaults)
    compare_zero(args.cetta, program, defaults)
    events = [None, {"message": "same", "user_task": True},
              {"message": "same", "user_task": False}]
    calls = [["nop"], ["send"], ["nop", "shell"], ["send", "nop"], ["other", "tool"]]
    cap = defaults["MAX_TOOL_CALLS"]
    calls.extend([["shell"] * (cap - 1) + ["nop", "send"],
                  ["shell"] * cap + ["nop"], ["nop", "nop"]])
    cases = list(itertools.product(events, [True, False], [True, False],
                                   [0, 1, 18, 19, 20, 91], calls))
    # Invalid arguments and an unknown tool take different failure paths.
    # Either rejected nop still requests a new burst on a focused turn.
    for name, fresh in [("nop", True), ("other", False)]:
        for arguments in ("{}", "!"):
            result = expected(program, defaults, None, False, False, 0, [name], arguments)
            if result[3] is not fresh:
                raise AssertionError((name, arguments, result))
    for installed in (False, True):
        label = "installed" if installed else "unavailable"
        pinned = [expected(program, defaults, *case, installed=installed) for case in cases]
        # A refused nop must pace the turn just like any other refused
        # name. Run the pinned branch on that control and keep the actual
        # retained names. A working nop must agree with the pin directly.
        corrected = []
        for case, old in zip(cases, pinned, strict=True):
            new = old
            if not installed:
                renamed = ["other" if name == "nop" else name for name in case[4]]
                control = expected(program, defaults, *case[:4], renamed)
                new = [*control[:-1], old[-1]]
            changed = not same_json(old, new)
            if changed != (not installed and "nop" in old[-1]):
                raise AssertionError((case, old, new))
            corrected.append(new)
        changes = sum(not same_json(a, b) for a, b in zip(pinned, corrected, strict=True))
        print(f"nop {label}: {changes} intentional changes from the pin")
        if args.lean_project:
            compare_lean(args.lean_project, defaults, cases, pinned, corrected, installed)
        if args.trace:
            compare_trace(args.cetta, args.trace.read_text(), defaults, cases, corrected, installed)
        compare(args.cetta, f"Iter cycles with nop {label}", cases, corrected,
                {"ITER_FIXTURE_NOP": int(installed)})
    for label, inputs, outputs, settings in cleanups(trim):
        compare(args.cetta, label, inputs, outputs, settings)


if __name__ == "__main__":
    main()
