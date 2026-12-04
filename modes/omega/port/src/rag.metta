; Port of upstream Omega's src/rag.py (88c84bee21): the markdown files of
; knowledge-priors, cut into chunks that carry their heading path and indexed into
; the agent's durable memory, which remember and query use.  The host's memory
; (sm:open and (library memory_groups)) takes the place of upstream's Chroma
; collection: one file's chunks and its hash are replaced together, or not at all.
; A chunk is (Chunk text breadcrumb).
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library proc))
!(import! &self (library system))
!(import! &self py.metta)
!(import! &self logging.metta)
!(import! &self config.metta)
!(import! &self embedding_models.metta)
!(import! &self host.metta)

(= (rag.log $level $message) (let $_ (logging.emit "rag" $level $message) None))
(= (rag.MIN_CHUNK_CHARS) 100)
(= (rag.MAX_CHUNK_CHARS) 6000)

; ---------------------------------------------------------------- cutting
; A text over the limit, cut at the last space or newline before it, or at the
; limit itself where there is none.
(= (rag._cut_to_limit $text $breadcrumb) (rag.cut (py.strip $text) $breadcrumb))
(= (rag.cut $text $breadcrumb)
   (if (<= (str:char-length $text) (rag.MAX_CHUNK_CHARS)) (if (== $text "") () ((Chunk $text $breadcrumb)))
     (let* (($window (str:char-slice $text 0 (rag.MAX_CHUNK_CHARS)))
            ($newline (str:rfind-index "\n" $window)) ($space (str:rfind-index " " $window))
            ($last (if (> $newline $space) $newline $space))
            ($cut (if (<= $last 0) (rag.MAX_CHUNK_CHARS) $last))
            ($head (py.strip (str:char-slice $text 0 $cut)))
            ($rest (rag.cut (py.strip (str:char-slice $text $cut (str:char-length $text))) $breadcrumb)))
       (if (== $head "") $rest (cons-atom (Chunk $head $breadcrumb) $rest)))))

