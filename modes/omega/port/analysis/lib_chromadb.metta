; Port status of petta_lib_chromadb, which upstream fetches: the functions Omega's
; memory calls (modes/omega/port/src/lib_chromadb.metta).

(PortArity "lib_chromadb" "remember" 3)
(PortArity "lib_chromadb" "query" 2)
(OmegaPoint "lib_chromadb" "query" nearest-first
  "Every memory, knowledge chunks and remembered texts alike, nearest first by the angle between embeddings: the order Chroma's squared distance gives unit vectors.  Upstream's hash records are no memories here."
  (Test "tests/unit/omega_port_memory.metta" knowledge-index-matches-upstream))
(PortStatus "lib_chromadb" "remember" (Ported "lib_chromadb.remember"))
(PortStatus "lib_chromadb" "query" (Ported "lib_chromadb.query"))
