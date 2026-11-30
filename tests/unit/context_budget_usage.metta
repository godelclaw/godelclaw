!(import! &self ../task_context_fixture.metta)
!(import! &self ../../src/task_context_cetta.metta)
!(import! &self ../../src/task_context_views.metta)
!(import! &self ../../src/request_state_cetta.metta)
!(import! &self ../../src/completion_effects_cetta.metta)

; The model's calibration file gives its ratio.
!(let* (($_ (tcf:fresh "calibration"))
        ($path (path:join (nt:required-env "HOME") "context-token-calibration.json"))
        ($usage (json:parse "{\"input_tokens\":10,\"cache_read_input_tokens\":90}"))
        ($_ (effects:calibrate-at 1000 $usage "fixture-model" $path))
        ($calibrated (context:ratio "fixture-model"))
        ($separate (context:ratio "other-model")))
   (nt:require calibration-includes-cached-input-and-stays-with-its-model
     (and (== $calibrated 10.0) (== $separate 2.5))))

(= (cbu:budget-rows $base $capacity)
   (let* (($text (task:budget-context $base "guide" "operator-event" $capacity 2.5))
          ($parts (str:split "TASK_CONTEXT " $text)))
     (if (== (size-atom $parts) 2)
       (size-atom (task:items (json-parse (index-atom $parts 1)) "transcript")) -1)))

; The same captured conversation at the window boundary. The prefix is 46
; UTF-8 bytes, costing 19 estimated tokens at this ratio, plus the fixed
; 128-token reserve. Counting characters makes the short window fit too.
!(let* (($_ (tcf:fresh "context-budget-boundary"))
        ($_ (tcf:call-turn (("read-file" "source")) ("Retained output λ🙂.")))
        ($view (task:conversation-view "guide" "operator-event"))
        ($count (size-atom (task:items $view "transcript")))
        ($cost (context:measure $view 2.5))
        ($prefix "{\"retrieve\":[\"task-read\",\"evidence-λ🙂\",0]}")
        ($_ (context:budget (+ $cost 50)))
        ($fits (cbu:budget-rows $prefix (repr (+ $cost 147))))
        ($short (cbu:budget-rows $prefix (repr (+ $cost 146))))
        ($_ (nt:require window-reserves-prefix-bytes-and-fixed-overhead
              (and (> $count 0) (and (== $fits $count) (and (>= $short 0) (< $short $count))))))
        ($unknown (cbu:budget-rows $prefix ""))
        ($_ (context:budget (- $cost 1)))
        ($limited (cbu:budget-rows $prefix ""))
        ($large (cbu:budget-rows $prefix (repr (+ $cost 500))))
        ($_ (context:full)))
   (nt:require explicit-target-still-applies-without-a-reported-window
     (and (== $unknown $count) (and (>= $limited 0) (and (< $limited $count) (== $large $limited))))))

!(let* (($_ (tcf:stop)) ($_ (nt:all-ran 3))) (println! UNIT_CONTEXT_BUDGET_USAGE_OK))
