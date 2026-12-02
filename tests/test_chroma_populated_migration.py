#!/usr/bin/env python3
"""Populated-state forward migration and forward-write recovery replay.

Tests both the pinned upstream memory_portability interface and the pinned
upstream Chroma public full-record interface on synthetic populated copies
(post-HNSW flush, > sync_threshold) against CeTTa's native SQLite store
(src/chroma_store_cetta.metta). Verifies and records exact compatibility or
incompatibility across:
  1. Vectors (bit exactness, float32 truncation, cosine HNSW rescale, zero vecs)
  2. IDs (user records, rag.py chunks, hash sentinels, deletes, reinserts)
  3. Metadata & collection config/metadata (scalars, lists, None, key deletions)
  4. Insertion order (full get() and paginated limit/offset across reopens)
  5. Equal-score top-k (partial tie cuts, full tie sets, near-tie f32 collapse)
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

import test_chroma_replay as tcr


REPO_ROOT = Path(__file__).resolve().parents[1]
MODULE_PATH = REPO_ROOT / "src" / "chroma_store_cetta.metta"


ORACLE_POPULATED_HELPER = r"""
import json, math, os, shutil, sqlite3, sys
from pathlib import Path
import numpy as np
import chromadb

req = json.loads(sys.stdin.read())
action = req["action"]

def clean(v):
    if v is None or isinstance(v, (bool, int, float, str)):
        return v
    if isinstance(v, dict):
        return {str(k): clean(val) for k, val in v.items()}
    if hasattr(v, "tolist"):
        return clean(v.tolist())
    if isinstance(v, (list, tuple)):
        return [clean(x) for x in v]
    return str(v)

def export_full(col):
    total = int(col.count())
    ids, docs, metas, embs = [], [], [], []
    for off in range(0, total, 10):
        page = col.get(limit=10, offset=off, include=["documents", "metadatas", "embeddings"])
        ids.extend(page["ids"])
        docs.extend(page["documents"])
        metas.extend(page["metadatas"])
        embs.extend([[float(x) for x in v] for v in page["embeddings"]])
    hnsw = col.configuration_json.get("hnsw") or {}
    return {
        "name": col.name,
        "count": total,
        "space": hnsw.get("space"),
        "sync_threshold": hnsw.get("sync_threshold"),
        "collection_metadata": clean(col.metadata),
        "ids": clean(ids),
        "documents": clean(docs),
        "metadatas": clean(metas),
        "embeddings": embs,
    }

def query_probe(col):
    q_dup2 = col.query(
        query_embeddings=[[1.0, 0.0, 0.0, 0.0]],
        n_results=2,
        where={"group": "dup"},
        include=["distances"],
    )
    q_dup6 = col.query(query_embeddings=[[1.0, 0.0, 0.0, 0.0]], n_results=6, include=["distances"])
    q_ortho3 = col.query(
        query_embeddings=[[1.0, 0.0, 0.0, 0.0]],
        n_results=3,
        where={"group": "ortho"},
        include=["distances"],
    )
    q_ortho6 = col.query(
        query_embeddings=[[1.0, 0.0, 0.0, 0.0]],
        n_results=6,
        where={"group": "ortho"},
        include=["distances"],
    )
    q_distinct = col.query(
        query_embeddings=[[0.9, 0.1, 0.0, 0.0]],
        n_results=3,
        where={"group": "distinct"},
        include=["distances"],
    )
    pages = [
        col.get(limit=5, offset=off, include=[])["ids"]
        for off in range(0, int(col.count()) + 5, 5)
    ]
    return {
        "q_dup2": {"ids": clean(q_dup2["ids"][0]), "distances": clean(q_dup2["distances"][0])},
        "q_dup6": {"ids": clean(q_dup6["ids"][0]), "distances": clean(q_dup6["distances"][0])},
        "q_ortho3": {"ids": clean(q_ortho3["ids"][0]), "distances": clean(q_ortho3["distances"][0])},
        "q_ortho6": {"ids": clean(q_ortho6["ids"][0]), "distances": clean(q_ortho6["distances"][0])},
        "q_distinct": {"ids": clean(q_distinct["ids"][0]), "distances": clean(q_distinct["distances"][0])},
        "pages5": pages,
    }

