; Capture the selected policy once; the active record describes its launcher.
!(import! &self ./src/loop_modes_cetta.metta)
!(import! &self ./src/state_file_cetta.metta)
!(import! &self (library re))

; Operator-visible launch settings. Keep credential and provider values in
; their owning process. The allowlist is also checked when reading a receipt.
(= (boot-state:runtime-keys)
   ("METTACLAW_ACTIVE_LOOP_MODE" "METTACLAW_ENGINE_STATE_PATH" "METTACLAW_RECYCLE_REQUEST_PATH"
    "METTACLAW_WAKE_REQUEST_PATH" "METTACLAW_OBSERVED_STRATEGY" "METTACLAW_STRATEGY_PATH"
    "METTACLAW_FAIR_GOALS" "METTACLAW_ACTIVE_ENGINE" "CETTA_BIN" "METTACLAW_LLM_POLICY"
    "METTACLAW_COMMAND_BATCH_LIMIT" "METTACLAW_INSTANCE" "METTACLAW_INPUT_ACK_SECONDS"
    "METTACLAW_INPUT_POLICY" "METTACLAW_BACKGROUND_MODELS" "METTACLAW_BACKGROUND_TOKENS"
    "METTACLAW_LLM_HARD_SECONDS" "METTACLAW_LLM_CONNECT_SECONDS" "METTACLAW_LLM_FIRST_BYTE_SECONDS"
    "METTACLAW_LLM_IDLE_SECONDS" "METTACLAW_LLM_STREAM"))
!(bind! &boot-invocation-pattern (new-state (re:compile "\\A[0-9a-fA-F]{32}\\z")))
(= (boot-state:invocation? $invocation)
   (if (== (get-type $invocation) String)
     (and (!= $invocation "00000000000000000000000000000000")
          (re:is-match (get-state &boot-invocation-pattern) $invocation)) False))
(= (boot-state:settings $mode)
   (let* (($rows (map-atom (boot-state:runtime-keys) $key
                   (JsonPair $key (if (== $key "METTACLAW_ACTIVE_LOOP_MODE") $mode
                                     (system:getenv-or-default $key JsonNull)))))
          ($present (filter-atom $rows $row (let (JsonPair $_ $value) $row (!= $value JsonNull)))))
     (JsonObject $present)))
(= (boot-state:with-runtime $record $mode)
   (let $invocation (system:getenv-or-default "INVOCATION_ID" "")
     (if (boot-state:invocation? $invocation)
       (sf:put-all $record ((JsonPair "invocation_id" $invocation)
                            (JsonPair "runtime_settings" (boot-state:settings $mode))))
       $record)))

(= (boot-state:observe-runtime $record $pid $invocation $requested)
   (let* (($allowed (boot-state:runtime-keys))
          ($unexpected (filter-atom $requested $key (not (mv:contains $allowed $key))))
          ($settings (sf:get $record "runtime_settings" JsonNull)))
     (if (!= $unexpected ()) (BootRuntimeUnavailableV1 setting-not-allowlisted)
       (if (and (boot-state:invocation? $invocation)
                (and (> $pid 0) (and (== (sf:get $record "pid" 0) $pid)
                  (== (sf:get $record "invocation_id" "") $invocation))))
         (let* (($selected (map-atom $requested $key (JsonPair $key (sf:get $settings $key JsonNull))))
                ($missing (filter-atom $selected $pair (let (JsonPair $_ $value) $pair (!= (get-type $value) String)))))
           (if (== $missing ()) (BootRuntimeSettingsV1 (JsonObject $selected))
             (BootRuntimeUnavailableV1 required-setting-missing)))
         (BootRuntimeUnavailableV1 stale-or-unattested-launch)))))

(= (boot-state:record $mode $pid $directory)
  (let* (($path (mode-path:active-loop))
         ($temporary (str:join "" ($path ".tmp." (repr (system:pid)))))
         ($number (mv:int $pid)))
    (if (mv:failed? $number) $number
      (let* (($canonical (loop-mode:canonical $mode))
             ($base (JsonObject ((JsonPair "mode" $canonical)
                               (JsonPair "pid" $number)
                               (JsonPair "started_at" (system:wall-time))
                               (JsonPair "state_directory" $directory))))
             ($text (json:stringify-python (boot-state:with-runtime $base $canonical))))
        (mio:save $path $temporary $text True ())))))
(= (boot-state:mode) (loop-mode:current-result))
(= (boot-state:capture $pid)
  (let $mode (boot-state:mode)
    (if (mv:failed? $mode) $mode
      (if (or (== $mode "iter") (== $mode "omega")) (BootModeV1 $mode)
        (let $recorded (boot-state:record $mode $pid "")
          (if (== $recorded 1) (BootModeV1 $mode) $recorded))))))
(= (boot-state:recycle-selected)
  (if (== (mio:env "METTACLAW_ACTIVE_LOOP_MODE" "") "") False
    (let $requested (boot-state:mode)
      (if (mv:failed? $requested) $requested
        (let $active (loop-mode:process) (!= $requested $active))))))
(= (boot-state:recycle)
  (let $path (mio:env "METTACLAW_RECYCLE_REQUEST_PATH" "")
    (if (== $path "") (boot-state:recycle-selected)
      (case (catch (fs:is-file $path))
        ((True True) (False (boot-state:recycle-selected))
         ($bad (ErFailure NativeEvaluationError "recycle flag cannot be inspected" $bad)))))))
(= (boot-state:dispatch $operation)
  (case $operation
    (("capture" (boot-state:capture (mio:env "METTACLAW_BOOT_PARENT_PID" "")))
     ("current" (let $mode (boot-state:mode)
       (if (mv:failed? $mode) $mode (BootModeV1 $mode))))
     ("recycle" (let $answer (boot-state:recycle)
       (case $answer ((True (BootRecycleV1 True)) (False (BootRecycleV1 False)) ($bad $bad)))))
     ($bad (BootFailureV1 invalid-operation)))))
