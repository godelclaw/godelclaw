; Compile once for an installed runner. Source experiments can use
; intent:compile directly to pick up a changed theory.
!(import! &self ./intent.metta)
!(import! &self (library system))
!(import! &self (library path))
!(let $rules (intent:compile (path:join (system:entry-directory) "Plan.module") "Intent")
   (if (== (get-type $rules) String)
     (system:write stdout $rules)
     (system:exit 1)))