if action == "build_source":
    src_dir = Path(req["src_dir"])
    space = req["space"]
    if req.get("seed_from_ref"):
        shutil.copytree(req["seed_from_ref"], src_dir)
        c = chromadb.PersistentClient(path=str(src_dir))
        col = c.get_or_create_collection("memories", embedding_function=None)
        # Mirror lib_chromadb._ensure_sync_threshold: hnsw:space popped from metadata
        col.modify(configuration={"hnsw": {"sync_threshold": 20}})
        meta = dict(col.metadata or {})
        meta.pop("hnsw:space", None)
        meta["hnsw:sync_threshold"] = 20
        col.modify(metadata=meta)
    else:
        c = chromadb.PersistentClient(path=str(src_dir))
        col = c.get_or_create_collection(
            "memories",
            metadata={"hnsw:space": space, "hnsw:sync_threshold": 20, "embedding_output_dim": 4},
            embedding_function=None,
        )

    ids, embs, docs, metas = [], [], [], []
    # 1. Exact tie group A: 4 identical [1, 0, 0, 0]
    for i in range(4):
        ids.append(f"dup_{i}")
        embs.append([1.0, 0.0, 0.0, 0.0])
        docs.append(f"dup doc {i}")
        metas.append({"time": f"2026-12-02 01:00:0{i}", "group": "dup", "rank": i})
    # 2. Exact tie group B: 6 mutually orthogonal unit vectors (equal distance to [1,0,0,0])
    for i, v in enumerate([[0,1,0,0],[0,-1,0,0],[0,0,1,0],[0,0,-1,0],[0,0,0,1],[0,0,0,-1]]):
        ids.append(f"ortho_{i}")
        embs.append([float(x) for x in v])
        docs.append(f"ortho doc {i}")
        metas.append({"time": f"2026-12-02 01:01:0{i}", "group": "ortho"})
    # 3. Well-separated distinct group (non-tied top-k control)
    for i, v in enumerate([[0.95, 0.05, 0.0, 0.0], [0.7, 0.3, 0.0, 0.0], [0.2, 0.8, 0.0, 0.0]]):
        ids.append(f"dist_{i}")
        embs.append(v)
        docs.append(f"distinct doc {i}")
        metas.append({"time": f"2026-12-02 01:02:0{i}", "group": "distinct", "idx": i})
    # 4. Special vectors & metadata: non-unit, high-precision f64, list metadata, None meta, None doc
    spec = [
        ("spec_nonunit", [3.1, 4.2, 5.3, 6.4], "nonunit doc",
         {"time": "t_nu", "flag": True, "score": 2.5, "linkedEpisodes": ["e1", "e2"]}),
        ("spec_f64", [0.1234567890123456, 0.9876543210987654, -0.3333333333333333, 0.7777777777777778], "f64 doc",
         {"time": "t_f64", "drop_me": "bye", "keep_me": 7}),
        ("spec_null_meta", [0.6, 0.8, 0.0, 0.0], "doc without meta", None),
        ("spec_null_doc", [0.8, 0.6, 0.0, 0.0], None, {"time": "t_nd"}),
    ]
    for i, v, d, m in spec:
        ids.append(i); embs.append(v); docs.append(d); metas.append(m)
    # 5. rag.py knowledge chunks (10) + zero-vector hash sentinels (2) -> 29 rows (> sync_threshold=20!)
    for i in range(10):
        ids.append(f"guide.md_chunk_{i}")
        embs.append([0.1 * (i + 1), 0.2 * ((i % 4) + 1), 0.3, 0.4])
        docs.append(f"chunk {i}")
        metas.append({"source": "guide.md", "breadcrumb": f"guide.md > S{i}", "type": "chunk", "time": "knowledge_prior"})
    for j in range(2):
        ids.append(f"hash_guide{j}.md")
        embs.append([0.0, 0.0, 0.0, 0.0])
        docs.append(f"hash sentinel for guide{j}.md")
        metas.append({"type": "hash", "hash": f"h{j}", "source": f"guide{j}.md"})

    col.upsert(ids=ids, embeddings=embs, documents=docs, metadatas=metas)
    # Non-trivial seq_id history: delete one row, add tail row
    col.delete(ids=["guide.md_chunk_9"])
    col.add(ids=["src_tail"], embeddings=[[0.2, 0.9, 0.1, 0.0]], documents=["src tail"], metadatas=[{"time": "t_tail"}])

    conn = sqlite3.connect(src_dir / "chroma.sqlite3")
    emb_rows = conn.execute("SELECT count(*) FROM embeddings").fetchone()[0]
    queue_rows = conn.execute("SELECT count(*) FROM embeddings_queue").fetchone()[0]
    conn.close()
    print(json.dumps({
        "chromadb_version": chromadb.__version__,
        "flushed_evidence": {"embeddings_rows": emb_rows, "embeddings_queue_rows": queue_rows},
        "export": export_full(col),
        "queries": query_probe(col),
    }))

