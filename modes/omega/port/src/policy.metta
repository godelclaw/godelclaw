; Port of upstream Omega's profile/policy.py (88c84bee21): the file access policy
; of a YAML file, enforced on this process and its descendants with Linux
; Landlock, as py_landlock 0.1.1 enforces it, and reported to the agent.
; A policy is (Policy strict read-only read-write): paths and glob patterns, as
; pathlib writes them.
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library fs))
!(import! &self (library system))
!(import! &self py.metta)
!(import! &self pyyaml.metta)
!(import! &self logging.metta)

(= (policy.log $level $message) (let $_ (logging.emit "policy" $level $message) None))
; _applied_paths: a policy file's path, and the paths it resolved to when applied.
!(bind! &policy-applied (new-state (Dict ())))
(= (policy._policy_key $path) (str:strip-python (py.strip (if (py.truthy $path) (py.str $path) "")) "\""))

; The kernel is its Landlock ABI and the function that enforces a plan.
(= (policy.apply_security_policy $path) (policy.apply-on (fs:landlock-abi) policy.enforce $path))
(= (policy.apply-on $abi $enforce $path)
   (if (py.truthy $path)
       (let $paths (policy.load-and-apply $abi $enforce $path)
         (if (py.raised? $paths)
             (let $_ (policy.log 40 (str:concat "Unexpected exception: " (py.exc-text $paths))) $paths)
             (let $_ (change-state! &policy-applied
                       (py.dict-put (get-state &policy-applied) (policy._policy_key $path) $paths))
               None)))
       (policy.log 30 "SecurityPolicyPath is not set")))
(= (policy.load-and-apply $abi $enforce $path)
   (let* (($policy (policy.load_file $path))
          ($valid (if (py.raised? $policy) $policy (policy.validate $policy))))
     (if (py.raised? $valid) $valid (policy.apply $abi $enforce $policy))))

; The paths the agent may read, and read and write, as JSON: those applied, or
; those the file would give.
(= (policy.get_allowed_policy_paths $path)
   (let $key (policy._policy_key $path)
     (if (== $key "")
         (let $_ (policy.log 30 "SecurityPolicyPath is not set") "Could not retrieve policy: policy is not set")
         (let* (($applied (py.dict-get (get-state &policy-applied) $key None))
                ($paths (if (== $applied None) (policy.file-paths $key) $applied)))
           (if (py.raised? $paths)
               (let $_ (policy.log 40 (str:concat "Could not retrieve a policy due to unexpected exception: " (py.exc-text $paths)))
                 "Could not retrieve a policy: unexpected exception")
               (let ($read-only $read-write) $paths
                 (py.json-dumps-ascii (Dict (("read_only" $read-only) ("read_write" $read-write))))))))))
(= (policy.file-paths $path)
   (let $policy (policy.load_file $path)
     (if (py.raised? $policy) $policy
       (let (Policy $strict $read-only $read-write) $policy
         (py.map policy._resolve_paths ($read-only $read-write))))))

; ---------------------------------------------------------------- the file
(= (policy.load_file $path)
   (let* (($_ (policy.log 20 (str:concat "Loading policy from file " (py.str $path))))
          ($loaded (yaml.safe_load-file (py.str $path))))
     (if (py.raised? $loaded) $loaded (policy.load_dict $loaded))))
(= (policy.load_str $text)
   (let $loaded (yaml.safe_load $text) (if (py.raised? $loaded) $loaded (policy.load_dict $loaded))))
(= (policy.load_dict $policy)
   (let $version (py.get $policy "version" None)
     (if (py.raised? $version) $version
       (if (not (or (== $version 1) (== $version True))) (py.raise "AssertionError" "")
         (let $strict (policy.strict (py.get $policy "landlock" None))
           (if (py.raised? $strict) $strict
             (let $fs (py.get $policy "filesystem_policy" None)
               (if (py.truthy $fs) (policy.load-paths $strict $fs (py.truthy (py.get $policy "include_workdir" None)))
                 (Policy $strict () ())))))))))
(= (policy.strict $landlock)
   (let $name (if (py.truthy $landlock) (py.get $landlock "compatibility" None) None)
     (if (py.raised? $name) $name
       (if (py.truthy $name)
           (let $level (py.upper $name)
             (if (py.raised? $level) $level
               (if (== $level "HARD_REQUIREMENT") True
                 (if (== $level "BEST_EFFORT") False (py.raise "KeyError" (py.repr-text $level))))))
           False))))
