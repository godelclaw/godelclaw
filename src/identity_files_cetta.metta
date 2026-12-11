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

(= (identity:roles) ("soul" "agents" "metadata"))
(= (identity:metadata-own) (system:getenv-or-default "METTACLAW_METADATA_PATH" "./memory/metadata.md"))
(= (identity:metadata-default) "identity/default-metadata.md")
(= (identity:path $role)
   (if (== $role "soul") (system:getenv-or-default "METTACLAW_PROMPT_PATH" "./memory/soul.md")
     (if (== $role "agents") (system:getenv-or-default "METTACLAW_AGENTS_PATH" "./memory/agents.md")
       (let $own (identity:metadata-own)
         (if (identity:file? $own) $own (identity:metadata-default))))))
; The paths a role's authority covers: for metadata also the operator's
; override, which would otherwise replace the release's formats.
(= (identity:guarded-paths $role)
   (if (== $role "metadata") ((identity:metadata-own) (identity:metadata-default)) ((identity:path $role))))

(= (identity:authority-default $role) (if (== $role "agents") "invited" "read-only"))
(= (identity:authority-env $role)
   (if (== $role "soul") "METTACLAW_SOUL_AUTHORITY"
     (if (== $role "agents") "METTACLAW_AGENTS_AUTHORITY" "METTACLAW_METADATA_AUTHORITY")))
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

; metadata.md: each "## " heading opens a section whose non-blank lines join
; into one paragraph; text before the first heading is for people. A section
; is shown in file order, and "Goal intent" only while the agent has roots.
(= (identity:sections $text) (identity:section-lines (str:split "\n" $text) None () ()))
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
         (if (and (== $name "Goal intent") (not $roots)) $rest
           (str:concat (str:concat " " $body) $rest))))))
(= (identity:metadata-text $roots)
   (identity:render (identity:sections (identity:text (identity:path "metadata"))) $roots))

; The authored part of the system prompt: the soul, agents.md when it says
; anything, then each file's authority for the agent.
(= (identity:prompt $soul)
   (let* (($agents (identity:text (identity:path "agents")))
          ($parts (if (identity:blank? $agents) ((str:trim $soul)) ((str:trim $soul) (str:trim $agents)))))
     (str:join "\n\n" (list:append $parts ((identity:authority-line))))))
(= (identity:authority-line)
   (str:concat "IDENTITY_FILES: "
     (str:join " " (map-atom (identity:roles) $role (identity:authority-sentence $role)))))
(= (identity:authority-sentence $role)
   (let $mode (identity:authority $role)
     (str:join "" ((identity:path $role) " (" $role "): "
       (if (== $mode "invited") "yours to evolve; each change is recorded with the lines it changed."
         (if (== $mode "allowed") "you may edit it; each change is recorded with the lines it changed."
           "read-only for you; propose changes to your operator."))))))

; The file tools ask before writing: "" when the agent may write the path,
; otherwise why not.
(= (identity:absolute $path)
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
           (str:join "" ("write refused: " $path " is your " $role " file, read-only for you; propose the change to your operator"))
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
