#!/usr/bin/env python3
"""Qualify direct Python-to-MeTTa lowering against CPython on Linux.

Run with CPython 3.12 and provide the stock CeTTa executable with --cetta.
The output directory receives the callable formatter and the replay receipt.
The process check uses readelf and strace.
"""

import argparse
import hashlib
import json
import random
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
TRANSLATOR = ROOT / "scripts/python_to_metta.py"
FORMATTER = "_format_omega_version"
MODULE = "format_omega_version.metta"
HEAD = f"omega:helper:{FORMATTER}"
CETTA_FLAGS = ("--no-results", "--lang", "petta", "--profile", "extended", "--import-mode", "ancestor-walk")

ORACLE = """
import json, runpy, sys, time
from pathlib import Path

source, entry, mode = sys.argv[1:]
sys.path.insert(0, str(Path(source).parents[1]))
function = runpy.run_path(source)[entry]
if mode == 'values':
    result = [function(*arguments) for arguments in json.load(sys.stdin)]
else:
    text = ' Omega ' + 'x' * int(mode) + ' '
    total = 0
    start = time.process_time_ns()
    for _ in range(64):
        total += len(function(text))
    result = (total, time.process_time_ns() - start)
print(json.dumps(result, ensure_ascii=True))
"""

SECOND_SOURCE = '''\
def decorate(value: str, prefix: str) -> str | None:
    value = value.strip()
    if value.startswith("!"):
        return None
    if not prefix:
        value = value[len("Ω"):]
    if value:
        return f'"{prefix}{value}\\n'
    return None

def predicate(value: str) -> bool:
    blank = not value.strip()
    if value.startswith("Ω"):
        return True
    return blank

def suffix(value: str) -> str:
    return value.strip()[2:]

def literal() -> str:
    return "Ω\\0\\n"
'''

REFUSALS = {
    "unresolved": 'def probe(value: str) -> str:\n    return missing\n',
    "unbound": 'def probe(value: str) -> str:\n    if value:\n        local = value\n    return local\n',
    "dynamic-index": 'def probe(value: str, index: str) -> str:\n    return value[len(index):]\n',
    "format-spec": 'def probe(value: str) -> str:\n    return f"{value:>8}"\n',
    "surrogate-literal": 'def probe(value: str) -> str:\n    return "\\ud800"\n',
    "unknown-method": 'def probe(value: str) -> str:\n    return value.lower()\n',
    "loops": 'def probe(value: str) -> str:\n    for _ in value:\n        return value\n    return value\n',
    "module-shadow": 'def len(value):\n    return 0\ndef probe(value: str) -> str:\n    return value[len("x"):]\n',
    "argument-shadow": 'def probe(value: str, len: str) -> str:\n    return value[len("x"):]\n',
    "bad-annotation": 'def probe(value: int) -> str:\n    return value\n',
    "fallthrough": 'def probe(value: str) -> str | None:\n    if value:\n        return value\n',
    "wrong-return": 'def probe(value: str) -> str:\n    return False\n',
}


def require(condition, reason):
    if not condition:
        raise RuntimeError(reason)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def transcribe(source, entry, namespace, output):
    return subprocess.run(
        [sys.executable, "-B", TRANSLATOR, source, "--entry", entry,
         "--namespace", namespace, "--out", output],
        capture_output=True, text=True, timeout=15,
    )


def build(source, entry, namespace, output):
    process = transcribe(source, entry, namespace, output)
    require(process.returncode == 0 and not process.stderr, f"translation failed: {process.stderr}")


def oracle(source, entry, inputs=None, mode="values"):
    proc = subprocess.run(
        [sys.executable, "-I", "-B", "-c", ORACLE, source, entry, mode],
        cwd=source.parent, input=json.dumps(inputs, ensure_ascii=True),
        text=True, capture_output=True, timeout=30, check=True,
    )
    require(not proc.stderr, f"oracle wrote diagnostics: {proc.stderr}")
    return json.loads(proc.stdout)


