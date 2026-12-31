"""Cross-process handoff of the retained-call controller. No model or tool runs."""

import json
import os
from pathlib import Path
import subprocess
import tempfile

import bridge


def execute(engine, rules, source):
    args = bridge.command(engine, "--repl", rules, page="BatchStream.module")
    return subprocess.check_output(args, cwd=bridge.HERE, text=True, env=bridge.environment(engine),
                                   input=source + "\n").splitlines()


def decision(outcome):
    if outcome == "Same":
        return None
    status, (tag, *bits) = outcome
    if status != "Diff" or tag != "Suffix":
        raise ValueError(outcome)
    return [{"Nop": True, "Other": False}[name] for name in bits]


def save(row):
    head, speed, fresh, reset = row
    if head != "Boundary":
        raise ValueError(row)
    bit = {"On": True, "Off": False}
    return dict(rest={"Rest": True, "Fast": False}[speed], fresh=bit[fresh], reset=bit[reset])


def observations(line):
    _, low, high = bridge.operation(line, {"Review"})
    for full, row in zip(("Off", "On"), (low, high)):
        if row == ["Unresolved", full]:
            yield None, "unresolved"
            continue
        tag, flag, cells, clear, seen, first, second = row
        if tag != "Clock" or flag != full or cells[0] != "Tally" or len(cells) != 5:
            raise ValueError(row)
        keys = ("offOff", "offOn", "onOff", "onOn")
        bits = {k: {"On": True, "Off": False}[x] for k, x in zip(keys, cells[1:])}
        data = dict(full=full == "On", clear=save(clear), seen=save(seen), **bits)
        yield data, [decision(first), decision(second)]


def check_lean(root, rows):
    # This dependency chain uses only Lean's toolchain and the MeTTapedia sources.
    cwd = root.resolve() / "lean/mettapedia"
    oracle = bridge.HERE.parents[1] / "modes/conformance/IterRevision.lean"
    with tempfile.TemporaryDirectory() as work:
        env = dict(os.environ, LEAN_PATH=work)
        modules = ["Tools/ExposedRepr", "Machines/AsyncWait", "Machines/AdmissionFrontier",
                   "Machines/CooperativeQueue", "Machines/EventPump", "Machines/IterController",
                   "Machines/IterBehavior", "Machines/IterRevision", "Machines/IterStream"]
        for name in modules:
            path = Path("Mettapedia") / name
            target = Path(work) / path.with_suffix(".olean")
            target.parent.mkdir(parents=True, exist_ok=True)
            result = subprocess.run(["lean", "-R", ".", "-o", target, path.with_suffix(".lean")],
                                    cwd=cwd, env=env, text=True, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT)
            if result.returncode:
                raise SystemExit(f"Lean failed while building {name} ({result.returncode})\n"
                                 + result.stdout)
        wire = json.dumps([row for row, _ in rows])
        result = subprocess.check_output(["lean", "--run", oracle], cwd=cwd, env=env,
                                         text=True, input=wire + "\n")
        predicted = [json.loads(line) for line in result.splitlines()]
        expected = [verdict for _, verdict in rows]
        if predicted != expected:
            raise AssertionError(("Lean", predicted, "Relay", expected))
    print(f"Lean agreed on {2 * len(rows)} start states across the deterministic tables.")


def check(engine, variant, mettapedia):
    if not (engine.parent / "lib/relay_oslf_evidence.metta").is_file():
        raise SystemExit("This CeTTa installation lacks Relay's oslf-evidence library. "
                         "Set CETTA_BIN to the engine at CETTA_REF with its matching lib/. "
                         "To build a new bundle from the repository root, use "
                         "./scripts/build_cetta.sh --prefix NEW_DIRECTORY.")
    source = (bridge.HERE / "prefixes.metta").read_text()
    baseline, stream, port, pending = execute(
        engine, bridge.RULES, source + "\n!(repr &collect)\n!(repr (pending))")
    if stream != ("[(Stream (Edges True) (SeenStaysFresh established) (ClearStaysFresh refuted) "
                  "(CanFinishFresh established) (MustEnd refuted))]"):
        raise AssertionError(stream)
    print("Stream verified. A nop persists. A stream can finish fresh, but need not end.", flush=True)
    records = []

    def review(line, expected):
        for (row, actual), wanted in zip(observations(line), expected, strict=True):
            if actual != wanted:
                raise AssertionError((line, wanted, actual))
            if row is not None:
                records.append((row, actual))

    same = [None, None]
    review(baseline, (same, same))
    # Only the two values printed by the sender cross into each fresh reader.
    saved, = json.loads(port)
    waiting, = json.loads(pending)
    read = f"""
!(include "Handoff.metta")
!(bind! &saved (parse {json.dumps(saved)}))
!(bind! &waiting (parse {json.dumps(waiting)}))
!(bind! &received (compare-port &saved))
!(let $r &received $r)
!(Last (last-result &waiting))
"""
    with tempfile.TemporaryDirectory() as work:
        moved, last, new = execute(engine, variant("swapped", work), read + "!(compare-port &collect)")
        review(moved, (same, same))
        review(new, ([[True], []], [[], None]))
        if last != "[(Last (Save Rest On On))]":
            raise AssertionError(last)
        print("Swapped binder. The received continuation survives. The new one differs.", flush=True)

        moved, last = execute(engine, variant("changed", work), read)
        review(moved, (same, [[], None]))
        if last != "[(Last (Save Rest On On))]":
            raise AssertionError(last)
        print("Changed limit. A full clock differs only while no nop has been seen.", flush=True)

        edited = read + '!(include "Stream.metta")\n!(stream-edit (document:text &page) &received)'
        moved, last, edit = execute(engine, variant("forget", work), edited)
        review(moved, ([[True, False], [False]], [[True, False], [False]]))
        if last != "[(Last (Save Rest Off On))]" or edit != (
                "[(Edit (OldEdges False) (NewEdges True) (OldProof Rejected) (SeenStaysFresh refuted))]"):
            raise AssertionError((last, edit))
        print("Last name only. [nop, other] loses the mark. The old invariant fails.", flush=True)

        moved, last = execute(engine, variant("conflict", work), read)
        review(moved, (same, "unresolved"))
        if last != "[(Last Stopped)]":
            raise AssertionError(last)
        print("Conflicting rules. No verdict for the full clock and no save for the pending call.")
    if mettapedia is not None:
        check_lean(mettapedia, records)
