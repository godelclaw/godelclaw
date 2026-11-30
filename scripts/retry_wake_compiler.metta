; Native RetryWake .module reader and artifact renderer.
;
; (rwc:read-module PATH) reads PATH once as raw text, then parses and hashes
; that identical snapshot with CeTTa's module-core-reader. It returns either
; RetryWakeModelV1 or RetryWakeRefusedV1. A model contains the raw-source
; SHA-256, constructor-order request/call vocabularies, transitions, active
; classifiers and terminal classifiers. Each transition is
;   (RetryWakeTransitionV1 REQUEST CALL RESULT ORIGINATING-RULE-ID)
; and each classifier is (RetryWakeClassifierV1 STATE BOOL). All names are
; strings; transitions and classifiers retain source rule order.
;
; (rwc:model-metta MODEL) and (rwc:model-json MODEL) are pure byte-for-byte
; renderers for the checked-in native artifacts. (rwc:artifacts MODEL) returns
; ((relative-path text) ...) for those two artifacts only. The Python model and
; generator remain references; this bounded port does not rewrite them.
!(import! &self (library lib_module))
!(import! &self (library fs))
!(import! &self (library json))
!(import! &self (library str))

(= (rwc:refused $reason) (RetryWakeRefusedV1 $reason))
(= (rwc:requests)
   ("RequestPending" "RequestCompleted" "RequestFailed" "RequestUnknown"))
(= (rwc:calls)
   ("CallAbsent" "CallClaimed" "CallSubmitted" "CallCompleted" "CallFailed" "CallUncertain"))
(= (rwc:flags) ("FlagFalse" "FlagTrue"))

(= (rwc:member? $item $items)
   (if (== $items ()) False
     (if (== $item (car-atom $items)) True (rwc:member? $item (cdr-atom $items)))))

; The carrier declarations are a set; constructor declaration order remains
; significant below, just as it is in the Python reference adapter.
(= (rwc:types-ok? $types $seen)
   (case $types
     ((LNil (== (size-atom $seen) 3))
      ((LCons (TypeDecl $name $carrier) $tail)
       (if (and (== (get-type $name) String)
                (and (rwc:member? ($name $carrier)
                       (("RequestState" CarrierAst) ("CallState" CarrierAst) ("Flag" CarrierAst)))
                     (not (rwc:member? $name $seen))))
         (rwc:types-ok? $tail (cons-atom $name $seen)) False))
      ($other False))))

(= (rwc:parameters? $parameters $expected)
   (case $parameters
     ((LNil (== $expected ()))
      ((LCons (TermSimple $label (TBase $actual)) $tail)
       (if (== $expected ()) False
         (if (== $actual (car-atom $expected))
           (rwc:parameters? $tail (cdr-atom $expected)) False)))
      ($other False))))

(= (rwc:operation-signature? $name $category $parameters)
   (case ($name $category)
     ((("Reconcile" "CallState") (rwc:parameters? $parameters ("RequestState" "CallState")))
      (("IsActive" "Flag") (rwc:parameters? $parameters ("CallState")))
      (("IsTerminal" "Flag") (rwc:parameters? $parameters ("RequestState")))
      ($other False))))

(= (rwc:add-term (RetryWakeTermsV1 $requests $calls $flags) $rule)
   (case $rule
     (((GrammarRule $name $category $parameters $syntax $external)
       (if (or (not (== (get-type $name) String)) (not (== (get-type $category) String)))
         (rwc:refused constructor-names-must-be-text)
         (if (rwc:member? $name ("Reconcile" "IsActive" "IsTerminal"))
           (if (rwc:operation-signature? $name $category $parameters)
             (RetryWakeTermsV1 $requests $calls $flags)
             (rwc:refused unsupported-operation-signature))
           (if (and (== $parameters LNil)
                    (rwc:member? $category ("RequestState" "CallState" "Flag")))
             (if (== $category "RequestState")
               (RetryWakeTermsV1 (union-atom $requests ($name)) $calls $flags)
               (if (== $category "CallState")
                 (RetryWakeTermsV1 $requests (union-atom $calls ($name)) $flags)
                 (RetryWakeTermsV1 $requests $calls (union-atom $flags ($name)))))
             (rwc:refused unsupported-finite-constructor)))))
      ($other (rwc:refused malformed-grammar-rule)))))

(= (rwc:read-terms-loop $source $terms)
   (case $source
     ((LNil $terms)
      ((LCons $rule $tail)
       (case (rwc:add-term $terms $rule)
         (((RetryWakeRefusedV1 $reason) (RetryWakeRefusedV1 $reason))
          ($next (rwc:read-terms-loop $tail $next)))))
      ($other (rwc:refused malformed-grammar-list)))))
(= (rwc:read-terms $rules)
   (rwc:read-terms-loop $rules (RetryWakeTermsV1 () () ())))

