; Process workers for CeTTa's durable activity service. Only the coordinator
; accepts continuations; this controller runs bounded captured jobs and
; records each start and each result before its next boundary. A start
; saved without a result becomes unknown on recovery: a provider call or a
; tool is never blindly run again. CWP1 results are inert data and keep
; their original identities.
!(import! &self (library cwp))
!(import! &self (library re))
!(import! &self (library proc))
!(import! &self (library host_io))
!(import! &self (library io))
!(import! &self (library list))
!(import! &self (library json))
!(import! &self (library path))
!(import! &self (library math))
!(import! &self ./state_file_cetta.metta)

;; ------------------------------------------------------------ values

!(bind! &actw-identity (new-state (re:compile "^[A-Za-z0-9_.-]{1,64}$")))
!(bind! &actw-nul (new-state (re:compile "\\x00")))
(= (actw:identity? $text) (and (== (get-type $text) String) (== (re:is-match (get-state &actw-identity) $text) True)))
(= (actw:has-nul? $text) (== (re:is-match (get-state &actw-nul) $text) True))
(= (actw:body-max) 65536)
(= (actw:member? $value $items) (if (== $items ()) False (if (== $value (car-atom $items)) True (actw:member? $value (cdr-atom $items)))))
(= (actw:take $items $n) (if (or (<= $n 0) (== $items ())) () (cons-atom (car-atom $items) (actw:take (cdr-atom $items) (- $n 1)))))
; The channel's bounded JSON text of a value, or AwTooLargeV1. JSON text
; escapes control characters, so it never holds a NUL.
(= (actw:packed $value)
   (let $text (json:stringify-python-with $value ((ensure-ascii False) (separators "," ":")))
     (if (> (str:byte-length $text) (actw:body-max)) AwTooLargeV1 $text)))
(= (actw:field $object $key $default) (sf:get $object $key $default))
(= (actw:object? $value) (case $value (((JsonObject $pairs) True) ($other False))))
(= (actw:parse $text) (let $value (json:parse-python $text) (if (actw:object? $value) $value none)))
(= (actw:refused $why) (AwRefusedV1 $why))
(= (actw:refused? $value) (case $value (((AwRefusedV1 $why) True) ($other False))))

;; ------------------------------------------------------------ private storage

; A private entry: of its kind, and without group or other permissions.
; Only this user writes into its private directories, so no other user's
; file or link can appear in them.
(= (actw:private? $path $kind)
   (case (fs:metadata-v2 $path no-follow)
     (((fs:info-v2 $found $size $identity $modified $changed (fs:permissions $mode) $blocks)
       (and (== $found $kind) (== (% $mode 64) 0)))
      ($missing False))))

;; ------------------------------------------------------------ options

; (AwOptionsV1 engine socket state journal budget model max-tokens parallel
;  intake-ms reserve-interactive retain-results ((NAME PATH) ...)) or a refusal.
(= (actw:option $argv $name $default)
   (if (== $argv ()) $default
     (if (and (== (car-atom $argv) $name) (not (== (cdr-atom $argv) ()))) (car-atom (cdr-atom $argv))
       (actw:option (cdr-atom $argv) $name $default))))
(= (actw:options-all $argv $name)
   (if (== $argv ()) ()
     (if (and (== (car-atom $argv) $name) (not (== (cdr-atom $argv) ())))
       (cons-atom (car-atom (cdr-atom $argv)) (actw:options-all (cdr-atom (cdr-atom $argv)) $name))
       (actw:options-all (cdr-atom $argv) $name))))
(= (actw:number $text $default) (if (== $text none) $default (let $value (parse $text) (if (== (get-type $value) Number) $value -1))))
(= (actw:options $arguments)
   (let* (($argv (map-atom $arguments $argument (if (== (get-type $argument) String) $argument (repr $argument))))
          ($engine (actw:option $argv "--engine" none)) ($socket (actw:option $argv "--socket" none))
          ($state (actw:option $argv "--state" none)) ($journal (actw:option $argv "--journal-dir" none))
          ($budget (actw:option $argv "--budget" none)) ($model (actw:option $argv "--model" none))
          ($maximum (actw:number (actw:option $argv "--max-tokens" none) 1024)) ($parallel (actw:number (actw:option $argv "--parallel" none) 2))
          ($intake (actw:number (actw:option $argv "--intake-ms" none) 20)) ($reserve (actw:number (actw:option $argv "--reserve-interactive" none) 1))
          ($retain (actw:number (actw:option $argv "--retain-results" none) 0))
          ($tools (actw:tools (actw:options-all $argv "--tool") ())))
     (if (actw:member? none ($engine $socket $state $journal $budget $model)) (actw:refused missing-required-option)
       (if (or (or (< $reserve 1) (>= $reserve $parallel)) (or (<= $maximum 0) (or (< $retain 0) (<= $intake 0))))
         (actw:refused invalid-worker-resource-configuration)
         (if (not (and (actw:private? $state directory) (actw:private? $journal directory))) (actw:refused private-worker-storage-required)
           (if (not (and (fs:is-file $engine) (== (fs:access $engine ("execute")) True))) (actw:refused configured-engine-is-not-executable)
             (if (actw:refused? $tools) $tools
               (AwOptionsV1 $engine $socket $state $journal $budget $model $maximum $parallel $intake $reserve $retain $tools))))))))
; Registered tools: NAME=PATH, each name once, each path an executable file.
(= (actw:tools $items $done)
   (if (== $items ()) $done
     (let* (($item (car-atom $items)) ($parts (str:split "=" $item)) ($name (car-atom $parts))
            ($path (str:join "=" (cdr-atom $parts))))
       (if (or (< (size-atom $parts) 2) (or (not (actw:identity? $name)) (not (== (actw:tool-path $done $name) none))))
         (actw:refused invalid-registered-tool)
         (if (not (and (fs:is-file $path) (== (fs:access $path ("execute")) True))) (actw:refused registered-tool-is-not-executable)
           (let* (($resolved (path:normalize $path)) ($entry ($name $resolved))) (actw:tools (cdr-atom $items) (list:append $done ($entry)))))))))