def point_list(text):
    return "(" + " ".join(str(ord(char)) for char in text) + ")"


def cases_for_formatter():
    spaces = [chr(code) for code in range(sys.maxunicode + 1) if chr(code).isspace()]
    values = ["", "Omega", "Omega ", "Omega version=", "Omega version=v1", "Omega v2",
              " v3\r\n", "\ufeff", "\u200b", "Ω🙂e\u0301", "Omega \0🙂", "\0", 'a"\\b',
              "Omega\u00a0v4", "Omega version=Omega v5", "Omega \U0010ffff",
              "\tOmega version=\x00\n", "".join(spaces)]
    for space in spaces:
        values.extend((space, f"{space}Omega Ω{space}", f"Ω{space}x"))
    generator = random.Random(127)
    alphabet = 'Ω🙂a"\\\0\u0301\ufeff \x1c\t'
    for _ in range(80):
        prefix = generator.choice(("", "Omega ", "Omega version=", "\tOmega "))
        values.append(prefix + "".join(generator.choices(alphabet, k=generator.randrange(1, 25))))
    return [[value] for value in dict.fromkeys(values)]


def encoded(value):
    if value is None:
        return "none"
    if type(value) is bool:
        return "true" if value else "false"
    return point_list(value)


def value_driver(module, head, inputs, kind):
    forms = [f"!(import! &self ./{module})", '''
(= (points $text)
  (if (== (get-type $text) String)
    (str:python-codepoints $text)
    (wrong-result-type (get-type $text))))''']
    for index, row in enumerate(inputs):
        args = " ".join(f"(str:from-codepoints {point_list(text)})" for text in row)
        if kind == "optional":
            result = "(case $value (((Some $text) (points $text)) (None none) ($bad $bad)))"
        elif kind == "str":
            result = "(points $value)"
        else:
            result = "(if (== (get-type $value) Bool) $value (wrong-result-type (get-type $value)))"
        invocation = " ".join(part for part in (head, args) if part)
        forms.append(f"!(let $value ({invocation}) (println! (row {index} {result})))")
    return "\n".join(forms) + "\n"


def execute(cetta, directory, source, *, trace=False):
    path = directory / "driver.metta"
    path.write_text(source, encoding="utf-8")
    cmd = [cetta, *CETTA_FLAGS, path]
    logfile = directory / "exec.trace"
    if trace:
        strace = shutil.which("strace")
        require(strace is not None, "strace is required for the process check")
        cmd = [strace, "-f", "-qq", "-e", "trace=execve,execveat", "-o", logfile, *cmd]
    started = time.monotonic_ns()
    proc = subprocess.run(
        cmd, cwd=directory, env={"HOME": str(directory), "PATH": "/nonexistent", "LC_ALL": "C.UTF-8"},
        text=True, capture_output=True, timeout=30,
    )
    duration = time.monotonic_ns() - started
    require(proc.returncode == 0 and not proc.stderr, f"CeTTa failed: {proc.stderr}\n{proc.stdout[:500]}")
    if trace:
        events = logfile.read_text().splitlines()
        calls = [line for line in events if re.search(r"\bexecve(?:at)?\(", line)]
        require(len(calls) == 1 and f'execve("{cetta}"' in calls[0] and calls[0].endswith("= 0"),
                "the candidate must execute only CeTTa")
    return proc.stdout.splitlines(), duration


def differential(cetta, directory, source, entry, module, head, inputs, kind, trace=False):
    expect = [f"(row {i} {encoded(value)})" for i, value in enumerate(oracle(source, entry, inputs))]
    actual, _ = execute(cetta, directory, value_driver(module, head, inputs, kind), trace=trace)
    require(len(actual) == len(expect), f"{entry}: expected {len(expect)} single results, saw {len(actual)}")
    for row, wanted, found in zip(inputs, expect, actual):
        require(wanted == found, f"{entry}{tuple(row)!r}: expected {wanted}, got {found}")
    return expect


