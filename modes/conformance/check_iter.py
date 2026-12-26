"""Compare the native cycle with the pinned upstream decision branches.

Only the reference check needs Python. The upstream module is never imported.
"""
import argparse
import ast
import hashlib
import itertools
import json
import os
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
    return compile(ast.Module(body=statements, type_ignores=[]), pin, "exec"), defaults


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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--upstream", required=True, help="local Git checkout of patham9/iter")
    parser.add_argument("--cetta", required=True, type=Path)
    args = parser.parse_args()
    program, defaults = reference(args.upstream)
    events = [None, {"message": "same", "user_task": True},
              {"message": "same", "user_task": False}]
    calls = [["nop"], ["send"], ["nop", "shell"], ["send", "nop"], ["other", "tool"]]
    cap = defaults["MAX_TOOL_CALLS"]
    calls.extend([["shell"] * (cap - 1) + ["nop", "send"],
                  ["shell"] * cap + ["nop"], ["nop", "nop"]])
    cases = list(itertools.product(events, [True, False], [True, False],
                                   [0, 1, 18, 19, 20, 91], calls))
    wanted = [expected(program, defaults, *case) for case in cases]
    with tempfile.TemporaryDirectory() as work:
        path = Path(work) / "rows.jsonl"
        path.write_text("".join(json.dumps(case) + "\n" for case in cases))
        for workers in (1, 4):
            argv = [str(args.cetta.resolve()), "--lang", "petta", "--profile", "extended",
                    "--import-mode", "ancestor-walk", "--num-threads", str(workers),
                    "--no-results", str(HERE / "iter_boundaries.metta"), str(path)]
            result = subprocess.run(argv, cwd=work, capture_output=True, text=True, check=True,
                                    env={"HOME": work, "PATH": os.environ["PATH"], "LANG": "C.UTF-8"})
            got = [json.loads(line) for line in result.stdout.splitlines()]
            if len(got) != len(wanted):
                raise AssertionError((len(wanted), len(got), result.stderr))
            for case, before, after in zip(cases, wanted, got):
                if before != after:
                    raise AssertionError((case, before, after))
            print(f"{len(got)} matching Iter cycles on {workers} worker(s)")


if __name__ == "__main__":
    main()
