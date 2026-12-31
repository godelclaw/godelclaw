"""Replay Iter equations under PeTTa and the evaluator derived from PeTTa.module."""
import argparse
import hashlib
import itertools
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


HERE = Path(__file__).resolve().parent
REV = "62f3b96ef89a4ad1f5abefc479d21435861d4d3a"  # patham9/iter, metta
DIGEST = "a475bdfb9b7dbb51780f287d8fba384bef685e44d172637d93874ae331c96db4"


def upstream_text(upstream):
    raw = subprocess.check_output(["git", "-C", upstream, "show", f"{REV}:iter.metta"])
    if hashlib.sha256(raw).hexdigest() != DIGEST:
        raise ValueError("unexpected upstream source")
    return raw.decode("utf-8")


def equation(text, name):
    """The pinned file indents every continuation line of these equations."""
    start = text.index("\n(= (" + name) + 1
    end = text.index("\n", start)
    while text.startswith(" ", end + 1):
        end = text.index("\n", end + 1)
    return text[start:end] + "\n"


def literal(requests):
    def row(message):
        if message["role"] not in ("system", "user"):
            raise ValueError("unexpected fixture role")
        return "({} {})".format(message["role"], json.dumps(message["content"], ensure_ascii=False))
    return "(" + " ".join("(" + " ".join(map(row, r)) + ")" for r in requests) + ")"


def prompt(text, requests):
    helpers = ("MAX_TOKENS)", "MAX_TOOLS)", "MAX_TOOL_DESCRIPTION_CHARS)", "DYNAMIC_TIMEOUT)",
               "MAX_TOOL_CALLS)", "str-cat ", "empty-string ", "join ", "snoc ", "push! ", "take ")
    states = ("temporary_message INOPS TOOLS TRANSFORMATIONS MEMORY request_messages "
              "request_tools message finish_reason response usage tool_calls seen")
    terms = [equation(text, name) for name in helpers]
    terms += [(HERE / "iter_ports.metta").read_text(), equation(text, "LLMLoop ")]
    terms += [f"!(bind! &{name} (new-state ()))" for name in states.split()]
    # Check order inside one tagged result. The outer checker compares bags.
    terms += ['!(bind! &experience (new-state ((user "goal"))))',
              '!(bind! &base_temporary_message (new-state ((user "base"))))',
              '!(LLMLoop ())',
              f'!(let $r (get-state &seen) (Trial (== (as-text $r) (as-text {literal(requests)})) '
              '(get-state &tool_calls) (get-state &experience)))']
    return "\n".join(terms) + "\n"


def tagged(index, expression):
    return f'!(let $answer {expression} ("case{index}" $answer))'


def messages(text):
    # The retained-name expression is inside Loop, whose final cut is outside the definition.
    nop = "(is-member nop (map-atom (get-state &tool_calls) $call (index-atom $call 1)))"
    if text.count(nop) != 1:
        raise ValueError("retained-call test changed")
    lines = [equation(text, "drop_leading_tool_messages "), "!(bind! &tool_calls (new-state ()))"]
    for i, calls in enumerate(['()', '(("a" search "{}"))', '(("a" nop "[]"))',
                               '(("a" search "{}") ("b" nop "{}"))']):
        lines.extend([f'!(change-state! &tool_calls {calls})', tagged(i, nop)])
    for i, rows in enumerate(['()', '((user "keep") (tool "b" "keep"))',
                              '((tool "a" "drop") (tool "b" "drop") (user "keep"))',
                              '((tool "a" "drop"))'], 4):
        lines.append(tagged(i, f"(drop_leading_tool_messages {rows})"))
    return "\n".join(lines) + "\n"


def controller():
    bits = ("On", "Off")
    questions = []
    for name, domains in [
        ("poll", (("User", "Notice", "Quiet"), bits, ("Focus", "Auto"))),
        ("finish", (bits, bits)), ("tally", (bits, bits)),
        ("response", (("Calls", "Empty", "Length", "Failed"),)),
        ("receive", (("Last", "Spare"), ("AnsweredRequest", "Declined", "Unavailable"))),
    ]:
        for inputs in itertools.product(*domains):
            values = " ".join(f'("{x}")' for x in inputs)
            questions.append(f'(plain:{name} {values})')
    for term in ['("StartCycle")', '("Received" ("Ask" plain:response) ("Empty"))',
                 '("AfterTools" ("Execute" plain:finish) ("On") ("Off"))',
                 '("Fold" ("On"))', '("Fold" ("Off"))']:
        questions.append(f"(plain:read {term})")
    return (HERE / "iter_plain.metta").read_text() + "\n" + "\n".join(
        tagged(i, q) for i, q in enumerate(questions)) + "\n"


def specialize(program, work, cli, root):
    """Emit the whole program including its questions, then run it separately."""
    specialized = work / f"{program.stem}.specialized.metta"
    specialized.write_bytes(subprocess.check_output(
        [*cli, "--no-results", HERE / "iter_space.metta", "--", program, "emit"], cwd=root))
    return subprocess.check_output([*cli, "--quiet", specialized], text=True, cwd=root)