def benchmark(cetta, directory, source):
    start_form = f'!(import! &self ./{MODULE})\n!(println! Loaded)\n'
    startup = []
    for _ in range(5):
        rows, elapsed = execute(cetta, directory, start_form)
        require(rows == ["Loaded"], "missing native startup marker")
        startup.append(elapsed)
    samples = []
    for size in (1024, 8192, 65536):
        input_text = " Omega " + "x" * size + " "
        program = f'''\
!(import! &self ./{MODULE})
!(import! &self (library system))
(= (bench $count $input $total)
  (if (== $count 0) $total
    (let (Some $text) ({HEAD} $input)
      (bench (- $count 1) $input (+ $total (str:byte-length $text))))))
!(let* (($start (system:cpu-time-ns))
        ($total (bench 64 "{input_text}" 0))
        ($elapsed (- (system:cpu-time-ns) $start)))
  (println! (bench-result $total $elapsed)))
'''
        native_times, oracle_times = [], []
        for index in range(5):
            if index % 2:
                actual, _ = execute(cetta, directory, program)
                expected, oracle_ns = oracle(source, FORMATTER, mode=str(size))
            else:
                expected, oracle_ns = oracle(source, FORMATTER, mode=str(size))
                actual, _ = execute(cetta, directory, program)
            parsed = re.fullmatch(r"\(bench-result (\d+) (\d+)\)", "\n".join(actual))
            require(parsed and int(parsed[1]) == expected, f"wrong benchmark result for {size} bytes")
            native_times.append(int(parsed[2]) / 64)
            oracle_times.append(oracle_ns / 64)
        samples.append({"payload_bytes": size, "cetta_cpu_ns_per_call": statistics.median(native_times),
                        "cpython_cpu_ns_per_call": statistics.median(oracle_times)})
    first, last = samples[0], samples[-1]
    ratio = last["cetta_cpu_ns_per_call"] / first["cetta_cpu_ns_per_call"]
    require(ratio <= 2 * last["payload_bytes"] / first["payload_bytes"], "unexpected superlinear formatter growth")
    return {"startup_wall_ns_median": statistics.median(startup), "warm": samples}