(= (actw:tool-path $tools $name)
   (let $found (filter-atom $tools $tool (== (car-atom $tool) $name)) (if (== $found ()) none (index-atom (car-atom $found) 1))))

;; ------------------------------------------------------------ the request

; A captured operation: a model request within the configured bounds, or a
; registered tool with string arguments. Anything else is refused.
(= (actw:keys $value) (case $value (((JsonObject $pairs) (map-atom $pairs $pair (case $pair (((JsonPair $key $item) $key) ($other none))))) ($other ()))))
(= (actw:same-keys? $value $wanted)
   (let $keys (actw:keys $value)
     (and (== (size-atom $keys) (size-atom $wanted)) (== (filter-atom $wanted $key (not (actw:member? $key $keys))) ()))))
(= (actw:request $body $options)
   (let $value (actw:parse $body)
     (if (== $value none) (actw:refused invalid-captured-request)
       (let* (($lane (actw:field $value "lane" "")) ($kind (actw:field $value "kind" "")))
         (if (not (or (== $lane "interactive") (== $lane "background"))) (actw:refused invalid-captured-lane)
           (if (== $kind "model") (actw:model-request $value $options)
             (if (== $kind "tool") (actw:tool-request $value $options) (actw:refused unsupported-captured-operation))))))))
(= (actw:model-request $value $options)
   (let (AwOptionsV1 $engine $socket $state $journal $budget $model $maximum $parallel $intake $reserve $retain $tools) $options
     (if (not (actw:same-keys? $value ("kind" "lane" "model" "tokens" "effort" "prompt"))) (actw:refused invalid-captured-model-request)
       (let* (($tokens (actw:field $value "tokens" JsonNull)) ($effort (actw:field $value "effort" "")) ($prompt (actw:field $value "prompt" JsonNull)))
         (if (or (not (== (actw:field $value "model" "") $model))
                 (or (not (== (get-type $tokens) Number)) (or (< $tokens 1) (> $tokens $maximum))))
           (actw:refused model-request-exceeds-native-configuration)
           (if (or (not (actw:member? $effort ("minimal" "low" "medium" "high"))) (not (== (get-type $prompt) String)))
             (actw:refused invalid-model-request-data)
             (AwModelRequestV1 $value)))))))
(= (actw:tool-request $value $options)
   (let (AwOptionsV1 $engine $socket $state $journal $budget $model $maximum $parallel $intake $reserve $retain $tools) $options
     (if (not (actw:same-keys? $value ("kind" "lane" "tool" "arguments"))) (actw:refused tool-is-not-registered)
       (let* (($name (actw:field $value "tool" "")) ($path (actw:tool-path $tools $name)) ($arguments (actw:field $value "arguments" JsonNull)))
         (if (== $path none) (actw:refused tool-is-not-registered)
           (case $arguments
             (((JsonArray $items)
               (if (== (filter-atom $items $item (not (and (== (get-type $item) String) (not (actw:has-nul? $item))))) ())
                 (AwToolRequestV1 $value $path $items) (actw:refused invalid-captured-tool-arguments)))
              ($bad (actw:refused invalid-captured-tool-arguments)))))))))
(= (actw:lane-of $body $options)
   (case (actw:request $body $options)
     (((AwModelRequestV1 $value) (actw:field $value "lane" "interactive"))
      ((AwToolRequestV1 $value $path $items) (actw:field $value "lane" "interactive"))
      ($refused "interactive"))))

;; ------------------------------------------------------------ the fingerprint

; Engine, code, tools and configuration: each launch checks it, so a captured
; job never runs under another adapter than the one that accepted it.
(= (actw:root) (system:getenv-or-default "METTACLAW_RUNTIME_ROOT" (system:getcwd)))
(= (actw:fingerprint-sources)
   ("activity_worker_cetta.metta" "activity_worker_main.metta" "activity_model_worker.metta" "native_llm.metta"
    "native_call_cetta.metta" "llm_policy_cetta.metta" "native_lifetime_cetta.metta" "provider_call_cetta.metta"
    "provider_host_cetta.metta" "state_file_cetta.metta"))
(= (actw:file-digest $path)
   (case (fs:sha256-file $path) (((fs:hashed-v1 $hex $info) $hex) ($bad "unreadable"))))
(= (actw:fingerprint $options)
   (let (AwOptionsV1 $engine $socket $state $journal $budget $model $maximum $parallel $intake $reserve $retain $tools) $options
     (let* (($source (path:join (actw:root) "src"))
            ($code (map-atom (actw:fingerprint-sources) $name (str:join " " ($name (actw:file-digest (path:join $source $name))))))
            ($engine-entry ("engine" $engine))
            ($binaries (map-atom (cons-atom $engine-entry $tools) $tool (str:join " " ((car-atom $tool) (actw:file-digest (index-atom $tool 1))))))
            ($settings (str:join " " ($model (repr $maximum) (repr $parallel) (repr $reserve))))
            ($lines (cons-atom "native-activity-worker/2" (list:append $code (list:append $binaries ($settings))))))
       (str:sha256 (str:join "\n" $lines)))))

;; ------------------------------------------------------------ the cache

; A job's record lives in its state's directory: jobs/queued/LANE, started,
; result and reported, as KEY-ID.json, where the key orders the directory
; (the job's sequence number; for reported jobs, the order they were
; reported). A transition writes the new record durably, then removes the old
; one; recovery keeps the furthest state of a job a crash left in two. One
; controller owns the cache, and keeps its index in memory. A receipt,
; receipts/ID.json, is written when retention releases a job, and from then
; on refuses its identity as the retained record did before.
(= (actw:rank $state) (case $state (("queued" 0) ("started" 1) ("result" 2) ("reported" 3) ($other -1))))
(= (actw:state-dir $cache $state $lane)
   (if (== $state "queued") (path:join (path:join (path:join $cache "jobs") "queued") $lane) (path:join (path:join $cache "jobs") $state)))
