#!/usr/bin/env python3
"""Differential qualification of the generic libyaml + PeTTa YAML value contract."""

import argparse
import hashlib
import json
import math
import os
import re
import shutil
import struct
import subprocess
import tempfile
from pathlib import Path

import yaml


ROOT = Path(__file__).resolve().parents[1]
YAML_NATIVE = ROOT / "src/yaml_native.metta"
YAML_AST_C = ROOT / "tools/yaml_ast.c"
OPCFG_METTA = ROOT / "src/omega_plugin_configuration.metta"
FLAGS = ("--no-results", "--lang", "petta", "--profile", "extended", "--import-mode", "ancestor-walk")

VENDORED_OMEGA_YAMLS = (
    "config/config.yaml",
    "tests/res/src_config_empty.yaml",
    "tests/res/src_config_filled.yaml",
    "tests/res/src_config_priorities.yaml",
)

FULL_OMEGA_YAMLS = (
    "config/config.yaml",
    "config/plugins.yaml",
    "profile/policy.yaml",
    "profile/policy-gpu.yaml",
    "tests/res/src_config_empty.yaml",
    "tests/res/src_config_filled.yaml",
    "tests/res/src_config_priorities.yaml",
)


def require(condition, detail):
    if not condition:
        raise RuntimeError(detail)


def metta_str(value):
    return json.dumps(str(value), ensure_ascii=False)