elif action == "memory_portability_audit":
    sys.path.insert(0, req["mp_dir"])
    from memory_portability import MemoryTransfer
    from memory_portability.storage import MemoryStore

    os.environ["OMEGA_VERSION"] = "test-v1"
    work = Path(req["work_dir"])
    src_chroma = work / "mp_src_chroma"
    shutil.copytree(req["src_dir"], src_chroma)
    src_mem = work / "mp_src_mem"
    src_mem.mkdir()
    (src_mem / "history.metta").write_text('("2026-12-02 01:00:00" "seed")\n', encoding="utf-8")
    transfer_dir = work / "transfer"

    store_src = MemoryStore(
        memory_dir=src_mem,
        chroma_path=src_chroma,
        collection_name="memories",
        embedding_profile={"provider": "Local", "model": "test-model", "vector_dimension": 4},
    )
    t_src = MemoryTransfer(transfer_dir=transfer_dir, store=store_src)
    total_before = int(store_src.collection().count())

    # 1. With spec_null_doc present, memory_portability export fails ArchiveValidationError!
    null_doc_error = None
    try:
        t_src.export(component="ltm", include_embeddings=True, filename="with_null_doc.tar.gz")
    except Exception as exc:
        null_doc_error = f"{type(exc).__name__}: {exc}"

    # Remove spec_null_doc so we can inspect remaining incompatibilities on export/import
    store_src.collection().delete(ids=["spec_null_doc"])
    total_without_null_doc = int(store_src.collection().count())
    exp = t_src.export(component="both", include_embeddings=True, filename="populated.tar.gz")

    dst_chroma = work / "mp_dst_chroma"
    dst_mem = work / "mp_dst_mem"
    dst_mem.mkdir()
    store_dst = MemoryStore(
        memory_dir=dst_mem,
        chroma_path=dst_chroma,
        collection_name="memories",
        embedding_profile={"provider": "Local", "model": "test-model", "vector_dimension": 4},
    )
    t_dst = MemoryTransfer(transfer_dir=transfer_dir, store=store_dst)
    imp = t_dst.import_archive("populated.tar.gz", mode="overwrite")
    dst_col = store_dst.collection()
    null_meta_after = dst_col.get(ids=["spec_null_meta"], include=["metadatas"])["metadatas"][0]
    linked_after = dst_col.get(ids=["spec_nonunit"], include=["metadatas"])["metadatas"][0].get("linkedEpisodes")

    print(json.dumps({
        "source_count_with_null_doc": total_before,
        "null_doc_export_error": null_doc_error,
        "source_count_without_null_doc": total_without_null_doc,
        "exported_user_record_count": exp["record_count"],
        "dropped_non_user_records": total_without_null_doc - exp["record_count"],
        "imported_count": int(dst_col.count()),
        "source_space": store_src.collection().configuration_json["hnsw"]["space"],
        "imported_space": dst_col.configuration_json["hnsw"]["space"],
        "source_sync_threshold": store_src.collection().configuration_json["hnsw"]["sync_threshold"],
        "imported_sync_threshold": dst_col.configuration_json["hnsw"]["sync_threshold"],
        "imported_collection_metadata": clean(dst_col.metadata),
        "null_meta_mutated_to": clean(null_meta_after),
        "linked_episodes_preserved": clean(linked_after),
    }))

elif action == "recover_fresh":
    dst_dir = Path(req["dst_dir"])
    snap = req["snapshot"]
    c = chromadb.PersistentClient(path=str(dst_dir))
    kwargs = {
        "name": snap["name"],
        "configuration": {"hnsw": {"space": snap["space"], "sync_threshold": snap["sync_threshold"]}},
        "embedding_function": None,
    }
    if snap["collection_metadata"] is not None:
        kwargs["metadata"] = snap["collection_metadata"]
    col = c.get_or_create_collection(**kwargs)
    col.upsert(
        ids=snap["ids"],
        embeddings=snap["embeddings"],
        documents=snap["documents"],
        metadatas=snap["metadatas"],
    )
    print(json.dumps({"ok": True, "count": int(col.count())}))

elif action == "inspect_reopen":
    target_dir = Path(req["target_dir"])
    c = chromadb.PersistentClient(path=str(target_dir))
    col = c.get_or_create_collection("memories", embedding_function=None)
    extra = {}
    if req.get("check_fwd_near"):
        q_near = col.query(
            query_embeddings=[[1.0 + 5e-8, 1.0, 1.0, 1.0]],
            n_results=2,
            where={"group": "fwd_near"},
            include=["distances"],
        )
        got_near = col.get(ids=["fwd_f64_a", "fwd_f64_b"], include=["embeddings"])
        emb_map = dict(zip(got_near["ids"], got_near["embeddings"]))
        extra["fwd_near_vectors_collapsed_equal"] = bool(np.array_equal(emb_map["fwd_f64_a"], emb_map["fwd_f64_b"]))
        extra["fwd_near_query"] = {"ids": clean(q_near["ids"][0]), "distances": clean(q_near["distances"][0])}
    print(json.dumps({"export": export_full(col), "queries": query_probe(col), "extra": extra}))

elif action == "recover_inplace":
    ip_dir = Path(req["inplace_dir"])
    snap = req["snapshot"]
    # 1. Test naive upsert key resurrection on a separate scratch copy first
    naive_dir = Path(req["naive_dir"])
    shutil.copytree(ip_dir, naive_dir)
    c_n = chromadb.PersistentClient(path=str(naive_dir))
    col_n = c_n.get_or_create_collection("memories", embedding_function=None)
    idx_nu = snap["ids"].index("spec_nonunit")
    col_n.upsert(
        ids=["spec_nonunit"],
        embeddings=[snap["embeddings"][idx_nu]],
        documents=[snap["documents"][idx_nu]],
        metadatas=[snap["metadatas"][idx_nu]],
    )
    naive_resurrected_flag = "flag" in (col_n.get(ids=["spec_nonunit"], include=["metadatas"])["metadatas"][0] or {})

    # 2. Full in-place reconcile with explicit metadata key tombstones
    c_ip = chromadb.PersistentClient(path=str(ip_dir))
    col_ip = c_ip.get_or_create_collection("memories", embedding_function=None)
    old_ip = col_ip.get(include=["metadatas"])
    old_meta = dict(zip(old_ip["ids"], old_ip["metadatas"]))
    obsolete = sorted(set(old_ip["ids"]) - set(snap["ids"]))
    if obsolete:
        col_ip.delete(ids=obsolete)
    col_ip.upsert(
        ids=snap["ids"],
        embeddings=snap["embeddings"],
        documents=snap["documents"],
        metadatas=snap["metadatas"],
    )
    for item_id, new_m in zip(snap["ids"], snap["metadatas"]):
        om = old_meta.get(item_id) or {}
        nm = new_m or {}
        removed = {k: None for k in om if k not in nm}
        if removed:
            col_ip.update(ids=[item_id], metadatas=[removed])
    col_ip.modify(configuration={"hnsw": {"sync_threshold": snap["sync_threshold"]}})
    if snap["collection_metadata"] is not None:
        cm = dict(snap["collection_metadata"])
        cm.pop("hnsw:space", None)
        if cm:
            col_ip.modify(metadata=cm)
    print(json.dumps({
        "naive_upsert_resurrected_deleted_key": naive_resurrected_flag,
        "export": export_full(col_ip),
        "queries": query_probe(col_ip),
    }))