def qualify(args, directory):
    source = args.omega_root / "src/helper.py"
    identity_paths = {"source_sha256": source, "translator_sha256": TRANSLATOR,
                      "engine_sha256": args.cetta, "oracle_sha256": Path(sys.executable),
                      "manifest_sha256": args.manifest, "harness_sha256": Path(__file__)}
    identities = {name: digest(path) for name, path in identity_paths.items()}
    manifest = json.loads(args.manifest.read_bytes())
    declared = next(row for row in manifest["files"] if row["path"] == "src/helper.py")
    require(identities["source_sha256"] == declared["sha256"], "Omega helper differs from the upstream manifest")
    dynamic = subprocess.check_output(["readelf", "-d", args.cetta], text=True)
    require("libpython" not in dynamic.lower(), "CeTTa links a Python runtime")

    module = directory / MODULE
    build(source, FORMATTER, "omega:helper", module)
    build(source, FORMATTER, "omega:helper", directory / "repeat.metta")
    require(module.read_bytes() == (directory / "repeat.metta").read_bytes(), "regeneration changed bytes")
    inputs = cases_for_formatter()
    expected = differential(args.cetta, directory, source, FORMATTER, MODULE, HEAD, inputs, "optional", trace=True)
    second = directory / "literal_and_binding.py"
    second.write_text(SECOND_SOURCE, encoding="utf-8")
    fixtures = (
        ("decorate", [[" !ignore ", "p"], [" Ω🙂\0 ", ""], ["  aa ", "ζ"], [" Ω ", ""], ["", ""]], "optional"),
        ("predicate", [[""], [" \u00a0"], ["Ω"], ["not empty"]], "bool"),
        ("suffix", [[" Ω🙂hello "], [" x "], ['\\"\0']], "str"),
        ("literal", [[]], "str"),
    )
    for entry, rows, kind in fixtures:
        build(second, entry, "fixture", directory / f"{entry}.metta")
        differential(args.cetta, directory, second, entry, f"{entry}.metta", f"fixture:{entry}", rows, kind)

    refused = directory / "refused.py"
    sentinel = directory / "existing.metta"
    sentinel.write_bytes(b"keep existing artifact\n")
    for label, bad_source in REFUSALS.items():
        refused.write_text(bad_source, encoding="utf-8")
        result = transcribe(refused, "probe", "fixture", sentinel)
        require(result.returncode == 1 and re.search(r"refused\.py:\d+:\d+: ", result.stderr)
                and sentinel.read_bytes() == b"keep existing artifact\n", f"missing atomic refusal for {label}")

    calls = ("Symbol", "1", "(str:from-python-codepoints (56320))")
    rows = "\n".join(f"!(println! ({HEAD} {text}))" for text in calls)
    outputs, _ = execute(args.cetta, directory, f"!(import! &self ./{MODULE})\n{rows}\n")
    require(outputs == [f"(Error {HEAD} (ExpectedUnicodeScalarString 1))"] * len(calls), "input-domain refusal failed")
    mutated = module.read_text().replace("str:strip-python", "str:trim", 1)
    (directory / "mutant.metta").write_text(mutated, encoding="utf-8")
    wrong, _ = execute(args.cetta, directory, value_driver("mutant.metta", HEAD, inputs, "optional"))
    require(len(wrong) == len(expected) and wrong != expected, "the differential missed an ordinary-trim mutant")

    timing = benchmark(args.cetta, directory, source)
    require(identities == {name: digest(path) for name, path in identity_paths.items()}, "qualification inputs changed")
    identities.update(generated_sha256=digest(module), oracle=sys.version.split()[0])
    cases = {"omega": len(inputs), "other_functions": sum(len(rows) for _, rows, _ in fixtures),
             "build_refusals": len(REFUSALS), "argument_refusals": len(calls), "killed_mutants": 1}
    receipt_id = hashlib.sha256(json.dumps({"identities": identities, "cases": cases, "results": expected},
                                          sort_keys=True).encode()).hexdigest()
    return {"identities": identities, "cases": cases, "timing": timing, "batches": [{
        "repository": manifest["repository"], "revision": manifest["commit"],
        "subject": f'sha256:{identities["generated_sha256"]}', "engine": f'sha256:{identities["engine_sha256"]}',
        "layer": "direct-translation", "receipt": f"sha256:{receipt_id}", "results": [{
            "capability": "CapVersionFormat", "case": "omega-version-formatter/cpython-differential", "outcome": "matched",
            "detail": f"{len(inputs)} decoded scalar-string inputs produced identical return kinds and code points."
        }]
    }]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cetta", required=True, type=Path)
    parser.add_argument("--omega-root", type=Path, default=ROOT / "modes/omega/upstream")
    parser.add_argument("--manifest", type=Path, default=ROOT / "modes/omega/upstream-manifest.json")
    parser.add_argument("--out-dir", required=True, type=Path)
    args = parser.parse_args()
    for name in ("cetta", "omega_root", "manifest", "out_dir"):
        setattr(args, name, getattr(args, name).resolve())
    require(sys.implementation.name == "cpython" and sys.version_info[:2] == (3, 12), "use CPython 3.12")
    args.out_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=args.out_dir) as temporary:
        scratch = Path(temporary)
        receipt = qualify(args, scratch)
        (scratch / "qualification.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
        for name in (MODULE, "qualification.json"):
            (scratch / name).replace(args.out_dir / name)
    print(json.dumps({"cases": receipt["cases"], "timing": receipt["timing"]}, indent=2))


if __name__ == "__main__":
    main()
