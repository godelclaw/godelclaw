; Attention over the native memory world (loaded by tests/cognitive_memory.metta
; after tests/memory_world.metta). Guests that check numbers import
; tests/memory_attention_guest.metta.

!(import! &self (library fs))
!(import! &self (library lib_tensor))
!(import! &self (library path))
!(import! &self (library str))
(= (mat:guest-module $root) (str:join "" ("!(import! &self " (repr (path:join $root "tests/memory_attention_guest.metta")) ")\n")))
(= (mat:zero) "-?0(?:\\.0)?")
(= (mat:ecan $id $s $m $l) (str:join "" ("\\(ECANValue \"" $id "\" " $s " " $m " " $l "\\)")))

(= (mat:modes $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-modes"))
          ($out (mc:guest $world $root "
!(attention-policy \"exposure\" 0)
!(attention-policy \"sti-half-life\" 0)
!(attention-policy \"mti-half-life\" 0)
!(attention-policy \"lti-half-life\" 0)
!(println! (USE (attention-use \"b\" 100)))
!(println! (SIM (semantic:query \"alpha\" 1 \"similarity\")))
!(println! (ATTN (semantic:query \"alpha\" 1 \"attention\")))
!(println! (MIX (semantic:query \"alpha\" 1 \"hybrid\")))
!(println! (DETAIL (attention-last)))
!(println! (SET (attention-policy \"mode\" \"attention\")))" $env))
          ($_ (nt:require modes-rank-differently-and-distance-stays-distance
                (and (mc:has-all $out ("(SIM (MemoryResults ((MemoryHit \"a\"" "(ATTN (MemoryResults ((MemoryHit \"b\""
                                       "(MIX (MemoryResults ((MemoryHit \"a\"" "(Persistence true)"))
                     (mc:matches? $out "\\(ATTN .*MemoryHit \"b\" [^ ]+ \\(\"original\"\\) 1(?:\\.0)? \"beta reference\""))))
          ($again (mc:guest $world $root "!(println! (RESTORED (semantic:query \"alpha\" 1)))\n!(println! (attention-policy))" $env))
          ($_ (nt:require the-mode-persists
                (mc:has-all $again ("(RESTORED (MemoryResults ((MemoryHit \"b\"" "(AttentionSetting \"mode\" \"attention\")")))))
     (mc:stop $server)))

(= (mat:certified $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-certified"))
          ($out (mc:guest $world $root "
!(attention-policy \"exposure\" 0)
!(attention-policy \"bootstrap-neighbours\" 0)
!(attention-policy \"spread-rounds\" 50)
!(attention-policy \"restart\" 0.9)
!(println! (FIRST (semantic:query \"alpha\" 1 \"hybrid\")))
!(println! (EXPLAIN (attention-last)))
!(attention-policy \"restart\" 0)
!(println! (ZERO (semantic:query \"alpha\" 1 \"hybrid\")))
!(println! (EXPLAIN_ZERO (attention-last)))" $env))
          ($_ (nt:require spreading-stops-once-the-selection-is-certified
                (and (nt:contains $out "(FIRST (MemoryResults ((MemoryHit \"a\"")
                     (and (nt:contains (mc:line $out "(EXPLAIN ") "(Spread (Rounds 1) Certified)")
                          (nt:contains (mc:line $out "(EXPLAIN_ZERO ") "(Spread (Rounds 50) Uncertified)"))))))
     (mc:stop $server)))

(= (mat:spread $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-spread"))
          ($_ (nt:require bridge-records-join-the-store
                (mc:add $socket "at-spread" (("c" (tensor:from f64 (3) (0.0 0.0 1.0)) "linked bridge" (("time" "fixture")))
                                            ("d" (tensor:from f64 (3) (-1.0 0.0 0.0)) "linked destination" (("time" "fixture")))))))
          ($out (mc:guest $world $root "
!(attention-policy \"exposure\" 0)
!(attention-policy \"candidate-multiplier\" 1)
!(attention-policy \"restart\" 0.1)
!(attention-policy \"spread-rounds\" 3)
!(attention-use \"a\" 10)
!(attention-link \"a\" \"c\" 1)
!(attention-link \"a\" \"c\" 1)
!(attention-link \"c\" \"d\" 1)
!(println! (POLICY (attention-policy)))
!(println! (SIM (semantic:query \"alpha\" 1 \"similarity\")))
!(println! (SPREAD (semantic:query \"alpha\" 1 \"attention\")))
!(println! (EXPLAIN (attention-last)))
!(println! (FORGET (forget \"d\")))
!(println! (AFTER (semantic:query \"alpha\" 0 \"attention\")))
!(println! (POLICY_AFTER (attention-policy)))" $env))
          ($after (mc:after $out "(AFTER "))
          ($_ (nt:require weighted-spread-reaches-beyond-both-initial-pools
                (and (mc:has-all $out ("(Links 2)" "(SIM (MemoryResults ((MemoryHit \"a\"" "(SPREAD (MemoryResults ((MemoryHit \"d\""))
                     (and (not (nt:contains $after "(MemoryHit \"d\"")) (nt:contains $after "(Links 1)"))))))
     (mc:stop $server)))

(= (mat:exposure $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-exposure"))
          ($out (mc:guest $world $root "
!(attention-policy \"sti-half-life\" 0)
!(attention-policy \"mti-half-life\" 0)
!(attention-policy \"lti-half-life\" 0)
!(attention-policy \"exposure\" 0.25)
!(semantic:query \"alpha\" 1 \"similarity\")
!(println! (EXPOSED (attention-focus 0)))
!(memory-read \"a\")
!(println! (READ (attention-focus 0)))
!(attention-policy \"exposure\" 0)
!(attention-policy \"read-stimulus\" 0)
!(semantic:query \"alpha\" 1)
!(memory-read \"a\")
!(println! (DISABLED (attention-focus 0)))" $env))
          ($_ (nt:require exposure-and-an-explicit-read-are-distinct-and-optional
                (and (mc:has-all $out ("(ECANValue \"a\" 0.25 0 0)" "(ECANValue \"a\" 1.25 0.0625 0.00125)"))
                     (== (mc:line $out "(READ ") (mc:line $out "(DISABLED "))))))
     (mc:stop $server)))

(= (mat:bad-arguments $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-bad"))
          ($out (mc:guest $world $root "
!(println! (attention-policy \"sti-halflife\" 5))
!(println! (attention-policy \"sti-half-life\" -5))
!(println! (attention-policy \"restart\" -0.1))
!(println! (attention-policy \"spread-rounds\" 1.5))
!(println! (attention-use \"b\" -1))
!(println! (attention-link \"a\" \"b\" -1))
!(println! (attention-policy))
!(println! (STILL_WORKS (semantic:query \"alpha\" 1)))" $env))
          ($_ (nt:require bad-arguments-change-nothing-and-block-nothing
                (mc:has-all $out ("(AttentionSetting \"restart\" 0.5)" "(ECANSetting sti-half-life 300)"
                                  "(STILL_WORKS (MemoryResults ((MemoryHit \"a\"")))))
     (mc:stop $server)))

; "a2" repeats a's text: one memory written twice. It must not take a second
; slot from the distinct runner-up "c", in either mode.
(= (mat:sorted-ids $line) (let $ids (mc:hit-ids $line) (if (== $ids ("a" "c")) $ids (if (== $ids ("c" "a")) ("a" "c") $ids))))
(= (mat:copies $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-copies"))
          ($_ (nt:require a-copy-and-a-sibling-join-the-store
                (mc:add $socket "at-copies" (("a2" (tensor:from f64 (3) (1.0 0.0 0.0)) "old alpha" (("time" "original")))
                                            ("c" (tensor:from f64 (3) (0.8 0.6 0.0)) "alpha sibling" (("time" "original")))))))
          ($out (mc:guest $world $root "
!(println! (SIM (semantic:query \"alpha\" 2 \"similarity\")))
!(println! (SIMLINKS (am:links (am:bank))))
!(println! (MIX (semantic:query \"alpha\" 2 \"hybrid\")))
!(println! (DETAIL (attention-last)))
!(println! (LINKS (am:links (am:bank))))" $env))
          ($_ (nt:require copies-of-one-text-share-one-recall-slot
                (and (== (mat:sorted-ids (mc:line $out "(SIM ")) ("a" "c"))
                     (== (mat:sorted-ids (mc:line $out "(MIX ")) ("a" "c")))))
          ($_ (nt:require copies-never-link-to-each-other
                (and (not (mc:matches? (mc:line $out "(SIMLINKS ") "AttentionLink \"a2?\" \"a2?\""))
                (and (not (nt:contains (mc:line $out "(SIMLINKS ") "\"a2\""))
                (and (not (mc:matches? (mc:line $out "(LINKS ") "AttentionLink \"a2?\" \"a2?\""))
                     (not (nt:contains (mc:line $out "(LINKS ") "\"a2\"")))))))
          ($_ (nt:require the-recall-names-the-copies
                (nt:contains (mc:line $out "(DETAIL ") "(Copies ((Copies \"a\" (\"a2\"))))"))))
     (mc:stop $server)))

(= (mat:bootstrap-links $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-lazy"))
          ($_ (nt:require a-related-record-joins-the-store
                (mc:add $socket "at-lazy" (("c" (tensor:from f64 (3) (0.8 0.6 0.0)) "related alpha beta" ())))))
          ($out (mc:guest $world $root "
!(attention-policy \"exposure\" 0)
!(attention-link \"a\" \"c\" 7)
!(semantic:query \"alpha\" 0 \"similarity\")
!(println! (FIRST (am:links (am:bank))))
!(semantic:query \"alpha\" 0 \"similarity\")
!(println! (SECOND (am:links (am:bank))))
!(println! (MARKERS (am:graph-state (am:bank))))" $env))
          ($first (mc:line $out "(FIRST "))
          ($_ (nt:require the-lazy-semantic-bootstrap-is-idempotent-and-keeps-explicit-links
                (and (== $first (mc:line $out "(SECOND "))
                (and (mc:has-all $first ("(AttentionLink \"a\" \"c\" 7)" "(AttentionLink \"b\" \"c\" 0.06)"))
                (and (not (nt:contains $first "(AttentionLink \"a\" \"b\""))
                     (nt:contains $out "AttentionBootstrapped"))))))
          ($later (mc:guest $world $root "
!(println! (RESTORED (am:graph-state (am:bank))))
!(forget \"c\")
!(semantic:query \"alpha\" 0)
!(println! (FORGOTTEN (am:graph-state (am:bank))))" $env))
          ($_ (nt:require bootstrapped-links-persist-and-forget-removes-them
                (and (nt:contains $later "(AttentionLink \"a\" \"c\" 7)")
                     (not (nt:contains (mc:line $later "(FORGOTTEN ") "\"c\""))))))
     (mc:stop $server)))

(= (mat:pulse $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-pulse"))
          ($_ (nt:require a-distant-record-joins-the-store
                (mc:add $socket "at-pulse" (("c" (tensor:from f64 (3) (0.0 0.0 1.0)) "two hops away" ())))))
          ($out (mc:guest $world $root "
!(attention-policy \"exposure\" 0)
!(attention-policy \"bootstrap-neighbours\" 0)
!(attention-policy \"sti-half-life\" 0)
!(attention-policy \"mti-half-life\" 0)
!(attention-policy \"lti-half-life\" 0)
!(attention-policy \"sti-mti-rate\" 0)
!(attention-policy \"mti-lti-rate\" 0)
!(attention-policy \"recall-spread\" 0.25)
!(semantic:query \"alpha\" 0 \"similarity\")
!(attention-link \"a\" \"b\" 1)
!(attention-link \"b\" \"c\" 1)
!(attention-use \"a\" 4)
!(println! (PULSE (attention-focus 0)))
!(println! (TOTAL (ecan:total (am:bank))))
!(println! (FUNDS (ecan:funds (am:bank))))
!(attention-policy \"recall-spread\" 0)
!(attention-use \"a\" 4)
!(println! (DISABLED (attention-focus 0)))" $env))
          ($pulse (mc:line $out "(PULSE "))
          ($z (mat:zero))
          ($_ (nt:require a-recall-pulse-is-one-hop-and-keeps-the-bank-balanced
                (and (mc:matches? $pulse (mat:ecan "a" "3(?:\\.0)?" $z $z))
                (and (mc:matches? $pulse (mat:ecan "b" "1(?:\\.0)?" $z $z))
                (and (not (nt:contains $pulse "(ECANValue \"c\""))
                (and (mc:matches? $out (str:join "" ("\\(TOTAL \\(ECANTotal " $z " " $z " " $z "\\)\\)")))
                (and (mc:matches? $out (str:join "" ("\\(FUNDS \\(ECANFunds -4(?:\\.0)? " $z " " $z "\\)\\)")))
                     (mc:matches? $out (mat:ecan "a" "7(?:\\.0)?" $z $z))))))))))
     (mc:stop $server)))

(= (mat:read-bootstrap $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-read"))
          ($_ (nt:require a-neighbour-joins-the-store
                (mc:add $socket "at-read" (("c" (tensor:from f64 (3) (0.8 0.6 0.0)) "related alpha" ())))))
          ($out (mc:guest $world $root (str:concat (mat:guest-module $root) "
!(attention-policy \"sti-half-life\" 0)
!(attention-policy \"mti-half-life\" 0)
!(attention-policy \"lti-half-life\" 0)
!(memory-read \"a\")
!(println! (GRAPH (am:links (am:bank))))
!(let $focus (attention-focus 0)
   (nt:require a-read-bootstraps-without-consolidating-neighbours
     (and (ox:close3 (ox:ecan \"a\" $focus) (0.8 0.04 0.0008) 0.0000001)
          (ox:close3 (ox:ecan \"c\" $focus) (0.2 0 0) 0))))
!(println! READ_BOOTSTRAP_OK)") $env))
          ($_ (nt:require an-explicit-read-links-its-neighbour
                (mc:has-all $out ("(AttentionLink \"a\" \"c\"" "READ_BOOTSTRAP_OK")))))
     (mc:stop $server)))

(= (mat:corrupt $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-corrupt"))
          ($snapshot (path:join (mc:case-dir $world "at-corrupt") "attention.metta"))
          ($_ (fs:write $snapshot "(BrokenSnapshot \"keep me\")"))
          ($out (mc:guest $world $root "!(println! (semantic:query \"alpha\" 1))\n!(println! (attention-policy))" $env))
          ($_ (nt:require a-corrupt-snapshot-is-kept-and-similarity-carries-on
                (and (mc:has-all $out ("(MemoryHit \"a\"" "AttentionUnavailable snapshot"))
                     (== (fs:read-text $snapshot) "(BrokenSnapshot \"keep me\")")))))
     (mc:stop $server)))

(= (mat:health $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-health"))
          ($out (mc:guest $world $root "!(println! (semantic:health))" $env))
          ($_ (nt:require health-does-not-train-attention
                (and (nt:contains $out "(MemoryHealth healthy native")
                     (not (fs:exists (path:join (mc:case-dir $world "at-health") "attention.metta")))))))
     (mc:stop $server)))

(= (mat:co-use $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-co-use"))
          ($out (mc:guest $world $root "
!(semantic:query \"alpha\" 2)
!(println! (SEARCH_ONLY (attention-policy)))
!(am:begin-turn)
!(attention-use \"a\")
!(attention-use \"b\")
!(attention-use \"a\")
!(println! (FIRST (am:links (am:bank))))
!(am:begin-turn)
!(attention-use \"a\")
!(attention-use \"b\")
!(println! (SECOND (am:links (am:bank))))
!(attention-policy \"co-use-weight\" 0)
!(am:begin-turn)
!(attention-use \"a\")
!(attention-use \"b\")
!(println! (DISABLED (am:links (am:bank))))
!(forget \"a\")
!(attention-use \"b\")
!(println! (FORGOTTEN (am:links (am:bank))))" $env))
          ($second (mc:line $out "(SECOND "))
          ($_ (nt:require co-use-learns-once-per-turn-and-search-alone-teaches-nothing
                (and (mc:has-all $out ("(Links 0)" "(AttentionLink \"a\" \"b\" 1)" "(AttentionLink \"b\" \"a\" 1)" "(FORGOTTEN ())"))
                     (and (== $second (mc:line $out "(DISABLED "))
                          (nt:contains $second "(AttentionLink \"a\" \"b\" 2)")))))
          ($_ (nt:require forgetting-removes-learned-links-for-good
                (nt:contains (mc:guest $world $root "!(println! (attention-policy))\n!(println! (am:links (am:bank)))" $env) "(Links 0)"))))
     (mc:stop $server)))

(= (mat:transport $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-transport"))
          ($_ (nt:require transport-records-join-the-store
                (mc:add $socket "at-transport" (("c" (tensor:from f64 (3) (0.0 0.0 1.0)) "bridge" ())
                                               ("d" (tensor:from f64 (3) (-1.0 0.0 0.0)) "destination" ())))))
          ($out (mc:guest $world $root (str:concat (mat:guest-module $root) "
!(attention-policy \"exposure\" 0)
!(semantic:query \"alpha\" 1 \"similarity\")
!(nt:require transport-matches-the-exact-oracle-on-random-graphs (== (ox:trials 84 8 0) 8))
!(println! (TOTAL (ecan:total (am:bank))))
!(println! TRANSPORT_OK)") $env))
          ($_ (nt:require transport-leaves-the-bank-unchanged
                (mc:has-all $out ("(TOTAL (ECANTotal 0 0 0))" "TRANSPORT_OK")))))
     (mc:stop $server)))

(= (mat:invalid-setting $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-invalid"))
          ($snapshot (path:join (mc:case-dir $world "at-invalid") "attention.metta"))
          ($_ (mc:guest $world $root "!(attention-policy \"mode\" \"attention\")" $env))
          ($saved (fs:read-text $snapshot))
          ($damaged (str:join "(AttentionSetting \"restart\" -1)" (str:split "(AttentionSetting \"restart\" 0.5)" $saved)))
          ($_ (nt:require the-saved-setting-is-there-to-damage (not (== $damaged $saved))))
          ($_ (fs:write $snapshot $damaged))
          ($out (mc:guest $world $root "!(println! (semantic:query \"alpha\" 1))\n!(println! (attention-policy))" $env))
          ($_ (nt:require an-invalid-saved-setting-falls-back-without-overwriting
                (and (mc:has-all $out ("(MemoryHit \"a\"" "(AttentionUnavailable snapshot invalid-setting)"))
                     (== (fs:read-text $snapshot) $damaged)))))
     (mc:stop $server)))

(= (mat:bootstrap $world $service $root $sdk)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-bootstrap"))
          ($probe (nq:path $world "public-attention.metta"))
          ($_ (fs:write $probe "
!(println! (PUBLIC_POLICY (attention-policy)))
!(println! (PUBLIC_SET (attention-policy \"mode\" \"attention\")))
!(println! (PUBLIC_USE (attention-use \"b\" 100)))
!(println! (PUBLIC_QUERY (query \"alpha\" 1 \"attention\")))
!(println! (PUBLIC_CONTEXT (am:context)))
!(println! (PUBLIC_HELP (help \"attention-policy\")))
"))
          ($out (mc:bootstrap $world $root $sdk $probe $env))
          ($_ (nt:require the-attention-tools-work-through-the-bootstrap-and-prompt
                (and (mc:has-all $out ("(PUBLIC_QUERY (MemoryResults ((MemoryHit \"b\"" "(AttentionMemory (Mode \"attention\")"
                                       "co-use-weight"))
                     (not (nt:contains $out "(Error "))))))
     (mc:stop $server)))

(= (mat:beside-engine-state $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-beside"))
          ($engine (path:join (mc:case-dir $world "at-beside") "engine"))
          ($_ (fs:write $engine "cetta\n"))
          ($out (mc:guest $world $root "!(println! (attention-use \"a\"))" $env))
          ($_ (nt:require the-default-snapshot-sits-beside-the-engine-state
                (and (nt:contains $out "(AttentionUsed")
                (and (not (nt:contains $out "AttentionUnavailable"))
                (and (fs:exists (path:join (mc:case-dir $world "at-beside") "attention.metta"))
                     (== (fs:read-text $engine) "cetta\n"))))))
          ($_ (nt:require the-snapshot-is-read-back
                (nt:contains (mc:guest $world $root "!(println! (attention-focus 0))" $env) "(ECANValue \"a\""))))
     (mc:stop $server)))

; Goals are nodes of the graph (src/goal_attention_cetta.metta). Every text
; embeds as "a" does, so each goal has a prior to "a", weight 0.1, both ways,
; and none to "b". From a used "a", two rounds with restart 0.5 bring 0.125 to
; each goal; from "b" nothing reaches either. Co-use then links a goal to "a"
; and the attention moves to it. The worked focus pays its memories one
; exposure; an edited text replaces its priors; recall never sees a goal node;
; a goal off the stack is forgotten.
(= (mat:count $text $needle) (- (size-atom (str:split $needle $text)) 1))
(= (mat:goals $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-goals"))
          ($out (mc:guest $world $root "
!(attention-policy \"sti-half-life\" 0)
!(attention-policy \"mti-half-life\" 0)
!(attention-policy \"lti-half-life\" 0)
!(println! (GRAPH (am:goal-graph ((\"served\" \"served task\") (\"other\" \"other task\")))))
!(println! (PRIORS (am:graph-state (am:bank))))
!(println! (MASSES (am:goal-masses (\"a\") (\"served\" \"other\"))))
!(println! (APART (am:goal-masses (\"b\") (\"served\" \"other\"))))
!(println! (PULSE (am:goal-pulse \"served\")))
!(println! (FOCUS (attention-focus 0)))
!(println! (COUSE (am:goal-co-use \"other\" (\"a\"))))
!(println! (MOVED (am:goal-masses (\"a\") (\"served\" \"other\"))))
!(println! (EDITED (am:goal-graph ((\"served\" \"served task, edited\") (\"other\" \"other task\")))))
!(println! (REPLACED (am:graph-state (am:bank))))
!(attention-policy \"exposure\" 0)
!(println! (RECALL (semantic:query \"alpha\" 0 \"attention\")))
!(println! (DETAIL (attention-last)))
!(println! (FORGET (am:goal-graph ((\"other\" \"other task\")))))
!(println! (LEFT (am:graph-state (am:bank))))
!(println! (ROTATED (am:rotate (1 2 3) 1) (am:rotate (1 2 3) 4) (am:rotate () 2)))" $env))
          ($priors (mc:line $out "(PRIORS "))
          ($replaced (mc:line $out "(REPLACED "))
          ($z (mat:zero))
          ($_ (nt:require a-goal-has-priors-to-the-memories-nearest-its-text
                (and (mc:has-all $priors ("(AttentionGoalPrior \"goal:served\" \"a\" 0.1)" "(AttentionGoalPrior \"goal:other\" \"a\" 0.1)"))
                (and (not (nt:contains $priors "\"b\"")) (not (nt:contains $priors "(AttentionLink"))))))
          ($_ (nt:require attention-reaches-the-goals-a-used-memory-is-near-and-no-other
                (and (mc:has-all (mc:line $out "(MASSES ") ("(\"served\" 0.125)" "(\"other\" 0.125)"))
                     (nt:contains $out "(APART ())"))))
          ($_ (nt:require the-worked-focus-pays-its-memories-one-exposure
                (and (mc:matches? (mc:line $out "(FOCUS ") (mat:ecan "a" "0\\.1" $z $z))
                     (not (nt:contains (mc:line $out "(FOCUS ") "goal:")))))
          ($_ (nt:require co-use-links-a-goal-and-attention-follows-use
                (and (mc:matches? (mc:line $out "(MOVED ") "\\(\"other\" 0\\.2291")
                     (mc:matches? (mc:line $out "(MOVED ") "\\(\"served\" 0\\.02083"))))
          ($_ (nt:require an-edited-text-replaces-its-priors
                (and (== (mat:count $replaced "(AttentionGoalPrior \"goal:served\"") 1)
                (and (== (mat:count $replaced "(AttentionBootstrapped \"goal:served\"") 1)
                (and (nt:contains $replaced (str:sha256 "served task, edited"))
                     (not (nt:contains $replaced (str:sha256 "served task"))))))))
          ($_ (nt:require recall-never-sees-a-goal-node
                (and (nt:contains (mc:line $out "(RECALL ") "(MemoryHit \"a\"")
                (and (not (nt:contains (mc:line $out "(RECALL ") "goal:"))
                     (not (nt:contains (mc:line $out "(DETAIL ") "goal:"))))))
          ($_ (nt:require each-pass-starts-linking-one-goal-further-on
                (nt:contains $out "(ROTATED (2 3 1) (2 3 1) ())")))
          ($_ (nt:require a-goal-off-the-stack-is-forgotten
                (and (not (nt:contains (mc:line $out "(LEFT ") "goal:served"))
                     (mc:has-all (mc:line $out "(LEFT ") ("(AttentionLink \"goal:other\" \"a\" 1" "(AttentionGoalPrior \"goal:other\" \"a\" 0.1)"))))))
     (mc:stop $server)))

; A goal that no memory is near yet is not marked linked: once one is, the
; next pass links it.
(= (mat:goal-retry $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-goal-retry"))
          ($first (mc:guest $world $root "
!(forget \"a\")
!(semantic:query \"alpha\" 0)
!(println! (LONE (am:goal-graph ((\"late\" \"late task\")))))
!(println! (NONE (am:graph-state (am:bank))))" $env))
          ($_ (nt:require a-near-record-joins-the-store
                (mc:add $socket "at-goal-retry" (("c" (tensor:from f64 (3) (1.0 0.0 0.0)) "close to every goal" ())))))
          ($second (mc:guest $world $root "
!(semantic:query \"alpha\" 0)
!(println! (FOUND (am:goal-graph ((\"late\" \"late task\")))))
!(println! (NOW (am:graph-state (am:bank))))
!(forget \"c\")
!(semantic:query \"alpha\" 0)
!(println! (RETIRED (am:graph-state (am:bank))))" $env))
          ($_ (nt:require a-goal-nothing-is-near-is-tried-again
                (and (not (nt:contains (mc:line $first "(NONE ") "goal:late"))
                     (nt:contains (mc:line $second "(NOW ") "(AttentionGoalPrior \"goal:late\" \"c\" 0.1)"))))
          ($_ (nt:require a-retired-memory-takes-the-goal-mark-with-its-prior
                (not (nt:contains (mc:line $second "(RETIRED ") "goal:late")))))
     (mc:stop $server)))

; The kernel pass as the loop runs it (src/goal_attention_cetta.metta), one
; process per stretch of turns, each turn opened by am:begin-turn. Both goals'
; texts embed next to "a": using "a" lifts both above what decay leaves (0.3 to
; 0.31, not 0.285), using "b" lifts neither (0.2945). Every turn here ends in a
; rest that names no goal: work on a focus that held through the turn is credited
; to it, raises it, and still sends the other goal a share through "a" (0.2839,
; not 0.2798); after a restart the first turn is credited to the focus it starts
; under. A goal dropped and written again starts
; afresh: its first use is credited again, with weight 1. A turn that switches
; the focus credits nobody, and a continuation seeds what it uses itself and
; nothing its turn gave before the pass.
(= (mat:goal-line $name) (str:join "" ("(goal " $name " Work sti:0.3 lti:0.0 vibes:() blocked-by:none last-verified:never note:\"" $name " task\")")))
(= (mat:goal-turn $world $root $env $forms)
   (mc:guest $world $root (str:join "" ("!(import! &self " (repr (path:join $root "src/goal_attention_cetta.metta")) ")\n" $forms)) $env))
(= (mat:goal-pass $world $service $root)
   (let* (((OpenCase $server $socket $config $base) (mc:open-case $world $service "at-goal-pass"))
          ($goals (path:join (mc:case-dir $world "at-goal-pass") "goals.metta"))
          ($_ (fs:write $goals (str:join "\n" (";; test stack" (mat:goal-line "served") (mat:goal-line "other") ""))))
          ($env (cons-atom ("METTACLAW_GOALS_PATH" $goals) $base))
          ($turn "!(ga:begin-turn)\n")
          ($note "!(gk:rested)\n!(println! (NOTED (ga:note-work \"((COMMAND_RETURN: ((attention-use \\\"x\\\") \\\"\\\")))\")))\n")
          ($pass "!(println! (PASSED (ga:kernel-pass)))\n")
          ($first (mat:goal-turn $world $root $env (str:join "" ($turn "!(attention-use \"a\")\n" $note $pass))))
          ($one (fs:read-text $goals))
          ($second (mat:goal-turn $world $root $env (str:join "" ($turn "!(attention-use \"b\")\n" $note $pass))))
          ($two (fs:read-text $goals))
          ($third (mat:goal-turn $world $root $env (str:join "" ($turn "!(println! (FOCUSED (gk:goal-focus \"served\")))\n" $note
                     $turn "!(attention-use \"a\")\n" $note $pass "!(println! (LINKED (am:graph-state (am:bank))))\n"))))
          ($three (fs:read-text $goals))
          ($fourth (mat:goal-turn $world $root $env (str:join "" ($turn "!(attention-use \"a\")\n" $note
                     "!(println! (RESTARTED (am:graph-state (am:bank))))\n"
                     $turn "!(println! (DROPPED (gk:goal-drop \"served\" \"retired\")))\n" $note
                     "!(println! (GONE (am:graph-state (am:bank))))\n"
                     "!(println! (AGAIN (gk:goal-write " (repr (mat:goal-line "served")) ")))\n"
                     "!(println! (REFOCUSED (gk:goal-focus \"served\")))\n"
                     $turn "!(attention-use \"a\")\n" $note $pass "!(println! (FRESH (am:graph-state (am:bank))))\n"))))
          ($fifth (mat:goal-turn $world $root $env (str:join "" ($turn $note $turn "!(attention-use \"b\")\n"
                     "!(println! (SWITCHED (gk:goal-focus \"other\")))\n" $note "!(println! (UNCREDITED (am:graph-state (am:bank))))\n"
                     $pass $turn $note "!(println! (EMPTY (get-state &ga-used)))\n"
                     $turn "!(attention-use \"b\")\n" $note "!(println! (CARRIED (get-state &ga-used)))\n"))))
          ($_ (nt:require using-a-memory-that-serves-the-goals-lifts-them
                (and (nt:contains $first "(PASSED \"goal-kernel: 2 goals")
                (and (nt:contains $one "(goal served Work sti:0.31 ") (nt:contains $one "(goal other Work sti:0.31 ")))))
          ($_ (nt:require using-a-memory-that-serves-no-goal-lifts-none
                (and (nt:contains $two "(goal served Work sti:0.2945 ") (nt:contains $two "(goal other Work sti:0.2945 "))))
          ($_ (nt:require work-on-the-focus-is-credited-to-it-and-the-rest-still-get-a-share
                (and (nt:contains $third "(FOCUSED \"goal-focus: served")
                (and (nt:contains $three "(goal served Work sti:0.6698 ")
                (and (nt:contains $three "(goal other Work sti:0.2839 ")
                     (mc:has-all (mc:line $third "(LINKED ") ("(AttentionLink \"goal:served\" \"a\" 1)" "(AttentionGoalPrior \"goal:served\" \"a\" 0.1)")))))))
          ($_ (nt:require the-first-turn-after-a-restart-is-credited-to-the-focus-it-starts-under
                (nt:contains (mc:line $fourth "(RESTARTED ") "(AttentionLink \"goal:served\" \"a\" 2)")))
          ($_ (nt:require a-dropped-goal-is-forgotten-and-written-again-starts-afresh
                (and (nt:contains $fourth "(DROPPED \"goal served composted")
                (and (not (nt:contains (mc:line $fourth "(GONE ") "goal:served"))
                     (mc:has-all (mc:line $fourth "(FRESH ") ("(AttentionLink \"goal:served\" \"a\" 1)" "(AttentionGoalPrior \"goal:served\" \"a\" 0.1)"))))))
          ($_ (nt:require a-turn-that-switches-the-focus-credits-nobody
                (and (nt:contains $fifth "(SWITCHED \"goal-focus: other")
                (and (not (nt:contains (mc:line $fifth "(UNCREDITED ") "(AttentionLink \"goal:other\" \"b\""))
                     (not (nt:contains (mc:line $fifth "(UNCREDITED ") "(AttentionLink \"goal:served\" \"b\""))))))
          ($_ (nt:require a-continuation-seeds-what-it-uses-and-nothing-before
                (and (nt:contains $fifth "(EMPTY ())") (nt:contains $fifth "(CARRIED (\"b\"))")))))
     (mc:stop $server)))

; The rest that ends a stretch of work says which goals the memories it used
; belong to: until then they are owed, then they go to the goals it names and
; not to the focus, or to the focus when it names none. A turn noted twice counts
; once, a memory forgotten before the rest is linked to nothing, and while the
; end of the stretch can't be written, or its goals can't be read, its memories
; stay owed. A goal dropped before the rest may be named by it, but nothing is
; linked to it; one written again in the same batch is.
(= (mat:goal-report $world $service $root)
   (let* (((OpenCase $server $socket $config $base) (mc:open-case $world $service "at-goal-report"))
          ($goals (path:join (mc:case-dir $world "at-goal-report") "goals.metta"))
          ($_ (fs:write $goals (str:join "\n" (";; test stack" (mat:goal-line "served") (mat:goal-line "other") ""))))
          ($env (cons-atom ("METTACLAW_GOALS_PATH" $goals) $base))
          ($turn "!(ga:begin-turn)\n")
          ($work "!(println! (NOTED (ga:note-work \"((COMMAND_RETURN: ((attention-use \\\"x\\\") \\\"\\\")))\")))\n")
          ($rest "!(println! (NOTED (ga:note-work \"((COMMAND_RETURN: ((rest 60) \\\"\\\")))\")))\n")
          ($blocked (repr (path:join (mc:case-dir $world "at-goal-report") "goals_kernel.json.tmp")))
          ($line (repr (mat:goal-line "other"))) ($third (repr (mat:goal-line "third")))
          ($other "!(gk:rested)\n!(println! (SAID (gk:rest-report \"other: yes\")))\n")
          ($served "!(gk:rested)\n!(println! (SAID (gk:rest-report \"served: yes\")))\n")
          ($out (mat:goal-turn $world $root $env (str:join "" ("!(println! (FOCUSED (gk:goal-focus \"served\")))\n"
                  $turn "!(attention-use \"a\")\n" $work "!(println! (OWED (am:graph-state (am:bank))))\n"
                  $turn $other $rest $rest $other $rest "!(println! (NAMED (am:graph-state (am:bank))))\n"
                  $turn "!(attention-use \"b\")\n" "!(gk:rested)\n" $work "!(println! (UNNAMED (am:graph-state (am:bank))))\n"
                  $turn "!(attention-use \"a\")\n" $work "!(println! (GONE (forget \"a\")))\n"
                  $turn $served $rest "!(println! (FORGOTTEN (am:graph-state (am:bank))))\n"
                  $turn "!(attention-use \"b\")\n" $work "!(fs:make-directories " $blocked " 448)\n"
                  $turn $other $rest "!(println! (BLOCKED (am:graph-state (am:bank))))\n!(fs:remove-directory " $blocked ")\n"
                  $turn $other $rest "!(println! (WRITTEN (am:graph-state (am:bank))))\n"
                  $turn "!(attention-use \"b\")\n" $other $work $work "!(println! (OPEN (gk:stretch-worked? (gk:state (gv:path)))))\n"
                  $turn "!(attention-use \"b\")\n!(gk:goal-drop \"served\" \"retired\")\n" $work
                  $turn $served $rest "!(println! (DROPPED (am:graph-state (am:bank))))\n"
                  $turn "!(gk:goal-drop \"other\" \"retired\")\n" $work "!(println! (PARTED (am:graph-state (am:bank))))\n"
                  $turn "!(attention-use \"b\")\n!(gk:goal-write " $line ")\n!(gk:goal-drop \"other\" \"again\")\n!(gk:goal-write " $line ")\n"
                  $other $work "!(println! (REWRITTEN (am:graph-state (am:bank))))\n"
                  $turn "!(attention-use \"b\")\n!(gk:goal-write " $third ")\n" $work $turn "!(gk:rested)\n!(gk:rest-report \"third: yes\")\n!(bind! &goals (new-state (fs:read-text (gv:path))))\n!(fs:write (gv:path) \"(goal broken\")\n" $rest
                  "!(fs:write (gv:path) (get-state &goals))\n!(println! (UNREAD (am:graph-state (am:bank))))\n"
                  $turn "!(gk:rested)\n!(gk:rest-report \"third: yes\")\n" $rest "!(println! (READ (am:graph-state (am:bank))))\n"))))
          ($named (mc:line $out "(NAMED ")) ($unnamed (mc:line $out "(UNNAMED ")) ($forgotten (mc:line $out "(FORGOTTEN "))
          ($still (mc:line $out "(BLOCKED "))
          ($_ (nt:require the-memories-of-a-stretch-go-to-the-goals-its-rest-names
                (and (nt:contains $out "(SAID (helped \"other: yes\"))")
                (and (not (nt:contains (mc:line $out "(OWED ") "(AttentionLink \"goal:"))
                (and (nt:contains $named "(AttentionLink \"goal:other\" \"a\" 1)")
                     (not (nt:contains $named "(AttentionLink \"goal:served\"")))))))
          ($_ (nt:require a-rest-that-names-no-goal-leaves-them-to-the-focus
                (and (nt:contains $unnamed "(AttentionLink \"goal:served\" \"b\" 1)")
                     (not (nt:contains $unnamed "(AttentionLink \"goal:other\" \"b\"")))))
          ($_ (nt:require a-memory-forgotten-before-the-rest-is-linked-to-nothing
                (and (nt:contains $forgotten "(AttentionLink \"goal:served\" \"b\" 1)")
                     (not (nt:contains $forgotten "\"a\"")))))
          ($_ (nt:require memories-stay-owed-while-the-end-of-a-stretch-cannot-be-written
                (and (nt:contains $out "(GOAL_STATE_NOT_WRITTEN (Error gk:note-work ")
                (and (not (nt:contains $still "(AttentionLink \"goal:other\""))
                     (nt:contains (mc:line $out "(WRITTEN ") "(AttentionLink \"goal:other\" \"b\" 1)")))))
          ($_ (nt:require a-turn-noted-again-opens-no-new-stretch (nt:contains $out "(OPEN false)")))
          ($_ (nt:require a-goal-dropped-before-the-rest-is-linked-to-nothing
                (and (not (nt:contains $out "helped-not-counted"))
                (and (nt:contains (mc:line $out "(DROPPED ") "\"goal:other\"")
                     (not (nt:contains (mc:line $out "(DROPPED ") "\"goal:served\""))))))
          ($_ (nt:require a-goal-written-again-beside-its-rest-keeps-its-new-links
                (and (not (nt:contains (mc:line $out "(PARTED ") "\"goal:other\""))
                     (nt:contains (mc:line $out "(REWRITTEN ") "(AttentionLink \"goal:other\" \"b\" 1)"))))
          ($_ (nt:require memories-stay-owed-while-the-goals-cannot-be-read
                (and (not (nt:contains (mc:line $out "(UNREAD ") "(AttentionLink \"goal:third\""))
                     (nt:contains (mc:line $out "(READ ") "(AttentionLink \"goal:third\" \"b\" 1)")))))
     (mc:stop $server)))

; Every goal's prior leads to "a", so the attention that reaches "third", which
; no work is for, can be computed by hand: 0.2 times its mass after two rounds
; with restart 0.5 from the seeds, the goals the work was for and the memories it
; used. Two goals named together pay "a" one exposure between them, a goal's
; other memories draw attention away from "a", and a memory forgotten before the
; pass is no seed.
(= (mat:goal-spread $world $service $root)
   (let* (((OpenCase $server $socket $config $base) (mc:open-case $world $service "at-goal-spread"))
          ($goals (path:join (mc:case-dir $world "at-goal-spread") "goals.metta"))
          ($_ (fs:write $goals (str:join "\n" (";; test stack" (mat:goal-line "served") (mat:goal-line "other") (mat:goal-line "third") ""))))
          ($env (cons-atom ("METTACLAW_GOALS_PATH" $goals) $base))
          ($work "!(ga:note-work \"((COMMAND_RETURN: ((attention-use \\\"x\\\") \\\"\\\")))\")\n")
          ($rest (str:concat $work "!(println! (PLAN (ga:plan (gv:path))))\n!(ga:kernel-pass)\n"))
          ($served "!(gk:rested)\n!(gk:rest-report \"served: yes\")\n") ($turn "!(ga:begin-turn)\n")
          ($out (mat:goal-turn $world $root $env (str:join "" (
                  "!(attention-policy \"sti-half-life\" 0)\n!(attention-policy \"mti-half-life\" 0)\n!(attention-policy \"lti-half-life\" 0)\n"
                  $turn "!(attention-use \"a\")\n!(gk:rested)\n!(gk:rest-report \"served: yes, other: no\")\n" $rest "!(println! (PAID (attention-focus 0)))\n"
                  $turn "!(attention-use \"b\")\n" $served $rest $turn "!(attention-use \"a\")\n" $served $rest
                  $turn "!(attention-use \"a\")\n!(attention-use \"b\")\n" $work $turn "!(forget \"b\")\n" $served $rest))))
          ($plans (cdr-atom (str:split "(PLAN " $out))) ($z (mat:zero))
          ($_ (nt:require goals-named-together-pay-their-memories-one-exposure-between-them
                (mc:matches? (mc:line $out "(PAID ") "\"a\" 1\\.1\\b")))
          ($_ (nt:require the-spread-starts-from-the-goals-served-and-the-memories-still-there
                (and (== (size-atom $plans) 4)
                (and (nt:contains (index-atom $plans 0) "(\"third\" 0.0021739")
                (and (nt:contains (index-atom $plans 2) "(\"third\" 0.0012707")
                     (nt:contains (index-atom $plans 3) "(\"third\" 0.0011627")))))))
     (mc:stop $server)))

; A stalled embedder costs a pass its embedding budget, not the request
; timeout: three new goals against a peer that takes 5 s a reply give up after
; about 2 s rather than 15, mark nothing linked, and are tried again later. The
; peer is then answered once at full speed, so later cases find it idle.
(= (mat:goal-stall $world $service $root)
   (let* (((OpenCase $server $socket $config $env) (mc:open-case $world $service "at-goal-stall"))
          ($_ (fs:write (nq:path $world "delay-ms") "5000"))
          ($out (mc:guest $world $root "
!(println! (STALLED (let* (($t0 (system:monotonic-ns))
                           ($r (am:goal-graph ((\"g1\" \"one\") (\"g2\" \"two\") (\"g3\" \"three\"))))
                           ($t1 (system:monotonic-ns)))
                      ($r (/ (- $t1 $t0) 1000000)))))
!(println! (UNMARKED (am:graph-state (am:bank))))" $env))
          ($_ (fs:write (nq:path $world "delay-ms") "0"))
          ($drained (mc:guest $world $root "!(println! (DRAINED (semantic:query \"alpha\" 1 \"similarity\")))" $env))
          ($_ (nt:require a-stalled-embedder-costs-a-pass-its-budget-not-the-timeout
                (and (mc:matches? (mc:line $out "(STALLED ") "^\\(true [2-9][0-9]{3}(?:\\.[0-9]+)?\\)\\)")
                (and (not (nt:contains (mc:line $out "(UNMARKED ") "goal:"))
                     (nt:contains $drained "(DRAINED (MemoryResults"))))))
     (mc:stop $server)))

(= (mat:run $world $service $root $sdk)
   (let* (($_ (mat:modes $world $service $root))
          ($_ (mat:certified $world $service $root))
          ($_ (mat:spread $world $service $root))
          ($_ (mat:exposure $world $service $root))
          ($_ (mat:bad-arguments $world $service $root))
          ($_ (mat:copies $world $service $root))
          ($_ (mat:bootstrap-links $world $service $root))
          ($_ (mat:pulse $world $service $root))
          ($_ (mat:read-bootstrap $world $service $root))
          ($_ (mat:corrupt $world $service $root))
          ($_ (mat:health $world $service $root))
          ($_ (mat:co-use $world $service $root))
          ($_ (mat:transport $world $service $root))
          ($_ (mat:invalid-setting $world $service $root))
          ($_ (mat:bootstrap $world $service $root $sdk))
          ($_ (mat:beside-engine-state $world $service $root))
          ($_ (mat:goals $world $service $root))
          ($_ (mat:goal-retry $world $service $root))
          ($_ (mat:goal-pass $world $service $root))
          ($_ (mat:goal-report $world $service $root))
          ($_ (mat:goal-spread $world $service $root))
          ($_ (mat:goal-stall $world $service $root)))
     True))