; OriginViewV1 occurrences are triples whose third field is the exact source
; rule. Compare the complete sequence, not only rule names or a subset.
(= (rwc:origins-match? $origins $rules)
   (case ($origins $rules)
     (((LNil LNil) True)
      (((LCons $occurrence $origin-tail) (LCons $rule $rule-tail))
       (case $occurrence
         ((($tag $origin-rule $source-rule)
           (if (== $source-rule $rule)
             (rwc:origins-match? $origin-tail $rule-tail) False))
          ($bad False))))
      ($other False))))

(= (rwc:classifier-member? $state $rows)
   (if (== $rows ()) False
     (let (RetryWakeClassifierV1 $present $value) (car-atom $rows)
       (if (== $state $present) True (rwc:classifier-member? $state (cdr-atom $rows))))))
(= (rwc:transition-member? $request $call $rows)
   (if (== $rows ()) False
     (let (RetryWakeTransitionV1 $r $c $result $id) (car-atom $rows)
       (if (and (== $request $r) (== $call $c)) True
         (rwc:transition-member? $request $call (cdr-atom $rows))))))

(= (rwc:add-transition (RetryWakeRulesV1 $transitions $active $terminal)
                        $id $request $call $result)
   (if (or (not (== (get-type $id) String))
           (or (not (rwc:member? $request (rwc:requests)))
               (or (not (rwc:member? $call (rwc:calls)))
                   (not (rwc:member? $result (rwc:calls))))))
     (rwc:refused wrongly-sorted-reconciliation)
     (if (rwc:transition-member? $request $call $transitions)
       (rwc:refused overlapping-reconciliation)
       (RetryWakeRulesV1
         (union-atom $transitions ((RetryWakeTransitionV1 $request $call $result $id)))
         $active $terminal))))

(= (rwc:add-classifier (RetryWakeRulesV1 $transitions $active $terminal)
                        $kind $state $value)
   (let* (($domain (if (== $kind active) (rwc:calls) (rwc:requests)))
          ($rows (if (== $kind active) $active $terminal)))
     (if (not (rwc:member? $state $domain))
       (rwc:refused wrongly-sorted-classification)
       (if (rwc:classifier-member? $state $rows)
         (rwc:refused overlapping-classification)
         (if (== $kind active)
           (RetryWakeRulesV1 $transitions
             (union-atom $active ((RetryWakeClassifierV1 $state $value))) $terminal)
           (RetryWakeRulesV1 $transitions $active
             (union-atom $terminal ((RetryWakeClassifierV1 $state $value)))))))))

(= (rwc:add-rule $rules $rule)
   (case $rule
     (((RewriteRule $id LNil LNil
         (PApp "Reconcile"
           (LCons (PApp $request LNil) (LCons (PApp $call LNil) LNil)))
         (PApp $result LNil))
       (rwc:add-transition $rules $id $request $call $result))
      ((RewriteRule $id LNil LNil
         (PApp "IsActive" (LCons (PApp $state LNil) LNil))
         (PApp $flag LNil))
       (case $flag
         (("FlagFalse" (rwc:add-classifier $rules active $state False))
          ("FlagTrue" (rwc:add-classifier $rules active $state True))
          ($bad (rwc:refused invalid-active-classification)))))
      ((RewriteRule $id LNil LNil
         (PApp "IsTerminal" (LCons (PApp $state LNil) LNil))
         (PApp $flag LNil))
       (case $flag
         (("FlagFalse" (rwc:add-classifier $rules terminal $state False))
          ("FlagTrue" (rwc:add-classifier $rules terminal $state True))
          ($bad (rwc:refused invalid-terminal-classification)))))
      ($other (rwc:refused unsupported-source-rule)))))

(= (rwc:read-rules-loop $source $rules)
   (case $source
     ((LNil $rules)
      ((LCons $rule $tail)
       (case (rwc:add-rule $rules $rule)
         (((RetryWakeRefusedV1 $reason) (RetryWakeRefusedV1 $reason))
          ($next (rwc:read-rules-loop $tail $next)))))
      ($other (rwc:refused malformed-source-rule-list)))))

(= (rwc:finish-model $digest $rules)
   (case $rules
     (((RetryWakeRulesV1 $transitions $active $terminal)
       (if (and (== (size-atom $transitions) 24)
                (and (== (size-atom $active) 6) (== (size-atom $terminal) 4)))
         (RetryWakeModelV1 $digest (rwc:requests) (rwc:calls)
                           $transitions $active $terminal)
         (rwc:refused incomplete-finite-model)))
      ($refusal $refusal))))

(= (rwc:compile-view $digest $view)
   (case $view
     (((ModuleRewriteRulesV1
         (GSLTLanguageDefWireV1 $name $types $terms LNil $rules) $origins)
       (if (not (rwc:types-ok? $types ()))
         (rwc:refused unsupported-state-carriers)
         (case (rwc:read-terms $terms)
           (((RetryWakeTermsV1 $requests $calls $flags)
             (if (or (not (== $requests (rwc:requests)))
                     (or (not (== $calls (rwc:calls))) (not (== $flags (rwc:flags)))))
               (rwc:refused unsupported-finite-vocabulary-or-order)
               (if (not (rwc:origins-match? $origins $rules))
                 (rwc:refused rule-origins-do-not-cover-source-rules)
                 (rwc:finish-model $digest
                   (rwc:read-rules-loop $rules (RetryWakeRulesV1 () () ()))))))
            ($refusal $refusal)))))
      ($other (rwc:refused expected-one-elaborated-rule-bundle)))))