(= (actw:key-text $key)
   (let $digits (repr $key) (str:concat (str:join "" (map-atom (list:range 0 (- 12 (str:char-length $digits))) $i "0")) $digits)))
(= (actw:job-file $cache $state $lane $key $id) (path:join (actw:state-dir $cache $state $lane) (str:join "" ((actw:key-text $key) "-" $id ".json"))))
(= (actw:receipt-path $cache $id) (path:join (path:join $cache "receipts") (str:concat $id ".json")))
(= (actw:locations)
   ((ActwLocV1 "queued" "interactive") (ActwLocV1 "queued" "background") (ActwLocV1 "started" "") (ActwLocV1 "result" "") (ActwLocV1 "reported" "")))
(= (actw:make-dirs $cache)
   (let $made (fs:make-directories (path:join $cache "receipts") 448)
     (map-atom (actw:locations) $place (let (ActwLocV1 $state $lane) $place (fs:make-directories (actw:state-dir $cache $state $lane) 448)))))
; The index: (ActwAtV1 CACHE ID STATE LANE KEY), and the next key per cache.
(= (actw:at $cache $id) (let $found (collapse (match &self (ActwAtV1 $cache $id $state $lane $key) (ActwPlaceV1 $state $lane $key))) (if (== $found ()) none (car-atom $found))))
(= (actw:unindex $cache $id) (collapse (match &self (ActwAtV1 $cache $id $state $lane $key) (remove-atom &self (ActwAtV1 $cache $id $state $lane $key)))))
(= (actw:index $cache $id $state $lane $key) (let $gone (actw:unindex $cache $id) (add-atom &self (ActwAtV1 $cache $id $state $lane $key))))
(= (actw:take-key $cache)
   (let $found (collapse (match &self (ActwKeyV1 $cache $next) $next))
     (let* (($next (if (== $found ()) 1 (car-atom $found)))
            ($gone (collapse (match &self (ActwKeyV1 $cache $old) (remove-atom &self (ActwKeyV1 $cache $old)))))
            ($following (+ $next 1)) ($kept (add-atom &self (ActwKeyV1 $cache $following))))
       $next)))
(= (actw:name-key $name) (parse (car-atom (str:split "-" $name))))
(= (actw:name-id $name) (let $rest (str:join "-" (cdr-atom (str:split "-" $name))) (str:char-slice $rest 0 (- (str:char-length $rest) 5))))
(= (actw:names $dir) (if (fs:exists $dir) (filter-atom (sort-strings (fs:entries $dir)) $name (str:ends-with $name ".json")) ()))
; Opening reads the directories' names only: the index, the next key, and a
; job a crash left in two states kept at its furthest.
(= (actw:scan $cache)
   (map-atom (actw:locations) $place
     (let (ActwLocV1 $state $lane) $place
       (map-atom (actw:names (actw:state-dir $cache $state $lane)) $name
         (let* (($id (actw:name-id $name)) ($key (actw:name-key $name)) ($known (actw:at $cache $id))
                ($bumped (actw:raise-key $cache $key)))
           (case $known
             ((none (actw:index $cache $id $state $lane $key))
              ((ActwPlaceV1 $old-state $old-lane $old-key)
               (if (> (actw:rank $state) (actw:rank $old-state))
                 (let $dropped (fs:remove (actw:job-file $cache $old-state $old-lane $old-key $id)) (actw:index $cache $id $state $lane $key))
                 (fs:remove (actw:job-file $cache $state $lane $key $id)))))))))))
(= (actw:raise-key $cache $key)
   (let $found (collapse (match &self (ActwKeyV1 $cache $next) $next))
     (if (if (== $found ()) False (> (car-atom $found) $key)) True
       (let* (($gone (collapse (match &self (ActwKeyV1 $cache $old) (remove-atom &self (ActwKeyV1 $cache $old)))))
              ($following (+ $key 1)))
         (add-atom &self (ActwKeyV1 $cache $following))))))
; The owner's lock is held for the process's life; a second owner is refused.
(= (actw:open $cache $version $retained)
   (if (not (actw:private? $cache directory)) (actw:refused private-worker-storage-required)
     (let* (($made (actw:make-dirs $cache)) ($lock (fs:open-write (path:join $cache "owner.lock") ("create") 384)))
       (case $lock
         (((NativeHandle $kind $handle)
           (let $held (fs:lock $lock exclusive-nowait)
             (if (or (== $held fs:held) (sf:failed? $held)) (let $closed (fs:close $lock) (actw:refused cache-is-owned))
               (let* (($forgot (actw:forget $cache)) ($scanned (actw:scan $cache))
                      ($owner (AwCacheV1 $cache $version $retained $lock)) ($recovered (actw:recover $owner)))
                 $owner))))
          ($bad (actw:refused cache-lock-unavailable)))))))
(= (actw:forget $cache)
   (let* (($a (collapse (match &self (ActwAtV1 $cache $id $state $lane $key) (remove-atom &self (ActwAtV1 $cache $id $state $lane $key)))))
          ($k (collapse (match &self (ActwKeyV1 $cache $next) (remove-atom &self (ActwKeyV1 $cache $next))))))
     True))
(= (actw:record $cache $id)
   (case (actw:at $cache $id)
     ((none none)
      ((ActwPlaceV1 $state $lane $key)
       (let $path (actw:job-file $cache $state $lane $key $id) (if (fs:exists $path) (actw:parse (fs:read-text $path)) none))))))
(= (actw:rows-in $cache $state $lane)
   (filter-atom (map-atom (actw:names (actw:state-dir $cache $state $lane)) $name
                  (actw:parse (fs:read-text (path:join (actw:state-dir $cache $state $lane) $name))))
                $row (not (== $row none))))
