"""Compare the native cycle with the pinned upstream decision branches.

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
    # Execute just the decision on user_task and the final pace update.
    # Require the pinned loop structure. Exclude all I/O and setup.
    module = ast.parse(source)
    defaults = {
        node.targets[0].id: int(node.value.args[0].args[1].value)
        for node in module.body if isinstance(node, ast.Assign)
        and isinstance(node.targets[0], ast.Name)
        and node.targets[0].id in {"MAX_FAST_STEPS", "MAX_TOOL_CALLS"}
    }
    loop = module.body[-1]
    if not isinstance(loop, ast.While) or not isinstance(loop.body[-1], ast.Try):
        raise ValueError("unexpected upstream loop structure")
    body = loop.body[-1].body
    direction, = [node for node in body if isinstance(node, ast.If)
                  and isinstance(node.test, ast.Name) and node.test.id == "user_task"]
    cap, = [node for node in ast.walk(loop) if isinstance(node, ast.Assign)
            and ast.unparse(node.targets[0]) == "message.tool_calls"]
    statements = [direction, cap, *body[-4:-1]]
    if [node.lineno for node in statements] != [343, 396, 436, 437, 438]:
        raise ValueError("review the changed decision boundaries")
    cleanup = loop.body[:-1]
    if (cleanup[0].lineno, cleanup[-1].lineno) != (302, 329):
        raise ValueError("review the changed cleanup boundary")
    program = compile(ast.Module(body=statements, type_ignores=[]), pin, "exec")
    trim = compile(ast.Module(body=cleanup, type_ignores=[]), pin, "exec")
    return program, defaults, trim


def expected(program, defaults, event, burst, post, steps, names):
    waits = []
    calls = [SimpleNamespace(function=SimpleNamespace(name=name)) for name in names]
    context = dict(
        user_task=bool(event) and event["user_task"], new_burst=burst,
        post_task_mode=post, autonomous_steps=steps, **defaults,
        message=SimpleNamespace(tool_calls=calls), get_current_time=lambda: "time",
        tui=SimpleNamespace(status=lambda *_: None), experience=[], channel_errors=[],
        slow_wait_for_input=lambda *_: waits.append(True) or ([], False),
        __builtins__={"any": any},
    )
    exec(program, context)
    return [context["base_temporary_message"], context["post_task_mode"],
            context["autonomous_steps"], context["new_burst"], bool(waits),
            [call.function.name for call in context["message"].tool_calls]]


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
            (100, 30, 1000000, 10, 10, 100100), (50, 20, 0, 1, 0, 0)]:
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
        for workers in (1, 4):
            argv = [str(cetta.resolve()), "--lang", "petta", "--profile", "extended",
                    "--import-mode", "ancestor-walk", "--num-threads", str(workers),
                    "--no-results", str(HERE / "iter_boundaries.metta"), str(path)]
            result = subprocess.run(argv, cwd=work, capture_output=True, text=True, check=True,
                                    env=env)
            got = [json.loads(line) for line in result.stdout.splitlines()]
            if len(got) != len(wanted):
                raise AssertionError((len(wanted), len(got), result.stderr))
            for case, before, after in zip(cases, wanted, got):
                if before != after:
                    raise AssertionError((case, before, after))
            print(f"{len(got)} matching {label} on {workers} worker(s)")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--upstream", required=True, help="local Git checkout of patham9/iter")
    parser.add_argument("--cetta", required=True, type=Path)
    args = parser.parse_args()
    program, defaults, trim = reference(args.upstream)
    events = [None, {"message": "same", "user_task": True},
              {"message": "same", "user_task": False}]
    calls = [["nop"], ["send"], ["nop", "shell"], ["send", "nop"], ["other", "tool"]]
    cap = defaults["MAX_TOOL_CALLS"]
    calls.extend([["shell"] * (cap - 1) + ["nop", "send"],
                  ["shell"] * cap + ["nop"], ["nop", "nop"]])
    cases = list(itertools.product(events, [True, False], [True, False],
                                   [0, 1, 18, 19, 20, 91], calls))
    wanted = [expected(program, defaults, *case) for case in cases]
    compare(args.cetta, "Iter cycles", cases, wanted, {})
    for label, inputs, outputs, settings in cleanups(trim):
        compare(args.cetta, label, inputs, outputs, settings)


if __name__ == "__main__":
    main()
