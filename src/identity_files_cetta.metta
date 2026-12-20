; SPDX-License-Identifier: MIT
; The agent's instruction files and its authority over them. The soul says who
; the agent is (memory/soul.md). agents.md says how it works: the editable part
; of its system prompt (memory/agents.md). metadata.md gives the formats of the
; metadata it writes; an operator may provide memory/metadata.md, and otherwise
; the release's identity/default-metadata.md applies, so the formats follow the
; parsers that read them. Each file carries an authority for the agent:
; invited (its own to evolve), allowed (it may edit) or read-only. The agent's
; file tools refuse a read-only file, and a change to any of them, by any route,
; is recorded at the next turn with the lines it removed and added.
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library json))
!(import! &self (library system))
!(import! &self ./text_cetta.metta)
!(import! &self ./appraisal_cetta.metta)

(= (identity:note-roles)
   (filter-atom ("memory" "people") $role (!= (identity:path $role) "")))
(= (identity:roles) (list:append ("soul" "agents" "metadata") (identity:note-roles)))
(= (identity:metadata-own) (system:getenv-or-default "METTACLAW_METADATA_PATH" "./memory/metadata.md"))
(= (identity:metadata-default) "identity/default-metadata.md")
(= (identity:path $role)
   (case $role
     (("soul" (system:getenv-or-default "METTACLAW_PROMPT_PATH" "./memory/soul.md"))
      ("agents" (system:getenv-or-default "METTACLAW_AGENTS_PATH" "./memory/agents.md"))
      ("memory" (system:getenv-or-default "METTACLAW_MEMORY_NOTES_PATH" ""))
      ("people" (system:getenv-or-default "METTACLAW_PEOPLE_PATH" ""))
      ("metadata" (let $own (identity:metadata-own)
                    (if (identity:file? $own) $own (identity:metadata-default)))))))
; The paths a role's authority covers: for metadata also the operator's
; override, which would otherwise replace the release's formats.
(= (identity:guarded-paths $role)
   (if (== $role "metadata") ((identity:metadata-own) (identity:metadata-default)) ((identity:path $role))))

(= (identity:authority-default $role)
   (if (is-alpha-member $role ("agents" "memory" "people")) "invited" "read-only"))
(= (identity:authority-env $role)
   (case $role
     (("soul" "METTACLAW_SOUL_AUTHORITY")
      ("agents" "METTACLAW_AGENTS_AUTHORITY")
      ("memory" "METTACLAW_MEMORY_NOTES_AUTHORITY")
      ("people" "METTACLAW_PEOPLE_AUTHORITY")
      ("metadata" "METTACLAW_METADATA_AUTHORITY"))))
(= (identity:mode? $value)
   (if (== $value "invited") True (if (== $value "allowed") True (== $value "read-only"))))
(= (identity:authority $role)
   (let $value (str:trim (system:getenv-or-default (identity:authority-env $role) ""))
     (if (identity:mode? $value) $value (identity:authority-default $role))))

(= (identity:file? $path) (case (catch (fs:is-file $path)) ((True True) ($other False))))
(= (identity:text $path)
   (if (identity:file? $path)
     (let $text (catch (fs:read-text $path)) (if (== (get-type $text) String) $text ""))
     ""))
(= (identity:blank? $text) (== (str:trim $text) ""))

; A whole observation or a typed omission. The raw files remain available
; for editing. No note text participates in instruction or model selection.
(= (identity:note-view $text $limit)
   (let $bytes (str:byte-length $text)
     (if (identity:blank? $text) JsonNull
       (if (or (== $limit 0) (<= $bytes $limit)) (JsonString $text)
         (JsonObject ((JsonPair "omitted_bytes" (JsonNumber (repr $bytes)))))))))
(= (identity:note $path $limit)
   (case (catch (fs:read-text-result $path 0 "raw"))
     ((("missing" $_) JsonNull)
      (("ok" $raw)
        (if (== (str:utf8-error $raw) StrUtf8WellFormedV1)
          (identity:note-view (claw-text:prompt $raw) $limit)
          (JsonObject ((JsonPair "error" (JsonString "invalid UTF-8"))))))
      ($other (JsonObject ((JsonPair "error" (JsonString "unreadable"))))))))
(= (identity:notes) (identity:notes ()))
(= (identity:notes $extra)
   (let $roles (identity:note-roles)
     (if (and (== $roles ()) (== $extra ())) ""
       (let $cap (system:getenv-or-default "METTACLAW_NOTE_BYTES" "0")
         (if (or (== $cap "") (not (str:is-all-in digit $cap)))
           "Your notes cannot be shown: note_bytes is not a number."
           (let* (($limit (str:string->number $cap))
                  ($rows (map-atom $roles $role (JsonPair $role (identity:note (identity:path $role) $limit))))
                  ($present (list:append
                    (filter-atom $rows $pair (let (JsonPair $_ $value) $pair (!= $value JsonNull))) $extra)))
             (if (== $present ()) ""
               (str:join "\n\n" (map-atom $present $pair (identity:note-words $pair))))))))))
