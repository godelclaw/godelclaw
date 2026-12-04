; Unit tests of the Omega port's knowledge index and memory (modes/omega/port/src/
; rag.metta and lib_chromadb.metta) on a space service of their own.  The embedder
; is the only part replaced: a text's vector is made from its SHA-256, as in the
; oracle.  omega_port_rag_oracle.metta holds what upstream's rag.py answered,
; logged and then recalled, step by step, on Chroma 1.5.9; upstream's hash records
; are no memories, and are left out of what it recalls.
!(import! &self ../omega_port_store.metta)
!(import! &self ../../modes/omega/port/src/omega.metta)
!(import! &self ../../modes/omega/port/src/config.metta)
!(import! &self ../../modes/omega/port/src/rag.metta)
!(import! &self ../../modes/omega/port/src/lib_chromadb.metta)
!(import! &self ../../modes/omega/port/src/memory_export.metta)
!(import! &self (library tar))
!(import! &self omega_port_rag_oracle.metta)

; ---------------------------------------------------------------- the embedder
!(match &self (= (sm:embed $kind $text $dim) $body) (remove-atom &self (= (sm:embed $kind $text $dim) $body)))
(= (sm:embed $kind $text $dim)
   (if (get-state &opm-embedder-down) (MemoryUnavailable embedding down) (MemoryVector (opm:vector $text))))
!(bind! &opm-embedder-down (new-state False))
(= (opm:vector $text) (tensor:from f64 (4) (opm:numbers $text 4)))

; ---------------------------------------------------------------- the steps
(= (opm:step (OracleIndexing $changes $answer $logs $question $found))
   (let* (($root (omega.root))
          ($_ (opm:change $root $changes))
          ($_ (ops:start-capture))
          ($got (rag._index_knowledge "Local"))
          ($seen (ops:lines))
          ($rows (if (== $question "") ()
                   (map-atom (lib_chromadb.query (Embedding $question) 50) $row
                     (let ($time $text) $row ($time (str:byte-slice (py.sha256-hex $text) 0 12)))))))
     (if (== ($got $seen $rows) ((ops:subst $answer $root) (ops:texts $logs $root) $found)) ok
       (step $answer $got $seen $rows))))
(= (opm:change $root $changes)
   (if (== $changes ()) ok
     (let* ((($name $text) (car-atom $changes))
            ($directory (path:join $root "knowledge-priors"))
            ($_ (fs:make-directories $directory 493))
            ($path (path:join $directory $name))
            ($_ (if (== $text Removed) (fs:remove $path)
                  (if (== $text Undecodable) (fs:write $path (str:from-bytes (255 32 98 97 100)))
                    (fs:write $path (opr:document $text))))))
       (opm:change $root (cdr-atom $changes)))))
(= (opr:document $pieces)
   (str:join "" (map-atom $pieces $piece (let ($text $count) $piece (opr:times (ops:text $text) $count)))))
(= (opr:times $text $count)
   (if (== $count 0) ""
     (let* (($half (py.floordiv $count 2)) ($once (opr:times $text $half)) ($twice (str:join "" ($once $once))))
       (if (== (* 2 $half) $count) $twice (str:join "" ($twice $text))))))

; A re-index whose embedding fails leaves the file's old chunks, which upstream
; has deleted by then.
(= (opm:failed-reindex)
   (let* (($root (omega.root))
          ($before (lib_chromadb.query (Embedding "a") 50))
          ($_ (opm:change $root (("a.md" (("# Alpha\n\nanother text" 1))))))
          ($_ (change-state! &opm-embedder-down True))
          ($answer (rag._index_knowledge "Local"))
          ($_ (change-state! &opm-embedder-down False))
          ($after (lib_chromadb.query (Embedding "a") 50)))
     (if (== ($answer $after)
             ("Knowledge init failed: Embedding request failed: (MemoryUnavailable embedding down)" $before)) ok
       (reindex $answer $after))))
; A remembered text, once the memory has embedded it, is recalled with its time.
(= (opm:remembered)
   (let* (($id (lib_chromadb.remember "a memory of its own" (Embedding "a memory of its own") "now"))
          ((MStore $space $profile $dimensions) (sm:open))
          ($_ (sm:apply-write (car-atom (sm:pending-id $space $id)) (opm:vector "a memory of its own")))
          ((($time $text)) (lib_chromadb.query (Embedding "a memory of its own") 1)))
     (if (and (== $text "a memory of its own") (== (str:char-length $time) 19)) ok (remembered $time $text))))