(= (actw:rows $owner $state)
   (let (AwCacheV1 $cache $version $retained $lock) $owner
     (if (== $state "queued")
       (list:append (actw:rows-in $cache "queued" "interactive") (actw:rows-in $cache "queued" "background"))
       (actw:rows-in $cache $state ""))))
(= (actw:ids-in $cache $state $lane) (map-atom (actw:names (actw:state-dir $cache $state $lane)) $name (actw:name-id $name)))
(= (actw:next-queued $owner $lane)
   (let (AwCacheV1 $cache $version $retained $lock) $owner
     (let $names (actw:names (actw:state-dir $cache "queued" $lane))
       (if (== $names ()) none (actw:parse (fs:read-text (path:join (actw:state-dir $cache "queued" $lane) (car-atom $names))))))))
(= (actw:write $cache $state $lane $key $record)
   (sf:replace (actw:job-file $cache $state $lane $key (actw:field $record "id" "")) (json:stringify-python $record) 384 True))
(= (actw:apply $record $extra)
   (if (== $extra ()) $record
     (let* (($pair (car-atom $extra)) ($next (sf:put $record (car-atom $pair) (index-atom $pair 1)))) (actw:apply $next (cdr-atom $extra)))))
; A transition: the record in its new state's directory first, then the old
; one goes. A reported job takes a fresh key, so retention keeps the newest.
(= (actw:move $cache $record $state $extra)
   (let* (($id (actw:field $record "id" "")) ($lane (actw:field $record "lane" "interactive"))
          ((ActwPlaceV1 $old $old-lane $old-key) (let $at (actw:at $cache $id) (if (== $at none) (ActwPlaceV1 "" $lane 0) $at)))
          ($key (if (== $state "reported") (actw:take-key $cache) (actw:field $record "seq" 0)))
          ($now (system:wall-time))
          ($updated (actw:apply (sf:put (sf:put $record "state" $state) "updated" $now) $extra))
          ($written (actw:write $cache $state $lane $key $updated))
          ($dropped (if (and (== $old $state) (== $old-key $key)) True
                      (let $gone-path (actw:job-file $cache $old $old-lane $old-key $id) (if (fs:exists $gone-path) (fs:remove $gone-path) True))))
          ($indexed (actw:index $cache $id $state $lane $key)))
     $updated))
(= (actw:add $owner $id $body $lane)
   (let (AwCacheV1 $cache $version $retained $lock) $owner
     (if (or (not (actw:identity? $id)) (> (str:byte-length $body) (actw:body-max))) (actw:refused invalid-captured-job)
       (let $old (actw:record $cache $id)
         (if (not (== $old none))
           (if (== (actw:field $old "body" "") $body) AwKnownV1 (actw:refused conflicting-captured-job))
           (if (fs:exists (actw:receipt-path $cache $id)) (actw:refused settled-task-was-unexpectedly-reintroduced)
             (let* (($seq (actw:take-key $cache)) ($now (system:wall-time))
                    ($record (JsonObject ((JsonPair "id" $id) (JsonPair "body" $body) (JsonPair "version" $version)
                               (JsonPair "state" "queued") (JsonPair "lane" $lane) (JsonPair "result" JsonNull)
                               (JsonPair "updated" $now) (JsonPair "seq" $seq))))
                    ($written (actw:write $cache "queued" $lane $seq $record)) ($indexed (actw:index $cache $id "queued" $lane $seq)))
               AwAddedV1)))))))
(= (actw:start $owner $id)
   (let (AwCacheV1 $cache $version $retained $lock) $owner
     (let $row (actw:record $cache $id)
       (if (or (== $row none) (or (not (== (actw:field $row "state" "") "queued")) (not (== (actw:field $row "version" "") $version))))
         (actw:refused job-start-lacks-current-captured-authority)
         (actw:move $cache $row "started" ())))))
; A result is a complete data envelope; it never becomes evaluator code.
(= (actw:result $owner $id $body)
   (let (AwCacheV1 $cache $version $retained $lock) $owner
     (let $value (actw:parse $body)
       (if (or (== $value none) (not (actw:member? (actw:field $value "status" "") ("completed" "failed" "unknown"))))
         (actw:refused invalid-job-result)
         (let $packed (actw:packed $value)
           (if (== $packed AwTooLargeV1) (actw:refused invalid-job-result)
             (let $row (actw:record $cache $id)
               (if (== $row none) (actw:refused conflicting-job-result)
                 (let $old (actw:field $row "result" JsonNull)
                   (if (and (not (== $old JsonNull)) (not (== $old $packed))) (actw:refused conflicting-job-result)
                     (let $extra (("result" $packed)) (actw:move $cache $row "result" $extra))))))))))))
(= (actw:saved-result $cache $id)
   (let $path (path:join (path:join $cache $id) "result.json")
     (if (not (fs:exists $path)) none
       (if (not (actw:private? $path regular)) none
         (let $value (actw:parse (fs:read-text $path))
           (if (== $value none) none (let $packed (actw:packed $value) (if (== $packed AwTooLargeV1) none $packed))))))))
(= (actw:reported $owner $id)
   (let (AwCacheV1 $cache $version $retained $lock) $owner
     (let $row (actw:record $cache $id)
       (if (or (== $row none) (not (== (actw:field $row "state" "") "result"))) (actw:refused result-was-not-ready-for-acknowledgment)
         (let* (($moved (actw:move $cache $row "reported" ())) ($retained-now (actw:retain $cache $retained)))
           $moved)))))
; Retention releases the oldest reported jobs beyond the newest RETAINED. Each
; leaves a receipt, so a delayed retry of a settled identity never becomes
; new work; pending work is never pruned.
(= (actw:retain $cache $retained)
   (if (<= $retained 0) True
     (let* (($names (actw:names (actw:state-dir $cache "reported" ""))) ($excess (- (size-atom $names) $retained)))
       (if (<= $excess 0) True (let $released (map-atom (actw:take $names $excess) $name (actw:release $cache $name)) True)))))
