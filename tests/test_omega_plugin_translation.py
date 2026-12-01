#!/usr/bin/env python3
"""Compare a two-module plug-in callback across a native restart and source edit."""

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
FRONTEND = ROOT / "src/python_to_metta_frontend.metta"
COMPILER = ROOT / "src/python_to_metta_compiler.metta"
TRANSLATE = ROOT / "scripts/python_to_metta_cetta.metta"
FLAGS = ("--no-results", "--lang", "petta", "--profile", "extended", "--import-mode", "ancestor-walk")
PLUGIN = '''\
from helper import prefix
from pathlib import Path

def loadOmegaPlugin():
    Path("plugin-loaded.txt").write_text(prefix(" γ-ray "), encoding="utf-8")
'''
HELPER = '''\
def prefix(text: str) -> str:
    clean = text.strip()
    if not clean:
        return "empty"
    if clean:
        if clean.startswith("γ"):
            clean = "{label} " + clean
        else:
            clean = "other " + clean
    return clean
'''
START = '''\
!(import! &self {frontend})
!(case (python-to-metta:cached {parser} (python-to-metta:read-data {manifest}) {cache} {identity})
   (((PythonCompiledArtifactV1 $module $disposition)
      (let $loaded (collapse (catch (import! &self $module)))
        (if (== $loaded (True))
          (let $result (eval (plugin:loadOmegaPlugin))
            (println! (PluginBootV1 $disposition $result)))
          (let $_ (println! (PluginImportFailed $loaded)) (system:exit 1)))))
    ($failure (let $_ (println! $failure) (system:exit 1)))))
'''


def require(condition, detail):
    if not condition:
        raise RuntimeError(detail)


def raw(path):
    return json.dumps(str(path), ensure_ascii=False)


def ident(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def command(argv, cwd, env=None):
    return subprocess.run(argv, cwd=cwd, env=env, capture_output=True, text=True, timeout=30)


def qualify(engine, parser, directory):
    for binary in (engine, parser):
        elf = subprocess.check_output(["readelf", "-d", binary], text=True)
        require("libpython" not in elf.lower(), f"host Python linked into {binary.name}")
    trace = shutil.which("strace")
    require(trace is not None, "strace is required for the native process check")
    frontend_sha = ident(parser)
    engine_sha = ident(engine)
    identity = hashlib.sha256("\n".join((frontend_sha, engine_sha, ident(FRONTEND), ident(COMPILER),
                                            ident(ROOT / "src/state_file_cetta.metta"))).encode()).hexdigest()

    reference = directory / "reference"
    reference.mkdir()
    cache = directory / "cache"
    cache.mkdir()
    helper = directory / "helper.py"
    plugin = directory / "plugin.py"
    manifest = directory / "files.metta"
    native_driver = directory / "boot.metta"
    host_env = {"PATH": os.fspath(directory / "empty-path"), "HOME": os.fspath(directory), "LC_ALL": "C.UTF-8"}
    for root in (directory, reference):
        (root / "plugin.py").write_text(PLUGIN, encoding="utf-8")
    manifest.write_text(f'((PythonFileV1 "helper" {raw(helper)}) (PythonFileV1 "plugin" {raw(plugin)}))\n')
    native_driver.write_text(START.format(frontend=raw(FRONTEND), parser=raw(parser), manifest=raw(manifest),
                                         cache=raw(cache), identity=raw(identity)), encoding="utf-8")
    labels = (("initial", "compiled", 2), ("initial", "reused", 0), ("edited", "compiled", 2))
    cases = []
    for index, (label, disposition, expected_compiler_calls) in enumerate(labels, 1):
        contents = HELPER.format(label=label)
        if index != 2:
            helper.write_text(contents, encoding="utf-8")
            (reference / "helper.py").write_text(contents, encoding="utf-8")
        original = command([sys.executable, "-B", "-c", "import plugin; plugin.loadOmegaPlugin()"], reference)
        require((original.returncode, original.stdout, original.stderr) == (0, "", ""), original.stderr)
        trace_path = directory / "startup.trace"
        new = command([trace, "-f", "-qq", "-e", "trace=execve,execveat,openat", "-o", trace_path,
                       engine, *FLAGS, native_driver], directory, host_env)
        require((new.returncode, new.stdout, new.stderr) == (0, f"(PluginBootV1 {disposition} None)\n", ""),
                f"boot {index}: {new.returncode}, {new.stdout!r}, {new.stderr!r}")
        value = (directory / "plugin-loaded.txt").read_bytes()
        require(value == (reference / "plugin-loaded.txt").read_bytes(), "callback file bytes differ")
        require(value == f"{label} γ-ray".encode(), "callback did not see the selected helper")
        records = trace_path.read_text().splitlines()
        execs = [row for row in records if re.search(r"\bexecve(?:at)?\(", row)]
        require(len(execs) == expected_compiler_calls + 1 and f'execve("{engine}"' in execs[0]
                and all(f'execve("{parser}"' in row and '"--stage", "ast"' in row for row in execs[1:]),
                "the candidate executed an unexpected process or compiler stage")
        writes = [row for row in records if '"plugin-loaded.txt"' in row and "O_TRUNC" in row]
        require(len(writes) == 1, "callback wrote its file more or less than once")
        cases.append({"case": index, "helper": label, "artifact": disposition, "parser_calls": len(execs) - 1,
                      "callback_writes": len(writes), "file_sha256": hashlib.sha256(value).hexdigest()})

    source_manifest = directory / "source.json"
    source_manifest.write_text(json.dumps({"modules": {"helper": "helper.py", "plugin": "plugin.py"}}))
    offline = directory / "offline.metta"
    compilation = command([sys.executable, "-B", ROOT / "scripts/python_to_metta.py", "--manifest", source_manifest,
                           "--cetta", engine, "--out", offline], directory)
    require(compilation.returncode == 0 and not compilation.stderr, compilation.stderr)
    native = command([engine, *FLAGS, TRANSLATE, "native", parser, manifest], directory, host_env)
    require(native.returncode == 0 and not native.stderr and native.stdout == offline.read_text(),
            "native and CPython AST paths emitted different source")
    require(len(list(cache.iterdir())) == 2, "cache should hold exactly the two qualified generations")

    marker = (directory / "plugin-loaded.txt").read_bytes()
    plugin.write_text(PLUGIN.replace("from helper import prefix", "from absent import prefix"), encoding="utf-8")
    refused = command([engine, *FLAGS, native_driver], directory, host_env)
    require(refused.returncode == 1 and "import-closure" in refused.stdout, "missing import was not refused at startup")
    require(len(list(cache.iterdir())) == 2 and (directory / "plugin-loaded.txt").read_bytes() == marker,
            "refused startup published an artifact or ran a callback")
    return {"engine_sha256": engine_sha, "frontend_sha256": frontend_sha, "compiler_identity": identity, "boots": cases,
            "frontends_byte_identical": True, "missing_import_refused": True}


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--cetta", type=Path, required=True)
    args.add_argument("--frontend", type=Path, required=True)
    args.add_argument("--out", type=Path, required=True)
    options = args.parse_args()
    output = options.out.resolve()
    with tempfile.TemporaryDirectory(dir=output.parent) as temporary:
        report = qualify(options.cetta.resolve(), options.frontend.resolve(), Path(temporary))
    output.write_text(json.dumps(report, indent=2) + "\n")
    print("The edited helper was regenerated, the callback matched CPython, and the unchanged restart reused its artifact.")


if __name__ == "__main__":
    main()
