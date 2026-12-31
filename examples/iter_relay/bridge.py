"""Pass closed observations to a persistent Relay session, one operation at a time."""
from contextlib import closing, contextmanager
import json
import os
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
NATIVE = HERE.parent / "iter_native"
RULES = HERE.parents[1] / "modes/iter/Iter.module"
TAGS = set("User Notice Quiet On Off Auto Focus NoEdits Plugin Length Empty Calls Failed Retained Done".split())
OPS = set("Prune Sleep Read Capture Recapture AssemblePrompt TransformNext Disposition AskProvider "
          "RunTools Invoke Save Rollback".split())


def command(engine, program, rules=RULES, **sources):
    args = [engine, "--quiet", "--lang", "relay"]
    if rules is not None:
        args += ["--relay-text", "driver", "Driver.module", "--relay-text", "rules", rules]
    for label, path in sources.items():
        args += ["--relay-text", label, path]
    return [*args, program]


def environment(engine):
    return dict(PATH=os.defpath, LANG="C.UTF-8", CETTA_ROOT=str(engine.parent),
                CETTA_STDLIB=str(engine.parent / "lib"))


def event(data):
    """The native host encodes observations as nullary or applied constructors."""
    if data == "!":
        return "ErrorReply"
    tokens = re.findall(r'"[a-zA-Z]+"|[()]', data)
    if "".join(tokens) != "".join(data.split()):
        raise ValueError("unexpected host input")
    stack = [[]]
    for token in tokens:
        if token == "(":
            if len(stack) > 1 and not stack[-1]:
                raise ValueError("observation without a constructor")
            stack.append([])
        elif token == ")":
            if len(stack) < 2 or not stack[-1]:
                raise ValueError("invalid observation")
            row = stack.pop()
            if len(row) != 1 + {"Plugin": 1, "Retained": 2}.get(row[0], 0):
                raise ValueError("invalid observation arity")
            stack[-1].append(row[0] if len(row) == 1 else "(" + " ".join(row) + ")")
        elif len(stack) < 2 or stack[-1] or token[1:-1] not in TAGS:
            raise ValueError("unknown observation")
        else:
            stack[-1].append(token[1:-1])
    if len(stack) != 1:
        raise ValueError("unfinished observation")
    return "(" + " ".join(stack[0]) + ")"


def operation(line, allowed=OPS):
    """Only one proposed ticket can cross the host boundary."""
    if not re.fullmatch(r"\[\([() A-Za-z]+\)\]", line):
        raise RuntimeError("no single Relay operation: " + line[:160])
    stack = [[]]
    for token in re.findall(r"\(|\)|[A-Za-z]+", line):
        if token == "(":
            stack.append([])
        elif token == ")":
            if len(stack) < 2 or not stack[-1]:
                raise ValueError("invalid Relay field")
            row = stack.pop()
            stack[-1].append(row)
        else:
            stack[-1].append(token)
    if len(stack) != 1 or len(stack[0]) != 1 or stack[0][0][0] not in allowed:
        raise ValueError("unexpected Relay operation: " + line[:160])
    return stack[0][0]


@contextmanager
def session(engine):
    args = ["stdbuf", "-oL", *command(engine, "--repl")]
    with subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          text=True, cwd=HERE, start_new_session=True,
                          env=environment(engine)) as child:
        def ask(commands, allowed=OPS):
            child.stdin.write(commands + "\n")
            child.stdin.flush()
            line = child.stdout.readline()
            if not line:
                raise RuntimeError("Relay stopped")
            return operation(line.rstrip(), allowed)

        try:
            yield ask
        finally:
            if child.poll() is None:
                child.terminate()


def tickets(ask):
    command = '!(include "Ports.metta")\n!(bind! &s (boot))'
    while True:
        reply = yield ask(command + "\n!(present &s)")
        command = "!(bind! &s (continue &s " + event(reply) + "))"


def operations(engine):
    with session(engine) as ask:
        yield from tickets(ask)


def compare_ports(engine):
    replies = (NATIVE / "observations.in").read_text().splitlines()
    expected = [json.loads(row) for row in (NATIVE / "operations.out").read_text().splitlines()]
    if len(replies) + 1 != len(expected):
        raise ValueError("incomplete operation tape")
    with closing(operations(engine)) as port:
        for i, wanted in enumerate(expected):
            actual = next(port) if i == 0 else port.send(replies[i-1])
            if actual != wanted:
                raise AssertionError((i + 1, actual, wanted))
    print(f"Matched {len(expected)} host operations, including every prompt field.")


def live(engine, directory):
    sys.path.insert(0, str(NATIVE))
    import host

    host.run(directory, lambda: operations(engine))


if __name__ == "__main__":
    engine, job = sys.argv[1:]
    live(Path(engine).resolve(), Path(job).resolve())
