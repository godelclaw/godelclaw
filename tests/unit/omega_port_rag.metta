; Unit tests of the Omega port's markdown chunker (modes/omega/port/src/rag.metta).
; omega_port_rag_oracle.metta holds what upstream's rag.py answered under CPython
; 3.12: a document as repeated pieces, the chunks as their breadcrumb, length and
; the start of their SHA-256, and the warnings.
!(import! &self ../omega_port_support.metta)
!(import! &self ../../modes/omega/port/src/rag.metta)
!(import! &self omega_port_rag_oracle.metta)

(= (opr:document $pieces)
   (str:join "" (map-atom $pieces $piece (let ($text $count) $piece (opr:times (ops:text $text) $count)))))
(= (opr:times $text $count)
   (if (== $count 0) ""
     (let* (($half (py.floordiv $count 2)) ($once (opr:times $text $half)) ($twice (str:join "" ($once $once))))
       (if (== (* 2 $half) $count) $twice (str:join "" ($twice $text))))))
(= (opr:chunk (Chunk $text $breadcrumb))
   ($breadcrumb (str:char-length $text) (str:byte-slice (py.sha256-hex $text) 0 16)))
(= (opr:case (OracleChunks $number $pieces $chunks $logs))
   (let* (($_ (ops:start-capture))
          ($text (opr:document $pieces))
          ($found (rag._chunk_markdown $text "doc.md"))
          ($got (map-atom $found $chunk (opr:chunk $chunk)))
          ($seen (ops:lines)))
     (if (== ($got $seen) ((map-atom $chunks $c (let ($b $n $h) $c ((ops:text $b) $n $h))) (ops:texts $logs "")))
         ok (chunks $number $got $seen))))

!(logging.basic-config 10 "%(levelname)s %(name)s %(message)s" "%Y-%m-%d %H:%M:%S")
!(let* (($verdicts (collapse (match &self (OracleChunks $n $p $c $l) (opr:case (OracleChunks $n $p $c $l)))))
        ($_ (nt:require chunks-match-upstream (ops:all-ok $verdicts 91))))
   (println! "UNIT_OMEGA_PORT_RAG_OK"))