(= (actw:release $cache $name)
   (let* (($id (actw:name-id $name)) ($path (path:join (actw:state-dir $cache "reported" "") $name)) ($row (actw:parse (fs:read-text $path))))
     (if (== $row none) True
       (let* (($body-digest (str:sha256 (actw:field $row "body" ""))) ($result-digest (str:sha256 (actw:field $row "result" "")))
              ($now (system:wall-time))
              ($receipt (JsonObject ((JsonPair "id" $id) (JsonPair "body_digest" $body-digest)
                                     (JsonPair "result_digest" $result-digest) (JsonPair "updated" $now))))
              ($kept (sf:replace (actw:receipt-path $cache $id) (json:stringify-python $receipt) 384 True)))
         (if (== $kept True) (let* (($removed (fs:remove $path)) ($gone (actw:unindex $cache $id))) True) $kept)))))
; Recovery: a started job's saved result is kept; without one it is unknown.
(= (actw:recover $owner)
   (let (AwCacheV1 $cache $version $retained $lock) $owner
     (map-atom (actw:rows $owner "started") $row
       (let* (($id (actw:field $row "id" "")) ($saved (actw:saved-result $cache $id))
              ($unknown (JsonObject ((JsonPair "status" "unknown") (JsonPair "reason" "worker-interrupted-after-start"))))
              ($body (if (== $saved none) (actw:packed $unknown) $saved)))
         (actw:result $owner $id $body)))))
(= (actw:close $owner)
   (case $owner (((AwCacheV1 $cache $version $retained $lock) (let $forgot (actw:forget $cache) (fs:close $lock))) ($other True))))
(= (actw:result-ids $owner) (let (AwCacheV1 $cache $version $retained $lock) $owner (actw:ids-in $cache "result" "")))

;; ------------------------------------------------------------ the CWP1 channel

; A reply checked as the Python client checked it: a known status, a valid
; identity, a task with a name and a body, no data on any other reply, and a
; result's receipt under the result's own identity.
(= (actw:reply-ok? $code $identity $reply)
   (case $reply
     (((cwp:reply $status $name $body)
       (and (and (>= $status 64) (<= $status 72))
            (and (or (== $name "") (actw:identity? $name))
                 (if (== $status 65) (and (== $code 1) (and (not (== $name "")) (not (== $body ""))))
                   (and (== $body "") (if (== $code 1) (or (== $name "") (and (== $status 68) (== $name $identity))) (== $name $identity)))))))
      ($other False))))
(= (actw:call $socket $code $identity $body)
   (let $reply (cwp:call $socket $code $identity $body 5000)
     (case $reply
       (((cwp:unavailable $reason) (AwUnavailableV1 $reason))
        ($answer (if (actw:reply-ok? $code $identity $answer) $answer (actw:refused invalid-worker-response)))))))

;; ------------------------------------------------------------ launching

; The model process's environment: provider settings and the policy resource
; enter it; its engine is the controller's, never the request's or an
; ambient choice.
(= (actw:passed-names)
   ("PATH" "LANG" "LC_ALL" "SSL_CERT_FILE" "SYNTHETIC_API_KEY" "SYNTHETIC_BASE_URL" "OPENAI_API_KEY" "OPENAI_BASE_URL"
    "KIMI_API_KEY" "KIMI_BASE_URL" "ANTHROPIC_API_KEY" "ANTHROPIC_BASE_URL" "METTACLAW_INPUT_LEDGER_SOCKET"
    "METTACLAW_LLM_REQUESTS_PER_HOUR" "METTACLAW_LLM_OUTPUT_TOKENS_PER_DAY" "METTACLAW_LLM_FAILURES_PER_WINDOW"
    "METTACLAW_LLM_FAILURE_WINDOW_SECONDS" "METTACLAW_LLM_QUOTA_COOLDOWN_SECONDS"))
; The native client sends a key only inside its credential descriptor's scope.
(= (actw:credential-names)
   (let $aliases ("LLM_SYNTHETIC" "LLM_KIMI" "LLM_OPENAI" "LLM_ANTHROPIC")
     (collapse (let* (($alias (superpose $aliases)) ($suffix (superpose ("URL_PREFIX" "HEADER" "ENV" "PREFIX"))))
                 (str:join "" ("CETTA_IO_AUTH_" $alias "_" $suffix))))))
(= (actw:set-pairs $names)
   (filter-atom (map-atom $names $name (let $value (system:getenv-or-default $name AwUnsetV1) ($name $value)))
                $pair (not (== (index-atom $pair 1) AwUnsetV1))))
(= (actw:passed) (list:append (actw:set-pairs (actw:passed-names)) (actw:set-pairs (actw:credential-names))))
(= (actw:model-environment $options $id $dir $value)
   (let (AwOptionsV1 $engine $socket $state $journal $budget $model $maximum $parallel $intake $reserve $retain $tools) $options
     (let* (($lane (actw:field $value "lane" "interactive")) ($wanted (actw:field $value "model" ""))
            ($reserved (repr (* $reserve $maximum))) ($capacity (repr $parallel)) ($interactive (repr $reserve))
            ($policy (system:getenv-or-default "METTACLAW_LLM_POLICY" "managed"))
            ($policy-path (system:getenv-or-default "METTACLAW_LLM_POLICY_PATH" ""))
            ($input (path:join $dir "input.json")) ($result (path:join $dir "result.json")) ($root (actw:root))
            ($own (("CETTA_BIN" $engine) ("METTACLAW_ACTIVE_ENGINE" "cetta") ("METTACLAW_ENGINE" "cetta") ("METTACLAW_LLM_TRANSPORT" "native")
                   ("METTACLAW_LLM_POLICY" $policy) ("METTACLAW_LLM_POLICY_PATH" $policy-path)
                   ("METTACLAW_LLM_LEDGER_PATH" $budget) ("METTACLAW_ACTIVE_LOOP_MODE" "godelclaw") ("METTACLAW_OBSERVED_STRATEGY" "0")
                   ("METTACLAW_ACTIVITY_CALL_SCOPE" $id) ("METTACLAW_ACTIVITY_CALL_LANE" $lane)
                   ("METTACLAW_ACTIVITY_CALL_CAPACITY" $capacity) ("METTACLAW_ACTIVITY_INTERACTIVE_RESERVE" $interactive)
                   ("METTACLAW_ACTIVITY_RESERVED_OUTPUT" $reserved)
                   ("METTACLAW_ACTIVITY_INPUT" $input) ("METTACLAW_ACTIVITY_RESULT" $result)
                   ("METTACLAW_LLM_RESPONSE_BYTES" "1048576") ("SYNTHETIC_MODEL" $wanted) ("SYNTHETIC_EMPTY_BACKOFF" "0")
                   ("METTACLAW_RUNTIME_ROOT" $root)))
            ($paths (map-atom ("ENGINE_STATE" "MODEL_STATE" "LOOP_MODE" "COGNITIVE_HEALTH" "ANTHROPIC_USAGE" "RECYCLE_REQUEST" "LIFECYCLE") $stem
                      (let* (($name (str:join "" ("METTACLAW_" $stem "_PATH"))) ($file (path:join $dir (str:concat (str:lower $stem) ".json"))))
                        ($name $file))))
            ($latched (sf:replace (path:join $dir "lifecycle.json") "{\"schema\":1,\"state\":\"running\"}" 384 True)))
       (list:append (actw:passed) (list:append $own $paths)))))