def sha256_file(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run_cmd(argv, cwd, env=None, timeout=60):
    return subprocess.run(argv, cwd=cwd, env=env, capture_output=True, text=True, timeout=timeout)


def compile_yaml_ast(out_bin):
    compiler = shutil.which("cc") or shutil.which("gcc")
    require(compiler is not None, "a C compiler is required to build tools/yaml_ast.c")
    res = run_cmd([compiler, "-O2", "-Wall", "-Wextra", "-Werror", str(YAML_AST_C), "-o", str(out_bin), "-lyaml"],
                  cwd=ROOT)
    require(res.returncode == 0, f"failed to build yaml_ast: {res.stderr}")
    return out_bin


def py_to_tagged(obj):
    if obj is None:
        return ["null"]
    if isinstance(obj, bool):
        return ["bool", obj]
    if isinstance(obj, int):
        return ["int", str(obj)]
    if isinstance(obj, float):
        if math.isnan(obj):
            return ["float_special", "nan"]
        if math.isinf(obj):
            return ["float_special", "inf" if obj > 0 else "-inf"]
        return ["float", repr(obj)]
    if isinstance(obj, str):
        return ["str", obj]
    if isinstance(obj, list):
        return ["seq", [py_to_tagged(item) for item in obj]]
    if isinstance(obj, dict):
        return ["map", [[py_to_tagged(k), py_to_tagged(v)] for k, v in obj.items()]]
    raise AssertionError(f"unsupported Python type in differential oracle: {type(obj).__name__}")


def tagged_equal(actual, expected, path="$"):
    require(isinstance(actual, list) and isinstance(expected, list) and actual and expected,
            f"{path}: malformed tagged value actual={actual!r} expected={expected!r}")
    require(actual[0] == expected[0], f"{path}: tag mismatch actual={actual!r} expected={expected!r}")
    tag = actual[0]
    if tag == "null":
        require(actual == ["null"], f"{path}: unexpected null payload {actual!r}")
    elif tag in ("bool", "int", "float_special", "str"):
        require(actual == expected, f"{path}: mismatch actual={actual!r} expected={expected!r}")
    elif tag == "float":
        a_val = float(actual[1])
        e_val = float(expected[1])
        require(struct.pack("!d", a_val) == struct.pack("!d", e_val),
                f"{path}: binary64 mismatch actual={actual[1]!r} ({a_val!r}) expected={expected[1]!r} ({e_val!r})")
    elif tag == "seq":
        require(len(actual[1]) == len(expected[1]),
                f"{path}: seq length mismatch actual={len(actual[1])} expected={len(expected[1])}")
        for idx, (a_item, e_item) in enumerate(zip(actual[1], expected[1])):
            tagged_equal(a_item, e_item, f"{path}[{idx}]")
    elif tag == "map":
        require(len(actual[1]) == len(expected[1]),
                f"{path}: map length mismatch actual={len(actual[1])} expected={len(expected[1])}")
        for idx, ((a_k, a_v), (e_k, e_v)) in enumerate(zip(actual[1], expected[1])):
            tagged_equal(a_k, e_k, f"{path}.key[{idx}]")
            tagged_equal(a_v, e_v, f"{path}.val[{idx}]")
    else:
        raise AssertionError(f"{path}: unknown tag {tag!r}")


def parse_case_lines(stdout):
    parsed = {}
    for line in stdout.splitlines():
        if not line.strip():
            continue
        raw_json = json.loads(line)
        require(isinstance(raw_json, str), f"expected quoted JSON line, got: {line!r}")
        row = json.loads(raw_json)
        name, status = row[0], row[1]
        if status == "ok":
            parsed[name] = {"name": name, "status": "ok", "value": row[2]}
        else:
            parsed[name] = {"name": name, "status": "refused", "kind": row[2], "detail": row[3]}
    return parsed


def run_batch(engine, decoder, cases, workdir, host_env):
    """Run a batch of YAML files through yaml:load in a single CeTTa process."""
    driver_lines = [
        f"!(import! &self {metta_str(YAML_NATIVE)})",
        "(= (emit-case $name $decoder $file)",
        "   (case (yaml:load $decoder $file)",
        "     (((YamlValueV1 $v)",
        '       (println! (json:stringify (JsonArray ($name "ok" (yaml:to-tagged-json $v))))))',
        "      ((YamlRefusedV1 $kind $detail)",
        '       (println! (json:stringify (JsonArray ($name "refused" (repr $kind) (repr $detail)))))))))',
    ]
    for name, path in cases:
        driver_lines.append(f"!(emit-case {metta_str(name)} {metta_str(decoder)} {metta_str(path)})")
    driver = workdir / "batch.metta"
    driver.write_text("\n".join(driver_lines) + "\n", encoding="utf-8")
    res = run_cmd([engine, *FLAGS, driver], cwd=workdir, env=host_env)
    require(res.returncode == 0 and res.stderr == "",
            f"CeTTa batch failed: rc={res.returncode} stderr={res.stderr!r} stdout={res.stdout[:500]!r}")
    return parse_case_lines(res.stdout)


def scalar_cases():
    return [
        # Nulls
        ("null_empty_file", ""),
        ("null_comment_only", "# only a comment\n"),
        ("null_doc_marker", "---\n"),
        ("null_doc_end", "---\n...\n"),
        ("null_tilde", "~\n"),
        ("null_lower", "null\n"),
        ("null_title", "Null\n"),
        ("null_upper", "NULL\n"),
        ("null_explicit_text", "!!null anything\n"),
        ("null_explicit_empty", '!!null ""\n'),
        ("str_quoted_null", '"null"\n'),
        ("str_quoted_tilde", '"~"\n'),
        ("str_quoted_empty", '""\n'),
        # Booleans and non-booleans
        ("bool_grid", "\n".join([
            "- yes", "- Yes", "- YES",
            "- no", "- No", "- NO",
            "- true", "- True", "- TRUE",
            "- false", "- False", "- FALSE",
            "- on", "- On", "- ON",
            "- off", "- Off", "- OFF",
            "- y", "- n", "- Y", "- N",
            '- "true"', '- "false"', "- !!str true", "- !!str no",
            "- !!bool Yes", "- !!bool yES", "- !!bool OFF", "- !!bool on",
        ]) + "\n"),
        # Integers across all YAML 1.1 bases and edge cases
        ("int_grid", "\n".join([
            "- 0", "- -0", "- +0", "- 0_", "- 0_0",
            "- 42", "- -42", "- +42",
            "- 1_000_000", "- 1__0", "- 1_",
            f"- {2**80 + 17}", f"- {-(2**100 + 3)}",
            "- 0b1010", "- -0b11_00", "- +0b_1",
            "- 010", "- -010", "- 0_10", "- 0777",
            "- 08", "- 09", "- 0o10",
            "- 0x1a", "- -0xFF_00", "- +0x_f",
            "- 1:30", "- 1:02:03", "- -1:00", "- 1:5", "- 1:59", "- 1_:30",
            "- 0:30", "- 1:60", "- 12:34:60",
            '- !!int "010"', '- !!int "0x10"', '- !!int "0b101"',
            '- !!int "1:60"', '- !!int "1_0:30"',
            '- !!int "-99999999999999999999999999999"',
            "- ! 123", '- ! "123"', "- !!str 123",
        ]) + "\n"),
        # Floats, IEEE-754 edge cases, special values, non-floats
        ("float_grid", "\n".join([
            "- 0.0", "- -0.0", "- +0.0",
            "- 1.", "- -1.", "- +1.", "- 1._", "- 1.0_",
            "- .5", "- .5_", "- 1_000.25",
            "- 1.e+5", "- 1.0e+05", "- 1.0e-5", "- .5e+2", "- .5e-2",
            "- 1.0e+400", "- -1.0e+400", "- 1.0e-400", "- -1.0e-400",
            "- 0:30.5", "- 00:30.5", "- 1:02:03.25", "- 1:30.", "- 1:30._", "- -0:30.5",
            "- .inf", "- +.inf", "- -.inf", "- .Inf", "- .INF",
            "- .nan", "- .NaN", "- .NAN",
            "- 1e5", "- 1e+5", "- 1.0e5", "- 1.0e+5_",
            "- -.5", "- +.5", "- ._", "- ._5", "- +.nan", "- -.nan",
            '- !!float "1"', '- !!float "-0"', '- !!float "1e5"', '- !!float "-.5"',
            '- !!float "inf"', '- !!float "-inf"', '- !!float "nan"',
            '- !!float "+.nan"', '- !!float "-.nan"',
            '- !!float "1e400"', '- !!float "-1e400"', '- !!float "1:60.5"',
        ]) + "\n"),
        # Strings, Unicode, blocks, escapes, explicit collection tags
        ("strings_and_tags", "\n".join([
            'utf8: "γ-ray příliš žluťoučký kůň"',
            'escaped: "line1\\n\\t\\"quoted\\"\\\\end"',
            'nul_byte: "x\\0y"',
            'literal_merge: "<<"',
            'literal_eq: "="',
            "=: 1",
            "block_lit: |",
            "  first",
            "  second",
            "block_fold: >",
            "  folded",
            "  line",
            "explicit_seq: !!seq [1, 2]",
            "explicit_map: !!map {a: 1}",
            "nonspec_seq: ! [3, 4]",
            "nonspec_map: ! {b: 2}",
            "date_with_suffix: 2026-12-01 extra",
            "short_date: 2026-1-1",
        ]) + "\n"),
        ("empty_root_seq", "[]\n"),
        ("empty_root_map", "{}\n"),
        ("empty_nested_collections", "empty_seq: []\nempty_map: {}\nnested: [{}, [[]], {a: null}]\n"),
    ]


def alias_and_merge_cases():
    return [
        ("alias_scalar_key_val", "a: &k hello\n*k: *k\n"),
        ("alias_shared_dag", "base: &b\n  x: 1\n  y: [2, 3]\nfirst: *b\nsecond: *b\n"),
        ("alias_diamond_dag", "a: &a [1, 2]\nb: &b [*a, *a]\nc: [*b, *b]\n"),
        ("merge_single", "base: &b\n  x: 1\n  y: 2\nchild:\n  <<: *b\n  y: 20\n  z: 3\n"),
        ("merge_seq_order", "a: &a {x: 1, y: 2}\nb: &b {y: 20, z: 30}\nc: {w: 0, <<: [*a, *b], z: 300}\n"),
        ("merge_multiple_keys", "a: &a {x: 1, y: 2}\nb: &b {y: 20, z: 30}\nc: {<<: *a, <<: *b}\n"),
        ("merge_transitive", "a: &a {x: 1, y: 2}\nb: &b {<<: *a, y: 20, z: 30}\nc: {<<: *b, z: 300}\n"),
        ("merge_and_quoted_key", 'a: &m {x: 1}\nb: {<<: *m, "<<": literal}\n'),
        ("merge_explicit_tag", 'a: &m {x: 1, y: 2}\nb: {!!merge "<<": *m, y: 9}\n'),
    ]


def duplicate_key_cases():
    return [
        ("dup_str_order", "{a: 1, b: 2, a: 3}\n"),
        ("dup_int_then_bool", "{1: a, true: b}\n"),
        ("dup_bool_then_int", "{true: a, 1: b}\n"),
        ("dup_int_then_float", "{1: a, 1.0: b}\n"),
        ("dup_zero_false_neg0", "{0: a, false: b, -0.0: c}\n"),
        ("dup_false_zero_float", "{false: a, 0: b, 0.0: c}\n"),
        ("dup_null_tilde", "{null: a, ~: b}\n"),
        ("dup_inf", "{.inf: 1, .inf: 2, -.inf: 3}\n"),
        ("dup_nan", "{.nan: 1, .nan: 2}\n"),
        ("distinct_int_float_53bit", "{9007199254740993: a, 9007199254740992.0: b}\n"),
        ("equal_int_float_53bit", "{9007199254740992: a, 9007199254740992.0: b}\n"),
    ]


def refusal_cases():
    return [
        # Decoder failures
        ("refuse_syntax_err", "a: [1, 2\n", "decoder-failed"),
        ("refuse_multi_doc", "---\n1\n---\n2\n", "decoder-failed"),
        ("refuse_multi_empty_doc", "---\n...\n---\n", "decoder-failed"),
        ("refuse_undef_alias", "a: *missing\n", "decoder-failed"),
        ("refuse_dup_anchor", "a: &x 1\nb: &x 2\n", "decoder-failed"),
        # Cyclic aliases
        ("refuse_cycle_seq", "&a\n- *a\n", "cyclic-alias"),
        ("refuse_cycle_map", "&m\nk: *m\n", "cyclic-alias"),
        ("refuse_cycle_indirect", "a: &x\n  b: &y\n    c: *x\n", "cyclic-alias"),
        ("refuse_cycle_merge_self", "a: &m\n  k: 1\n  <<: *m\n", "cyclic-alias"),
        ("refuse_cycle_merge_seq", "a: &m\n  k: 1\n  <<: [*m]\n", "cyclic-alias"),
        # Unsafe and unsupported tags
        ("refuse_python_object", '!!python/object/apply:os.system ["echo hi"]\n', "unsupported-tag"),
        ("refuse_python_name", "!!python/name:os.system\n", "unsupported-tag"),
        ("refuse_custom_scalar", "!custom 123\n", "unsupported-tag"),
        ("refuse_custom_seq", "!custom [1, 2]\n", "unsupported-tag"),
        ("refuse_custom_map", "!custom {a: 1}\n", "unsupported-tag"),
        ("refuse_custom_merge_target", "a: {<<: !custom {x: 1}}\n", "unsupported-tag"),
        ("refuse_implicit_date", "2026-12-01\n", "unsupported-tag"),
        ("refuse_implicit_datetime", "2026-12-01T12:34:56Z\n", "unsupported-tag"),
        ("refuse_implicit_datetime_tz", "2026-12-01 12:34:56 +02:00\n", "unsupported-tag"),
        ("refuse_explicit_timestamp", "!!timestamp 2026-12-01\n", "unsupported-tag"),
        ("refuse_binary_tag", "!!binary R0lGODlh\n", "unsupported-tag"),
        ("refuse_set_tag", "!!set {a: ~}\n", "unsupported-tag"),
        ("refuse_omap_tag", "!!omap [a: 1]\n", "unsupported-tag"),
        ("refuse_pairs_tag", "!!pairs [a: 1]\n", "unsupported-tag"),
        ("refuse_value_in_val_pos", "a: =\n", "unsupported-tag"),
        ("refuse_merge_in_val_pos", "a: <<\n", "unsupported-tag"),
        # Tag/node kind mismatches
        ("refuse_str_on_seq", "!!str [1, 2]\n", "tag-node-mismatch"),
        ("refuse_int_on_map", "!!int {a: 1}\n", "tag-node-mismatch"),
        ("refuse_seq_on_scalar", '!!seq "abc"\n', "tag-node-mismatch"),
        ("refuse_map_on_seq", "!!map [1, 2]\n", "tag-node-mismatch"),
        ("refuse_seq_on_map", "!!seq {a: 1}\n", "tag-node-mismatch"),
        # Invalid explicit/implicit scalars
        ("refuse_bool_one", '!!bool "1"\n', "invalid-scalar"),
        ("refuse_bool_empty", '!!bool ""\n', "invalid-scalar"),
        ("refuse_int_bad_octal", "!!int 08\n", "invalid-scalar"),
        ("refuse_int_zero_sexa", "!!int 0:30\n", "invalid-scalar"),
        ("refuse_int_empty", '!!int ""\n', "invalid-scalar"),
        ("refuse_int_plus", '!!int "+"\n', "invalid-scalar"),
        ("refuse_int_empty_hex", '!!int "0x"\n', "invalid-scalar"),
        ("refuse_int_empty_bin", '!!int "0b"\n', "invalid-scalar"),
        ("refuse_implicit_bin_us", "0b_\n", "invalid-scalar"),
        ("refuse_implicit_hex_us", "0x_\n", "invalid-scalar"),
        ("refuse_float_empty", '!!float ""\n', "invalid-scalar"),
        ("refuse_float_plus", '!!float "+"\n', "invalid-scalar"),
        ("refuse_float_alpha", '!!float "abc"\n', "invalid-scalar"),
        ("refuse_float_double_sign", '!!float "--1"\n', "invalid-scalar"),
        # Invalid merges
        ("refuse_merge_scalar", "a: {<<: 1}\n", "invalid-merge"),
        ("refuse_merge_seq_scalar", "a: &m {x: 1}\nb: {<<: [*m, 1]}\n", "invalid-merge"),
        # Unhashable keys
        ("refuse_unhashable_seq", "? [1, 2]\n: v\n", "unhashable-key"),
        ("refuse_unhashable_map", "? {a: 1}\n: v\n", "unhashable-key"),
        ("refuse_unhashable_alias", "a: &s [1, 2]\n? *s\n: v\n", "unhashable-key"),
    ]


def verify_accessors_and_graph_guard(engine, workdir, host_env):
    probe = workdir / "accessors.metta"
    probe.write_text(f'''\
!(import! &self {metta_str(YAML_NATIVE)})
!(let $m (YamlMap ((YamlPair (YamlInt 1) (YamlStr "one"))
                    (YamlPair (YamlStr "k") (YamlSeq ((YamlInt 10) (YamlInt 20))))))
   (println! (acc (yaml:map-has? $m (YamlBool True))
                  (yaml:map-get $m (YamlFloat 1.0) YamlNull)
                  (yaml:map-get $m (YamlStr "missing") (YamlStr "fallback"))
                  (yaml:map-keys $m)
                  (yaml:seq-items (yaml:map-get $m (YamlStr "k") (YamlSeq ()))))))
!(println! (bad-graph (yaml:load-graph (JsonArray (99 (JsonArray ()))))))
!(println! (bad-json (yaml:load-graph (JsonString "oops"))))
''', encoding="utf-8")
    res = run_cmd([engine, *FLAGS, probe], cwd=workdir, env=host_env)
    require(res.returncode == 0 and res.stderr == "", f"accessor probe failed: {res.stderr}")
    lines = res.stdout.splitlines()
    require(len(lines) == 3, f"unexpected accessor probe output: {res.stdout!r}")
    require(lines[0] == '(acc true (YamlStr "one") (YamlStr "fallback") ((YamlInt 1) (YamlStr "k")) ((YamlInt 10) (YamlInt 20)))',
            f"unexpected accessor result: {lines[0]!r}")
    require(lines[1].startswith("(bad-graph (YamlRefusedV1 invalid-graph "), f"unexpected bad-graph: {lines[1]!r}")
    require(lines[2].startswith("(bad-json (YamlRefusedV1 invalid-graph "), f"unexpected bad-json: {lines[2]!r}")


def verify_legacy_compatibility(engine, decoder, workdir, host_env):
    plugins = workdir / "legacy_plugins.yaml"
    plugins.write_text('- name: alpha\n  loader: python\n  location: "{REPO}/channels"\n', encoding="utf-8")
    legacy = run_cmd([decoder, plugins], cwd=workdir, env=host_env)
    require(legacy.returncode == 0 and legacy.stderr == "", f"legacy yaml_ast failed: {legacy.stderr}")
    parsed = json.loads(legacy.stdout)
    require(isinstance(parsed, list) and parsed[0] == 1 and parsed[1][0][0] == "sequence",
            f"unexpected legacy AST format: {legacy.stdout!r}")

    probe = workdir / "legacy_opcfg.metta"
    probe.write_text(f'''\
!(import! &self {metta_str(OPCFG_METTA)})
!(println! (opcfg:read {metta_str(decoder)} {metta_str(plugins)} "/repo"))
''', encoding="utf-8")
    res = run_cmd([engine, *FLAGS, probe], cwd=workdir, env=host_env)
    require(res.returncode == 0 and res.stderr == "", f"opcfg:read failed: {res.stderr}")
    require(res.stdout.strip() == '(OmegaPluginConfigurationV1 ((OmegaPluginV1 0 "python" "alpha" "/repo/channels")))',
            f"opcfg:read mismatch: {res.stdout!r}")


def verify_process_and_linkage(engine, decoder, sample_yaml, workdir, host_env):
    for binary in (engine, decoder):
        elf = subprocess.check_output(["readelf", "-d", binary], text=True)
        require("libpython" not in elf.lower(), f"host Python linked into {binary.name}")

    trace = shutil.which("strace")
    require(trace is not None, "strace is required for the native process isolation check")
    driver = workdir / "isolated.metta"
    driver.write_text(f'''\
!(import! &self {metta_str(YAML_NATIVE)})
!(case (yaml:load {metta_str(decoder)} {metta_str(sample_yaml)})
   (((YamlValueV1 $_) (println! OK))
    ($err (let $_ (println! $err) (system:exit 1)))))
''', encoding="utf-8")
    trace_path = workdir / "yaml.trace"
    res = run_cmd([trace, "-f", "-qq", "-e", "trace=execve,execveat", "-o", trace_path,
                   engine, *FLAGS, driver], cwd=workdir, env=host_env)
    require(res.returncode == 0 and res.stdout.strip() == "OK" and res.stderr == "",
            f"isolated load failed: rc={res.returncode} out={res.stdout!r} err={res.stderr!r}")
    execs = [line for line in trace_path.read_text().splitlines() if re.search(r"\bexecve(?:at)?\(", line)]
    require(len(execs) == 2, f"expected exactly 2 execs (cetta + yaml_ast), got {execs!r}")
    require(f'execve("{engine}"' in execs[0], f"unexpected root exec: {execs[0]!r}")
    require(f'execve("{decoder}"' in execs[1] and '"--graph"' in execs[1],
            f"unexpected child exec: {execs[1]!r}")
    return {"exec_count": len(execs), "no_libpython": True, "no_python_child": True}


def qualify(engine, decoder, workdir, omega_root=None):
    host_env = {
        "PATH": os.fspath(workdir / "empty-path"),
        "HOME": os.fspath(workdir),
        "LC_ALL": "C.UTF-8",
    }
    cases_dir = workdir / "cases"
    cases_dir.mkdir()

    # 1. Real Omega YAML files
    omega_files = []
    if omega_root is not None:
        for rel in FULL_OMEGA_YAMLS:
            path = omega_root / rel
            require(path.is_file(), f"missing Omega YAML under --omega-root: {rel}")
            omega_files.append((f"omega:{rel}", path))
    else:
        for rel in VENDORED_OMEGA_YAMLS:
            path = ROOT / "modes/omega/upstream" / rel
            require(path.is_file(), f"missing vendored Omega YAML: {rel}")
            omega_files.append((f"omega:{rel}", path))

    # 2. Synthetic positive cases (scalars, aliases/merges, duplicate keys)
    positive_groups = {
        "scalars": scalar_cases(),
        "aliases_and_merges": alias_and_merge_cases(),
        "duplicate_keys": duplicate_key_cases(),
    }
    positive_files = []
    for group, items in positive_groups.items():
        for name, body in items:
            path = cases_dir / f"{name}.yaml"
            path.write_text(body, encoding="utf-8")
            positive_files.append((f"{group}:{name}", path))

    all_positive = omega_files + positive_files
    actual_positive = run_batch(engine, decoder, all_positive, workdir, host_env)
    require(len(actual_positive) == len(all_positive),
            f"missing positive results: got {len(actual_positive)} expected {len(all_positive)}")

    omega_receipts = []
    for name, path in all_positive:
        row = actual_positive[name]
        require(row["status"] == "ok", f"{name} unexpectedly refused: {row!r}")
        expected_obj = yaml.safe_load(path.read_text(encoding="utf-8"))
        expected_tagged = py_to_tagged(expected_obj)
        tagged_equal(row["value"], expected_tagged, path=name)
        if name.startswith("omega:"):
            omega_receipts.append({
                "file": name.removeprefix("omega:"),
                "sha256": sha256_file(path),
                "top_tag": expected_tagged[0],
                "matched_pyyaml_safe_load": True,
            })

    # 3. Refusal cases (including missing file)
    refusal_specs = refusal_cases()
    refusal_files = [("refuse_missing_file", cases_dir / "does-not-exist.yaml", "decoder-failed")]
    for name, body, expected_kind in refusal_specs:
        path = cases_dir / f"{name}.yaml"
        path.write_text(body, encoding="utf-8")
        refusal_files.append((name, path, expected_kind))

    actual_refusals = run_batch(engine, decoder, [(n, p) for n, p, _ in refusal_files], workdir, host_env)
    require(len(actual_refusals) == len(refusal_files),
            f"missing refusal results: got {len(actual_refusals)} expected {len(refusal_files)}")

    refusal_counts = {}
    for name, _, expected_kind in refusal_files:
        row = actual_refusals[name]
        require(row["status"] == "refused", f"{name} should have been refused, got {row!r}")
        require(row["kind"] == expected_kind,
                f"{name}: expected refusal kind {expected_kind!r}, got {row['kind']!r} ({row['detail']})")
        refusal_counts[expected_kind] = refusal_counts.get(expected_kind, 0) + 1

    # 4. Accessors, invalid-graph guard, legacy mode compatibility, process/linkage isolation
    verify_accessors_and_graph_guard(engine, workdir, host_env)
    verify_legacy_compatibility(engine, decoder, workdir, host_env)
    isolation = verify_process_and_linkage(engine, decoder, omega_files[0][1], workdir, host_env)

    return {
        "engine_sha256": sha256_file(engine),
        "yaml_ast_c_sha256": sha256_file(YAML_AST_C),
        "yaml_native_metta_sha256": sha256_file(YAML_NATIVE),
        "pyyaml_version": yaml.__version__,
        "omega_files": omega_receipts,
        "positive_cases": {group: len(items) for group, items in positive_groups.items()},
        "refusal_cases": refusal_counts,
        "total_refusals": len(refusal_files),
        "accessors_and_graph_guard_passed": True,
        "legacy_yaml_ast_compatible": True,
        "isolation": isolation,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cetta", type=Path, required=True)
    parser.add_argument("--yaml-decoder", type=Path)
    parser.add_argument("--omega-root", type=Path)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()

    out_dir = args.out.resolve().parent if args.out else ROOT
    with tempfile.TemporaryDirectory(dir=out_dir) as tmp:
        workdir = Path(tmp)
        decoder = args.yaml_decoder.resolve() if args.yaml_decoder else compile_yaml_ast(workdir / "yaml-ast")
        omega_root = args.omega_root.resolve() if args.omega_root else None
        report = qualify(args.cetta.resolve(), decoder, workdir, omega_root=omega_root)

    if args.out:
        args.out.resolve().write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(
        f"Qualified {len(report['omega_files'])} Omega YAML files, "
        f"{sum(report['positive_cases'].values())} differential positive suites, "
        f"and {report['total_refusals']} refusal cases against PyYAML {report['pyyaml_version']}."
    )


if __name__ == "__main__":
    main()
