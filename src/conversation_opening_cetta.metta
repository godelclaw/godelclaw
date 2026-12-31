; What stands at the beginning of a conversation stays as it was when the
; conversation began: who the agent is, how it acts, its commands, the tools it
; is offered. A provider reuses what it has read, and a model's thoughts stay
; valid, only behind the very same beginning. What has changed there since is
; told at the end, like everything else that stands
; (src/standing_facts_cetta.metta). After a fold, or with a model spoken to in
; another form, a conversation begins anew, with the texts of that day. The tools
; are today's as soon as they take something else: what a tool doesn't take, a
; model can't say, however often it is told.
!(import! &self (library fs))
!(import! &self (library json))
!(import! &self (library list))
!(import! &self (library path))
!(import! &self (library str))
!(import! &self ./src/identity_files_cetta.metta)
!(import! &self ./src/request_context.metta)
!(import! &self ./src/state_file_cetta.metta)
!(import! &self ./src/tool_turns_cetta.metta)

; The opening in use: (OpeningV1 KEY TEXT TOOLS), kept beside the health record
; for the process after this one. KEY names the conversation it opens.
!(bind! &opening (new-state none))
; Whether it is written; where that failed, it is tried again with every request.
!(bind! &opening-written (new-state True))
(= (opening:file)
   (let $health (system:getenv-or-default "METTACLAW_COGNITIVE_HEALTH_PATH" "")
     (if (== $health "") "" (path:join (path:dirname $health) "conversation-opening.json"))))
(= (opening:kept)
   (let $known (get-state &opening)
     (if (!= $known none) $known
       (let $file (opening:file)
         (if (== $file "") none
           (let $record (sf:object $file)
             (case ((sf:get $record "key" "") (sf:get $record "text" "") (sf:get $record "tools" ""))
               ; In use from here on, its tools too (opening:tools).
               ((((JsonString $key) (JsonString $text) (JsonString $tools)) (let $_ (change-state! &opening (OpeningV1 $key $text $tools)) (OpeningV1 $key $text $tools)))
                ($none none)))))))))
(= (opening:keep $key $text $tools)
   (let* (($_ (opening:write $key $text $tools)) ($_ (change-state! &opening (OpeningV1 $key $text $tools)))) (OpeningV1 $key $text $tools)))
(= (opening:write $key $text $tools)
   (let* (($file (opening:file))
          ($saved (if (== $file "") True
                    (catch (sf:replace $file (sf:python-json (JsonObject ((JsonPair "key" (JsonString $key)) (JsonPair "text" (JsonString $text)) (JsonPair "tools" (JsonString $tools))))) 384 False)))))
     (change-state! &opening-written (== $saved True))))

; A conversation is known by its first words, without what was told of the
; moment behind them.
(= (opening:key $history)
   (let $first (if (== $history ()) "" (car-atom (str:split "\n\n[now]\n" (car-atom (request:contents $history)))))
     (str:sha256 (str:join "\n" ((get-state &tools-model) $first)))))
(= (opening:in-use $history $text)
   (let* (($key (opening:key $history)) ($tools (if (tools:on?) (tools:list-text) "")) ($kept (opening:kept)))
     (case $kept
       (((OpeningV1 $opened $was $offered)
          (if (!= $opened $key) (opening:keep $key $text $tools)
            (if (opening:take-otherwise? $offered $tools) (opening:keep $key $was $tools)
              (let $_ (if (get-state &opening-written) True (opening:write $opened $was $offered)) $kept))))
        ($none (opening:keep $key $text $tools))))))
; Whether the tools of TODAY take something else than those OFFERED: another tool,
; or another argument of one. How they are described doesn't count.
(= (opening:take-otherwise? $offered $today)
   (if (or (== $offered $today) (or (== $offered "") (== $today ""))) False
     (!= (opening:undescribed (catch (json-parse $offered))) (opening:undescribed (catch (json-parse $today))))))
(= (opening:undescribed $json)
   (case $json
     (((JsonObject $pairs)
         (JsonObject (map-atom (filter-atom $pairs $pair (not (opening:description? $pair))) $pair
                       (let (JsonPair $name $value) $pair (JsonPair $name (opening:undescribed $value))))))
      ((JsonArray $items) (JsonArray (map-atom $items $item (opening:undescribed $item))))
      ($other $other))))
