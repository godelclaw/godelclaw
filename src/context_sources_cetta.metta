; Native context projection and assembly over a captured source registry.
!(import! &self (library str))
!(import! &self (library re))
!(import! &self (library json))
!(import! &self ./src/undelivered_prose_unicode)
!(import! &self ./src/context_registry_cetta.metta)
!(import! &self ./src/standing_facts_cetta.metta)
!(import! &self ./src/small_views_cetta.metta)
!(import! &self ./src/coding_estate_cetta.metta)
!(import! &self ./src/goal_views_cetta.metta)
!(import! &self ./src/effect_receipts_cetta.metta)

!(bind! &ctx-known (new-state ()))
!(bind! &ctx-epoch (new-state ""))
(= (ctx:begin-epoch $epoch)
   (if (== $epoch (get-state &ctx-epoch)) True
     (let* (($_ (change-state! &ctx-known ()))
            ($_ (change-state! &ctx-epoch $epoch))) True)))
(= (ctx:revision $raw) (str:concat "sha256:" (str:sha256 $raw)))
(= (ctx:clip $raw $limit $tail)
   (let $length (str:char-length $raw)
     (if (<= $length $limit) $raw
       (if $tail
         (str:concat "…\n" (str:char-slice $raw (- $length (- $limit 2)) $length))
         (str:concat (str:char-slice $raw 0 (- $limit 1)) "…")))))
(= (ctx:previous $id $known)
   (if (== $known ()) Missing
     (let (($key $text $revision) $rest) (decons-atom $known)
       (if (== $id $key) (Previous $text $revision) (ctx:previous $id $rest)))))
(= (ctx:without $id $known)
   (if (== $known ()) ()
     (let* ((($item $rest) (decons-atom $known))
            (($key $text $revision) $item)
            ($remaining (ctx:without $id $rest)))
       (if (== $id $key) $remaining (cons-atom $item $remaining)))))
(= (ctx:absent $id $epoch)
   (let $_ (change-state! &ctx-known (ctx:without ($id $epoch) (get-state &ctx-known)))
     (CtxObservation $id "absent" "" (ctx:revision "") $epoch)))
; This state transition refines ContextProjection.admit: absent -> none,
; unavailable -> previous, known -> some (bounded text, raw revision).
(= (ctx:observe $id $limit $tail $outcome)
   (ctx:observe-at $id $limit $tail $outcome (get-state &ctx-epoch)))
(= (ctx:observe-at $id $limit $tail $outcome $epoch)
   (case $outcome
     ((("unavailable")
       (case (ctx:previous ($id $epoch) (get-state &ctx-known))
         ((Missing (CtxObservation $id "unavailable" "" "" $epoch))
          ((Previous $text $revision) (CtxObservation $id "stale-known" $text $revision $epoch)))))
      (("missing") (ctx:absent $id $epoch))
      (("value" $raw)
       (if (ctx:blank? $raw) (ctx:absent $id $epoch)
         (let* (($text (if (== $limit Whole) $raw (ctx:clip $raw $limit $tail)))
                ($revision (ctx:revision $raw))
                ($_ (change-state! &ctx-known
                      (cons-atom (($id $epoch) $text $revision) (ctx:without ($id $epoch) (get-state &ctx-known))))))
           (CtxObservation $id "known" $text $revision $epoch))))
      ($other (Error ctx:observe invalid-outcome)))))
; Assembly: prepare + five retained loaders = six loader crossings (was eight).
; Add the shared Python work-state marker on successfully rendered work and
; the allowed capability engine lookup: eight total. NOT a full-turn count.
(= (ctx:load (CtxLoadersV1 $views $conversation) $id)
   (case $id
     (("active-query-declaration" (sv:load $id)) ("commitment-state" (sv:load $id))
      ("task-phase" (sv:load $id)) ("development-state" (sv:load $id))
      ("project-evidence" (sv:load $id))
      ("work-state" (gv:observations (gv:path))) ("affect-gestalt" (gv:load $id))
      ("appraisal-notes" (appraisal:view (appraisal:path) $id))
      ("appraisal-choices" (appraisal:view (appraisal:path) $id))
      ("recent-repeats" (er:repeats))
      ("effect-receipts" (er:context-load)) ("coding-sessions" (estate:load))
      ($retained (ctx:source (CtxSourceV1 $views $conversation $id))))))
; Python text is String on the native bridge and Symbol on older bridges.
(= (ctx:text $value)
   (if (== (get-type $value) String) $value (str:symbol->string $value)))
(= (ctx:project $loaders $specs $epoch)
   (if (== $specs ()) ()
     (let* (((($key $limit $tail) $rest) (decons-atom $specs))
            ($id (ctx:text $key))
            ; Keep loader/str(value) conversion outside the decode catch: a
            ; conversion exception still fails the bundle, exactly as Python.
            ($outcome (ctx:load $loaders $id))
            ($items (case $outcome
              (((GoalViews $notes $levels)
                 ((ctx:observe-at $id $limit $tail $notes $epoch)
                  (ctx:observe-at "goal-attention" Whole False $levels $epoch)))
               ($one (cons-atom (ctx:observe-at $id $limit $tail $one $epoch) ())))))
            ($others (ctx:project $loaders $rest $epoch)))
       (append $items $others))))
(= (ctx:decode $wire)
   (case $wire
     (((0) ("unavailable")) ((1) ("missing"))
      ((2 $encoded)
       (ctx:decoded (collapse (catch (json:parse (ctx:text $encoded))))))
      ($other ("unavailable")))))