def edited(work, cli, root):
    """Compare one live edit and its undo, then isolate the changed snapshot."""
    plain = (HERE / "iter_plain.metta").read_text()
    changes = (HERE / "iter_edit.metta").read_text()
    program = work / "live.metta"
    program.write_text(plain + "\n" + changes)
    rest = '("Boundary" ("Rest") ("On") ("On"))'
    both = sorted([f"(WithRival {rest})", '(WithRival ("Boundary" ("Fast") ("Off") ("Off")))'])
    direct = subprocess.check_output([*cli, "--quiet", program], text=True, cwd=root)
    for result in (direct, specialize(program, work, cli, root)):
        lines = result.splitlines()
        if (lines[:2] != [f"(Before {rest})", "true"] or sorted(lines[2:-2]) != both
                or lines[-2:] != ["true", f"(Restored {rest})"]):
            raise ValueError(f"lost an alternative: {result[-400:]}")
    print("Ordinary and specialized PeTTa both gave 1, 2, 1 decisions across an edit and its undo.")
    added, = [line for line in changes.splitlines() if line.startswith("!(add-atom &self ")]
    ask, = [line for line in changes.splitlines() if "(WithRival " in line]
    equation = added.removeprefix("!(add-atom &self ").removesuffix(")")
    return plain + "\n" + equation + "\n" + ask + "\n", both


def by_steps(root, folder, work, dialect):
    engine = root / "cetta"
    checker = root / "tests/gslt/petta/check_programs.py"
    count = len(list(folder.glob("*.metta")))
    result = subprocess.run([sys.executable, "-B", checker, engine, folder, "--by-steps",
                             "--dialect", dialect, "--jobs", "1", "--names"], cwd=root,
                            stdout=subprocess.PIPE, text=True, env=dict(os.environ, TMPDIR=work))
    # Refusals and timeouts need not give the checker a failing exit status.
    lines = result.stdout.splitlines()
    for line in lines:
        if not line.startswith("the programs are in "):  # temporary copies expire on return
            print(line)
    if result.returncode or f"{count} programs by steps: {count} same, 0 refused" not in lines:
        raise SystemExit(f"{dialect} step comparison incomplete")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--upstream", type=Path, help="patham9/iter Git checkout")
    parser.add_argument("--cetta-source", type=Path, required=True, help="built CeTTa source tree")
    parser.add_argument("--live-steps", choices=["petta", "he"],
                        help="test only the in-place edit in this dialect's step evaluator")
    args = parser.parse_args()
    root = args.cetta_source.resolve()
    # The checker copies its input directory. Supply only the selected programs.
    with tempfile.TemporaryDirectory() as work:
        folder = Path(work) / "input/tests/iter"
        folder.mkdir(parents=True)
        if args.live_steps:
            source = (HERE / "iter_plain.metta").read_text() + "\n" + (HERE / "iter_edit.metta").read_text()
            (folder / "live.metta").write_text(source)
            by_steps(root, folder, work, args.live_steps)
            return
        if not args.upstream:
            parser.error("--upstream is required for the fixed-program comparison")
        fixed(args.upstream, root, folder, Path(work))
        print("By steps: fixed equations only. Use --live-steps petta for the in-place edit.")
        by_steps(root, folder, work, "petta")


def fixed(upstream, root, folder, work):
    text = upstream_text(upstream)
    cli = [root / "cetta", "--lang", "petta", "--profile", "extended"]
    requests = json.loads(subprocess.check_output([*cli, "--no-results", HERE / "iter_prompt.metta"]))
    if len(requests) != 3:
        raise ValueError("expected three attempts")
    snapshot, both = edited(work, cli, root)
    for name, body in [("prompt", prompt(text, requests)), ("messages", messages(text)),
                       ("controller", controller()), ("snapshot", snapshot)]:
        file = folder / f"{name}.metta"
        file.write_text(body, encoding="utf-8")
        output = subprocess.check_output([*cli, "--quiet", file], cwd=root, text=True)
        if name == "prompt":
            if output.splitlines()[-1:] != ['(Trial true (("id" nop "{}")) ((user "goal")))']:
                raise ValueError(f"prompt mismatch: {output[-400:]}")
            if specialize(file, work, cli, root) != output:
                raise ValueError("the specialized LLMLoop changed its answers")
            print("LLMLoop matched all three Iter.module prompts, retained nop and left history intact.")
        elif name == "snapshot":
            if sorted(output.splitlines()) != both:
                raise ValueError("the new snapshot must include both decisions")
        else:
            answers = [line for line in output.splitlines() if line.startswith('("case')]
            expected = 8 if name == "messages" else 35
            if len(answers) != expected or any(not line.startswith(f'("case{i}" ')
                                               for i, line in enumerate(answers)):
                raise ValueError(f"missing or repeated answers in {name}")


if __name__ == "__main__":
    main()
