#!/usr/bin/env python3
"""Controlled Chroma initialization/reopen differential replay against chromadb.

Compares CeTTa's narrow native SQLite vector collection contract
(src/chroma_store_cetta.metta) against a pinned upstream ChromaDB oracle across:
  1. Existing app memory / storage contract incompatibilities.
  2. Copied upstream reference-boot chroma_db reopen (read-write & read-only).
  3. Full Omega rag.py, petta_lib_chromadb, and memory_portability lifecycles,
     including separate-process close & reopen replays.
  4. Fresh initialization across cosine, l2, and ip distance spaces.
  5. Exact refusal and boundary parity (including populated upstream HNSW stores).
  6. Python-free process attestation via readelf and strace.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import random
import re
import shutil
import sqlite3
import struct
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any


REPO_ROOT = Path(__file__).resolve().parents[1]
MODULE_PATH = REPO_ROOT / "src" / "chroma_store_cetta.metta"


def _metta_str(value: str) -> str:
    escaped = (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "\\r")
        .replace("\t", "\\t")
    )
    return f'"{escaped}"'


def _metta_num(value: int | float) -> str:
    if isinstance(value, bool):
        return "True" if value else "False"
    if isinstance(value, float):
        if math.isnan(value):
            return "(/ 0.0 0.0)"
        if math.isinf(value):
            return "(/ 1.0 0.0)" if value > 0 else "(/ -1.0 0.0)"
        s = repr(value)
        if "." not in s and "e" not in s and "E" not in s:
            s += ".0"
        return s
    return str(value)


def _metta_meta_val(value: Any) -> str:
    if value is None:
        return "ChromaNone"
    if isinstance(value, bool):
        return f"(ChromaBool {'True' if value else 'False'})"
    if isinstance(value, int):
        return f"(ChromaInt {value})"
    if isinstance(value, float):
        return f"(ChromaFloat {_metta_num(value)})"
    if isinstance(value, str):
        return f"(ChromaStr {_metta_str(value)})"
    if isinstance(value, list):
        items = " ".join(_metta_meta_val(v) for v in value)
        return f"(ChromaList ({items}))"
    raise TypeError(f"Unsupported metadata value: {value!r}")


def _metta_meta(meta: dict[str, Any] | None) -> str:
    if meta is None:
        return "ChromaNone"
    pairs = " ".join(f"({_metta_str(k)} {_metta_meta_val(v)})" for k, v in meta.items())
    return f"(ChromaMeta ({pairs}))"


def _metta_where(where: dict[str, Any] | None) -> str:
    if where is None:
        return "ChromaWhereNone"
    if len(where) != 1:
        return "(ChromaBadWhere)"
    key, value = next(iter(where.items()))
    if key == "$and":
        inner = " ".join(_metta_where(v) for v in value)
        return f"(ChromaAnd ({inner}))"
    if key == "$or":
        inner = " ".join(_metta_where(v) for v in value)
        return f"(ChromaOr ({inner}))"
    if key.startswith("$"):
        return f"(ChromaUnsupportedOp {_metta_str(key)})"
    if isinstance(value, dict):
        if list(value.keys()) == ["$eq"]:
            return f"(ChromaEq {_metta_str(key)} {_metta_meta_val(value['$eq'])})"
        return f"(ChromaUnsupportedOp {_metta_str(next(iter(value.keys())))})"
    return f"(ChromaEq {_metta_str(key)} {_metta_meta_val(value)})"


def _metta_list_str(items: list[str] | None) -> str:
    if items is None:
        return "ChromaNone"
    return "(" + " ".join(_metta_str(x) for x in items) + ")"


def _metta_docs(items: list[str | None] | None) -> str:
    if items is None:
        return "ChromaNone"
    return "(" + " ".join("ChromaNone" if x is None else _metta_str(x) for x in items) + ")"


def _metta_metas(items: list[dict[str, Any] | None] | None) -> str:
    if items is None:
        return "ChromaNone"
    return "(" + " ".join(_metta_meta(x) for x in items) + ")"


def _metta_embeds(items: list[list[float]] | None) -> str:
    if items is None:
        return "ChromaNone"
    vecs = []
    for vec in items:
        if any(isinstance(x, float) and (math.isnan(x) or math.isinf(x)) for x in vec):
            # Construct a real IEEE-754 1D f64 tensor via CTN1 decode so non-finite
            # values reach chroma:coerce-vector directly without triggering Prolog div0.
            header = b"CTN1" + bytes([2]) + struct.pack("<IQ", 1, len(vec))
            body = b"".join(struct.pack("<d", float(x)) for x in vec)
            hex_bytes = (header + body).hex().upper()
            vecs.append(
                f'(let (sqlite:result $tc (((sqlite:blob $tb))) $tch $tlr) '
                f'(sqlite:query ":memory:" "SELECT X\'{hex_bytes}\'" () 1000) '
                f'(tensor:decode $tb))'
            )
        else:
            vecs.append("(" + " ".join(_metta_num(x) for x in vec) + ")")
    return "(" + " ".join(vecs) + ")"


def _metta_include(include: list[str]) -> str:
    return "(" + " ".join(include) + ")"


# MeTTa JSON serializer appended to candidate scripts so every result comes out
# as strict machine-parseable JSON with preserved int/float/bool/None/list types.
METTA_JSON_HELPER = r"""
(= (t:val->json $v)
   (case $v
     ((ChromaNone JsonNull)
      ((ChromaStr $s) (JsonString $s))
      ((ChromaInt $n) (JsonNumber (repr $n)))
      ((ChromaFloat $f) (JsonNumber (repr $f)))
      ((ChromaBool $b) (JsonBool $b))
      ((ChromaList $xs) (JsonArray (t:vals->json $xs)))
      ((ChromaMeta $ps) (JsonObject (t:pairs->json $ps)))
      ((ChromaConfig $sp $st $dim)
       (JsonObject ((JsonPair "space" (JsonString $sp))
                    (JsonPair "sync_threshold" (JsonNumber (repr $st)))
                    (JsonPair "dimension" (if (== $dim ChromaNone) JsonNull (JsonNumber (repr $dim)))))))
      ((ChromaGetResult $ids $docs $metas $embeds)
       (JsonObject ((JsonPair "ids" (JsonArray (t:strs->json $ids)))
                    (JsonPair "documents" (if (== $docs ChromaNone) JsonNull (JsonArray (t:opt-strs->json $docs))))
                    (JsonPair "metadatas" (if (== $metas ChromaNone) JsonNull (JsonArray (t:vals->json $metas))))
                    (JsonPair "embeddings" (if (== $embeds ChromaNone) JsonNull (JsonArray (t:vecs->json $embeds)))))))
      ((ChromaQueryResult $ids $docs $metas $dists $embeds)
       (JsonObject ((JsonPair "ids" (JsonArray (t:str-lists->json $ids)))
                    (JsonPair "documents" (if (== $docs ChromaNone) JsonNull (JsonArray (t:opt-str-lists->json $docs))))
                    (JsonPair "metadatas" (if (== $metas ChromaNone) JsonNull (JsonArray (t:val-lists->json $metas))))
                    (JsonPair "distances" (if (== $dists ChromaNone) JsonNull (JsonArray (t:vecs->json $dists))))
                    (JsonPair "embeddings" (if (== $embeds ChromaNone) JsonNull (JsonArray (t:vec-lists->json $embeds)))))))
      ((ChromaClient $p) (JsonObject ((JsonPair "client" (JsonString $p)))))
      ((ChromaCollection $p $n) (JsonObject ((JsonPair "collection" (JsonString $n)))))
      ($atom
       (if (== (get-type $atom) Bool) (JsonBool $atom)
         (if (== (get-type $atom) Number) (JsonNumber (repr $atom))
           (if (== (get-type $atom) String) (JsonString $atom)
             (JsonString (repr $atom)))))))))