; Residual transport failures cost only their source. Never invent absence or
; install non-text data: admission retains the prior value as stale-known.
(= (ctx:decoded $answers)
   (case $answers
     ((($text) (if (== (get-type $text) String) ("value" $text) ("unavailable")))
      ($other ("unavailable")))))
; What the agent reads: what it is, and its text. A source with nothing to say
; says that too, and so does one that could not be read; what of it is told is
; the business of src/standing_facts_cetta.metta.
(= (ctx:heading $id)
   (case $id
     (("work-state" "Your goals") ("goal-attention" "Goal attention")
      ("commitment-state" "Your commitment") ("task-phase" "Where the task stands")
      ("active-query-declaration" "Questions in play") ("affect-gestalt" "How you have felt lately")
      ("appraisal-notes" "Recent observations and guesses, sources as attributed")
      ("appraisal-choices" "Forecasts, intentions and later outcomes")
      ("recent-repeats" "Repeated commands")
      ("pins" "Your pins") ("effect-receipts" "Your recent commands") ("development-state" "Your transformations")
      ("recent-proposals" "Your recent answers") ("relevant-files" "Files you named lately")
      ("project-evidence" "Your projects") ("coding-sessions" "Your coding sessions")
      ("conversation" "Where you can write") ($other $other))))
(= (ctx:render-one $observation)
   (let (CtxObservation $id $status $text $revision $epoch) $observation
     (case $status
       (("absent" (stands:matter (ctx:heading $id) ""))
        ("unavailable" (stands:matter (ctx:heading $id) "(could not be read)"))
        ("stale-known" (stands:matter (ctx:heading $id) (str:concat "(could not be read now; this was last known)\n" (ctx:words $id $text))))
        ($known (stands:matter (ctx:heading $id) (ctx:words $id $text)))))))
; The sources that keep their state as data are said in words.
(= (ctx:words $id $text)
   (case $id
     (("pins" (ctx:pins-words $text))
      ("development-state" (ctx:transformations (json-object-get (json-parse $text) "iter_transformations")))
      ("active-query-declaration"
        (case (json-parse $text) (((JsonArray $items) (str:join "\n" (map-atom $items $item (str:concat "- " (ctx:said $item))))) ($other $text))))
      ($other $text))))
(= (ctx:said $value) (case $value (((JsonString $words) $words) ($other (json-stringify $other)))))
; "PINNED newest N of M; (pins) reads the full retained list", and the pins.
(= (ctx:pins-words $text)
   (if (not (str:starts-with $text "PINNED newest ")) $text
     (let* (($lines (str:split "\n" $text)) ($head (str:split " " (car-atom $lines)))
            ($shown (index-atom $head 2)) ($all (index-atom $head 4))
            ($pins (str:join "\n- " (str:split " | " (str:join "\n" (cdr-atom $lines))))))
       (str:join "" ((if (== (str:concat $shown ";") $all) ""
                       (str:join "" ("(the newest " $shown " of " (str:join "" (str:split ";" $all)) "; (pins) shows them all)\n")))
                     "- " $pins)))))
(= (ctx:transformations $state)
   (let* (($on (ctx:names $state "active")) ($off (ctx:names $state "disabled"))
          ($said (filter-atom ((if (== $on "") "" (str:concat "In use: " $on)) (if (== $off "") "" (str:concat "Switched off: " $off))) $part (!= $part ""))))
     (if (!= $said ()) (str:join "\n" $said)
       (str:concat "They could not be read: "
         (case (json-object-get $state "error") (((JsonString $why) $why) ($unnamed (ctx:said (json-object-get $state "error_kind")))))))))
(= (ctx:names $state $key)
   (case (json-object-get $state $key)
     (((JsonArray $entries) (str:join ", " (map-atom $entries $entry (ctx:said (json-object-get $entry "name"))))) ($none ""))))
(= (ctx:group $observations $group)
   (if (== $observations ()) ()
     (let* ((($item $rest) (decons-atom $observations))
            ((CtxObservation $id $status $text $revision $epoch) $item)
            ($others (ctx:group $rest $group))
            ($belongs (if (== $group "turn")
                        (not (is-alpha-member $id ("development-state" "project-evidence" "coding-sessions" "conversation")))
                        (== $id $group))))
       (if $belongs
         (let $shown (ctx:render-one $item) (cons-atom $shown $others))
         $others))))
(= (ctx:layout $observations)
   (let $stable (union-atom (ctx:group $observations "development-state")
                  (union-atom (ctx:group $observations "project-evidence")
                              (ctx:group $observations "coding-sessions")))
     (str:join "\n\n"
       (union-atom $stable
         (union-atom (ctx:group $observations "conversation") (ctx:group $observations "turn"))))))
(= (ctx:build $prepared)
   (let* ((($loaders $specs $epoch) $prepared)
          ($_ (ctx:begin-epoch $epoch))) (ctx:layout (ctx:project $loaders $specs $epoch))))
; Capture errors, empty/nondeterministic answers, and unreduced helpers. None
; of these can silently choose context_sources.bundle on the native route.
(= (ctx:safe $answers)
   (case $answers
     ((($text) (if (== (get-type $text) String) $text (ctx:unread)))
      ($other (ctx:unread)))))
(= (ctx:unread)
   (str:join "\n\n" (map-atom (ctx:specs) $spec (let ($id $limit $tail) $spec (ctx:render-one (CtxObservation $id "unavailable" "" "" ""))))))
(= (context-bundle:with-views $views $conversation)
   (ctx:safe (collapse (catch (ctx:build (ctx:native-prepare $views $conversation))))))