(= (actw:tool-environment) (actw:set-pairs ("PATH" "LANG" "LC_ALL")))
; A captured job's launch. Its start is recorded before its process starts.
(= (actw:launch $controller $row)
   (let (AwControllerV1 $options $owner) $controller
     (let (AwCacheV1 $cache $version $retained $lock) $owner
       (let $id (actw:field $row "id" "")
         (if (or (not (== (actw:field $row "version" "") $version)) (not (== (actw:fingerprint $options) $version)))
           (actw:failed $owner $id "captured-adapter-changed")
           (let $request (actw:request (actw:field $row "body" "") $options)
             (if (actw:refused? $request) (actw:failed $owner $id "invalid-captured-request")
               (let* (($dir (path:join $cache $id)) ($made (fs:make-directories $dir 448)))
                 (if (not (actw:private? $dir directory)) (actw:failed $owner $id "private-worker-storage-required")
                   (let* (($input (sf:replace (path:join $dir "input.json") (actw:field $row "body" "") 384 True))
                          ($started (actw:start $owner $id)))
                     (if (actw:refused? $started) $started (actw:spawn $options $owner $id $dir $request))))))))))))
(= (actw:failed $owner $id $reason)
   (let $value (JsonObject ((JsonPair "status" "failed") (JsonPair "reason" $reason))) (actw:result $owner $id (actw:packed $value))))
(= (actw:command $options $id $dir $request)
   (let (AwOptionsV1 $engine $socket $state $journal $budget $model $maximum $parallel $intake $reserve $retain $tools) $options
     (case $request
       (((AwModelRequestV1 $value)
         (let* (($lane (actw:field $value "lane" "interactive"))
                ($worker (path:join (path:join (actw:root) "src") "activity_model_worker.metta"))
                ($argv ($engine "--lang" "petta" "--import-mode" "ancestor-walk" "--quiet" $worker))
                ($env (actw:model-environment $options $id $dir $value)))
           (AwCommandV1 model $lane $argv $env)))
        ((AwToolRequestV1 $value $path $items)
         (let* (($lane (actw:field $value "lane" "interactive")) ($argv (cons-atom $path $items)) ($env (actw:tool-environment)))
           (AwCommandV1 tool $lane $argv $env)))))))
(= (actw:spawn $options $owner $id $dir $request)
   (let (AwOptionsV1 $engine $socket $state $journal $budget $model $maximum $parallel $intake $reserve $retain $tools) $options
     (let* (($out-path (path:join $dir "stdout.bin")) ($err-path (path:join $dir "stderr.bin"))
            ($out (fs:open-write $out-path ("create" "truncate") 384)) ($err (fs:open-write $err-path ("create" "truncate") 384))
            ((AwCommandV1 $kind $lane $argv $env) (actw:command $options $id $dir $request))
            ($child (proc:spawn $argv ((cwd $dir) (env $env) (mode stream) (max-bytes 262144) (lifetime owner)))))
       (case $child
         (((NativeHandle $handle-kind $handle)
           (let $closed (proc:close-input $child)
             (AwRunV1 $id $kind $lane $child $dir $out $err $out-path $err-path False False "")))
          ($refused (let* (($c1 (fs:close $out)) ($c2 (fs:close $err))) (actw:failed $owner $id "process-not-started"))))))))

;; ------------------------------------------------------------ collecting

; Output is spooled to the job's files while the volume keeps its reserve; a
; tool that would exhaust it is cancelled, and its effects stay unknown.
(= (actw:reserve $root)
   (case (host:volume $root)
     (((HostVolume $total $available)
       (let* (($explicit (system:getenv-or-default "METTACLAW_TOOL_STORAGE_RESERVE_BYTES" ""))
              ($reserve (if (== $explicit "") (max 67108864 (* $total 0.01)) (parse $explicit))))
         (AwRoomV1 (- $available $reserve))))
      ($bad (AwRoomV1 -1)))))
(= (actw:drain $child $stream $file $ended $margin $left)
   (if (or $ended (<= $left 0)) (AwDrainV1 $ended "")
     (if (< $margin 65536) (AwDrainV1 False "storage-exhausted")
       (case (proc:read $child $stream 0)
         (((proc:chunk $bytes)
           (let $size (str:byte-length $bytes)
             (if (< $margin (+ $size 65536)) (AwDrainV1 False "storage-exhausted")
               (let $wrote (fs:write-all $file $bytes)
                 (if (sf:failed? $wrote) (AwDrainV1 False "storage-exhausted")
                   (actw:drain $child $stream $file False (- $margin $size) (- $left 1)))))))
          (proc:eof (AwDrainV1 True ""))
          (proc:pending (AwDrainV1 False ""))
          ($bad (AwDrainV1 False "capture-failed")))))))