(= (t:vals->json $xs)
   (if (== $xs ()) () (cons-atom (t:val->json (car-atom $xs)) (t:vals->json (cdr-atom $xs)))))
(= (t:val-lists->json $xs)
   (if (== $xs ()) () (cons-atom (JsonArray (t:vals->json (car-atom $xs))) (t:val-lists->json (cdr-atom $xs)))))
(= (t:pairs->json $ps)
   (if (== $ps ()) ()
     (let ($k $v) (car-atom $ps)
       (cons-atom (JsonPair $k (t:val->json $v)) (t:pairs->json (cdr-atom $ps))))))
(= (t:strs->json $xs)
   (if (== $xs ()) () (cons-atom (JsonString (car-atom $xs)) (t:strs->json (cdr-atom $xs)))))
(= (t:str-lists->json $xs)
   (if (== $xs ()) () (cons-atom (JsonArray (t:strs->json (car-atom $xs))) (t:str-lists->json (cdr-atom $xs)))))
(= (t:opt-strs->json $xs)
   (if (== $xs ()) ()
     (let $h (car-atom $xs)
       (cons-atom (if (== $h ChromaNone) JsonNull (JsonString $h)) (t:opt-strs->json (cdr-atom $xs))))))
(= (t:opt-str-lists->json $xs)
   (if (== $xs ()) () (cons-atom (JsonArray (t:opt-strs->json (car-atom $xs))) (t:opt-str-lists->json (cdr-atom $xs)))))
(= (t:nums->json $xs)
   (if (== $xs ()) () (cons-atom (JsonNumber (repr (car-atom $xs))) (t:nums->json (cdr-atom $xs)))))
(= (t:vecs->json $xs)
   (if (== $xs ()) () (cons-atom (JsonArray (t:nums->json (car-atom $xs))) (t:vecs->json (cdr-atom $xs)))))
(= (t:vec-lists->json $xs)
   (if (== $xs ()) () (cons-atom (JsonArray (t:vecs->json (car-atom $xs))) (t:vec-lists->json (cdr-atom $xs)))))

(= (t:emit $tag $res)
   (let $payload
     (case $res
       (((ChromaOk $val)
         (JsonObject ((JsonPair "tag" (JsonString $tag))
                      (JsonPair "ok" (JsonBool True))
                      (JsonPair "value" (t:val->json $val)))))
        ((ChromaError $code $msg)
         (JsonObject ((JsonPair "tag" (JsonString $tag))
                      (JsonPair "ok" (JsonBool False))
                      (JsonPair "code" (JsonString (repr $code)))
                      (JsonPair "message" (JsonString $msg)))))
        ($other
         (JsonObject ((JsonPair "tag" (JsonString $tag))
                      (JsonPair "ok" (JsonBool False))
                      (JsonPair "code" (JsonString "unexpected"))
                      (JsonPair "message" (JsonString (repr $other))))))))
     (println! (str:concat "RESULT_JSON:" (json-stringify $payload)))))
"""


def run_cetta_session(
    cetta_bin: Path,
    store_dir: Path,
    ops: list[dict[str, Any]],
    strace_out: Path | None = None,
) -> list[dict[str, Any]]:
    lines = [
        f"!(import! &self {MODULE_PATH})",
        METTA_JSON_HELPER,
        "!(bind! &t-client (new-state ChromaNone))",
        "!(bind! &t-col (new-state ChromaNone))",
    ]
    for idx, op in enumerate(ops):
        tag = op.get("tag", f"op_{idx}")
        kind = op["op"]
        if kind == "open":
            target = op.get("path", str(store_dir))
            lines.append(
                f"!(let $r (chroma:open {_metta_str(target)}) "
                f"(progn (case $r (((ChromaOk $c) (change-state! &t-client $c)) ($_ ()))) "
                f"(t:emit {_metta_str(tag)} $r)))"
            )
        elif kind == "get_or_create":
            ef = "ChromaNone" if op.get("embedding_function") is None else _metta_str(str(op["embedding_function"]))
            lines.append(
                f"!(let $r (chroma:get-or-create-collection (get-state &t-client) "
                f"{_metta_str(op['name'])} {_metta_meta(op.get('metadata'))} {ef}) "
                f"(progn (case $r (((ChromaOk $c) (change-state! &t-col $c)) ($_ ()))) "
                f"(t:emit {_metta_str(tag)} $r)))"
            )
        elif kind == "get_collection":
            ef = "ChromaNone" if op.get("embedding_function") is None else _metta_str(str(op["embedding_function"]))
            lines.append(
                f"!(let $r (chroma:get-collection (get-state &t-client) {_metta_str(op['name'])} {ef}) "
                f"(progn (case $r (((ChromaOk $c) (change-state! &t-col $c)) ($_ ()))) "
                f"(t:emit {_metta_str(tag)} $r)))"
            )
        elif kind == "metadata":
            lines.append(f"!(t:emit {_metta_str(tag)} (chroma:collection-metadata (get-state &t-col)))")
        elif kind == "config":
            lines.append(f"!(t:emit {_metta_str(tag)} (chroma:collection-config (get-state &t-col)))")
        elif kind == "modify":
            cfg = (
                "ChromaNone"
                if op.get("sync_threshold") is None
                else f"(ChromaModifyConfig {_metta_num(op['sync_threshold'])})"
            )
            meta = _metta_meta(op.get("metadata"))
            lines.append(f"!(t:emit {_metta_str(tag)} (chroma:modify (get-state &t-col) {cfg} {meta}))")
        elif kind == "count":
            lines.append(f"!(t:emit {_metta_str(tag)} (chroma:count (get-state &t-col)))")
        elif kind in ("add", "upsert", "update"):
            fn = f"chroma:{kind}"
            lines.append(
                f"!(t:emit {_metta_str(tag)} ({fn} (get-state &t-col) "
                f"{_metta_list_str(op.get('ids'))} {_metta_embeds(op.get('embeddings'))} "
                f"{_metta_docs(op.get('documents'))} {_metta_metas(op.get('metadatas'))}))"
            )
        elif kind == "get":
            limit = "ChromaNone" if op.get("limit") is None else _metta_num(op["limit"])
            offset = "ChromaNone" if op.get("offset") is None else _metta_num(op["offset"])
            include = op.get("include", ["documents", "metadatas"])
            lines.append(
                f"!(t:emit {_metta_str(tag)} (chroma:get (get-state &t-col) "
                f"{_metta_list_str(op.get('ids'))} {_metta_where(op.get('where'))} "
                f"{limit} {offset} {_metta_include(include)}))"
            )
        elif kind == "delete":
            lines.append(
                f"!(t:emit {_metta_str(tag)} (chroma:delete (get-state &t-col) "
                f"{_metta_list_str(op.get('ids'))} {_metta_where(op.get('where'))}))"
            )
        elif kind == "query":
            include = op.get("include", ["documents", "metadatas", "distances"])
            lines.append(
                f"!(t:emit {_metta_str(tag)} (chroma:query (get-state &t-col) "
                f"{_metta_embeds(op.get('query_embeddings'))} {_metta_num(op.get('n_results', 10))} "
                f"{_metta_where(op.get('where'))} {_metta_include(include)}))"
            )
        else:
            raise ValueError(f"Unknown op: {kind}")

    with tempfile.NamedTemporaryFile("w", suffix=".metta", delete=False, encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")
        script_path = Path(fh.name)
    try:
        cmd = [str(cetta_bin), "--lang", "petta", str(script_path)]
        if strace_out is not None:
            cmd = ["strace", "-f", "-e", "trace=execve,openat", "-o", str(strace_out), *cmd]
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if proc.returncode != 0:
            raise RuntimeError(f"CeTTa exited {proc.returncode}:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}")
        results: list[dict[str, Any]] = []
        for raw_line in proc.stdout.splitlines():
            line = raw_line.strip()
            if line.startswith('"RESULT_JSON:') and line.endswith('"'):
                # println! quotes strings in PeTTa mode
                unescaped = json.loads(line)
                results.append(json.loads(unescaped[len("RESULT_JSON:") :]))
            elif line.startswith("RESULT_JSON:"):
                results.append(json.loads(line[len("RESULT_JSON:") :]))
        if len(results) != len(ops):
            raise RuntimeError(
                f"Expected {len(ops)} results, got {len(results)}.\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
            )
        return results
    finally:
        script_path.unlink(missing_ok=True)


ORACLE_RUNNER = r"""
import json, math, sys
import chromadb