; An export holds the history and the one memory, not the indexed knowledge, and leaves
; nothing else behind.  Each file in it is (name text).
(= (opm:exported)
   (let* (($transfer (path:join (nt:required-env "HOME") "transfer")) ($_ (py.global! "memory_export" _TRANSFER_DIR $transfer))
          ($memory (path:join (omega.root) "memory")) ($_ (fs:make-directories $memory 493)) ($_ (fs:write (path:join $memory "history.metta") "(\"a line\")\n"))
          ($_ (config.init_config ("memoryExportEnabled=true" (str:concat "memoryDirectory=" $memory) "logConfigPath=")))
          ($said (str:split "\n" (memory_export.handle_export_command "/memory-export both" "101")))
          ((proc:exited 0 $listed $err) (proc:run ("ls" "-A" $transfer) "." inherit 10000 0)) ($names (str:split "\n" (str:trim $listed)))
          ((tar:reader $reader) (tar:open-read (path:join $transfer (car-atom $names)) gz)) ((tar:member-list $members) (tar:members $reader))
          ($files (map-atom $members $member (opm:file $reader $member))) ($_ (tar:close $reader))
          (($history $manifest $collections $records) $files) (($name $line) $records) ($record (py.json-loads $line))
          ($stated (py.json-loads (car-atom (cdr-atom $manifest)))))
     (($said $names)
      ($history (map-atom $files $file (car-atom $file))
       (py.item $record "document") (py.item $record "embedding") (py.item $stated "record_count") (py.item $stated "components")))))
(= (opm:file $reader (tar:member $index $name $type $size $mode $mtime $link))
   (let* (((tar:stream $stream) (tar:extract-open $reader $index)) ((tar:chunk $bytes) (tar:extract-read $stream -1))) ($name $bytes)))
(= (opm:export-verdict ((($done $file $size $sha $count) ($archive)) $content))
   (if (and (== ($done $file $count) ("Memory export complete" (str:concat "File:     " $archive) "Records:  1"))
            (== $content (("history/history.metta" "(\"a line\")\n") ("history/history.metta" "manifest.json" "vector/collections.json" "vector/records.jsonl")
                          "a memory of its own" (opm:numbers "a memory of its own" 4) 1 ("history" "ltm")))) ok
       (export $done $file $size $sha $count $archive $content)))

; The program that indexes in a process of its own, staged beside the knowledge:
; it says why it cannot embed, where no embedder is configured.
(= (opm:stage)
   (let* (($port (path:join (omega.root) "port"))
          ($_ (proc:run ("cp" "-r" "modes/omega/port/src" $port) "." inherit 10000 0))
          ($host (path:join $port "host.metta"))
          ($_ (fs:write $host (str:join (str:concat (system:cwd) "/") (str:split "../../../../" (fs:read-text $host))))))
     (path:join $port "knowledge.metta")))
(= (opm:background)
   (let* (($program (opm:stage))
          ($run (proc:run ((system:executable) "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk" "--quiet"
                           $program "Local" "logConfigPath=") "." inherit 60000 0))
          ((proc:exited $code $out $err) $run)
          ($said (py.contains (str:concat $out $err) "Knowledge init failed: Embedding request failed"))
          ($_ (config.init_config ("knowledgeIndexingBackground=true")))
          ($started (rag.init_knowledge "Local"))
          ($again (rag.init_knowledge "Local"))
          ($_ (proc:await (get-state &rag-worker)))
          ($ended (rag.worker-alive? (get-state &rag-worker))))
     (if (== ($code $said $started $again $ended)
             (0 True "Knowledge indexing started in background" "Knowledge indexing already running" False)) ok
       (background $code $out $err $started $again $ended))))

!(logging.basic-config 20 "%(levelname)s %(name)s %(message)s" "%Y-%m-%d %H:%M:%S")
!(let* (($socket (opm:socket))
        ($_ (opm:serve (nt:required-env "HOME") $socket 4))
        ; the steps run in order, each on what the last one left
        ($steps (collapse (match &self (OracleIndexing $c $a $l $q $f) (OracleIndexing $c $a $l $q $f))))
        ($verdicts (map-atom $steps $step (opm:step $step)))
        ($_ (nt:require knowledge-index-matches-upstream (ops:all-ok $verdicts 10)))
        ($failed (opm:failed-reindex))
        ($_ (nt:require a-failed-embedding-keeps-the-old-chunks (ops:all-ok ($failed) 1)))
        ($remembered (opm:remembered))
        ($_ (nt:require memories-are-recalled (ops:all-ok ($remembered) 1)))
        ($exported (opm:exported))
        ($_ (nt:require the-export-is-whole (ops:all-ok ((opm:export-verdict $exported)) 1)))
        ($background (opm:background))
        ($_ (nt:require background-indexing (ops:all-ok ($background) 1)))
        ($_ (fs:remove $socket)))
   (println! "UNIT_OMEGA_PORT_MEMORY_OK"))