; As upstream: a null read_write empties read_only, and then is not iterable.
(= (policy.load-paths $strict $fs $workdir)
   (let $ro (py.get $fs "read_only" ())
     (if (py.raised? $ro) $ro
       (let* (($rw (py.get $fs "read_write" ()))
              ($writable (if $workdir (py.append $rw (system:cwd)) $rw)))
         (if (py.raised? $writable) $writable
           (let $read-only (policy.as-paths (if (or (== $ro None) (== $rw None)) () $ro))
             (if (py.raised? $read-only) $read-only
               (let $read-write (policy.as-paths $writable)
                 (if (py.raised? $read-write) $read-write (Policy $strict $read-only $read-write))))))))))
(= (policy.as-paths $paths)
   (let $items (py.iter $paths)
     (if (py.raised? $items) $items (map-atom $items $path (py.pathlib-str (py.str $path))))))

; ---------------------------------------------------------------- paths
; What the patterns match, each path once, in pathlib's order.
(= (policy._resolve_paths $patterns)
   (let $found (py.map policy.glob $patterns)
     (if (py.raised? $found) $found (list:sort-by policy.path-before (list:unique (policy.concat $found))))))
(= (policy.concat $lists) (if (== $lists ()) () (list:append (car-atom $lists) (policy.concat (cdr-atom $lists)))))
; glob.glob(pattern), its paths as pathlib writes them.
(= (policy.glob $pattern)
   (case (fs:glob $pattern False False "" surrogatepass)
     (((fs:glob-matches $matches) (map-atom $matches $match (py.pathlib-str $match)))
      ($refused (py.raise "ValueError" "scandir: embedded null character in path")))))
(= (policy.path-before $a $b) (policy.parts-before (str:split "/" $a) (str:split "/" $b)))
(= (policy.parts-before $a $b)
   (if (== $a ()) True
     (if (== $b ()) False
       (let $order (str:compare (car-atom $a) (car-atom $b))
         (if (== $order 0) (policy.parts-before (cdr-atom $a) (cdr-atom $b)) (== $order -1))))))

; Only the GPU paths may be missing on a host machine.
(= (policy.OPTIONAL_PATH_PREFIXES)
   ("/dev/dxg" "/dev/nvidia" "/sys/bus/pci" "/sys/class/drm" "/sys/devices/pci" "/usr/lib/wsl" "/run/nvidia-persistenced"))
(= (policy._is_optional $path) (policy.any-prefix $path (policy.OPTIONAL_PATH_PREFIXES)))
(= (policy.any-prefix $path $prefixes)
   (if (== $prefixes ()) False
     (if (str:starts-with $path (car-atom $prefixes)) True (policy.any-prefix $path (cdr-atom $prefixes)))))
; The patterns that match nothing.
(= (policy.missing $patterns)
   (let $found (py.map policy.glob $patterns)
     (if (py.raised? $found) $found (policy.unmatched $patterns $found))))
(= (policy.unmatched $patterns $found)
   (if (== $patterns ()) ()
     (let $rest (policy.unmatched (cdr-atom $patterns) (cdr-atom $found))
       (if (== (car-atom $found) ()) (cons-atom (car-atom $patterns) $rest) $rest))))
(= (policy.validate (Policy $strict $read-only $read-write))
   (let* (($required (filter-atom (list:append $read-only $read-write) $path (not (policy._is_optional $path))))
          ($missing (policy.missing $required)))
     (if (or (== $missing ()) (py.raised? $missing)) $missing
       (py.raise "ValueError" (str:concat "Policy paths missing on a host machine: " (py.repr $missing))))))

; ---------------------------------------------------------------- Landlock
; The rights, least bit first, each with the Landlock ABI that brought it.
(= (policy.AccessFs)
   ((EXECUTE 1) (WRITE_FILE 1) (READ_FILE 1) (READ_DIR 1) (REMOVE_DIR 1) (REMOVE_FILE 1) (MAKE_CHAR 1) (MAKE_DIR 1)
    (MAKE_REG 1) (MAKE_SOCK 1) (MAKE_FIFO 1) (MAKE_BLOCK 1) (MAKE_SYM 1) (REFER 2) (TRUNCATE 3) (IOCTL_DEV 5)))
(= (policy.READ_ONLY_DIR_ACCESS) (READ_DIR READ_FILE))
(= (policy.READ_ONLY_FILE_ACCESS) (READ_FILE))
(= (policy.READ_WRITE_DIR_ACCESS)
   (READ_FILE READ_DIR WRITE_FILE TRUNCATE MAKE_REG MAKE_DIR MAKE_SYM REMOVE_FILE REMOVE_DIR MAKE_FIFO MAKE_SOCK))
(= (policy.READ_WRITE_FILE_ACCESS) (READ_FILE WRITE_FILE TRUNCATE IOCTL_DEV))