payload = json.loads(sys.stdin.read())
store_dir = payload["store_dir"]
ops = payload["ops"]

def clean_val(v):
    if v is None or isinstance(v, (bool, int, float, str)):
        return v
    if isinstance(v, dict):
        return {str(k): clean_val(val) for k, val in v.items()}
    if hasattr(v, "tolist"):
        return clean_val(v.tolist())
    if isinstance(v, (list, tuple)):
        return [clean_val(x) for x in v]
    return str(v)

client = None
col = None
out = []

for idx, op in enumerate(ops):
    tag = op.get("tag", f"op_{idx}")
    kind = op["op"]
    try:
        if kind == "open":
            target = op.get("path", store_dir)
            client = chromadb.PersistentClient(path=target)
            val = {"client": target}
        elif kind == "get_or_create":
            kwargs = {"name": op["name"], "embedding_function": op.get("embedding_function")}
            if "metadata" in op and op["metadata"] is not None:
                kwargs["metadata"] = op["metadata"]
            elif "metadata" in op and op.get("explicit_empty_meta"):
                kwargs["metadata"] = {}
            col = client.get_or_create_collection(**kwargs)
            val = {"collection": col.name}
        elif kind == "get_collection":
            col = client.get_collection(name=op["name"], embedding_function=op.get("embedding_function"))
            val = {"collection": col.name}
        elif kind == "metadata":
            val = clean_val(col.metadata)
        elif kind == "config":
            hnsw = col.configuration_json.get("hnsw") or {}
            # Chroma 1.5.9 exposes space & sync_threshold via configuration_json
            val = {
                "space": hnsw.get("space"),
                "sync_threshold": hnsw.get("sync_threshold"),
            }
        elif kind == "modify":
            kwargs = {}
            if op.get("sync_threshold") is not None:
                kwargs["configuration"] = {"hnsw": {"sync_threshold": op["sync_threshold"]}}
            if op.get("metadata") is not None:
                kwargs["metadata"] = op["metadata"]
            col.modify(**kwargs)
            val = True
        elif kind == "count":
            val = int(col.count())
        elif kind in ("add", "upsert", "update"):
            kwargs = {"ids": op["ids"]}
            if op.get("embeddings") is not None:
                kwargs["embeddings"] = op["embeddings"]
            if op.get("documents") is not None:
                kwargs["documents"] = op["documents"]
            if op.get("metadatas") is not None:
                kwargs["metadatas"] = op["metadatas"]
            getattr(col, kind)(**kwargs)
            val = True
        elif kind == "get":
            kwargs = {}
            if op.get("ids") is not None:
                kwargs["ids"] = op["ids"]
            if op.get("where") is not None:
                kwargs["where"] = op["where"]
            if op.get("limit") is not None:
                kwargs["limit"] = op["limit"]
            if op.get("offset") is not None:
                kwargs["offset"] = op["offset"]
            if "include" in op:
                kwargs["include"] = op["include"]
            res = col.get(**kwargs)
            val = {
                "ids": clean_val(res["ids"]),
                "documents": clean_val(res.get("documents")),
                "metadatas": clean_val(res.get("metadatas")),
                "embeddings": clean_val(res.get("embeddings")),
            }
        elif kind == "delete":
            kwargs = {}
            if op.get("ids") is not None:
                kwargs["ids"] = op["ids"]
            if op.get("where") is not None:
                kwargs["where"] = op["where"]
            col.delete(**kwargs)
            val = True
        elif kind == "query":
            kwargs = {
                "query_embeddings": op["query_embeddings"],
                "n_results": op.get("n_results", 10),
            }
            if op.get("where") is not None:
                kwargs["where"] = op["where"]
            if "include" in op:
                kwargs["include"] = op["include"]
            res = col.query(**kwargs)
            val = {
                "ids": clean_val(res["ids"]),
                "documents": clean_val(res.get("documents")),
                "metadatas": clean_val(res.get("metadatas")),
                "distances": clean_val(res.get("distances")),
                "embeddings": clean_val(res.get("embeddings")),
            }
        else:
            raise ValueError(f"Unknown op: {kind}")
        out.append({"tag": tag, "ok": True, "value": val})
    except Exception as exc:
        out.append({"tag": tag, "ok": False, "exc": type(exc).__name__, "message": str(exc)})

