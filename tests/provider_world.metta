; Shared by the native provider-kernel units. Each claim gets a fresh
; knowledge store under the unit's home, and these helpers cover its facts,
; reads and audit; JSON fields of recorded data; and fresh engine processes on
; the same store, with or without a store fault injected by
; tests/support/knowledge_store_fault.c. A step that cannot run as the claim
; requires ends the unit with what it saw.
!(import! &self ./native_test_support.metta)
!(import! &self ./support/knowledge_store_probe.metta)
!(import! &self (library list))

!(bind! &pkw-sequence (new-state 0))
(= (pkw:next) (let $n (+ (get-state &pkw-sequence) 1) (let $_ (change-state! &pkw-sequence $n) $n)))
; A checker's transient directory, removed before a failed step exits.
!(bind! &pkw-transient (new-state none))
(= (pkw:discard)
   (let $transient (get-state &pkw-transient)
     (if (== $transient none) True
       (let* (($path (system:getenv-or-default "PATH" "/usr/bin:/bin")) ($env (("PATH" $path)))
              ($_ (proc:run ("rm" "-rf" "--" $transient) "/" $env 30000 4096)))
         (change-state! &pkw-transient none)))))
(= (pkw:stop $label $seen) (let* (($_ (pkw:discard)) ($_ (println! (PROVIDER_WORLD_STEP_FAILED $label $seen)))) (system:exit 1)))
(= (pkw:headed? $atom $head)
   (if (== (get-metatype $atom) Expression) (if (== $atom ()) False (== (car-atom $atom) $head)) False))
(= (pkw:committed? $result) (pkw:headed? $result KnowledgeCommittedV1))
(= (pkw:member? $x $xs) (if (== $xs ()) False (if (== (car-atom $xs) $x) True (pkw:member? $x (cdr-atom $xs)))))
(= (pkw:last $items) (index-atom $items (- (size-atom $items) 1)))

;; ------------------------------------------------------------ the store

; The engine for fresh processes: the unit runner's core, else this one.
(= (pkw:engine) (let $core (system:getenv-or-default "NATIVE_TEST_CORE" "") (if (== $core "") (system:executable) (path:join $core "cetta"))))
; The repository: the unit runner names it; a checker runs from its root.
(= (pkw:repository) (let $named (system:getenv-or-default "TEST_REPOSITORY" "") (if (== $named "") (system:getcwd) $named)))
; Worlds live under the unit's home, or under a root a checker chose.
!(bind! &pkw-root (new-state none))
(= (pkw:home) (let $root (get-state &pkw-root) (if (== $root none) (nt:required-env "HOME") $root)))
; (PkwWorldV1 directory store epoch).
(= (pkw:world $name)
   (let* (($directory (path:join (pkw:home) $name))
          ($made (fs:make-directories $directory 448))
          ($path (path:join $directory "store"))
          ($store (fs:make-directories $path 448))
          ($_ (change-state! &pkw-sequence 0)))
     (case (knowledge-probe:run (Create $path))
       (((KnowledgeReadyV1 $epoch $revision) (PkwWorldV1 $directory $path $epoch))
        ($refused (pkw:stop create $refused))))))
(= (pkw:directory (PkwWorldV1 $directory $path $epoch)) $directory)
(= (pkw:path (PkwWorldV1 $directory $path $epoch)) $path)
(= (pkw:epoch (PkwWorldV1 $directory $path $epoch)) $epoch)
(= (pkw:knowledge $world $operation) (let $path (pkw:path $world) (knowledge-probe:run (At $path $operation))))
; CHANGES applied under a fresh fixture receipt, after reading IDS.
(= (pkw:application $changes $ids)
   (let $n (pkw:next) (KnowledgeApplyV1 $ids (FixtureReceipt $n) (FixtureChange $changes) FixtureAccepted $changes 1048576)))
(= (pkw:put-change (PkwFactV1 $key $value)) (KnowledgePutV1 $key $value))
(= (pkw:changes $facts) (map-atom $facts $fact (pkw:put-change $fact)))
(= (pkw:put $world $facts)
   (let* (($changes (pkw:changes $facts))
          ($application (pkw:application $changes ()))
          ($result (pkw:knowledge $world $application)))
     (if (pkw:committed? $result) True (pkw:stop put $result))))
(= (pkw:values $world $identities)
   (let $read (KnowledgeReadV1 $identities 1048576)
     (case (pkw:knowledge $world $read)
       (((KnowledgeObservedV1 $points $reads) (map-atom $points $point (index-atom $point 2)))
        ($unobserved (pkw:stop read $unobserved))))))
(= (pkw:value $world $identity) (car-atom (pkw:values $world ($identity))))
(= (pkw:audit $world)
   (case (pkw:knowledge $world KnowledgeProbeAuditV1)
     (((KnowledgeAuditV1 $rows) (map-atom $rows $row (index-atom $row 1)))
      ($unaudited (pkw:stop audit $unaudited)))))