; One run's tick: drain, cancel on failure, settle once its process is done.
(= (actw:collect-run $owner $run)
   (let (AwRunV1 $id $kind $lane $child $dir $out $err $out-path $err-path $out-ended $err-ended $prior) $run
     (let (AwCacheV1 $cache $version $retained $lock) $owner
       (let* (((AwRoomV1 $room) (actw:reserve $cache))
              ((AwDrainV1 $next-out $out-error) (actw:drain $child stdout $out $out-ended $room 8))
              ((AwDrainV1 $next-err $err-error) (actw:drain $child stderr $err $err-ended $room 8))
              ($reason (if (!= $prior "") $prior (if (!= $out-error "") $out-error $err-error)))
              ($cancelled (if (!= $reason "") (proc:cancel $child) True))
              ($status (proc:status $child)))
         (if (and (== $status proc:ready) (or (and $next-out $next-err) (!= $reason "")))
           (actw:settle $owner $id $kind $child $dir $out $err $out-path $err-path $reason)
           (AwRunV1 $id $kind $lane $child $dir $out $err $out-path $err-path $next-out $next-err $reason))))))
(= (actw:exit-code $result)
   (case $result (((proc:result (proc:exited $code) $a $b $c $d) $code)
                 ((proc:result (proc:signaled $signal) $a $b $c $d) (- 0 $signal)) ($bad -1))))
(= (actw:preview $path)
   (let* (($file (fs:open-read $path)) ($bytes (fs:read-chunk $file 6000)) ($closed (fs:close $file))
          ($decoder (str:utf8-new replace)))
     (case $bytes
       (((fs:chunk $data $more) (case (str:utf8-feed $decoder $data True) (((Utf8DecodedV1 $text $rest) $text) ($bad ""))))
        ($empty "")))))
; An artifact by content digest under tool-results, with its preview.
(= (actw:artifact $path $root $complete)
   (let* (($preview (actw:preview $path)) ($made (fs:make-directories $root 448)))
     (case (fs:sha256-file $path)
       (((fs:hashed-v1 $digest (fs:info-v2 $k $bytes $i $m $c $p $b))
         (let* (($target (path:join $root (str:concat $digest ".txt"))) ($moved (fs:rename $path $target))
                ($truncated (> $bytes 6000)))
           (AwArtifactV1 $preview (JsonObject ((JsonPair "path" $target) (JsonPair "sha256" $digest) (JsonPair "bytes" $bytes)
                                               (JsonPair "preview_truncated" $truncated) (JsonPair "complete" $complete))))))
        ($bad (AwArtifactV1 "" (JsonObject ((JsonPair "path" "") (JsonPair "sha256" "") (JsonPair "bytes" 0)
                                             (JsonPair "preview_truncated" False) (JsonPair "complete" False)))))))))
(= (actw:settle $owner $id $kind $child $dir $out $err $out-path $err-path $reason)
   (let (AwCacheV1 $cache $version $retained $lock) $owner
     (let* (($ran (proc:await $child)) ($closed (proc:close $child)) ($c1 (fs:close $out)) ($c2 (fs:close $err)))
       (if (actw:launch-failed? $ran) (actw:failed $owner $id "process-not-started")
       (if (== $kind model)
         (let* (($saved (actw:saved-result $cache $id))
                ($why (if (!= $reason "") $reason "child-ended-without-recorded-result"))
                ($unknown (JsonObject ((JsonPair "status" "unknown") (JsonPair "reason" $why) (JsonPair "working_directory" $dir)))))
           (actw:result $owner $id (if (== $saved none) (actw:packed $unknown) $saved)))
         (let* (($complete (== $reason "")) ($root (path:join $cache "tool-results"))
                ((AwArtifactV1 $preview $artifact) (actw:artifact $out-path $root $complete))
                ((AwArtifactV1 $errors $error-artifact) (actw:artifact $err-path $root $complete))
                ($code (actw:exit-code $ran))
                ($status (if (!= $reason "") "unknown" (if (== $code 0) "completed" "failed"))))
           (actw:result $owner $id (actw:tool-result $status $code $preview $errors $artifact $error-artifact $dir $reason))))))))
; A child whose program never started: its exec failed after the spawn.
(= (actw:launch-failed? $ran)
   (case $ran (((proc:result (proc:launch-failed $code $operation) $a $b $c $d) True) ($other False))))
; The tool's envelope within the channel bound: previews halve until it fits.
(= (actw:tool-result $status $code $preview $errors $artifact $error-artifact $dir $reason)
   (let* (($truncated (sf:get $artifact "preview_truncated" False))
          ($bytes (sf:get $artifact "bytes" 0)) ($digest (sf:get $artifact "sha256" ""))
          ($base ((JsonPair "status" $status) (JsonPair "kind" "tool") (JsonPair "exit_code" $code)
                  (JsonPair "value" $preview) (JsonPair "stderr" $errors) (JsonPair "truncated" $truncated)
                  (JsonPair "output_bytes" $bytes) (JsonPair "output_digest" $digest)
                  (JsonPair "output_artifact" $artifact) (JsonPair "stderr_artifact" $error-artifact) (JsonPair "working_directory" $dir)))
          ($pairs (if (== $reason "") $base (list:append $base ((JsonPair "reason" $reason) (JsonPair "effects" "unknown")))))
          ($packed (actw:packed (JsonObject $pairs))))
     (if (not (== $packed AwTooLargeV1)) $packed
       (if (and (== $preview "") (== $errors ""))
         (actw:packed (JsonObject ((JsonPair "status" "unknown") (JsonPair "reason" "result-exceeds-channel-bound"))))
         (let* (($shorter (str:char-slice $preview 0 (math:floor (/ (str:char-length $preview) 2))))
                ($fewer (str:char-slice $errors 0 (math:floor (/ (str:char-length $errors) 2))))
                ($cut-artifact (sf:put $artifact "preview_truncated" True)))
           (actw:tool-result $status $code $shorter $fewer $cut-artifact $error-artifact $dir $reason))))))