else:
    raise ValueError(f"Unknown action: {action}")
"""


def run_oracle_helper(oracle_python: Path, payload: dict[str, Any]) -> dict[str, Any]:
    proc = subprocess.run(
        [str(oracle_python), "-c", ORACLE_POPULATED_HELPER],
        input=json.dumps(payload),
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError(f"Oracle helper failed ({proc.returncode}):\n{proc.stdout}\n{proc.stderr}")
    return json.loads(proc.stdout)


def vector_error_stats(expected_vecs: list[list[float]], actual_vecs: list[list[float]]) -> dict[str, Any]:
    assert len(expected_vecs) == len(actual_vecs)
    max_abs = 0.0
    max_rel = 0.0
    max_vs_f32 = 0.0
    bit_diffs = 0
    zero_exact = True
    import struct

    for ev, av in zip(expected_vecs, actual_vecs):
        assert len(ev) == len(av)
        if ev != av:
            bit_diffs += 1
        abs_d = max(abs(a - b) for a, b in zip(ev, av))
        max_abs = max(max_abs, abs_d)
        norm_e = sum(x * x for x in ev) ** 0.5
        diff_l2 = sum((a - b) ** 2 for a, b in zip(av, ev)) ** 0.5
        if norm_e == 0.0:
            if any(a != 0.0 for a in av):
                zero_exact = False
        else:
            max_rel = max(max_rel, diff_l2 / norm_e)
        # Compare actual against pure float32 truncation of expected
        f32_ev = [struct.unpack("<f", struct.pack("<f", x))[0] for x in ev]
        f32_diff_l2 = sum((a - b) ** 2 for a, b in zip(av, f32_ev)) ** 0.5
        max_vs_f32 = max(max_vs_f32, f32_diff_l2)
    return {
        "total_vectors": len(expected_vecs),
        "exact_bit_diffs": bit_diffs,
        "max_abs_diff": max_abs,
        "max_rel_l2_err": max_rel,
        "max_diff_vs_pure_f32": max_vs_f32,
        "zero_vectors_exact": zero_exact,
    }


def forward_migrate_to_native(cetta_bin: Path, native_dir: Path, src_export: dict[str, Any]) -> dict[str, Any]:
    col_meta = src_export["collection_metadata"]
    create_meta = dict(col_meta or {})
    create_meta["hnsw:space"] = src_export["space"]
    create_meta["hnsw:sync_threshold"] = src_export["sync_threshold"]

    ops: list[dict[str, Any]] = [
        {"tag": "open", "op": "open"},
        {"tag": "create", "op": "get_or_create", "name": src_export["name"], "metadata": create_meta},
    ]
    if col_meta is not None and "hnsw:space" not in col_meta:
        ops.append({"tag": "restore_col_meta", "op": "modify", "metadata": col_meta})
    ops.append({
        "tag": "load",
        "op": "upsert",
        "ids": src_export["ids"],
        "embeddings": src_export["embeddings"],
        "documents": src_export["documents"],
        "metadatas": src_export["metadatas"],
    })
    res = tcr.run_cetta_session(cetta_bin, native_dir, ops)
    assert all(r["ok"] for r in res), [r for r in res if not r["ok"]]

    # Verify in a SEPARATE fresh CeTTa process (reopen!)
    reopen_ops: list[dict[str, Any]] = [
        {"tag": "open", "op": "open"},
        {"tag": "col", "op": "get_or_create", "name": src_export["name"]},
        {"tag": "cfg", "op": "config"},
        {"tag": "meta", "op": "metadata"},
        {"tag": "cnt", "op": "count"},
        {"tag": "all", "op": "get", "include": ["documents", "metadatas", "embeddings"]},
        {"tag": "q_dup2", "op": "query", "query_embeddings": [[1.0, 0.0, 0.0, 0.0]], "n_results": 2, "where": {"group": "dup"}, "include": ["distances"]},
        {"tag": "q_dup6", "op": "query", "query_embeddings": [[1.0, 0.0, 0.0, 0.0]], "n_results": 6, "include": ["distances"]},
        {"tag": "q_ortho3", "op": "query", "query_embeddings": [[1.0, 0.0, 0.0, 0.0]], "n_results": 3, "where": {"group": "ortho"}, "include": ["distances"]},
        {"tag": "q_ortho6", "op": "query", "query_embeddings": [[1.0, 0.0, 0.0, 0.0]], "n_results": 6, "where": {"group": "ortho"}, "include": ["distances"]},
        {"tag": "q_distinct", "op": "query", "query_embeddings": [[0.9, 0.1, 0.0, 0.0]], "n_results": 3, "where": {"group": "distinct"}, "include": ["distances"]},
    ]
    for off in range(0, src_export["count"] + 5, 5):
        reopen_ops.append({"tag": f"page_{off}", "op": "get", "limit": 5, "offset": off, "include": []})
    res2 = tcr.run_cetta_session(cetta_bin, native_dir, reopen_ops)
    assert all(r["ok"] for r in res2), [r for r in res2 if not r["ok"]]
    m = {r["tag"]: r["value"] for r in res2}
    pages5 = [m[f"page_{off}"]["ids"] for off in range(0, src_export["count"] + 5, 5)]
    return {
        "name": src_export["name"],
        "count": m["cnt"],
        "space": m["cfg"]["space"],
        "sync_threshold": m["cfg"]["sync_threshold"],
        "collection_metadata": m["meta"],
        "ids": m["all"]["ids"],
        "documents": m["all"]["documents"],
        "metadatas": m["all"]["metadatas"],
        "embeddings": m["all"]["embeddings"],
        "queries": {
            "q_dup2": {"ids": m["q_dup2"]["ids"][0], "distances": m["q_dup2"]["distances"][0]},
            "q_dup6": {"ids": m["q_dup6"]["ids"][0], "distances": m["q_dup6"]["distances"][0]},
            "q_ortho3": {"ids": m["q_ortho3"]["ids"][0], "distances": m["q_ortho3"]["distances"][0]},
            "q_ortho6": {"ids": m["q_ortho6"]["ids"][0], "distances": m["q_ortho6"]["distances"][0]},
            "q_distinct": {"ids": m["q_distinct"]["ids"][0], "distances": m["q_distinct"]["distances"][0]},
            "pages5": pages5,
        },
    }


def apply_forward_writes_on_native(cetta_bin: Path, native_dir: Path) -> dict[str, Any]:
    fwd_ops = [
        {"tag": "open", "op": "open"},
        {"tag": "col", "op": "get_or_create", "name": "memories"},
        {"tag": "mod_st", "op": "modify", "sync_threshold": 24},
        {
            "tag": "upd_inplace",
            "op": "upsert",
            "ids": ["spec_nonunit"],
            "embeddings": [[6.0, 8.0, 0.0, 0.0]],
            "documents": ["nonunit updated"],
            "metadatas": [{"flag": None, "rev": 2}],
        },
        {
            "tag": "upd_meta",
            "op": "update",
            "ids": ["spec_f64"],
            "metadatas": [{"drop_me": None, "linkedEpisodes": ["fwd-ep-1"]}],
        },
        {"tag": "del_rows", "op": "delete", "ids": ["guide.md_chunk_3", "dup_2"]},
        {
            "tag": "reinsert_dup2",
            "op": "add",
            "ids": ["dup_2"],
            "embeddings": [[1.0, 0.0, 0.0, 0.0]],
            "documents": ["dup_2 reinserted at tail"],
            "metadatas": [{"time": "2026-12-02 02:00:00", "group": "dup", "rank": 99}],
        },
        {
            "tag": "add_fwd",
            "op": "add",
            "ids": ["fwd_f64_a", "fwd_f64_b", "fwd_null_doc", "fwd_null_meta", "hash_fwd.md"],
            "embeddings": [
                [1.0, 1.0, 1.0, 1.0],
                [1.0 + 5e-8, 1.0, 1.0, 1.0],
                [0.3, 0.7, 0.1, 0.2],
                [0.4, 0.6, 0.2, 0.1],
                [0.0, 0.0, 0.0, 0.0],
            ],
            "documents": ["fwd f64 a", "fwd f64 b", None, "fwd doc no meta", "hash sentinel for fwd.md"],
            "metadatas": [
                {"time": "t_fa", "group": "fwd_near"},
                {"time": "t_fb", "group": "fwd_near"},
                {"time": "t_fnd"},
                None,
                {"type": "hash", "hash": "ff00", "source": "fwd.md"},
            ],
        },
    ]
    res = tcr.run_cetta_session(cetta_bin, native_dir, fwd_ops)
    assert all(r["ok"] for r in res), [r for r in res if not r["ok"]]

    # Snapshot from a fresh reopen process
    snap_ops: list[dict[str, Any]] = [
        {"tag": "open", "op": "open"},
        {"tag": "col", "op": "get_or_create", "name": "memories"},
        {"tag": "cfg", "op": "config"},
        {"tag": "meta", "op": "metadata"},
        {"tag": "cnt", "op": "count"},
        {"tag": "all", "op": "get", "include": ["documents", "metadatas", "embeddings"]},
        {"tag": "q_dup2", "op": "query", "query_embeddings": [[1.0, 0.0, 0.0, 0.0]], "n_results": 2, "where": {"group": "dup"}, "include": ["distances"]},
        {"tag": "q_ortho3", "op": "query", "query_embeddings": [[1.0, 0.0, 0.0, 0.0]], "n_results": 3, "where": {"group": "ortho"}, "include": ["distances"]},
        {"tag": "q_distinct", "op": "query", "query_embeddings": [[0.9, 0.1, 0.0, 0.0]], "n_results": 3, "where": {"group": "distinct"}, "include": ["distances"]},
        {
            "tag": "q_fwd_near",
            "op": "query",
            "query_embeddings": [[1.0 + 5e-8, 1.0, 1.0, 1.0]],
            "n_results": 2,
            "where": {"group": "fwd_near"},
            "include": ["distances"],
        },
    ]
    res2 = tcr.run_cetta_session(cetta_bin, native_dir, snap_ops)
    assert all(r["ok"] for r in res2), [r for r in res2 if not r["ok"]]
    m = {r["tag"]: r["value"] for r in res2}
    count = m["cnt"]
    page_ops = [{"tag": "open", "op": "open"}, {"tag": "col", "op": "get_or_create", "name": "memories"}] + [
        {"tag": f"p_{off}", "op": "get", "limit": 5, "offset": off, "include": []}
        for off in range(0, count + 5, 5)
    ]
    pres = {r["tag"]: r["value"] for r in tcr.run_cetta_session(cetta_bin, native_dir, page_ops)}
    pages5 = [pres[f"p_{off}"]["ids"] for off in range(0, count + 5, 5)]
    return {
        "name": "memories",
        "count": count,
        "space": m["cfg"]["space"],
        "sync_threshold": m["cfg"]["sync_threshold"],
        "collection_metadata": m["meta"],
        "ids": m["all"]["ids"],
        "documents": m["all"]["documents"],
        "metadatas": m["all"]["metadatas"],
        "embeddings": m["all"]["embeddings"],
        "queries": {
            "q_dup2": {"ids": m["q_dup2"]["ids"][0], "distances": m["q_dup2"]["distances"][0]},
            "q_ortho3": {"ids": m["q_ortho3"]["ids"][0], "distances": m["q_ortho3"]["distances"][0]},
            "q_distinct": {"ids": m["q_distinct"]["ids"][0], "distances": m["q_distinct"]["distances"][0]},
            "q_fwd_near": {"ids": m["q_fwd_near"]["ids"][0], "distances": m["q_fwd_near"]["distances"][0]},
            "pages5": pages5,
        },
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cetta", type=Path, required=True)
    parser.add_argument("--oracle-python", type=Path, required=True)
    parser.add_argument("--reference-chroma-db", type=Path, required=True)
    parser.add_argument("--memory-portability-dir", type=Path, required=True)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()

    with tempfile.TemporaryDirectory(prefix="chroma-populated-mig-") as td:
        tmp = Path(td)
        per_space: dict[str, Any] = {}
        mp_audit: dict[str, Any] = {}

        for space, seed_ref in [("cosine", str(args.reference_chroma_db)), ("l2", None), ("ip", None)]:
            src_dir = tmp / f"src_{space}"
            built = run_oracle_helper(
                args.oracle_python,
                {"action": "build_source", "src_dir": str(src_dir), "space": space, "seed_from_ref": seed_ref},
            )
            src_exp = built["export"]
            src_q = built["queries"]
            assert built["flushed_evidence"]["embeddings_rows"] > built["flushed_evidence"]["embeddings_queue_rows"]

            # Run memory_portability audit on the cosine copy seeded from reference-boot/chroma_db
            if space == "cosine":
                mp_work = tmp / "mp_audit"
                mp_work.mkdir()
                mp_audit = run_oracle_helper(
                    args.oracle_python,
                    {
                        "action": "memory_portability_audit",
                        "mp_dir": str(args.memory_portability_dir),
                        "src_dir": str(src_dir),
                        "work_dir": str(mp_work),
                    },
                )
                assert mp_audit["null_doc_export_error"] is not None
                assert mp_audit["dropped_non_user_records"] == 11  # 9 chunks + 2 hash sentinels
                assert mp_audit["source_space"] == "cosine" and mp_audit["imported_space"] == "l2"
                assert mp_audit["source_sync_threshold"] == 20 and mp_audit["imported_sync_threshold"] == 1000
                assert mp_audit["imported_collection_metadata"] is None
                assert mp_audit["null_meta_mutated_to"] == {"record_kind": "user_memory"}

            # 1. Forward migration: populated Chroma -> native CeTTa SQLite (verified after reopen)
            native_dir = tmp / f"native_{space}"
            nat_after_mig = forward_migrate_to_native(args.cetta, native_dir, src_exp)
            fwd_vec_stats = vector_error_stats(src_exp["embeddings"], nat_after_mig["embeddings"])

            assert nat_after_mig["count"] == src_exp["count"]
            assert nat_after_mig["space"] == src_exp["space"]
            assert nat_after_mig["sync_threshold"] == src_exp["sync_threshold"]
            assert nat_after_mig["collection_metadata"] == src_exp["collection_metadata"]
            assert nat_after_mig["ids"] == src_exp["ids"]
            assert nat_after_mig["documents"] == src_exp["documents"]
            assert nat_after_mig["metadatas"] == src_exp["metadatas"]
            assert nat_after_mig["queries"]["pages5"] == src_q["pages5"]
            assert fwd_vec_stats["exact_bit_diffs"] == 0 and fwd_vec_stats["zero_vectors_exact"]
            # Non-tied top-k and full tie sets match; record partial tie cut behavior explicitly
            assert nat_after_mig["queries"]["q_distinct"]["ids"] == src_q["q_distinct"]["ids"]
            assert set(nat_after_mig["queries"]["q_ortho6"]["ids"]) == set(src_q["q_ortho6"]["ids"])
            assert set(nat_after_mig["queries"]["q_dup2"]["ids"]) <= {"dup_0", "dup_1", "dup_2", "dup_3"}
            assert set(src_q["q_dup2"]["ids"]) <= {"dup_0", "dup_1", "dup_2", "dup_3"}
            assert set(nat_after_mig["queries"]["q_ortho3"]["ids"]) <= {f"ortho_{i}" for i in range(6)}
            assert set(src_q["q_ortho3"]["ids"]) <= {f"ortho_{i}" for i in range(6)}

            # 2. Forward writes on native store
            nat_after_fwd = apply_forward_writes_on_native(args.cetta, native_dir)
            assert nat_after_fwd["queries"]["q_distinct"]["ids"] == ["dist_0", "dist_1", "dist_2"]
            # Native f64 distinguishes fwd_f64_b from fwd_f64_a (1e-9 apart)
            assert nat_after_fwd["queries"]["q_fwd_near"]["ids"][0] == "fwd_f64_b"

            # 3. Recovery R1: rebuild fresh Chroma in native seq_id order, then reopen in fresh process
            rec_fresh_dir = tmp / f"rec_fresh_{space}"
            r1_write = run_oracle_helper(
                args.oracle_python,
                {"action": "recover_fresh", "dst_dir": str(rec_fresh_dir), "snapshot": nat_after_fwd},
            )
            assert r1_write["ok"] and r1_write["count"] == nat_after_fwd["count"]

            r1_reopen = run_oracle_helper(
                args.oracle_python,
                {"action": "inspect_reopen", "target_dir": str(rec_fresh_dir), "check_fwd_near": True},
            )
            r1_exp = r1_reopen["export"]
            r1_q = r1_reopen["queries"]
            r1_vec_stats = vector_error_stats(nat_after_fwd["embeddings"], r1_exp["embeddings"])

            assert r1_exp["count"] == nat_after_fwd["count"]
            assert r1_exp["space"] == nat_after_fwd["space"]
            assert r1_exp["sync_threshold"] == nat_after_fwd["sync_threshold"]
            assert r1_exp["collection_metadata"] == nat_after_fwd["collection_metadata"]
            assert r1_exp["ids"] == nat_after_fwd["ids"]
            assert r1_exp["documents"] == nat_after_fwd["documents"]
            assert r1_exp["metadatas"] == nat_after_fwd["metadatas"]
            assert r1_q["pages5"] == nat_after_fwd["queries"]["pages5"]
            assert r1_q["q_distinct"]["ids"] == nat_after_fwd["queries"]["q_distinct"]["ids"]
            assert r1_vec_stats["zero_vectors_exact"] is True
            assert r1_vec_stats["max_rel_l2_err"] < 2e-6
            assert r1_reopen["extra"]["fwd_near_vectors_collapsed_equal"] is True
            if space == "cosine":
                assert r1_vec_stats["max_diff_vs_pure_f32"] > 0.0
            else:
                assert r1_vec_stats["max_diff_vs_pure_f32"] == 0.0

            # 4. Second roundtrip stability: Fresh Chroma R1 -> Native2
            native2_dir = tmp / f"native2_{space}"
            nat2 = forward_migrate_to_native(args.cetta, native2_dir, r1_exp)
            rt2_vec_stats = vector_error_stats(r1_exp["embeddings"], nat2["embeddings"])
            assert nat2["ids"] == r1_exp["ids"]
            assert nat2["documents"] == r1_exp["documents"]
            assert nat2["metadatas"] == r1_exp["metadatas"]
            assert rt2_vec_stats["exact_bit_diffs"] == 0

            # 5. Recovery R2 (cosine): in-place reconcile into original copied Chroma store
            inplace_summary = None
            if space == "cosine":
                ip_dir = tmp / "rec_inplace_cosine"
                shutil.copytree(src_dir, ip_dir)
                ip_res = run_oracle_helper(
                    args.oracle_python,
                    {
                        "action": "recover_inplace",
                        "inplace_dir": str(ip_dir),
                        "naive_dir": str(tmp / "rec_inplace_naive_cosine"),
                        "snapshot": nat_after_fwd,
                    },
                )
                ip_exp = ip_res["export"]
                nat_by_id = {
                    i: (d, m)
                    for i, d, m in zip(nat_after_fwd["ids"], nat_after_fwd["documents"], nat_after_fwd["metadatas"])
                }
                ip_by_id = {
                    i: (d, m)
                    for i, d, m in zip(ip_exp["ids"], ip_exp["documents"], ip_exp["metadatas"])
                }
                assert ip_res["naive_upsert_resurrected_deleted_key"] is True
                assert set(ip_exp["ids"]) == set(nat_after_fwd["ids"])
                assert nat_by_id == ip_by_id
                assert ip_exp["ids"] != nat_after_fwd["ids"]  # dup_2 stayed at old seq_id!
                inplace_summary = {
                    "naive_upsert_resurrected_deleted_key": ip_res["naive_upsert_resurrected_deleted_key"],
                    "id_set_exact": True,
                    "docs_and_metadata_by_id_exact_with_tombstones": True,
                    "insertion_order_preserved": False,
                    "dup_2_native_index": nat_after_fwd["ids"].index("dup_2"),
                    "dup_2_inplace_index": ip_exp["ids"].index("dup_2"),
                }

            per_space[space] = {
                "flushed_evidence": built["flushed_evidence"],
                "forward_migration": {
                    "ids_exact": True,
                    "documents_exact": True,
                    "metadata_and_collection_config_exact": True,
                    "insertion_order_and_pagination_exact": True,
                    "non_tied_topk_exact": True,
                    "vector_stats": fwd_vec_stats,
                    "equal_score_dup2_source": src_q["q_dup2"]["ids"],
                    "equal_score_dup2_native": nat_after_mig["queries"]["q_dup2"]["ids"],
                    "equal_score_dup2_exact_order_match": src_q["q_dup2"]["ids"] == nat_after_mig["queries"]["q_dup2"]["ids"],
                    "equal_score_ortho3_source": src_q["q_ortho3"]["ids"],
                    "equal_score_ortho3_native": nat_after_mig["queries"]["q_ortho3"]["ids"],
                    "equal_score_ortho3_exact_order_match": src_q["q_ortho3"]["ids"] == nat_after_mig["queries"]["q_ortho3"]["ids"],
                },
                "recovery_r1_fresh_chroma_reopen": {
                    "ids_exact": True,
                    "documents_exact": True,
                    "metadata_and_collection_config_exact": True,
                    "insertion_order_and_pagination_exact": True,
                    "non_tied_topk_exact": True,
                    "vector_stats": r1_vec_stats,
                    "fwd_near_5e8_collapsed_equal_in_chroma": r1_reopen["extra"]["fwd_near_vectors_collapsed_equal"],
                    "equal_score_dup2_native": nat_after_fwd["queries"]["q_dup2"]["ids"],
                    "equal_score_dup2_recovered_chroma": r1_q["q_dup2"]["ids"],
                    "equal_score_ortho3_native": nat_after_fwd["queries"]["q_ortho3"]["ids"],
                    "equal_score_ortho3_recovered_chroma": r1_q["q_ortho3"]["ids"],
                    "second_roundtrip_native_bit_exact": rt2_vec_stats["exact_bit_diffs"] == 0,
                },
                "recovery_r2_inplace_chroma": inplace_summary,
            }

    receipt = {
        "status": "passed",
        "module": "src/chroma_store_cetta.metta",
        "module_sha256": hashlib.sha256(MODULE_PATH.read_bytes()).hexdigest(),
        "cetta_sha256": hashlib.sha256(args.cetta.read_bytes()).hexdigest(),
        "memory_portability_audit": mp_audit,
        "full_record_migration_and_recovery_by_space": per_space,
        "exact_incompatibilities": {
            "memory_portability_interface": [
                "is_user_record excludes non-user rows (rag.py type='chunk' and type='hash' zero-vector sentinels); 11 of 28 non-null-doc rows dropped on synthetic populated copy.",
                "vector/collections.json omits hnsw:space, hnsw:sync_threshold, and collection.metadata; fresh import silently creates an l2/1000/metadata=None collection instead of cosine/20.",
                "validator._validate_records rejects document=None with ArchiveValidationError.",
                "storage.upsert_records mutates metadata=None into {'record_kind': 'user_memory'}.",
            ],
            "full_record_forward_migration_and_recovery": [
                "Equal-score partial top-k cuts (n_results < tie_group_size): chromadb 1.5.9 HNSW returns an HNSW-graph-dependent tie subset (and even Chroma->fresh Chroma rebuilds pick a different subset), whereas native exact scan breaks ties deterministically by seq_id. Full tie sets and non-tied top-k match 100%.",
                "Vector quantization on recovery into chromadb 1.5.9: native float64 forward writes are truncated to float32 in all spaces (l2/ip: exact float32; cosine: additional ~1 ULP HNSW normalize+rescale drift, max_rel_l2_err < 2e-6; zero vectors remain exact). Sub-float32 near-ties (5e-8 apart at magnitude 1.0, strictly ordered in native f64 across cosine/l2/ip) collapse to bit-identical vectors and equal distances on recovery into Chroma.",
                "In-place recovery into an existing Chroma store (R2): naive upsert resurrects deleted metadata keys unless explicit per-key {k: None} update tombstones are issued, and in-place reconcile cannot preserve insertion order (seq_id) after delete-and-reinsert (fresh rebuild R1 in native seq_id order preserves insertion order 100%).",
            ],
        },
    }
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(receipt, indent=2))


if __name__ == "__main__":
    main()