(= (identity:note-words (JsonPair $role $value))
   (let $said (identity:note-text $role $value)
     (case $role
       (("possible_inquiries" (str:join "" ("This may touch questions you hold: " $said ".")))
        ("people" (str:concat "Your notes on people (they may be out of date):\n" $said))
        ("memory" (str:concat "Your memory notes (they may be out of date):\n" $said))
        ($other (str:join "" ($other ":\n" $said)))))))
(= (identity:note-text $role $value)
   (case $value
     (((JsonString $text) $text)
      ((JsonArray $items)
        (str:join ", " (map-atom $items $item (case $item (((JsonString $name) $name) ($shown (json-stringify $shown)))))))
      ((JsonObject ((JsonPair "omitted_bytes" (JsonNumber $bytes))))
        (str:join "" ("not shown here, being " $bytes " bytes long; (read-file " (repr (identity:path $role)) ") shows them.")))
      ((JsonObject ((JsonPair "error" (JsonString $why)))) (str:join "" ("could not be read: " $why ".")))
      ($shown (json-stringify $shown)))))

; metadata.md: each "## " heading opens a section whose non-blank lines join
; into one paragraph; text before the first heading is for people. A section
; is shown in file order. Goal intent needs roots. Appraisal needs its store.
(= (identity:sections $text)
   (identity:section-lines (str:split "\n" (claw-text:prompt $text)) None () ()))
(= (identity:section-lines $lines $name $body $out)
   (if (== $lines ())
     (list:reverse (identity:close-section $name $body $out))
     (let* (($line (str:trim (car-atom $lines))) ($rest (cdr-atom $lines)))
       (if (str:starts-with $line "## ")
         (identity:section-lines $rest (str:trim (str:byte-slice $line 3 (str:byte-length $line))) ()
           (identity:close-section $name $body $out))
         (if (== $name None) (identity:section-lines $rest $name $body $out)
           (if (== $line "") (identity:section-lines $rest $name $body $out)
             (identity:section-lines $rest $name (cons-atom $line $body) $out)))))))
(= (identity:close-section $name $body $out)
   (if (== $name None) $out
     (cons-atom (IdentitySection $name (str:join " " (list:reverse $body))) $out)))
(= (identity:render $sections $roots)
   (if (== $sections ()) ""
     (let* (((IdentitySection $name $body) (car-atom $sections))
            ($rest (identity:render (cdr-atom $sections) $roots)))
       (if (== $body "") $rest
         (if (or (and (== $name "Goal intent") (not $roots))
                 (and (== $name "Appraisal") (not (appraisal:on?)))) $rest
           (str:concat (str:concat " " $body) $rest))))))
(= (identity:metadata-text $roots)
   (identity:render (identity:sections (identity:text (identity:path "metadata"))) $roots))

; Optional level-two model sections in agents.md use the exact selection
; string. An ordinary level-two heading resumes shared text. No model name
; is interpreted as a path or a regular expression.
(= (identity:practice $raw $model)
   (let $body (claw-text:prompt $raw)
     (case (str:find $body "## @model")
       (((TextNotFound $_) $body)
        ($at (str:join "\n" (identity:lines (str:split "\n" $body) $model True ())))))))
(= (identity:lines $lines $model $active $out)
   (if (== $lines ()) (list:reverse $out)
     (let* ((($line $rest) (decons-atom $lines))
            ($heading (str:trim $line)))
       (if (or (== $heading "## @model") (str:starts-with $heading "## @model "))
         (identity:lines $rest $model (== $heading (str:concat "## @model " $model)) $out)
         (let $show (or $active (str:starts-with $heading "## "))
           (identity:lines $rest $model $show (if $show (cons-atom $line $out) $out)))))))

; Only the rendered view loses comments. The change journal and file tools
; continue to use the original byte strings.
(= (identity:prompt $soul) (identity:prompt $soul ""))
(= (identity:prompt $soul $model)
   (let* (($agents (identity:practice (identity:text (identity:path "agents")) $model))
          ($core (str:trim (claw-text:prompt $soul)))
          ($parts (if (identity:blank? $agents) ($core) ($core (str:trim $agents)))))
     (str:join "\n\n" (list:append $parts ((identity:authority-line))))))