;; ------------------------------------------------------------ the step

; Collect finished runs, hand over results under their original identities,
; take new tasks, and launch within capacity: interactive work first, and
; background work only while the interactive reserve stays free.
(= (actw:collect $controller $runs)
   (let (AwControllerV1 $options $owner) $controller
     (filter-atom (map-atom $runs $run (actw:collect-run $owner $run)) $kept
       (case $kept (((AwRunV1 $a $b $c $d $e $f $g $h $i $j $k $l) True) ($settled False))))))
(= (actw:deadline $options)
   (let (AwOptionsV1 $engine $socket $state $journal $budget $model $maximum $parallel $intake $reserve $retain $tools) $options
     (+ (system:monotonic-ns) (* $intake 1000000))))
; Each step hands over at least one result, then yields at its deadline.
(= (actw:report $controller $ids $deadline)
   (if (== $ids ()) True
     (let (AwControllerV1 $options $owner) $controller
       (let (AwOptionsV1 $engine $socket $state $journal $budget $model $maximum $parallel $intake $reserve $retain $tools) $options
         (let (AwCacheV1 $cache $version $retained $lock) $owner
           (let* (($id (car-atom $ids)) ($row (actw:record $cache $id))
                  ($reply (actw:call $socket 2 $id (actw:field $row "result" ""))))
             (case $reply
               (((cwp:reply 66 $name $body)
                 (let $settled (actw:reported $owner $id)
                   (if (>= (system:monotonic-ns) $deadline) True (actw:report $controller (cdr-atom $ids) $deadline))))
                ((AwUnavailableV1 $why) $reply)
                ($other (actw:refused result-was-not-recorded-under-its-original-identity))))))))))
(= (actw:intake $controller $after $deadline)
   (let (AwControllerV1 $options $owner) $controller
     (let (AwOptionsV1 $engine $socket $state $journal $budget $model $maximum $parallel $intake $reserve $retain $tools) $options
       (let $reply (actw:call $socket 1 $after "")
         (case $reply
           (((cwp:reply 65 $id $body)
             (let $added (actw:add $owner $id $body (actw:lane-of $body $options))
               (if (actw:refused? $added) $added
                 (if (>= (system:monotonic-ns) $deadline) (AwAfterV1 $id) (actw:intake $controller $id $deadline)))))
            ((cwp:reply 64 $name $body) (AwAfterV1 ""))
            ((cwp:reply 68 $name $body) (AwAfterV1 ""))
            ((AwUnavailableV1 $why) $reply)
            ($other (actw:refused worker-task-unavailable))))))))
(= (actw:backgrounds $runs) (size-atom (filter-atom $runs $run (case $run (((AwRunV1 $a $b $lane $d $e $f $g $h $i $j $k $l) (== $lane "background")) ($o False))))))
(= (actw:launch-within $controller $runs $deadline)
   (let (AwControllerV1 $options $owner) $controller
     (let (AwOptionsV1 $engine $socket $state $journal $budget $model $maximum $parallel $intake $reserve $retain $tools) $options
       (if (>= (size-atom $runs) $parallel) $runs
         (let* (($interactive (actw:next-queued $owner "interactive"))
                ($row (if (not (== $interactive none)) $interactive
                        (if (< (actw:backgrounds $runs) (- $parallel $reserve)) (actw:next-queued $owner "background") none))))
           (if (== $row none) $runs
             (let* (($launched (actw:launch $controller $row))
                    ($more (case $launched (((AwRunV1 $a $b $c $d $e $f $g $h $i $j $k $l) (cons-atom $launched $runs)) ($settled $runs)))))
               (if (>= (system:monotonic-ns) $deadline) $more (actw:launch-within $controller $more $deadline)))))))))
; One step: (AwStepV1 RUNS AFTER). A service that cannot be reached keeps
; every result and every live job for the next step.
(= (actw:step $controller $runs $after)
   (let (AwControllerV1 $options $owner) $controller
     (let* (($collected (actw:collect $controller $runs))
            ($reported (actw:report $controller (actw:result-ids $owner) (actw:deadline $options)))
            ($taken (if (actw:refused? $reported) $reported (actw:intake $controller $after (actw:deadline $options))))
            ($next (case $taken (((AwAfterV1 $position) $position) ($other $after))))
            ($running (actw:launch-within $controller $collected (actw:deadline $options))))
       (if (actw:refused? $taken) $taken (AwStepV1 $running $next)))))
(= (actw:pause $milliseconds)
   (let (io:pending $id) (io:submit (timer:after $milliseconds)) (io:wait $id 30000)))
; The live runs and the intake position are this process's state; a tick
; answers True only when the controller must stop.
!(bind! &actw-runs (new-state ()))
!(bind! &actw-after (new-state ""))
!(bind! &actw-stop (new-state AwRunningV1))
(= (actw:tick $controller)
   (let $stepped (actw:step $controller (get-state &actw-runs) (get-state &actw-after))
     (case $stepped
       (((AwStepV1 $running $next)
         (let* (($r (change-state! &actw-runs $running)) ($a (change-state! &actw-after $next))
                ($paused (actw:pause (if (== $running ()) 1000 200))))
           False))
        ($stopped (let $noted (change-state! &actw-stop $stopped) True))))))
(= (actw:loop $controller) (if (actw:tick $controller) (get-state &actw-stop) (actw:loop $controller)))
(= (actw:controller $options)
   (let (AwOptionsV1 $engine $socket $state $journal $budget $model $maximum $parallel $intake $reserve $retain $tools) $options
     (let $owner (actw:open $state (actw:fingerprint $options) $retain)
       (if (actw:refused? $owner) $owner (AwControllerV1 $options $owner)))))