(= (pkw:fact-at? $fact $key) (case $fact (((KnowledgeFactV1 $at $value) (== $at $key)) ($not-fact False))))
(= (pkw:fact-keyed? $fact $head) (case $fact (((KnowledgeFactV1 $at $value) (pkw:headed? $at $head)) ($not-fact False))))
(= (pkw:resolve $world $receipt $command)
   (let $resolve (KnowledgeResolveV1 $receipt $command 1048576) (pkw:knowledge $world $resolve)))
(= (pkw:revision $world) (pkw:knowledge $world KnowledgeProbeRevisionV1))

;; ------------------------------------------------------------ recorded data

; A JSON file of the repository, parsed.
(= (pkw:json-file $relative)
   (let* (($root (pkw:repository))
          ($text (fs:read-text (path:join $root $relative))))
     (json:parse-python $text)))
(= (pkw:pair $pairs $key)
   (if (== $pairs ()) (pkw:stop missing-field $key)
     (case (car-atom $pairs)
       (((JsonPair $name $value) (if (== $name $key) $value (pkw:pair (cdr-atom $pairs) $key)))
        ($not-pair (pkw:stop field $not-pair))))))
(= (pkw:field $object $key) (case $object (((JsonObject $pairs) (pkw:pair $pairs $key)) ($not-object (pkw:stop object $not-object)))))
(= (pkw:items $array) (case $array (((JsonArray $items) $items) ($not-array (pkw:stop array $not-array)))))

;; ------------------------------------------------------------ fresh processes

; Each expression evaluated in a fresh engine process with the production
; import policy, after importing PROBE (a repository path), and with EXTRA
; settings: (PkwChildV1 exit answers), each answer as text. The engine also
; prints every top-level form's own result, so answers are tagged.
(= (pkw:child $world $label $probe $expressions $extra)
   (let* (($directory (pkw:directory $world))
          ($program (path:join $directory (str:concat $label ".metta")))
          ($module (path:join (pkw:repository) $probe))
          ($forms (map-atom $expressions $expression (str:join "" ("!(let $r " $expression " (println! (PkwOut $r)))\n"))))
          ($body (str:join "" $forms))
          ($text (str:join "" ("!(import! &self " $module ")\n" $body)))
          ($_ (fs:write $program $text))
          ($engine (pkw:engine))
          ($env (list:append (nt:environment $directory) $extra))
          ($argv ($engine "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk" "--quiet" $program))
          ($ran (proc:run $argv $directory $env 120000 1048576)))
     (case $ran
       (((proc:exited $code $out $err)
         (let* (($tagged (filter-atom (str:split "\n" $out) $candidate (str:starts-with $candidate "(PkwOut ")))
                ($answers (map-atom $tagged $kept (pkw:untagged $kept))))
           (PkwChildV1 $code $answers)))
        ($failed (pkw:stop (PkwChildFailedV1 $label) $failed))))))
(= (pkw:untagged $line) (let $size (str:byte-length $line) (str:byte-slice $line 8 (- $size 1))))

!(bind! &pkw-shim (new-state none))
; The fault seam, built once. A one-shot flag file selects the fault: "file"
; fails a record write, "directory" a directory sync after the root rename,
; "readback" any sync; "crash" and "crash-before" end the process (exit 86
; after publication, 87 before it).
(= (pkw:shim)
   (let $built (get-state &pkw-shim)
     (if (not (== $built none)) $built
       (let* (($home (nt:required-env "HOME"))
              ($out (path:join $home "knowledge-fault.so"))
              ($root (pkw:repository))
              ($source (path:join $root "tests/support/knowledge_store_fault.c"))
              ($env (nt:environment $home))
              ($ran (proc:run ("cc" "-shared" "-fPIC" "-Wall" "-Wextra" "-Werror" "-O2" $source "-ldl" "-o" $out) $root $env 60000 65536)))
         (case $ran
           (((proc:exited 0 $o $e) (let $_ (change-state! &pkw-shim $out) $out))
            ($failed (pkw:stop shim $failed))))))))
(= (pkw:flag $world) (let $directory (pkw:directory $world) (path:join $directory "fault")))
; One expression in a disposable process with the fault MODE armed.
(= (pkw:faulted $world $label $probe $mode $expression)
   (let* (($flag (pkw:flag $world)) ($_ (fs:write $flag $mode)) ($shim (pkw:shim)))
     (pkw:child $world $label $probe ($expression) (("LD_PRELOAD" $shim) ("GODELCLAW_TEST_STORE_FAULT" $flag)))))
; The armed fault consumed its flag: the seam was reached.
(= (pkw:seam-reached? $world) (let $flag (pkw:flag $world) (not (fs:exists $flag))))
