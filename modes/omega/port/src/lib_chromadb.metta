; The two functions of petta_lib_chromadb that Omega's memory calls, on the host's
; durable memory.  That memory embeds the texts itself: an embedding is the text it
; stands for (rag.metta).
!(import! &self (library str))
!(import! &self (library io))
!(import! &self py.metta)
!(import! &self embedding_models.metta)
!(import! &self host.metta)

; The text is durable at once, and searchable when this returns, as upstream's is,
; unless its embedding fails: the memory then tries again later.
(= (lib_chromadb.remember $content $embedding $time)
   (case (semantic:remember (py.str $content))
     (((MemoryQueued $id $operation) (let $_ (lib_chromadb.settle $operation 3000) $id))
      ($failed (py.raise "RuntimeError" (repr $failed))))))
(= (lib_chromadb.settle $operation $left)
   (let $_ (semantic:maintain)
     (if (if (sm:live? $operation) (> $left 0) False)
         (let* (((io:pending $timer) (io:submit (timer:after 10))) ($_ (io:wait $timer 1000)))
           (lib_chromadb.settle $operation (- $left 1)))
         ok)))
; The K memories nearest to the text, nearest first, each as its time and text.
(= (lib_chromadb.query (Embedding $text) $k)
   (case (semantic:query $text $k "similarity")
     (((MemoryResults $hits $unindexed) (map-atom $hits $hit (lib_chromadb.row $hit)))
      ($failed (py.raise "RuntimeError" (repr $failed))))))
(= (lib_chromadb.row (MemoryHit $id $revision $times $distance $document))
   ((if (== $times ()) None (car-atom $times)) $document))
