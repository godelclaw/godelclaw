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
PARSER_DRIVER = ROOT / "scripts/python_compiler_parse_cetta.metta"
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
    if clean.startswith("γ"):
        rendered = "{label} " + clean
    else:
        rendered = "other " + clean
    return rendered
'''
START = '''\
!(import! &self {frontend})
{configuration_import}
!(case {artifact}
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


def qualify_utils(engine, directory, descriptor, host_env):
    source = ROOT / "modes/omega/upstream/src/utils.py"
    revision = json.loads((ROOT / "modes/omega/upstream-manifest.json").read_bytes())
    declared = next(item for item in revision["files"] if item["path"] == "src/utils.py")
    require(ident(source) == declared["sha256"], "the utility source differs from the upstream manifest")
    contracts = {
        "listNew": {"args": [], "returns": "List"},
        "listAppend": {"args": ["List", "Value"], "returns": "List"},
        "listSlice": {"args": ["List", "Number", "IntegerOption"], "returns": "List"},
    }
    manifest = directory / "utils.json"
    manifest.write_text(json.dumps({"modules": {"utils": str(source)}, "contracts": {"utils": contracts}}))
    data = directory / "utils-spec.metta"
    signatures = " ".join(
        f'(FunctionContractV1 "utils" {raw(name)} ({" ".join(sig["args"])}) {sig["returns"]})'
        for name, sig in contracts.items()
    )
    data.write_text(f'(PythonFilesV2 ((PythonFileV1 "utils" {raw(source)})) ({signatures}))\n')
    artifact = directory / "utils.metta"
    offline = command([sys.executable, "-B", ROOT / "scripts/python_to_metta.py", "--manifest", manifest,
                       "--cetta", engine, "--out", artifact], directory)
    require((offline.returncode, offline.stdout, offline.stderr) == (0, "", ""), offline.stderr)
    native = command([engine, *FLAGS, TRANSLATE, "native", descriptor, data], directory, host_env)
    require((native.returncode, native.stdout, native.stderr) == (0, artifact.read_text(), ""),
            "utility module differs between frontends")

    cases = [(left, right) for left in (-2**80, -5, -1, 0, 1, 4, 2**80) for right in (-5, -1, 0, 2, 8, None)]
    independent = command([sys.executable, "-B", "-c", '''
import json, runpy, sys
ops = runpy.run_path(sys.argv[1])
original = ops["listNew"]()
alias = ops["listAppend"](original, 11)
ops["listAppend"](alias, 2**70)
ops["listAppend"](original, -3)
rows = []
for left, right in json.loads(sys.argv[2]):
    copy = ops["listSlice"](alias, left) if right is None else ops["listSlice"](alias, left, right)
    ops["listAppend"](copy, 29)
    rows.append([original, copy])
print(json.dumps(rows))
''', source, json.dumps(cases)], directory)
    require(independent.returncode == 0 and not independent.stderr, independent.stderr)
    rows = json.loads(independent.stdout)
    generated = [
        "!(import! &self ./utils.metta)",
        "(= (probe:items $owner $count $acc)"
        "   (if (== $count 0) $acc"
        "     (let $last (- $count 1)"
        "       (probe:items $owner $last (cons-atom (translated:vector-at $owner $last) $acc)))))",
        "(= (probe:snapshot $owner) (probe:items $owner (translated:vector-size $owner) ()))",
    ]
    for index, (left, right) in enumerate(cases):
        bounds = str(left) if right is None else f"{left} {right}"
        generated.append(
            f"!(let* (($original (utils:listNew)) ($alias (utils:listAppend $original 11))"
            f"         ($_ (utils:listAppend $alias {2**70})) ($_ (utils:listAppend $original -3))"
            f"         ($copy (utils:listSlice $alias {bounds})) ($_ (utils:listAppend $copy 29)))"
            f"    (println! (row {index} (probe:snapshot $original) (probe:snapshot $copy))))"
        )
    driver = directory / "utils-test.metta"
    driver.write_text("\n".join(generated) + "\n")
    expected = "".join(
        f"(row {index} ({' '.join(map(str, original))}) ({' '.join(map(str, copy))}))\n"
        for index, (original, copy) in enumerate(rows)
    )
    replay = command([engine, *FLAGS, driver], directory, host_env)
    require((replay.returncode, replay.stdout, replay.stderr) == (0, expected, ""),
            f"utility alias/slice mismatch: {replay.returncode} {replay.stdout[:500]!r} {replay.stderr[:500]!r}")
    return {"source_sha256": ident(source), "generated_sha256": ident(artifact),
            "slice_cases": len(cases), "frontends_byte_identical": True,
            "append_keeps_alias_and_slice_is_independent": True}


def qualify(engine, parser, directory, yaml_decoder=None):
    binaries = (engine, parser) if yaml_decoder is None else (engine, parser, yaml_decoder)
    for binary in binaries:
        elf = subprocess.check_output(["readelf", "-d", binary], text=True)
        require("libpython" not in elf.lower(), f"host Python linked into {binary.name}")
    trace = shutil.which("strace")
    require(trace is not None, "strace is required for the native process check")
    frontend_sha = ident(parser)
    engine_sha = ident(engine)
    language = parser.parent / "langdef/python"
    identity = hashlib.sha256("\n".join((frontend_sha, engine_sha, ident(FRONTEND), ident(COMPILER),
                                            ident(PARSER_DRIVER), ident(language / "core.metta"),
                                            ident(language / "scope.metta"), ident(language / "ast.metta"),
                                            ident(ROOT / "src/state_file_cetta.metta"))).encode()).hexdigest()
    frontend = f"(NativePythonFrontendV1 {raw(parser)} {raw(PARSER_DRIVER)} {raw(language / 'core.metta')})"
    descriptor = directory / "frontend.metta"
    descriptor.write_text(frontend + "\n")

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
    configuration_import = ""
    artifact = (f"(python-to-metta:cached {frontend} (python-to-metta:read-data {raw(manifest)})"
                f" {raw(cache)} {raw(identity)})")
    if yaml_decoder is not None:
        config = directory / "plugins.yaml"
        config.write_text('- name: plugin\n  loader: python\n  location: "{REPO}"\n')
        configuration_import = f"!(import! &self {raw(ROOT / 'src/omega_plugin_configuration.metta')})"
        artifact = f'''\
(case (opcfg:read {raw(yaml_decoder)} {raw(config)} {raw(directory)})
  (((OmegaPluginConfigurationV1 ((OmegaPluginV1 0 "python" $name $location)))
    (python-to-metta:cached-root {frontend} $name
      (path:join $location (str:concat $name ".py")) {raw(cache)} {raw(identity)}))
   ($failure $failure)))'''
    native_driver.write_text(START.format(frontend=raw(FRONTEND), configuration_import=configuration_import,
                                         artifact=artifact), encoding="utf-8")
    labels = (("initial", "compiled", 2), ("initial", "reused", 0), ("edited", "compiled", 2))
    if yaml_decoder is not None:
        labels += (("added-dependency", "compiled", 2), ("shadowed", "compiled", 2), ("shadowed", "reused", 0))
    helper_module = "helper"
    cases = []
    for index, (label, disposition, expected_compiler_calls) in enumerate(labels, 1):
        contents = HELPER.format(label=label)
        if index == 4:
            helper_module = "added_helper"
            helper = directory / f"{helper_module}.py"
            for root in (directory, reference):
                switched = PLUGIN.replace("from helper import prefix", "import added_helper as selected")
                (root / "plugin.py").write_text(switched.replace('prefix(" γ-ray ")', 'selected.prefix(" γ-ray ")'),
                                                encoding="utf-8")
                (root / "added_helper.py").write_text(contents, encoding="utf-8")
        elif index == 5:
            for root in (directory, reference):
                (root / helper_module).mkdir()
                (root / helper_module / "__init__.py").write_text(contents, encoding="utf-8")
            helper = directory / helper_module / "__init__.py"
        elif index in (1, 3):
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
        parser_execs = execs[1:]
        if yaml_decoder is not None:
            require(parser_execs and f'execve("{yaml_decoder}"' in parser_execs[0], "configuration decoder did not run")
            parser_execs = parser_execs[1:]
        require(len(parser_execs) == expected_compiler_calls and f'execve("{engine}"' in execs[0]
                and all(f'execve("{parser}"' in row and '"--lang", "petta"' in row
                        and '"parse-source"' in row for row in parser_execs),
                "the candidate executed an unexpected process or compiler stage")
        writes = [row for row in records if '"plugin-loaded.txt"' in row and "O_TRUNC" in row]
        require(len(writes) == 1, "callback wrote its file more or less than once")
        cases.append({"case": index, "helper": label, "artifact": disposition, "parser_calls": len(parser_execs),
                      "callback_writes": len(writes), "file_sha256": hashlib.sha256(value).hexdigest()})

    source_manifest = directory / "source.json"
    source_manifest.write_text(json.dumps({"modules": {helper_module: str(helper.relative_to(directory)), "plugin": "plugin.py"}}))
    manifest.write_text(f'((PythonFileV1 {raw(helper_module)} {raw(helper)}) (PythonFileV1 "plugin" {raw(plugin)}))\n')
    offline = directory / "offline.metta"
    compilation = command([sys.executable, "-B", ROOT / "scripts/python_to_metta.py", "--manifest", source_manifest,
                           "--cetta", engine, "--out", offline], directory)
    require(compilation.returncode == 0 and not compilation.stderr, compilation.stderr)
    native = command([engine, *FLAGS, TRANSLATE, "native", descriptor, manifest], directory, host_env)
    require(native.returncode == 0 and not native.stderr and native.stdout == offline.read_text(),
            "native and CPython AST paths emitted different source")
    generations = 2 if yaml_decoder is None else 4
    require(len(list(cache.glob("*.metta"))) == generations and not list(cache.glob("source-*.py")),
            "cache should hold only the qualified generations and no staged source files")

    marker = (directory / "plugin-loaded.txt").read_bytes()
    plugin.write_text(PLUGIN.replace("from helper import prefix", "from absent import prefix"), encoding="utf-8")
    refused = command([engine, *FLAGS, native_driver], directory, host_env)
    failed_import = "import-closure" if yaml_decoder is None else "plugin-source"
    require(refused.returncode == 1 and failed_import in refused.stdout, "missing import was not refused at startup")
    require(len(list(cache.glob("*.metta"))) == generations and (directory / "plugin-loaded.txt").read_bytes() == marker,
            "refused startup published an artifact or ran a callback")
    return {"engine_sha256": engine_sha, "frontend_sha256": frontend_sha, "compiler_identity": identity, "boots": cases,
            "frontends_byte_identical": True, "missing_import_refused": True,
            "configured_source_discovery": yaml_decoder is not None,
            "upstream_list_utilities": qualify_utils(engine, directory, descriptor, host_env)}


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--cetta", type=Path, required=True)
    args.add_argument("--frontend", type=Path, required=True)
    args.add_argument("--yaml-decoder", type=Path)
    args.add_argument("--out", type=Path, required=True)
    options = args.parse_args()
    output = options.out.resolve()
    with tempfile.TemporaryDirectory(dir=output.parent) as temporary:
        decoder = options.yaml_decoder.resolve() if options.yaml_decoder else None
        report = qualify(options.cetta.resolve(), options.frontend.resolve(), Path(temporary), decoder)
    output.write_text(json.dumps(report, indent=2) + "\n")
    print("The edited helper was regenerated, the callback matched CPython, and the unchanged restart reused its artifact.")


if __name__ == "__main__":
    main()