print(json.dumps({"chromadb_version": chromadb.__version__, "results": out}))
"""


def run_oracle_session(oracle_python: Path, store_dir: Path, ops: list[dict[str, Any]]) -> tuple[str, list[dict[str, Any]]]:
    proc = subprocess.run(
        [str(oracle_python), "-c", ORACLE_RUNNER],
        input=json.dumps({"store_dir": str(store_dir), "ops": ops}),
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError(f"Oracle exited {proc.returncode}:\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}")
    data = json.loads(proc.stdout)
    return data["chromadb_version"], data["results"]


def assert_close_lists(a: Any, b: Any, tol: float = 1e-5, path: str = "") -> None:
    if a is None or b is None:
        assert a is None and b is None, f"{path}: {a!r} != {b!r}"
        return
    if isinstance(a, (int, float)) and isinstance(b, (int, float)) and not isinstance(a, bool) and not isinstance(b, bool):
        assert abs(float(a) - float(b)) <= tol, f"{path}: {a} vs {b} (tol={tol})"
        return
    if isinstance(a, list) and isinstance(b, list):
        assert len(a) == len(b), f"{path}: len {len(a)} != {len(b)} ({a!r} vs {b!r})"
        for i, (x, y) in enumerate(zip(a, b)):
            assert_close_lists(x, y, tol=tol, path=f"{path}[{i}]")
        return
    assert a == b, f"{path}: {a!r} != {b!r}"


def compare_step(op: dict[str, Any], oracle_res: dict[str, Any], cand_res: dict[str, Any], tol: float = 1e-5) -> None:
    tag = op.get("tag", op["op"])
    assert oracle_res["tag"] == cand_res["tag"] == tag
    if not oracle_res["ok"]:
        assert not cand_res["ok"], f"{tag}: oracle failed ({oracle_res}) but candidate succeeded ({cand_res})"
        return
    assert cand_res["ok"], f"{tag}: oracle succeeded ({oracle_res}) but candidate failed ({cand_res})"
    kind = op["op"]
    ov, cv = oracle_res["value"], cand_res["value"]
    if kind in ("open", "get_or_create", "get_collection", "modify", "add", "upsert", "update", "delete"):
        return
    if kind == "config":
        assert cv["space"] == ov["space"], f"{tag}: space {cv} vs {ov}"
        assert cv["sync_threshold"] == ov["sync_threshold"], f"{tag}: sync_threshold {cv} vs {ov}"
        return
    if kind == "count":
        assert cv == ov, f"{tag}: count {cv} != {ov}"
        return
    if kind == "metadata":
        assert cv == ov, f"{tag}: metadata {cv} != {ov}"
        return
    if kind == "get":
        assert cv["ids"] == ov["ids"], f"{tag}: get ids {cv['ids']} != {ov['ids']}"
        assert cv["documents"] == ov["documents"], f"{tag}: get docs {cv['documents']} != {ov['documents']}"
        assert cv["metadatas"] == ov["metadatas"], f"{tag}: get metas {cv['metadatas']} != {ov['metadatas']}"
        assert_close_lists(cv["embeddings"], ov["embeddings"], tol=tol, path=f"{tag}.embeddings")
        return
    if kind == "query":
        assert cv["distances"] is None and ov["distances"] is None or (
            cv["distances"] is not None and ov["distances"] is not None
        )
        # Compare query results per query vector. On exact distance ties (e.g.
        # orthogonal and zero vectors at cosine distance 1.0), verify tie sets
        # and aligned payloads rather than HNSW internal insertion order.
        for qi, (oids, cids) in enumerate(zip(ov["ids"], cv["ids"])):
            assert len(oids) == len(cids), f"{tag}[{qi}]: len {len(cids)} != {len(oids)}"
            if ov["distances"] is not None:
                odists = ov["distances"][qi]
                cdists = cv["distances"][qi]
                assert_close_lists(cdists, odists, tol=tol, path=f"{tag}.distances[{qi}]")
                # Check tie-aware set agreement for every distinct distance bucket
                # and verify document/metadata alignment per returned id.
                i = 0
                while i < len(oids):
                    j = i + 1
                    while j < len(oids) and abs(odists[j] - odists[i]) <= tol:
                        j += 1
                    assert set(cids[i:j]) == set(oids[i:j]), (
                        f"{tag}[{qi}] tie bucket [{i}:{j}]: {cids[i:j]} != {oids[i:j]}"
                    )
                    i = j
                o_by_id = {oid: idx for idx, oid in enumerate(oids)}
                for c_idx, cid in enumerate(cids):
                    o_idx = o_by_id[cid]
                    if ov["documents"] is not None:
                        assert cv["documents"][qi][c_idx] == ov["documents"][qi][o_idx]
                    if ov["metadatas"] is not None:
                        assert cv["metadatas"][qi][c_idx] == ov["metadatas"][qi][o_idx]
            else:
                assert cids == oids, f"{tag}[{qi}]: ids {cids} != {oids}"
                if ov["documents"] is not None:
                    assert cv["documents"][qi] == ov["documents"][qi]
                if ov["metadatas"] is not None:
                    assert cv["metadatas"][qi] == ov["metadatas"][qi]
        return
    raise AssertionError(f"Unhandled compare kind: {kind}")


def sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run_existing_contracts_audit(cetta_bin: Path, oracle_python: Path, tmp: Path) -> dict[str, Any]:
    """Mechanically attest exact incompatibilities of existing app storage contracts."""
    checks: dict[str, Any] = {}

    # 1. lib_memory_collection rejects zero-norm vectors (required by rag.py hash sentinels)
    # and durable:open requires a durable host commit boundary.
    probe = r"""
!(import! &self (library lib_memory_collection))
!(import! &self (library lib_tensor))
!(import! &self (library durable))
!(let $zv (tensor:from f64 (4) (0.0 0.0 0.0 0.0))
   (let $row (Memory "hash_guide.md" 1 "prof" $zv "hash sentinel" (("type" "hash")))
     (println! (list "LMC_ZERO" (memory:dispatch (upsert "prof" 4 $row))))))