(= (identity:authority-line)
   (str:concat "# Your own files\n\n"
     (str:join "\n" (map-atom (identity:roles) $role (identity:authority-sentence $role)))))
; Who looks after this agent's setup, by name.
(= (identity:keeper)
   (let $name (str:trim (system:getenv-or-default "METTACLAW_OWNER" ""))
     (if (== $name "") "whoever set you up" $name)))
(= (identity:authority-sentence $role)
   (let $mode (identity:authority $role)
     (str:join "" ("- " (identity:path $role) " (" $role "): "
       (if (== $mode "invited") "yours to evolve; each change is recorded."
         (if (== $mode "allowed") "you may edit it; each change is recorded."
           (str:join "" ("you can read it; tell " (identity:keeper) " what you would change."))))))))

; The file tools ask before writing: "" when the agent may write the path,
; otherwise why not.
(= (identity:absolute $reference)
   (identity:canonical (system:expanduser $reference)))
(= (identity:canonical $path)
   (case (fs:try-canonical-path $path)
     (((FS:CanonicalPath $real) $real)
      ($fault (path:normalize (if (path:is-absolute $path) $path (path:join (system:getcwd) $path)))))))
(= (identity:covers? $paths $target)
   (if (== $paths ()) False
     (if (== (identity:absolute (car-atom $paths)) $target) True (identity:covers? (cdr-atom $paths) $target))))
(= (identity:refusal $path) (identity:refusal-in (identity:roles) (identity:absolute $path) $path))
(= (identity:refusal-in $roles $target $path)
   (if (== $roles ()) ""
     (let $role (car-atom $roles)
       (if (identity:covers? (identity:guarded-paths $role) $target)
         (if (== (identity:authority $role) "read-only")
           (str:join "" ("not written: " $path " is your " $role " file, which you can read but not change; tell " (identity:keeper) " what you would change"))
           "")
         (identity:refusal-in (cdr-atom $roles) $target $path)))))

; Each turn: a file whose text differs from the copy last seen is recorded in
; changes.jsonl with the lines it removed and added, and the earlier text is
; kept beside the record. A file seen for the first time only sets the
; baseline. Without a state directory nothing is observed.
(= (identity:state-dir)
   (let $health (system:getenv-or-default "METTACLAW_COGNITIVE_HEALTH_PATH" "")
     (if (== $health "") "" (path:join (path:dirname $health) "identity"))))
(= (identity:observe) (identity:observe-in (identity:state-dir)))
(= (identity:observe-in $dir)
   (if (== $dir "") ()
     (let $_ (catch (fs:make-directories $dir 504))
       (map-atom (identity:roles) $role (catch (identity:observe-role $dir $role))))))
(= (identity:has-line? $lines $line)
   (if (== $lines ()) False (if (== (car-atom $lines) $line) True (identity:has-line? (cdr-atom $lines) $line))))
(= (identity:missing $from $in) (filter-atom $from $line (not (identity:has-line? $in $line))))
(= (identity:strings $lines) (map-atom (list:take 60 $lines) $line (JsonString $line)))
(= (identity:observe-role $dir $role)
   (let* (($path (identity:path $role)) ($text (identity:text $path))
          ($seen-path (path:join $dir (str:concat $role ".seen"))))
     (if (not (identity:file? $seen-path))
       (let $_ (fs:write $seen-path $text) baseline)
       (let* (($seen (identity:text $seen-path)) ($old (str:sha256 $seen)) ($new (str:sha256 $text)))
         (if (== $old $new) unchanged
           (let* (($old-lines (str:split "\n" $seen)) ($new-lines (str:split "\n" $text))
                  ($removed (identity:missing $old-lines $new-lines))
                  ($added (identity:missing $new-lines $old-lines))
                  ($earlier (path:join $dir (str:join "" ($role "-" (str:byte-slice $old 0 12) ".txt"))))
                  ($_ (fs:write $earlier $seen))
                  ($record (json-stringify (JsonObject
                     ((JsonPair "at" (JsonNumber (repr (system:wall-time))))
                      (JsonPair "file" (JsonString $role)) (JsonPair "path" (JsonString $path))
                      (JsonPair "from" (JsonString $old)) (JsonPair "to" (JsonString $new))
                      (JsonPair "removed" (JsonArray (identity:strings $removed)))
                      (JsonPair "added" (JsonArray (identity:strings $added)))
                      (JsonPair "earlier" (JsonString $earlier))))))
                  ($_ (fs:append-text (path:join $dir "changes.jsonl") (str:concat $record "\n")))
                  ($_ (println! (IdentityChange $role $path (size-atom $added) (size-atom $removed))))
                  ($_ (fs:write $seen-path $text)))
             changed))))))