; ---------------------------------------------------------------- headings
; ^(#{1,4})[ \t]+(.+)$ on one line: (Heading level text), or None.
(= (rag.heading $line)
   (let* (($level (rag.level $line)) ($rest (str:char-slice $line $level (str:char-length $line))))
     (if (or (== $level 0) (< (str:char-length $rest) 2)) None
       (if (or (str:starts-with $rest " ") (str:starts-with $rest "\t")) (Heading $level (py.strip $rest)) None))))
(= (rag.level $line)
   (if (str:starts-with $line "#####") 0
     (if (str:starts-with $line "####") 4
       (if (str:starts-with $line "###") 3
         (if (str:starts-with $line "##") 2 (if (str:starts-with $line "#") 1 0))))))

; The sections of a text in order, each (Section text breadcrumb heading): what
; comes before the first heading belongs to the file alone, and only if it is not
; empty.  The breadcrumb is the file and the headings over the section.
; None when there is no heading.
(= (rag._sections_from_headings $text $filename)
   (let $end (foldl-atom (str:split "\n" $text) (Scan () () None ()) $scan $line (rag.scan-line $filename $scan $line))
     (let (Scan $done $body $open $path) $end
       (if (== $open None) None (list:reverse (rag.close $filename $done $body $open))))))
(= (rag.scan-line $filename (Scan $done $body $open $path) $line)
   (let $heading (rag.heading $line)
     (if (== $heading None) (Scan $done (cons-atom $line $body) $open $path)
       (let* (((Heading $level $text) $heading)
              ($above (filter-atom $path $entry (< (car-atom $entry) $level)))
              ($next (list:append $above (($level $text)))))
         (Scan (rag.close $filename $done $body $open) ()
               (Open (str:join " > " (cons-atom $filename (map-atom $next $entry (car-atom (cdr-atom $entry))))) $text)
               $next)))))
; The section now ending, before those already done: newest first.
(= (rag.close $filename $done $body $open)
   (let $text (py.strip (str:join "\n" (list:reverse $body)))
     (if (== $open None) (if (== $text "") $done (cons-atom (Section $text $filename "") $done))
       (let (Open $breadcrumb $heading) $open (cons-atom (Section $text $breadcrumb $heading) $done)))))

; Every section but the table of contents; one under the limit joins the next.
; An empty heading's breadcrumb stays for the section it joins.
(= (rag.merge $sections $filename)
   (rag.merge-from (filter-atom $sections $section (rag.kept $section)) $filename "" ""))
(= (rag.kept (Section $text $breadcrumb $heading))
   (== (str:find-index "table of contents" (str:python-lower $heading)) -1))
(= (rag.merge-from $sections $filename $carry $carry-crumb)
   (if (== $sections ()) ()
     (let* (((Section $text $breadcrumb $heading) (car-atom $sections))
            ($combined (if (== $carry "") $text (py.strip (str:join "\n\n" ($carry $text)))))
            ($crumb (if (or (== $carry-crumb $filename) (== $carry-crumb "")) $breadcrumb $carry-crumb))
            ($more (cdr-atom $sections)))
       (if (and (< (str:char-length $combined) (rag.MIN_CHUNK_CHARS)) (!= $more ()))
           (rag.merge-from $more $filename $combined $crumb)
           (cons-atom (Chunk $combined $crumb) (rag.merge-from $more $filename "" ""))))))

; ---------------------------------------------------------------- chunks
(= (rag._chunk_markdown $text $filename)
   (let* (($sections (rag._sections_from_headings $text $filename))
          ($merged (if (== $sections None)
                       (let $_ (rag.log 30 (str:concat $filename ": no headings, chunking on paragraphs"))
                         ((Chunk (py.strip $text) $filename)))
                       (rag.merge $sections $filename)))
          ($cut (rag.fit $merged))
          ((Cut $chunks $hard) $cut)
          ($_ (if (== $hard 0) ()
                (rag.log 30 (str:join "" ($filename ": " (py.str $hard) " chunk(s) cut to MAX_CHUNK_CHARS"))))))
     $chunks))
; Chunks over the limit are split at paragraphs, and a paragraph over it is cut;
; with the chunks, how many such cuts there were.
(= (rag.fit $merged)
   (if (== $merged ()) (Cut () 0)
     (let* (($chunk (car-atom $merged)) ((Chunk $text $breadcrumb) $chunk)
            ((Cut $here $hard) (if (<= (str:char-length $text) (rag.MAX_CHUNK_CHARS)) (Cut ($chunk) 0)
                                 (rag.paragraphs (rag.split-paragraphs $text) $breadcrumb "")))
            ((Cut $rest $more) (rag.fit (cdr-atom $merged))))
       (Cut (list:append $here $rest) (+ $hard $more)))))
(= (rag.split-paragraphs $text) (str:split "\n\n" $text))
(= (rag.paragraphs $paragraphs $breadcrumb $chunk)
   (if (== $paragraphs ())
       (if (== (py.strip $chunk) "") (Cut () 0) (rag.pieces $chunk $breadcrumb))
       (let* (($paragraph (car-atom $paragraphs)) ($more (cdr-atom $paragraphs)))
         (if (and (!= $chunk "") (> (+ 2 (+ (str:char-length $chunk) (str:char-length $paragraph))) (rag.MAX_CHUNK_CHARS)))
             (let* (((Cut $here $hard) (rag.pieces $chunk $breadcrumb))
                    ((Cut $rest $others) (rag.paragraphs $more $breadcrumb $paragraph)))
               (Cut (list:append $here $rest) (+ $hard $others)))
             (rag.paragraphs $more $breadcrumb (py.strip (str:join "\n\n" ($chunk $paragraph))))))))
(= (rag.pieces $chunk $breadcrumb)
   (let $pieces (rag._cut_to_limit $chunk $breadcrumb) (Cut $pieces (- (size-atom $pieces) 1))))

; ---------------------------------------------------------------- indexing
; The memory embeds the texts itself (embedding_models.metta).
(= (rag.cloud_embed $text) (embedding_models.embed $text))

; Index the knowledge directory, or have a process of its own do it when the
; configuration asks: the memory's groups take writes from both at once.
(= (rag.init_knowledge $selection)
   (if (rag.worker-alive? (get-state &rag-worker)) "Knowledge indexing already running"
     (if (rag.true? (config.config_get_by_key "knowledgeIndexingBackground" False)) (rag.start-background $selection)
       (rag._index_knowledge $selection))))
; _knowledge_worker: the process that indexes, or None.
!(bind! &rag-worker (new-state None))
(= (rag.worker-alive? $worker)
   (if (== $worker None) False (== (proc:poll $worker) proc:pending)))
(= (rag.start-background $selection)
   (let* (($program (path:join (omega.root) "port/knowledge.metta"))
          ($command ((system:executable) "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk" "--quiet"
                     $program (py.str $selection)))
          ($worker (proc:spawn (list:append $command (get-state &config-command-line))
                               ((env inherit) (lifetime owner) (stdout inherit) (stderr inherit)))))
     (case $worker
       (((NativeHandle $kind $number) (let $_ (change-state! &rag-worker $worker) "Knowledge indexing started in background"))
        ($failed (let* (($text (str:concat "Knowledge init failed: " (repr $failed))) ($_ (rag.log 40 $text))) $text))))))
(= (rag.true? $value)
   (if (== (py.type-name $value) "bool") $value
     (if (== (py.type-name $value) "str") (== (str:python-lower (py.strip $value)) "true") False)))
(= (rag._index_knowledge $selection)
   (let* (($_ (rag.log 20 (str:concat "Embedding type selected is " (py.str $selection))))
          ($answer (rag.index-directory (path:join (omega.root) "knowledge-priors"))))
     (if (py.raised? $answer)
         (let* (($text (str:concat "Knowledge init failed: " (py.exc-text $answer))) ($_ (logging.exception "rag" $text $answer))) $text)
         $answer)))
(= (rag.index-directory $directory)
   (if (not (py.os-path-isdir $directory))
       (str:join "" ("Knowledge dir not found: " $directory ", bypassing knowledge load..."))
       (let $found (fs:glob (path:join $directory "*.md") False False "" surrogatepass)
         (case $found
           (((fs:glob-matches $paths)
             (if (== $paths ())
                 "No markdown .md files found in directory knowledge-priors, bypassing knowledge load..."
                 (rag.index-files (list:sort-by rag.text-before $paths) 0 0)))
            ($refused (py.raise "OSError" (repr $refused))))))))
(= (rag.text-before $a $b) (<= (str:compare $a $b) 0))
(= (rag.index-files $paths $unchanged $indexed)
   (if (== $paths ())
       (str:join "" ("Knowledge: " (py.str (+ $unchanged $indexed)) " files (" (py.str $unchanged) " unchanged, "
                     (py.str $indexed) " re-indexed)"))
       (let $outcome (rag.index-file (car-atom $paths))
         (if (py.raised? $outcome) $outcome
           (case $outcome
             ((Unchanged (rag.index-files (cdr-atom $paths) (+ $unchanged 1) $indexed))
              ((Indexed $count) (rag.index-files (cdr-atom $paths) $unchanged (+ $indexed 1)))))))))

; One file's group in the memory, named as upstream names its hash: unchanged, or
; its chunks embedded and put in place of those of the file before.
(= (rag.index-file $path)
   (let* (($name (py.basename $path)) ($store (sm:open)))
     (case $store
       (((MStore $space $profile $dimensions)
         (let $result (memory:group-refresh (sm:socket) $space (str:concat "hash_" $name) (space:request-id)
                        $profile $dimensions cosine
                        (|-> ($group) (rag.read $path))
                        str:sha256
                        (|-> ($group $text) (rag.prepare $name $profile $dimensions $text)))
           (case $result
             (((GroupUnchanged $generation)
               (let $_ (rag.log 10 (str:concat $name ": unchanged (skipped)")) Unchanged))
              ((SpaceCommitted (GroupVersion $generation $metadata $ids))
               (let $_ (rag.log 20 (str:join "" ($name ": indexed " (py.str (size-atom $ids)) " chunks")))
                 (Indexed (size-atom $ids))))
              ((RagRaised $class $message) (py.raise $class $message))
              ($failed (py.raise "RuntimeError" (str:join "" ($name ": " (repr $failed)))))))))
        ($unavailable (py.raise "RuntimeError" (repr $unavailable)))))))
(= (rag.read $path)
   (let $text (py.read-text $path)
     (if (py.raised? $text) (RagRaised (py.exc-class $text) (py.exc-text $text)) (GroupInput $text))))
; The rows of a file's chunks, each embedded as a document.
(= (rag.prepare $name $profile $dimensions $text)
   (let $rows (rag.rows $name $profile $dimensions (rag._chunk_markdown $text $name) 0)
     (if (rag.failure? $rows) $rows (GroupPrepared (("source" $name) ("type" "hash")) $rows))))
(= (rag.failure? $rows) (if (== $rows ()) False (== (car-atom $rows) RagRaised)))
(= (rag.rows $name $profile $dimensions $chunks $number)
   (if (== $chunks ()) ()
     (let* (((Chunk $text $breadcrumb) (car-atom $chunks)) ($embedded (sm:embed "document" $text $dimensions)))
       (case $embedded
         (((MemoryVector $vector)
           (let $rest (rag.rows $name $profile $dimensions (cdr-atom $chunks) (+ $number 1))
             (if (rag.failure? $rest) $rest
               (cons-atom
                 (Memory (str:join "" ($name "_chunk_" (py.str $number))) 1 $profile $vector $text
                   (("source" $name) ("breadcrumb" $breadcrumb) ("type" "chunk") ("time" "knowledge_prior")))
                 $rest))))
          ($failed (RagRaised "RuntimeError" (str:concat "Embedding request failed: " (repr $failed)))))))))