!(println! (list "DURABLE_OPEN" (durable:open "unused-durable-probe")))
"""
    proc = subprocess.run([str(cetta_bin), "--lang", "petta", "-e", probe], capture_output=True, text=True, check=True)
    checks["lib_memory_collection_rejects_zero_vector"] = "invalid-norm" in proc.stdout
    checks["durable_requires_commit_boundary"] = "commit-boundary-required" in proc.stdout
    assert checks["lib_memory_collection_rejects_zero_vector"], proc.stdout
    assert checks["durable_requires_commit_boundary"], proc.stdout

    # 2. Prove upstream Chroma 1.5.9 flushes embeddings_queue past sync_threshold=20
    # into HNSW binary/pickle segment files, and candidate refuses raw reopen cleanly.
    pop_dir = tmp / "upstream_populated_hnsw"
    ops = [
        {
            "tag": "open",
            "op": "open",
        },
        {
            "tag": "col",
            "op": "get_or_create",
            "name": "memories",
            "metadata": {"hnsw:space": "cosine", "hnsw:sync_threshold": 20},
        },
        {
            "tag": "bulk_25",
            "op": "upsert",
            "ids": [f"doc_{i}" for i in range(25)],
            "embeddings": [[float(i + 1), float((i % 5) + 1), 0.5, 0.25] for i in range(25)],
            "documents": [f"document {i}" for i in range(25)],
            "metadatas": [{"idx": i, "source": "bulk.md"} for i in range(25)],
        },
    ]
    _, o_res = run_oracle_session(oracle_python, pop_dir, ops)
    assert all(r["ok"] for r in o_res), o_res

    conn = sqlite3.connect(pop_dir / "chroma.sqlite3")
    emb_count = conn.execute("SELECT count(*) FROM embeddings").fetchone()[0]
    queue_count = conn.execute("SELECT count(*) FROM embeddings_queue").fetchone()[0]
    conn.close()
    hnsw_files = sorted(
        str(p.relative_to(pop_dir)) for p in pop_dir.rglob("*") if p.is_file() and p.name != "chroma.sqlite3"
    )
    has_pickle = any(f.endswith("index_metadata.pickle") for f in hnsw_files)
    has_data_bin = any(f.endswith("data_level0.bin") for f in hnsw_files)
    checks["upstream_hnsw_flush_evidence"] = {
        "embeddings_table_rows": emb_count,
        "embeddings_queue_rows_after_flush": queue_count,
        "has_index_metadata_pickle": has_pickle,
        "has_data_level0_bin": has_data_bin,
        "hnsw_segment_file_count": len(hnsw_files),
    }
    assert emb_count == 25 and queue_count < emb_count and has_pickle and has_data_bin

    # Verify candidate refuses populated upstream Chroma dir honestly without mutating chroma.sqlite3
    before_hash = sha256_file(pop_dir / "chroma.sqlite3")
    cand_refusal = run_cetta_session(cetta_bin, pop_dir, [{"tag": "open_populated", "op": "open"}])[0]
    after_hash = sha256_file(pop_dir / "chroma.sqlite3")
    assert not cand_refusal["ok"] and cand_refusal["code"] == "incompatible-upstream-populated-state", cand_refusal
    assert before_hash == after_hash
    checks["candidate_refuses_populated_upstream_without_mutation"] = True
    return checks


def run_copied_reference_replay(
    cetta_bin: Path,
    oracle_python: Path,
    reference_chroma_db: Path,
    tmp: Path,
) -> dict[str, Any]:
    """Differential replay starting from a copy of pinned reference-boot/chroma_db."""
    # A. Read-only reopen failure parity (matches reference-boot/controlled-stderr.log)
    ro_oracle = tmp / "ref_ro_oracle"
    ro_cand = tmp / "ref_ro_cand"
    shutil.copytree(reference_chroma_db, ro_oracle)
    shutil.copytree(reference_chroma_db, ro_cand)
    for d in (ro_oracle, ro_cand):
        os.chmod(d / "chroma.sqlite3", 0o444)
        os.chmod(d, 0o555)
    try:
        ro_ops = [{"tag": "open_ro", "op": "open"}]
        _, o_ro = run_oracle_session(oracle_python, ro_oracle, ro_ops)
        c_ro = run_cetta_session(cetta_bin, ro_cand, ro_ops)
        assert not o_ro[0]["ok"] and not c_ro[0]["ok"], (o_ro, c_ro)
        assert c_ro[0]["code"] == "readonly-database", c_ro[0]
    finally:
        for d in (ro_oracle, ro_cand):
            os.chmod(d, 0o755)
            os.chmod(d / "chroma.sqlite3", 0o644)

    # B. Read-write copied-state initialization + Omega rag/lib_chromadb/portability
    # + separate-process reopen (3 processes total!)
    rw_oracle = tmp / "ref_rw_oracle"
    rw_cand = tmp / "ref_rw_cand"
    shutil.copytree(reference_chroma_db, rw_oracle)
    shutil.copytree(reference_chroma_db, rw_cand)
    upstream_sqlite_before = sha256_file(rw_cand / "chroma.sqlite3")

    proc1_ops = [
        {"tag": "p1_open", "op": "open"},
        {"tag": "p1_col", "op": "get_or_create", "name": "memories"},
        {"tag": "p1_cfg0", "op": "config"},
        {"tag": "p1_meta0", "op": "metadata"},
        {"tag": "p1_cnt0", "op": "count"},
        {"tag": "p1_empty_query", "op": "query", "query_embeddings": [[1.0, 0.0, 0.0, 0.0]], "n_results": 5},
        # lib_chromadb._ensure_sync_threshold update path
        {"tag": "p1_mod_st", "op": "modify", "sync_threshold": 32},
        {
            "tag": "p1_mod_meta",
            "op": "modify",
            "metadata": {
                "embedding_backend": "sentence-transformers",
                "embedding_model": "unspecified",
                "embedding_normalized": True,
                "embedding_output_dim": 1024,
                "embedding_protocol": "qwen3-embedding-8b-1024-v1",
                "embedding_query_prompt_name": "query",
                "hnsw:sync_threshold": 32,
            },
        },
        {"tag": "p1_cfg1", "op": "config"},
        {"tag": "p1_meta1", "op": "metadata"},
        # rag.py init_knowledge first index (chunks + zero-vector hash sentinel)
        {"tag": "p1_hash_miss", "op": "get", "ids": ["hash_guide.md"], "include": ["metadatas"]},
        {
            "tag": "p1_rag_upsert",
            "op": "upsert",
            "ids": ["guide.md_chunk_0", "guide.md_chunk_1", "hash_guide.md"],
            "embeddings": [[1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]],
            "documents": ["alpha knowledge chunk", "beta knowledge chunk", "hash sentinel for guide.md"],
            "metadatas": [
                {"source": "guide.md", "breadcrumb": "guide.md > A", "type": "chunk", "time": "knowledge_prior"},
                {"source": "guide.md", "breadcrumb": "guide.md > B", "type": "chunk", "time": "knowledge_prior"},
                {"type": "hash", "hash": "md5_v1", "source": "guide.md"},
            ],
        },
        {"tag": "p1_hash_hit", "op": "get", "ids": ["hash_guide.md"], "include": ["metadatas"]},
        {"tag": "p1_rag_where", "op": "get", "where": {"source": "guide.md"}, "include": []},
        # lib_chromadb.remember + duplicate add preservation
        {
            "tag": "p1_remember",
            "op": "add",
            "ids": ["mem-1", "mem-2"],
            "embeddings": [[0.8, 0.6, 0.0, 0.0], [0.0, 0.0, 1.0, 0.0]],
            "documents": ["remembered alpha fact", "remembered gamma fact"],
            "metadatas": [{"time": "2026-12-02 01:00:00"}, {"time": "2026-12-02 01:05:00"}],
        },
        {
            "tag": "p1_dup_add",
            "op": "add",
            "ids": ["mem-1"],
            "embeddings": [[0.0, 0.0, 0.0, 1.0]],
            "documents": ["MUST NOT OVERWRITE"],
            "metadatas": [{"time": "1999-01-01 00:00:00"}],
        },
        {"tag": "p1_after_dup", "op": "get", "ids": ["mem-1"], "include": ["documents", "metadatas", "embeddings"]},
        # lib_chromadb.link_episode / unlink_episode
        {"tag": "p1_link1", "op": "update", "ids": ["mem-1"], "metadatas": [{"linkedEpisodes": ["t0", "t1"]}]},
        {"tag": "p1_link_get1", "op": "get", "ids": ["mem-1"], "include": ["metadatas"]},
        {"tag": "p1_unlink_last", "op": "update", "ids": ["mem-1"], "metadatas": [{"linkedEpisodes": None}]},
        {"tag": "p1_link_get2", "op": "get", "ids": ["mem-1"], "include": ["metadatas"]},
        {"tag": "p1_link_keep", "op": "update", "ids": ["mem-2"], "metadatas": [{"linkedEpisodes": ["ep-a", "ep-b"]}]},
        # query with n_results > count and with where filter
        {
            "tag": "p1_query_all",
            "op": "query",
            "query_embeddings": [[1.0, 0.0, 0.0, 0.0], [0.0, 0.0, 1.0, 0.0]],
            "n_results": 20,
            "include": ["documents", "metadatas", "distances"],
        },
        {
            "tag": "p1_query_chunks",
            "op": "query",
            "query_embeddings": [[0.9, 0.1, 0.0, 0.0]],
            "n_results": 5,
            "where": {"type": "chunk"},
            "include": ["documents", "metadatas", "distances"],
        },
    ]

    # Process 2: fresh reopen of persisted state + rag.py reindex + memory_portability pagination
    proc2_ops = [
        {"tag": "p2_open", "op": "open"},
        {
            "tag": "p2_col_reopen",
            "op": "get_or_create",
            "name": "memories",
            "metadata": {"hnsw:space": "l2", "ignored_on_reopen": "yes"},
        },
        {"tag": "p2_cfg", "op": "config"},
        {"tag": "p2_meta", "op": "metadata"},
        {"tag": "p2_cnt", "op": "count"},
        {"tag": "p2_page0", "op": "get", "limit": 2, "offset": 0, "include": ["documents", "metadatas", "embeddings"]},
        {"tag": "p2_page1", "op": "get", "limit": 2, "offset": 2, "include": ["documents", "metadatas", "embeddings"]},
        {"tag": "p2_page2", "op": "get", "limit": 2, "offset": 4, "include": ["documents", "metadatas", "embeddings"]},
        {"tag": "p2_page_zero", "op": "get", "limit": 0, "offset": 0, "include": ["documents"]},
        {"tag": "p2_page_past", "op": "get", "limit": 5, "offset": 50, "include": ["documents"]},
        {"tag": "p2_ids_by_time", "op": "get", "where": {"time": "2026-12-02 01:05:00"}, "include": []},
        {"tag": "p2_by_ids_missing", "op": "get", "ids": ["mem-2", "missing", "mem-1"], "include": ["documents", "metadatas"]},
        # rag.py re-index (delete old by ids, upsert new chunks + new hash sentinel)
        {"tag": "p2_del_old", "op": "delete", "ids": ["guide.md_chunk_0", "guide.md_chunk_1", "hash_guide.md"]},
        {
            "tag": "p2_reindex",
            "op": "upsert",
            "ids": ["guide.md_chunk_0", "hash_guide.md"],
            "embeddings": [[0.0, 0.0, 0.0, 1.0], [0.0, 0.0, 0.0, 0.0]],
            "documents": ["updated delta chunk", "hash sentinel for guide.md"],
            "metadatas": [
                {"source": "guide.md", "breadcrumb": "guide.md > Delta", "type": "chunk", "time": "knowledge_prior"},
                {"type": "hash", "hash": "md5_v2", "source": "guide.md"},
            ],
        },
        # Upsert metadata merge + delete non-existent ID + update non-existent ID
        {"tag": "p2_upsert_merge", "op": "upsert", "ids": ["mem-1"], "embeddings": [[0.6, 0.8, 0.0, 0.0]], "documents": ["updated alpha"], "metadatas": [{"tag": "v2"}]},
        {"tag": "p2_del_missing", "op": "delete", "ids": ["does-not-exist"]},
        {"tag": "p2_upd_missing", "op": "update", "ids": ["does-not-exist"], "metadatas": [{"x": "y"}]},
        {"tag": "p2_query_reopen", "op": "query", "query_embeddings": [[0.0, 0.0, 0.0, 1.0]], "n_results": 10, "include": ["documents", "metadatas", "distances"]},
    ]

    # Process 3: final reopen verification (plus strace on candidate!)
    proc3_ops = [
        {"tag": "p3_open", "op": "open"},
        {"tag": "p3_col", "op": "get_or_create", "name": "memories"},
        {"tag": "p3_cnt", "op": "count"},
        {"tag": "p3_all", "op": "get", "include": ["documents", "metadatas", "embeddings"]},
        {"tag": "p3_and", "op": "get", "where": {"$and": [{"source": "guide.md"}, {"type": "chunk"}]}, "include": ["documents", "metadatas"]},
        {"tag": "p3_or", "op": "get", "where": {"$or": [{"type": "hash"}, {"time": "2026-12-02 01:05:00"}]}, "include": ["documents", "metadatas"]},
        {"tag": "p3_query", "op": "query", "query_embeddings": [[0.6, 0.8, 0.0, 0.0]], "n_results": 5, "include": ["documents", "metadatas", "distances"]},
    ]

    strace_log = tmp / "candidate_reopen.strace"
    total_steps = 0
    version = ""
    for round_idx, (ops, st_path) in enumerate([(proc1_ops, None), (proc2_ops, None), (proc3_ops, strace_log)], start=1):
        version, o_res = run_oracle_session(oracle_python, rw_oracle, ops)
        c_res = run_cetta_session(cetta_bin, rw_cand, ops, strace_out=st_path)
        for op, o_step, c_step in zip(ops, o_res, c_res):
            compare_step(op, o_step, c_step)
            total_steps += 1

    upstream_sqlite_after = sha256_file(rw_cand / "chroma.sqlite3")
    assert upstream_sqlite_before == upstream_sqlite_after, "candidate modified upstream chroma.sqlite3"

    # Analyze strace for Python-free execution
    strace_text = strace_log.read_text(encoding="utf-8", errors="replace")
    execs = re.findall(r'execve\("([^"]+)"', strace_text)
    python_hits = [
        line for line in strace_text.splitlines()
        if any(tok in line.lower() for tok in ("python", "chromadb", ".pyc"))
    ]
    assert len(execs) == 1 and Path(execs[0]).name == cetta_bin.name, execs
    assert not python_hits, python_hits[:5]

    return {
        "chromadb_version": version,
        "readonly_refusal_matched": True,
        "upstream_chroma_sqlite_untouched": True,
        "separate_process_reopens": 3,
        "differential_steps_passed": total_steps,
        "strace_exec_count": len(execs),
        "strace_python_references": len(python_hits),
    }


def run_fresh_spaces_and_refusals(cetta_bin: Path, oracle_python: Path, tmp: Path) -> dict[str, Any]:
    """Differential replay for fresh init across l2/cosine/ip plus all refusal cases."""
    space_steps = 0
    for space, create_meta in [
        ("l2", None),  # rag.py / MemoryStore default
        ("cosine", {"hnsw:space": "cosine", "hnsw:sync_threshold": 20}),
        ("ip", {"hnsw:space": "ip", "hnsw:sync_threshold": 25}),
    ]:
        o_dir = tmp / f"fresh_{space}_oracle"
        c_dir = tmp / f"fresh_{space}_cand"
        ops1 = [
            {"tag": f"{space}_open1", "op": "open"},
            {"tag": f"{space}_create", "op": "get_or_create", "name": "memories", "metadata": create_meta},
            {"tag": f"{space}_cfg1", "op": "config"},
            {"tag": f"{space}_meta1", "op": "metadata"},
            {
                "tag": f"{space}_upsert",
                "op": "upsert",
                "ids": ["a", "zero", "b", "c", "neg"],
                "embeddings": [
                    [1.0, 0.0, 0.0, 0.0],
                    [0.0, 0.0, 0.0, 0.0],
                    [0.0, 1.0, 0.0, 0.0],
                    [3.0, 4.0, 0.0, 0.0],
                    [-1.0, 0.0, 0.0, 0.0],
                ],
                "documents": ["doc a", "zero vec", "doc b", "doc c", "doc neg"],
                "metadatas": [
                    {"k": "v1", "n": 1, "ok": True, "f": 1.5},
                    {"type": "hash", "hash": "0000"},
                    {"k": "v2", "n": 2, "ok": False},
                    {"k": "v1", "n": 3},
                    None,
                ],
            },
            {
                "tag": f"{space}_q1",
                "op": "query",
                "query_embeddings": [[1.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0]],
                "n_results": 10,
                "include": ["documents", "metadatas", "distances"],
            },
            {
                "tag": f"{space}_q_where",
                "op": "query",
                "query_embeddings": [[1.0, 0.0, 0.0, 0.0]],
                "n_results": 5,
                "where": {"k": "v1"},
                "include": ["documents", "metadatas", "distances"],
            },
            {
                "tag": f"{space}_q_where_empty",
                "op": "query",
                "query_embeddings": [[1.0, 0.0, 0.0, 0.0]],
                "n_results": 5,
                "where": {"k": "nomatch"},
                "include": ["documents", "metadatas", "distances"],
            },
        ]
        # Process 2: reopen with different metadata dict (e.g. lib_chromadb opening rag.py's l2 store)
        ops2 = [
            {"tag": f"{space}_open2", "op": "open"},
            {
                "tag": f"{space}_reopen_cross",
                "op": "get_or_create",
                "name": "memories",
                "metadata": {"hnsw:space": "cosine", "hnsw:sync_threshold": 20, "extra": "ignored"},
            },
            {"tag": f"{space}_cfg2", "op": "config"},
            {"tag": f"{space}_meta2", "op": "metadata"},
            {"tag": f"{space}_del_where", "op": "delete", "where": {"k": "v2"}},
            {"tag": f"{space}_cnt2", "op": "count"},
            {"tag": f"{space}_q2", "op": "query", "query_embeddings": [[1.0, 0.0, 0.0, 0.0]], "n_results": 5, "include": ["documents", "metadatas", "distances"]},
        ]
        for ops in (ops1, ops2):
            _, o_res = run_oracle_session(oracle_python, o_dir, ops)
            c_res = run_cetta_session(cetta_bin, c_dir, ops)
            for op, os_, cs_ in zip(ops, o_res, c_res):
                compare_step(op, os_, cs_)
                space_steps += 1

    # Exact refusal parity suite (differential against chromadb 1.5.9)
    ref_o = tmp / "refusal_oracle"
    ref_c = tmp / "refusal_cand"
    refusal_ops = [
        {"tag": "r_open", "op": "open"},
        {"tag": "r_missing_col", "op": "get_collection", "name": "does_not_exist"},
        {"tag": "r_bad_name_short", "op": "get_or_create", "name": "m"},
        {"tag": "r_bad_name_prefix", "op": "get_or_create", "name": "_bad"},
        {"tag": "r_empty_col_meta", "op": "get_or_create", "name": "empty_meta_col", "metadata": {}, "explicit_empty_meta": True},
        {"tag": "r_col_ok", "op": "get_or_create", "name": "memories", "metadata": {"hnsw:space": "cosine", "hnsw:sync_threshold": 20}},
        {"tag": "r_mod_space", "op": "modify", "metadata": {"hnsw:space": "ip"}},
        {"tag": "r_mod_empty_meta", "op": "modify", "metadata": {}},
        {"tag": "r_seed", "op": "add", "ids": ["a"], "embeddings": [[1.0, 0.0, 0.0, 0.0]], "documents": ["d"], "metadatas": [{"k": "v"}]},
        {"tag": "r_add_empty_ids", "op": "add", "ids": [], "embeddings": [], "documents": [], "metadatas": []},
        {"tag": "r_add_dup_batch", "op": "add", "ids": ["d", "d"], "embeddings": [[1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0]], "documents": ["1", "2"], "metadatas": [{"k": 1}, {"k": 2}]},
        {"tag": "r_upsert_dup_batch", "op": "upsert", "ids": ["d", "d"], "embeddings": [[1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0]], "documents": ["1", "2"], "metadatas": [{"k": 1}, {"k": 2}]},
        {"tag": "r_upsert_empty_meta", "op": "upsert", "ids": ["e"], "embeddings": [[1.0, 0.0, 0.0, 0.0]], "documents": ["d"], "metadatas": [{}]},
        {"tag": "r_update_empty_list", "op": "update", "ids": ["a"], "metadatas": [{"linkedEpisodes": []}]},
        {"tag": "r_upsert_dim", "op": "upsert", "ids": ["bad_dim"], "embeddings": [[1.0, 2.0]], "documents": ["x"], "metadatas": [{"k": "v"}]},
        {"tag": "r_upsert_nan", "op": "upsert", "ids": ["bad_nan"], "embeddings": [[float("nan"), 0.0, 0.0, 0.0]], "documents": ["x"], "metadatas": [{"k": "v"}]},
        {"tag": "r_upsert_inf", "op": "upsert", "ids": ["bad_inf"], "embeddings": [[float("inf"), 0.0, 0.0, 0.0]], "documents": ["x"], "metadatas": [{"k": "v"}]},
        {"tag": "r_query_dim", "op": "query", "query_embeddings": [[1.0, 2.0]], "n_results": 1},
        {"tag": "r_query_empty_q", "op": "query", "query_embeddings": [], "n_results": 5},
        {"tag": "r_query_n0", "op": "query", "query_embeddings": [[1.0, 0.0, 0.0, 0.0]], "n_results": 0},
        {"tag": "r_query_nneg", "op": "query", "query_embeddings": [[1.0, 0.0, 0.0, 0.0]], "n_results": -1},
        {"tag": "r_get_empty_ids", "op": "get", "ids": []},
        {"tag": "r_del_empty_ids", "op": "delete", "ids": []},
        {"tag": "r_del_no_args", "op": "delete"},
        {"tag": "r_count_preserved", "op": "count"},
    ]
    _, o_ref = run_oracle_session(oracle_python, ref_o, refusal_ops)
    c_ref = run_cetta_session(cetta_bin, ref_c, refusal_ops)
    refusal_matched = 0
    for op, os_, cs_ in zip(refusal_ops, o_ref, c_ref):
        compare_step(op, os_, cs_)
        if not os_["ok"]:
            refusal_matched += 1

    # Candidate-only explicit boundary refusals (features outside narrow contract,
    # plus finite-query validation where chromadb 1.5.9 returns NaN distances).
    boundary_ops = [
        {"tag": "b_open", "op": "open"},
        {"tag": "b_ef", "op": "get_or_create", "name": "memories", "embedding_function": "custom_ef"},
        {"tag": "b_col", "op": "get_or_create", "name": "memories"},
        {"tag": "b_where_gt", "op": "get", "where": {"n": {"$gt": 1}}},
        {"tag": "b_where_ne", "op": "get", "where": {"k": {"$ne": "v"}}},
        {"tag": "b_mod_bad_st", "op": "modify", "sync_threshold": 0},
        {"tag": "b_query_nan", "op": "query", "query_embeddings": [[float("nan"), 0.0, 0.0, 0.0]], "n_results": 1},
        {"tag": "b_query_inf", "op": "query", "query_embeddings": [[float("inf"), 0.0, 0.0, 0.0]], "n_results": 1},
    ]
    c_bound = run_cetta_session(cetta_bin, ref_c, boundary_ops)
    assert c_bound[1]["ok"] is False and c_bound[1]["code"] == "unsupported-embedding-function", c_bound[1]
    assert c_bound[3]["ok"] is False and c_bound[3]["code"] == "invalid-where", c_bound[3]
    assert c_bound[4]["ok"] is False and c_bound[4]["code"] == "invalid-where", c_bound[4]
    assert c_bound[5]["ok"] is False and c_bound[5]["code"] == "invalid-argument", c_bound[5]
    assert c_bound[6]["ok"] is False and c_bound[6]["code"] == "invalid-argument", c_bound[6]
    assert c_bound[7]["ok"] is False and c_bound[7]["code"] == "invalid-argument", c_bound[7]

    # Native read-only reopen check (after native store already exists)
    os.chmod(ref_c / "cetta_chroma.sqlite3", 0o444)
    os.chmod(ref_c, 0o555)
    try:
        ro_native = run_cetta_session(cetta_bin, ref_c, [{"tag": "ro_native_open", "op": "open"}])[0]
        assert ro_native["ok"] is False and ro_native["code"] == "readonly-database", ro_native
    finally:
        os.chmod(ref_c, 0o755)
        os.chmod(ref_c / "cetta_chroma.sqlite3", 0o644)

    # Realistic 1024-dim Omega vector + adversarial SQL/JSON string reopen replay
    rng = random.Random(102401)
    dim1024_vecs = [[round(rng.uniform(-1.0, 1.0), 5) for _ in range(1024)] for _ in range(5)]
    dim1024_vecs.append([0.0] * 1024)
    dim1024_q = [round(rng.uniform(-1.0, 1.0), 5) for _ in range(1024)]
    tricky_text = "O'Reilly \"quoted\"\nline2; DROP TABLE cetta_chroma_items; --"
    o_1024 = tmp / "dim1024_oracle"
    c_1024 = tmp / "dim1024_cand"
    ops_1024_p1 = [
        {"tag": "d1024_open1", "op": "open"},
        {"tag": "d1024_col1", "op": "get_or_create", "name": "memories", "metadata": {"hnsw:space": "cosine", "hnsw:sync_threshold": 20, "embedding_output_dim": 1024}},
        {
            "tag": "d1024_upsert",
            "op": "upsert",
            "ids": ["v0", "v1", "v2", "v3", "v4", "hash_tricky.md"],
            "embeddings": dim1024_vecs,
            "documents": [tricky_text, "d1", "d2", "d3", "d4", "hash sentinel for tricky.md"],
            "metadatas": [
                {"source": tricky_text, "time": "2026-12-02 02:00:00"},
                {"time": "t1"},
                {"time": "t2"},
                {"time": "t3"},
                {"time": "t4"},
                {"type": "hash", "hash": "cafebabe", "source": "tricky.md"},
            ],
        },
    ]
    ops_1024_p2 = [
        {"tag": "d1024_open2", "op": "open"},
        {"tag": "d1024_col2", "op": "get_or_create", "name": "memories"},
        {"tag": "d1024_cnt", "op": "count"},
        {"tag": "d1024_get_tricky", "op": "get", "where": {"source": tricky_text}, "include": ["documents", "metadatas"]},
        {"tag": "d1024_query", "op": "query", "query_embeddings": [dim1024_q], "n_results": 6, "include": ["documents", "metadatas", "distances"]},
    ]
    dim1024_steps = 0
    for ops in (ops_1024_p1, ops_1024_p2):
        _, o_res = run_oracle_session(oracle_python, o_1024, ops)
        c_res = run_cetta_session(cetta_bin, c_1024, ops)
        for op, os_, cs_ in zip(ops, o_res, c_res):
            compare_step(op, os_, cs_)
            dim1024_steps += 1

    return {
        "spaces_verified": ["l2", "cosine", "ip"],
        "fresh_space_differential_steps": space_steps,
        "dim1024_reopen_differential_steps": dim1024_steps,
        "native_readonly_reopen_refused": True,
        "oracle_refusal_cases_matched": refusal_matched,
        "explicit_contract_boundary_refusals": 6,
    }


def check_elf_no_python(cetta_bin: Path) -> dict[str, Any]:
    proc = subprocess.run(["readelf", "-d", str(cetta_bin)], capture_output=True, text=True, check=True)
    needed = re.findall(r"\(NEEDED\)\s+Shared library:\s+\[([^\]]+)\]", proc.stdout)
    py_libs = [lib for lib in needed if "python" in lib.lower()]
    assert not py_libs, py_libs
    return {"needed_libraries": needed, "python_libraries": py_libs}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cetta", type=Path, required=True, help="Path to CeTTa binary")
    parser.add_argument("--oracle-python", type=Path, required=True, help="Path to Python with pinned chromadb")
    parser.add_argument("--reference-chroma-db", type=Path, required=True, help="Path to pinned reference-boot chroma_db")
    parser.add_argument("--output", type=Path, help="Optional path to write JSON qualification receipt")
    args = parser.parse_args()

    with tempfile.TemporaryDirectory(prefix="chroma-replay-") as td:
        tmp = Path(td)
        elf = check_elf_no_python(args.cetta)
        existing_audit = run_existing_contracts_audit(args.cetta, args.oracle_python, tmp)
        ref_replay = run_copied_reference_replay(args.cetta, args.oracle_python, args.reference_chroma_db, tmp)
        fresh_replay = run_fresh_spaces_and_refusals(args.cetta, args.oracle_python, tmp)

    receipt = {
        "status": "passed",
        "module": "src/chroma_store_cetta.metta",
        "module_sha256": sha256_file(MODULE_PATH),
        "cetta_sha256": sha256_file(args.cetta),
        "elf": elf,
        "existing_contracts_audit": existing_audit,
        "copied_reference_boot_replay": ref_replay,
        "fresh_spaces_and_refusals": fresh_replay,
        "narrowest_native_contract": [
            "chroma:open(dir) — native SQLite store (cetta_chroma.sqlite3), read-only bootstrap from empty upstream chroma.sqlite3, readonly detection",
            "chroma:get-or-create-collection / chroma:get-collection(client, name, metadata, ChromaNone) — immutable hnsw:space in {l2, cosine, ip}, hnsw:sync_threshold > 0, lazy dimension lock",
            "chroma:collection-metadata / chroma:collection-config / chroma:modify — preserves hnsw:space immutability and sync_threshold/metadata updates",
            "chroma:count(col)",
            "chroma:add / chroma:upsert / chroma:update — batch uniqueness, duplicate-add preservation, zero-vector support, metadata merge + None key deletion, non-empty homogeneous scalar list metadata",
            "chroma:get — optional ids, where (equality/$eq/$and/$or), limit/offset, include subset, insertion-order preservation",
            "chroma:delete — by ids and/or where",
            "chroma:query — exact f64 cosine/l2-squared/ip scan over zero and non-zero vectors, n_results clamping, where filter, multi-query batching",
        ],
        "exact_incompatible_operations": {
            "existing_app_contracts": {
                "modes/omega/native/memory.metta + history.metta": "Standalone JSONL text append + casefold substring grep; no embeddings, distances, IDs, metadata, or collection API.",
                "src/semantic_memory_cetta.metta": "Requires live cetta-space-service Unix-socket daemon and HTTP embedding daemon; async queue (MemoryPending); workspace/attention filtering; rejects zero-norm vectors.",
                "CeTTa lib/petta/lib_memory_collection.metta + NativeCollection": "In-memory/space-service only; rejects zero-norm vectors (breaks rag.py hash sentinels); cosine-only (no l2/ip); requires fixed dimension before first write; diverges on duplicate add, get(ids=[]), update empty list metadata, and update missing ID.",
                "CeTTa lib/durable.metta": "Refuses outside durable host commit boundary (durable:failure commit-boundary-required).",
            },
            "chroma_surface_outside_narrow_contract": [
                "Direct raw-file reopen of populated upstream chroma_db directories (count > 0): after sync_threshold, chromadb 1.5.9 purges embeddings_queue and stores vectors solely in HNSWlib binary/pickle segments (data_level0.bin + index_metadata.pickle); migrate via record export/import instead.",
                "Bidirectional raw-file sharing with upstream chromadb 1.5.9 or direct SQL probes against Chroma internal tables (e.g. Autotests SELECT COUNT(*) FROM embeddings on chroma.sqlite3).",
                "Custom embedding_function (must be None; embeddings supplied by caller).",
                "Where comparison/membership operators ($ne, $gt, $gte, $lt, $lte, $in, $nin, $contains) and where_document full-text filters.",
                "URIs/data payload fields, multi-tenant/multi-database clients, HTTP/client-server Chroma, delete_collection/list_collections, and approximate HNSW recall/tie-order divergence at scale.",
                "Non-finite (NaN/Inf) query_embeddings: chromadb 1.5.9 refuses NaN/Inf on upsert/add but returns NaN distances on query; the native contract refuses non-finite vectors on both write and query.",
            ],
        },
    }
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(receipt, indent=2))


if __name__ == "__main__":
    main()
