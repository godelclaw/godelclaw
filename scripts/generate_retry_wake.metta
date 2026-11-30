; Generate RetryWake's native executable model and JSON manifest in process.
;
;   cetta --lang petta --profile extended scripts/generate_retry_wake.metta
;   cetta --lang petta --profile extended scripts/generate_retry_wake.metta --check
;
; The running engine must be the bundle selected by CETTA_REF. --check writes
; nothing and exits 1 naming stale artifacts; invalid arguments, an unverified
; engine, an invalid module, or a write failure exits 2. Unlike the Python
; reference, no --cetta or --output option is needed: there is no child engine
; or temporary module-export directory in this native entrypoint.
!(import! &self ./scripts/retry_wake_compiler.metta)
!(import! &self (library path))
!(import! &self (library system))

(= (rwgen:root) (path:dirname (system:entry-directory)))
(= (rwgen:at $relative) (path:join (rwgen:root) $relative))
(= (rwgen:refuse $why)
   (progn (system:write stderr (str:concat "REFUSE: " (str:concat $why "\n")))
          (system:exit 2)))
(= (rwgen:require $ok $why) (if $ok True (rwgen:refuse $why)))

; Verify both the manifest's executable digest and its source revision. This
; intentionally checks the running bundle, never a live engine by assumption.
(= (rwgen:engine-revision)
   (let* (($exe (system:executable))
          ($_ (rwgen:require (== (get-type $exe) String)
                "the running engine cannot name its executable"))
          ($manifest-path (path:join (path:dirname $exe) "build-manifest.json"))
          ($_ (rwgen:require (fs:exists $manifest-path)
                "the running engine is not a bundle with a manifest"))
          ($manifest (json:parse (fs:read-text $manifest-path)))
          ($revision (json:get $manifest "revision"))
          ($hashed (fs:sha256-file $exe))
          ($digest (case $hashed
                     (((fs:hashed-v1 $value $info) $value)
                      ($failure (rwgen:refuse "the running engine cannot be hashed")))))
          ($_ (rwgen:require
                (== $digest (json:get (json:get $manifest "files") "cetta"))
                "the running engine does not match its manifest"))
          ($_ (rwgen:require
                (== $revision (str:trim (fs:read-text (rwgen:at "CETTA_REF"))))
                "the running engine is not the bundle CETTA_REF selects")))
     $revision))

(= (rwgen:model)
   (let $model (rwc:read-module (rwgen:at "verification/RetryWake.module"))
     (case $model
       (((RetryWakeModelV1 $digest $requests $calls $transitions $active $terminal) $model)
        ($refusal (rwgen:refuse (repr $refusal)))))))

(= (rwgen:stale $artifacts)
   (if (== $artifacts ()) ()
     (let* ((($relative $text) (car-atom $artifacts))
            ($path (rwgen:at $relative))
            ($rest (rwgen:stale (cdr-atom $artifacts))))
       (if (and (fs:exists $path) (== (fs:read-text $path) $text))
         $rest (cons-atom $relative $rest)))))

(= (rwgen:write $artifact)
   (let* ((($relative $text) $artifact)
          ($written (fs:write (rwgen:at $relative) $text)))
     (rwgen:require (== $written ())
       (str:concat "could not write " (str:concat $relative
         (str:concat ": " (repr $written)))))))

(= (rwgen:summary $model $check)
   (let (RetryWakeModelV1 $digest $requests $calls $transitions $active $terminal) $model
     (json:stringify-python
       (JsonObject
         ((JsonPair "transitions" (size-atom $transitions))
          (JsonPair "module_sha256" $digest)
          (JsonPair "checked" $check))))))

(= (rwgen:main $args)
   (let* (($_ (rwgen:require (and (>= (size-atom $args) 0) (<= (size-atom $args) 1))
                "usage: generate_retry_wake.metta [--check]"))
          ($check (== $args ("--check")))
          ($_ (rwgen:require (or (== $args ()) $check)
                "usage: generate_retry_wake.metta [--check]"))
          ($revision (rwgen:engine-revision))
          ($model (rwgen:model))
          ($artifacts (rwc:artifacts $model)))
     (if $check
       (let $stale (rwgen:stale $artifacts)
         (if (== $stale ())
           (progn (system:write stdout (str:concat (rwgen:summary $model True) "\n")) 0)
           (let $_ (map-atom $stale $relative
                      (system:write stderr
                        (str:concat $relative " is stale; regenerate with the qualified CeTTa bundle\n")))
             1)))
       (progn
         (map-atom $artifacts $artifact (rwgen:write $artifact))
         (system:write stdout (str:concat (rwgen:summary $model False) "\n"))
         0))))

(= (rwgen:arguments) (map-atom (system:args) $arg (str:symbol->string $arg)))
!(system:exit (rwgen:main (rwgen:arguments)))