; The rights an ABI knows, and a set of rights as Landlock's bits.
(= (policy.known $abi) (policy.known-in (policy.AccessFs) $abi))
(= (policy.known-in $rights $abi)
   (if (== $rights ()) ()
     (let* ((($right $since) (car-atom $rights)) ($rest (policy.known-in (cdr-atom $rights) $abi)))
       (if (<= $since $abi) (cons-atom $right $rest) $rest))))
(= (policy.bits $set) (policy.bits-from (policy.AccessFs) 1 $set))
(= (policy.bits-from $rights $bit $set)
   (if (== $rights ()) 0
     (let ($right $since) (car-atom $rights)
       (+ (if (is-alpha-member $right $set) $bit 0) (policy.bits-from (cdr-atom $rights) (* 2 $bit) $set)))))

; The rules Landlock gets: every right the ABI knows is handled, and denied
; where no rule allows it.  What the ABI does not know is dropped, or refused
; when the policy is a hard requirement.
(= (policy.plan $abi $strict $read-only $read-write)
   (let $rules (policy.add-rules $abi $strict
                 ((("/") (EXECUTE))
                  ((policy.directories $read-write) (policy.READ_WRITE_DIR_ACCESS))
                  ((policy.others $read-write) (policy.READ_WRITE_FILE_ACCESS))
                  ((policy.directories $read-only) (policy.READ_ONLY_DIR_ACCESS))
                  ((policy.others $read-only) (policy.READ_ONLY_FILE_ACCESS))))
     (if (py.raised? $rules) $rules (Plan (policy.bits (policy.known $abi)) $rules))))
(= (policy.directories $paths) (filter-atom $paths $path (py.os-path-isdir $path)))
(= (policy.others $paths) (filter-atom $paths $path (not (py.os-path-isdir $path))))
(= (policy.add-rules $abi $strict $groups)
   (if (== $groups ()) ()
     (let* ((($paths $set) (car-atom $groups))
            ($known (policy.known $abi))
            ($unknown (filter-atom $set $right (not (is-alpha-member $right $known)))))
       (if (and $strict (!= $unknown ())) (policy.unsupported $unknown $abi)
         (let* (($bits (policy.bits (filter-atom $set $right (is-alpha-member $right $known))))
                ($rules (if (== $bits 0) () (policy.add-paths $paths $bits)))
                ($more (if (py.raised? $rules) $rules (policy.add-rules $abi $strict (cdr-atom $groups)))))
           (if (py.raised? $more) $more (list:append $rules $more)))))))
(= (policy.add-paths $paths $bits)
   (if (== $paths ()) ()
     (let* (($path (car-atom $paths)) ($resolved (py.pathlib-resolve $path)))
       (if (py.raised? $resolved) $resolved
         (if (not (py.os-path-exists $resolved)) (py.raise "PathError" (str:concat "Path does not exist: " $path))
           (let $rest (policy.add-paths (cdr-atom $paths) $bits)
             (if (py.raised? $rest) $rest (cons-atom (LandlockPathV1 $resolved $bits) $rest))))))))
(= (policy.unsupported $set $abi)
   (let* (($names (map-atom (filter-atom (policy.AccessFs) $entry (is-alpha-member (car-atom $entry) $set)) $entry (car-atom $entry)))
          ($needed (policy.latest $set)))
     (py.raise "CompatibilityError"
       (str:join "" ("AccessFs flags <AccessFs." (str:join "|" (map-atom $names $name (str:symbol->string $name))) ": "
                     (py.str (policy.bits $set)) "> requires Landlock ABI V" (py.str $needed)
                     ", but kernel only supports V" (py.str $abi))))))
(= (policy.latest $set)
   (let $since (map-atom (filter-atom (policy.AccessFs) $entry (is-alpha-member (car-atom $entry) $set)) $entry (car-atom (cdr-atom $entry)))
     (foldl-atom $since 0 $_ $abi $abi)))

; Resolve the paths, plan for that ABI, and enforce the plan.
(= (policy.apply $abi $enforce (Policy $strict $ro $rw))
   (let $paths (py.map policy._resolve_paths ($ro $rw))
     (if (py.raised? $paths) $paths
       (let* ((($read-only $read-write) $paths)
              ($missing (policy.missing (list:append $ro $rw)))
              ($_ (if (== $missing ()) ()
                    (policy.log 20 (str:concat "Skipped missing optional policy paths: " (py.repr $missing)))))
              ($plan (case $abi
                       (((LandlockAbiV1 $version) (policy.plan $version $strict $read-only $read-write))
                        ($failed (policy.landlock-error $failed)))))
              ($applied (if (py.raised? $plan) $plan ($enforce $plan))))
         (if (py.raised? $applied) $applied
           (let $_ (policy.log 20 "Policy applied") $paths))))))