(= (opening:description? $pair) (case $pair (((JsonPair "description" (JsonString $text)) True) ($other False))))
(= (opening:tools)
   (case (get-state &opening) (((OpeningV1 $key $text $tools) (if (== $tools "") (tools:list-text) $tools)) ($none (tools:list-text)))))

; The size of what stands in every request besides the conversation: BASE, and the
; tools offered.
(= (opening:bytes $base) (+ (request:bytes $base) (opening:tool-bytes)))
(= (opening:tool-bytes) (if (tools:on?) (str:byte-length (opening:tools)) 0))

; What the present TEXT says otherwise than the one a conversation began with:
; every section that changed, whole, as it reads now, and the headings of those
; that are gone. So the beginning and what is told here are the present text,
; whatever was moved, repeated or left out.
(= (opening:changed $was $text)
   (if (== $was $text) ""
     (let* (($then (opening:sections $was)) ($today (opening:sections $text))
            ($changed (filter-atom $today $one (let (SectionV1 $heading $words) $one (!= (opening:under $heading $then) (opening:under $heading $today)))))
            ($gone (unique-atom (filter-atom (map-atom $then $one (let (SectionV1 $heading $words) $one $heading)) $heading (== (opening:under $heading $today) ())))))
       (str:join "\n" (append (if (== $changed ()) () (cons-atom "These parts now read, whole:" (map-atom $changed $one (opening:part $one))))
                               (if (== $gone ()) () ((str:concat "These parts are gone: " (str:join ", " $gone)))))))))
; The sections of TEXT, each under its heading; "" heads what stands before the first.
(= (opening:sections $text) (opening:cut (str:split "\n" $text) "" () ()))
(= (opening:cut $lines $heading $words $done)
   (if (== $lines ()) (list:reverse (opening:closed $heading $words $done))
     (let $line (car-atom $lines)
       (if (or (str:starts-with $line "# ") (str:starts-with $line "## ")) (opening:cut (cdr-atom $lines) $line () (opening:closed $heading $words $done))
         (opening:cut (cdr-atom $lines) $heading (cons-atom $line $words) $done)))))
(= (opening:closed $heading $words $done)
   (let $body (str:trim (str:join "\n" (list:reverse $words)))
     (if (and (== $heading "") (== $body "")) $done (cons-atom (SectionV1 $heading $body) $done))))
(= (opening:under $heading $sections)
   (map-atom (filter-atom $sections $one (let (SectionV1 $its $words) $one (== $its $heading))) $one (let (SectionV1 $its $words) $one $words)))
(= (opening:part (SectionV1 $heading $words)) (str:join "\n" ((if (== $heading "") "(before the first heading)" $heading) $words)))

; The same for the tools OFFERED since the conversation began. They stay as they
; were; what today's are like is told.
(= (opening:tools-changed $offered)
   (let $list (if (tools:on?) (tools:list-text) "")
     (if (or (== $offered $list) (or (== $offered "") (== $list ""))) ""
       (let* (($then (opening:functions $offered)) ($today (opening:functions $list)) ($names (map-atom $today $one (let (ToolV1 $name $text) $one $name)))
              ($changed (filter-atom $today $one (not (is-alpha-member $one $then))))
              ($gone (filter-atom (map-atom $then $one (let (ToolV1 $name $text) $one $name)) $name (not (is-alpha-member $name $names)))))
         (str:join "\n" (append (if (== $changed ()) () (cons-atom "These are now as follows:" (map-atom $changed $one (let (ToolV1 $name $text) $one $text))))
                                 (if (== $gone ()) () ((str:concat "These are gone: " (str:join ", " $gone))))))))))
(= (opening:functions $list)
   (case (catch (json-parse $list))
     (((JsonArray $tools) (map-atom $tools $tool
        (let* (($function (json-object-get $tool "function")) ((JsonString $name) (json-object-get $function "name")) ($text (json-stringify $function))) (ToolV1 $name $text))))
      ($none ()))))