(= (rwc:read-module $path)
   (case (fs:read-text-result $path 0 "raw")
     ((("ok" $raw)
       (let* (($reader (langdef:load-baked-parser "module-core-reader"))
              ($document (module:read-text $reader "retry-wake" $raw))
              ($digest (str:sha256 $raw))
              ($closed (langdef:close-parser $reader)))
         (case $document
           (((Error $call $reason) (rwc:refused module-read-failed))
            ($source
              (let* (($theory (module:assemble $source "RetryWake" LNil LNil
                                               OriginViewV1 "godelclaw-retry-wake:v2"))
                     ($view (module:rewrite-rules $theory "RetryWake")))
                (rwc:compile-view $digest $view)))))))
      ($failure (rwc:refused module-read-failed)))))

; Python's short(): remove Request, then Call, and lowercase the remainder.
(= (rwc:short $name)
   (let* (($requestless
            (if (str:starts-with $name "Request")
              (str:byte-slice $name 7 (str:byte-length $name)) $name))
          ($callless
            (if (str:starts-with $requestless "Call")
              (str:byte-slice $requestless 4 (str:byte-length $requestless)) $requestless)))
     (str:python-lower $callless)))

(= (rwc:transition-lines $rows)
   (if (== $rows ()) ""
     (let (RetryWakeTransitionV1 $request $call $result $id) (car-atom $rows)
       (str:concat
         (str:join "" ("(= (gc:reconcile " (rwc:short $request) " " (rwc:short $call)
                       ") " (rwc:short $result) ")\n"))
         (rwc:transition-lines (cdr-atom $rows))))))

(= (rwc:known-guard $states)
   (if (== $states ()) "False"
     (str:join "" ("(or (== $state " (rwc:short (car-atom $states)) ") "
                    (rwc:known-guard (cdr-atom $states)) ")"))))
(= (rwc:known-line $kind $states)
   (str:join "" ("(= (gc:known-" $kind " $state) " (rwc:known-guard $states) ")\n")))

(= (rwc:active-lines $rows)
   (if (== $rows ()) ""
     (let (RetryWakeClassifierV1 $state $value) (car-atom $rows)
       (str:concat
         (str:join "" ("(= (gc:active " (rwc:short $state) ") "
                        (if $value "active" "inactive") ")\n"))
         (rwc:active-lines (cdr-atom $rows))))))
(= (rwc:terminal-lines $rows)
   (if (== $rows ()) ""
     (let (RetryWakeClassifierV1 $state $value) (car-atom $rows)
       (str:concat
         (str:join "" ("(= (gc:terminal " (rwc:short $state) ") "
                        (if $value "terminal" "pending") ")\n"))
         (rwc:terminal-lines (cdr-atom $rows))))))

(= (rwc:model-metta (RetryWakeModelV1 $digest $requests $calls $transitions $active $terminal))
   (str:join ""
     ("; Generated from RetryWake.module; every head is disjoint.\n"
      "; No default transition; gc:decide reports unmodelled states explicitly.\n"
      "(= (gc:module-digest) \"" $digest "\")\n"
      (rwc:transition-lines $transitions)
      (rwc:known-line "request" $requests)
      (rwc:known-line "call" $calls)
      "(= (gc:decide $request $call) (if (and (gc:known-request $request) (gc:known-call $call)) (GcModelDecisionV2 $request $call (gc:reconcile $request $call)) (GcModelInapplicableV2 $request $call)))\n"
      (rwc:active-lines $active)
      (rwc:terminal-lines $terminal))))

(= (rwc:classifier-pairs $rows)
   (map-atom $rows $row
     (let (RetryWakeClassifierV1 $state $value) $row (JsonPair $state $value))))
(= (rwc:transition-json-rows $rows)
   (map-atom $rows $row
     (let (RetryWakeTransitionV1 $request $call $result $id) $row
       (JsonArray ($request $call $result $id)))))

(= (rwc:model-json (RetryWakeModelV1 $digest $requests $calls $transitions $active $terminal))
   (str:concat
     (json:stringify-python-with
       (JsonObject
         ((JsonPair "active" (JsonObject (rwc:classifier-pairs $active)))
          (JsonPair "calls" (JsonArray $calls))
          (JsonPair "module_sha256" $digest)
          (JsonPair "requests" (JsonArray $requests))
          (JsonPair "terminal" (JsonObject (rwc:classifier-pairs $terminal)))
          (JsonPair "transitions" (JsonArray (rwc:transition-json-rows $transitions)))))
       ((ensure-ascii True) (sort-keys True) (indent 2)))
     "\n"))

(= (rwc:artifacts $model)
   (("verification/RetryWakeModel.metta" (rwc:model-metta $model))
    ("verification/RetryWake.model.json" (rwc:model-json $model))))