(= (policy.enforce (Plan $handled $rules))
   (let $applied (fs:landlock-apply $handled $rules)
     (if (== $applied LandlockAppliedV1) None (policy.landlock-error $applied))))

; What py_landlock raises when a system call fails: an explained errno, or the
; call and the errno's name and number.
(= (policy.landlock-error (fs:failed $kind $op $path $errno $index $message))
   (let $calls (filter-atom (policy.landlock-calls) $entry (== (car-atom $entry) $op))
     (if (== $calls ()) (py.oserror (fs:failed $kind $op $path $errno $index $message) $path)
       (let* (($call (car-atom (cdr-atom (car-atom $calls))))
              ($known (filter-atom (policy.landlock-errors) $entry
                        (let ($where $name $class $text) $entry
                          (if (== $where $call) (== (system:errno-value $name) $errno) False)))))
         (if (== $known ())
             (py.raise "RulesetError" (str:join "" ($call " failed: " (policy.errno-name $errno) " (" (py.str $errno) ")")))
             (let ($where $name $class $text) (car-atom $known) (py.raise $class $text)))))))
(= (policy.landlock-calls)
   (("landlock-abi" "landlock_create_ruleset") ("landlock-create" "landlock_create_ruleset") ("landlock-add" "landlock_add_rule")
    ("landlock-restrict" "landlock_restrict_self") ("landlock-no-new-privs" "prctl(PR_SET_NO_NEW_PRIVS)")))
(= (policy.landlock-errors)
   (("landlock_create_ruleset" "ENOSYS" "LandlockNotAvailableError"
     "Landlock syscalls not available (kernel too old or not built with Landlock)")
    ("landlock_create_ruleset" "EOPNOTSUPP" "LandlockDisabledError" "Landlock is supported by the kernel but disabled at boot time")
    ("landlock_create_ruleset" "EINVAL" "RulesetError" "unknown flags, or unknown access, or unknown scope, or too small size")
    ("landlock_create_ruleset" "E2BIG" "RulesetError" "attr or size inconsistencies")
    ("landlock_create_ruleset" "EFAULT" "RulesetError" "attr or size inconsistencies")
    ("landlock_create_ruleset" "ENOMSG" "RulesetError" "empty landlock_ruleset_attr.handled_access_fs")
    ("landlock_add_rule" "EINVAL" "RulesetError" "invalid argument: flags is not 0, or rule accesses are not a subset of the ruleset handled accesses, or port is greater than 65535")
    ("landlock_add_rule" "ENOMSG" "RulesetError" "empty accesses (allowed_access is 0)")
    ("landlock_add_rule" "EBADF" "RulesetError" "ruleset_fd is not a file descriptor for the current thread, or a member of rule_attr is not a file descriptor as expected")
    ("landlock_add_rule" "EPERM" "RulesetError" "ruleset_fd has no write access to the underlying ruleset")
    ("landlock_add_rule" "EFAULT" "RulesetError" "rule_attr was not a valid address")
    ("landlock_restrict_self" "EOPNOTSUPP" "LandlockDisabledError" "Landlock is supported by the kernel but disabled at boot time")
    ("landlock_restrict_self" "EINVAL" "RulesetError" "flags contains an unknown bit")
    ("landlock_restrict_self" "EBADF" "RulesetError" "ruleset_fd is not a file descriptor for the current thread")
    ("landlock_restrict_self" "EPERM" "RulesetError" "ruleset_fd has no read access to the underlying ruleset, or the current thread is not running with no_new_privs, or it doesn't have CAP_SYS_ADMIN in its namespace")
    ("landlock_restrict_self" "E2BIG" "RulesetError" "the maximum number of stacked rulesets is reached for the current thread")
    ("prctl(PR_SET_NO_NEW_PRIVS)" "EINVAL" "LandlockNotAvailableError" "PR_SET_NO_NEW_PRIVS not supported (kernel too old, requires >= 3.5)")
    ("prctl(PR_SET_NO_NEW_PRIVS)" "EFAULT" "RulesetError" "prctl arguments caused a memory fault")))
; errno.errorcode for what these calls can answer.
(= (policy.errno-name $errno)
   (let $names (filter-atom ("ENOSYS" "ENOTSUP" "EINVAL" "E2BIG" "EFAULT" "ENOMSG" "ENOMEM" "EMFILE" "ENFILE" "EBADF" "EBADFD" "EPERM") $name
                 (== (system:errno-value $name) $errno))
     (if (== $names ()) "unknown" (car-atom $names))))
