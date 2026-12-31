"""Check the offline experiment against independent cases and the interactive tables."""
import itertools
import json
import re
import subprocess

import bridge


def require(value, label):
    if not value:
        raise AssertionError(label)


def together(engine):
    # Load the guest once for the unedited rules. These are repository files,
    # never provider text. Repeated includes share the same definitions.
    files = ("study", "proofs", "smoke", "claims", "routes")
    source = "\n".join((bridge.HERE / f"{name}.metta").read_text() for name in files)
    data = subprocess.check_output(bridge.command(engine, "--repl"), input=source + "\n",
                                   text=True, cwd=bridge.HERE, env=bridge.environment(engine))
    for answer in ["(Checked resume)", "(Checked necessary)", "(Checked after-cut)",
                   "(AskFor Direct Shorter)", "(Invoke Nop)", "(Invoke Read)",
                   "(Save Rest On On)", "(AskFor Select First)",
                   "(Proved (Finish Off On) (Boundary Rest Off On))",
                   "(RefutedReplay (Finish Off On) (Boundary Rest On On) (Boundary Rest Off On))"]:
        require(answer in data, (answer, data[:500]))
    return data


def decisions(output, hypothesis, support, shown):
    require(f"(Conclusion ({hypothesis})" in output and support in output, output[:400])
    require("(Initial (NopSeen AtLimit Rested))" in output, "two easy cases must leave a tie")
    rows = re.findall(r"\(Row (On|Off) (On|Off) (Fast|Rest) (On|Off)\)", output)
    measured = sorted([[n == "On", f == "On", p == "Rest", b == "On"] for n, f, p, b in rows])
    truth = []
    for nop, full in itertools.product((False, True), repeat=2):
        paused = nop or full
        fresh = {"NopSeen": nop, "AtLimit": full, "Rested": paused}[hypothesis]
        truth.append([nop, full, paused, fresh])
    require(measured == truth == sorted(shown), (hypothesis, measured))
    print(f"{hypothesis}: four observations and the proof comparison agree.", flush=True)


def routes(output, shown):
    found = re.findall(r"\(For \(Route (\w+) (\w+) (\w+) (\w+)\) \(\(([A-Za-z ]+)\)\)\)", output)
    expected = []
    for signal, fresh, mode in itertools.product(("Notice", "Quiet", "User"),
                                                 ("Off", "On"), ("Auto", "Focus")):
        if signal == "User":
            direction, mask = "Direct", "Task"
        elif fresh == "On":
            direction, mask = "Select", "Task Fresh"
        else:
            direction = "Continue" if mode == "Focus" else "Explore"
            mask = "Task Fresh Mode"
        expected.append([signal, fresh, mode, direction, mask])
    require(sorted(map(list, found)) == expected == sorted(shown), found)
    for result in ["(BadReuses ())", "(After Notice (ReuseDirection Continue))",
                   "(After User (Recompute Direct))", "(Losing Task ((Route User Off Focus Direct)))"]:
        require(result in output, result)
    counts = re.search(r"\(Reuses \(([0-9 ]+)\)\)", output)
    require(counts and sorted(map(int, counts[1].split())) == [2] * 4 + [4] * 8, "wrong reuse counts")
    print("All 12 routes agree. Reused 40 of 144 directions, no wrong reuses.", flush=True)


def local(engine, run):
    page = (bridge.HERE / "index.html").read_text()
    shown = json.loads(re.search(r"^const data=(.+);$", page, re.MULTILINE)[1])
    output = together(engine)
    require("(Prediction NopSeen On Actual On)" in output, "missing held-out prediction")
    require("(Hits (NopSeen 4) (AtLimit 2) (Rested 3) (InvertedNop 0))" in output, "scores")
    decisions(output, "NopSeen", "(Supported after-cut)", shown["batches"][0])
    routes(output, shown["routes"])
    require("(Proved no-pace-decoder)" in run("impossible"), "pace decoder")
    decisions(run("changed"), "Rested", "(Disagrees after-cut Primitives)", shown["batches"][1])
    decisions(run("swapped"), "AtLimit", "(Disagrees after-cut Handoff)", shown["batches"][2])
    conflict = run("conflict")
    witnesses = re.findall(r"\(Replayed \(Boundary ([A-Za-z ]+)\)\)", conflict)
    require(sorted(witnesses) == ["Fast Off Off", "Rest On On"], conflict[:420])
    for result in ["(Undecided (Finish On On))", "(AtLimit (NoOperation (Stopped",
                   "(Control (Port (Save Rest On On)", "(Input Other))", "(Ready On Focus)) Saved)"]:
        require(result in conflict, result)
    print("Replayed both witnesses. No save on conflict.", flush=True)
    bridge.compare_ports(engine)
