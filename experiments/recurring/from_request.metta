; The provider fixture extracts only the cache diagnostic and current
; version from the request. An absent observation supplies no reason.
!(import! &self ./recall.metta)
!(import! &self ../../src/cli_values_cetta.metta)
!(let ($old $current) (cli:strings (system:args))
   (let $evidence (if (== $old "") () ((Cache (Seen $old))))
     (system:write stdout (if (rec:ruled-out $evidence ((Cache (Seen $current))) Build Cached)
                            "Direct" "Cached"))))
