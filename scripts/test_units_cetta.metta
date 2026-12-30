; Per-module unit tests of native ports. Each file runs in a fresh child of
; the Python-disabled core with its own scratch directory, and must print its
; marker. Run from the checkout root with NATIVE_TEST_CORE and
; NATIVE_TEST_ARTIFACTS. NATIVE_UNIT runs only the units whose path contains
; its text; NATIVE_UNIT_START starts the list at the first unit whose path
; contains its text.
!(import! &self ../tests/native_test_support.metta)
!(import! &self (library re))

(= (units:all)
   (("tests/unit/model_selection.metta" "UNIT_MODEL_SELECTION_OK")
    ("tests/unit/mode_checkpoint.metta" "UNIT_NATIVE_MODE_CHECKPOINT_OK"
     (("METTACLAW_MODE_RUNTIME" "{home}/mode") ("METTACLAW_MODE_PROFILE" "standalone")))
    ("tests/unit/omega_native.metta" "UNIT_OMEGA_NATIVE_OK")
    ("tests/unit/omega_text_recall.metta" "UNIT_OMEGA_TEXT_RECALL_OK"
     (("METTACLAW_MODE_RUNTIME" "{home}/omega")))
    ("tests/unit/omega_results.metta" "UNIT_OMEGA_RESULT_LINES_OK" (("OMEGA_RESULTS_HOME" "{home}")))
    ("tests/unit/omega_results.metta" "UNIT_OMEGA_RESULT_STATES_OK" (("OMEGA_RESULTS_HOME" "{home}")))
    ("tests/unit/omega_results.metta" "UNIT_OMEGA_HISTORY_VIEW_OK" (("OMEGA_RESULTS_HOME" "{home}")))
    ("tests/unit/omega_results.metta" "UNIT_HISTORY_PENDING_OK" (("OMEGA_RESULTS_HOME" "{home}")))
    ("tests/unit/omega_view_pending.metta" "UNIT_OMEGA_VIEW_PENDING_OK"
     (("METTACLAW_MODE_RUNTIME" "{home}/modes/omega") ("METTACLAW_MODE_PROFILE" "supervised")
      ("METTACLAW_HISTORY_PATH" "{home}/history.metta")))
    ("tests/unit/mode_catch_up_pending.metta" "UNIT_MODE_CATCH_UP_PENDING_OK"
     (("METTACLAW_MODE_RUNTIME" "{home}/modes/iter") ("METTACLAW_MODE_PROFILE" "supervised")
      ("METTACLAW_HISTORY_PATH" "{home}/history.metta")))
    ("tests/unit/iter_catch_up_cursor.metta" "UNIT_ITER_CATCH_UP_CURSOR_OK"
     (("METTACLAW_MODE_RUNTIME" "{home}/modes/iter") ("METTACLAW_MODE_PROFILE" "supervised")
      ("METTACLAW_HISTORY_PATH" "{home}/history.metta")))
    ("tests/unit/mode_episodes.metta" "UNIT_MODE_EPISODES_OK" (("EPISODES_HOME" "{home}")))
    ("tests/unit/iter_invalid_requeue.metta" "UNIT_ITER_INVALID_REQUEUE_OK"
     (("METTACLAW_MODE_RUNTIME" "{home}/modes/iter") ("METTACLAW_MODE_PROFILE" "supervised")
      ("METTACLAW_HISTORY_PATH" "{home}/history.metta")))
    ("tests/unit/history_pending_standalone.metta" "UNIT_HISTORY_PENDING_STANDALONE_OK" (("PENDING_HOME" "{home}")))
    ("tests/unit/agent_history_bounds.metta" "UNIT_AGENT_HISTORY_BOUNDS_OK" (("METTACLAW_HISTORY_PATH" "{home}/history.metta")))
    ("tests/unit/history_handoff.metta" "UNIT_HISTORY_HANDOFF_OK"
     (("METTACLAW_MODE_RUNTIME" "{home}/modes/omega") ("METTACLAW_MODE_PROFILE" "supervised")
      ("METTACLAW_HISTORY_PATH" "{home}/history.metta")))
    ("tests/unit/history_handoff.metta" "UNIT_HISTORY_VIEW_COMPLETES_OK"
     (("METTACLAW_MODE_RUNTIME" "{home}/modes/omega") ("METTACLAW_MODE_PROFILE" "supervised")
      ("METTACLAW_HISTORY_PATH" "{home}/history.metta")))
    ("tests/unit/history_handoff.metta" "UNIT_HISTORY_APPEND_FAULTS_OK"
     (("METTACLAW_MODE_RUNTIME" "{home}/modes/omega") ("METTACLAW_MODE_PROFILE" "supervised")
      ("METTACLAW_HISTORY_PATH" "{home}/history.metta")))
    ("tests/unit/iter_request.metta" "UNIT_ITER_REQUEST_OK")
    ("tests/unit/iter_request.metta" "UNIT_ITER_TOOL_FAILURE_OK")
    ("tests/unit/iter_request.metta" "UNIT_ITER_REFUSAL_OK")
    ("tests/unit/iter_request.metta" "UNIT_ITER_WORDS_OK")
    ("tests/unit/hierarchy_stamp.metta" "UNIT_HIERARCHY_STAMP_OK")
    ("tests/unit/hierarchy_stamp.metta" "UNIT_HIERARCHY_EDGES_OK")
    ("tests/unit/telegram_clock.metta" "UNIT_TELEGRAM_CLOCK_OK")
    ("tests/unit/provider_routes.metta" "UNIT_PROVIDER_ROUTES_OK")
    ("tests/unit/anthropic_cache_points.metta" "UNIT_ANTHROPIC_CACHE_POINTS_OK")
    ("tests/unit/websearch_batch.metta" "UNIT_SEARCH_MERGE_OK")
    ("tests/unit/websearch_batch.metta" "UNIT_SEARCH_SEARXNG_OK")
    ("tests/unit/websearch_batch.metta" "UNIT_WEB_READ_TEXT_OK")
    ("tests/unit/websearch_batch.metta" "UNIT_WEB_BROWSE_OK")
    ("tests/unit/websearch_batch.metta" "UNIT_WEB_IDENTITY_OK")
    ("tests/unit/websearch_batch.metta" "UNIT_WEB_PACING_OK")
    ("tests/unit/web_browser.metta" "UNIT_WEB_BROWSER_OK" (("METTACLAW_LIGHTPANDA_BIN" "{env}")))
    ("tests/unit/console_history.metta" "UNIT_CONSOLE_HISTORY_OK" (("CONSOLE_HISTORY_HOME" "{home}")))
    ("tests/unit/console_editor_depth.metta" "UNIT_CONSOLE_EDITOR_DEPTH_OK")
    ("tests/unit/console_painter.metta" "UNIT_CONSOLE_PAINTER_OK" (("TMUX" "/tmp/unit-tmux,1,0")))
    ("tests/unit/own_calls.metta" "UNIT_OWN_CALLS_OK")
    ("tests/unit/tool_turns.metta" "UNIT_TOOL_TURNS_OK")
    ("tests/unit/gpt_tool_turns.metta" "UNIT_GPT_TOOL_TURNS_OK"
     (("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer") ("GPT_TURNS_PART" "turns")))
    ("tests/unit/gpt_tool_turns.metta" "UNIT_GPT_TOOL_TURNS_OK"
     (("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer") ("GPT_TURNS_PART" "summaries")))
    ("tests/unit/kept_between_turns.metta" "UNIT_KEPT_BETWEEN_TURNS_OK")
    ("tests/unit/other_models_requests.metta" "UNIT_OTHER_MODELS_REQUESTS_OK"
     (("METTACLAW_MODEL_COMMENTARY" "0") ("METTACLAW_LLM_STREAM" "1") ("OPENAI_API_KEY" "fixture-secret")
      ("ANTHROPIC_API_KEY" "fixture-secret") ("KIMI_API_KEY" "fixture-secret") ("DEEPSEEK_API_KEY" "fixture-secret")
      ("METTACLAW_CHATGPT_POLICY_PATH" "fixture/chatgpt.json")))
    ("tests/unit/other_models_requests.metta" "UNIT_OTHER_MODELS_REQUESTS_OK"
     (("METTACLAW_MODEL_COMMENTARY" "1") ("METTACLAW_LLM_STREAM" "1") ("OPENAI_API_KEY" "fixture-secret")
      ("ANTHROPIC_API_KEY" "fixture-secret") ("KIMI_API_KEY" "fixture-secret") ("DEEPSEEK_API_KEY" "fixture-secret")
      ("METTACLAW_CHATGPT_POLICY_PATH" "fixture/chatgpt.json")))
    ("tests/unit/standing_facts.metta" "UNIT_STANDING_FACTS_OK")
    ("tests/unit/conversation_opening.metta" "UNIT_CONVERSATION_OPENING_OK")
    ("tests/unit/cache_warmth.metta" "UNIT_CACHE_WARMTH_OK")
    ("tests/unit/pictures.metta" "UNIT_PICTURES_OK")
    ("tests/unit/without_systemd.metta" "UNIT_WITHOUT_SYSTEMD_OK")
    ("tests/unit/conversation_view.metta" "UNIT_CONVERSATION_VIEW_OK" (("METTACLAW_OWNER" "Ada")))
    ("tests/unit/identity_files.metta" "UNIT_IDENTITY_METADATA_OK"
     (("METTACLAW_PROMPT_PATH" "{home}/soul.md") ("METTACLAW_AGENTS_PATH" "{home}/agents.md") ("METTACLAW_METADATA_PATH" "{home}/metadata.md") ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/state/health.json")))
    ("tests/unit/identity_files.metta" "UNIT_IDENTITY_AUTHORITY_OK"
     (("METTACLAW_PROMPT_PATH" "{home}/soul.md") ("METTACLAW_AGENTS_PATH" "{home}/agents.md") ("METTACLAW_METADATA_PATH" "{home}/metadata.md") ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/state/health.json")))
    ("tests/unit/identity_files.metta" "UNIT_IDENTITY_CHANGES_OK"
     (("METTACLAW_PROMPT_PATH" "{home}/soul.md") ("METTACLAW_AGENTS_PATH" "{home}/agents.md") ("METTACLAW_METADATA_PATH" "{home}/metadata.md") ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/state/health.json")))
    ("tests/unit/identity_files.metta" "UNIT_IDENTITY_SETTINGS_OK"
     (("METTACLAW_PROMPT_PATH" "{home}/soul.md") ("METTACLAW_AGENTS_PATH" "{home}/agents.md") ("METTACLAW_METADATA_PATH" "{home}/metadata.md") ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/state/health.json")))
    ("tests/unit/inquiry_cues.metta" "UNIT_INQUIRY_CUES_OK"
     (("METTACLAW_INQUIRY_PATH" "{home}/cues.json") ("USER" "fixture")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine") ("METTACLAW_TELEGRAM_LOG_PATH" "{home}/telegram.jsonl")
      ("METTACLAW_TELEGRAM_PRIMARY_CHAT_ID" "701") ("METTACLAW_TELEGRAM_OPERATOR_IDS" "701,702")))
    ("tests/unit/inquiry_cues.metta" "UNIT_INQUIRY_CUES_OK"
     (("METTACLAW_INQUIRY_PATH" "{home}/cues.json") ("USER" "fixture")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine") ("METTACLAW_TELEGRAM_LOG_PATH" "{home}/telegram.jsonl")
      ("METTACLAW_TELEGRAM_OPERATOR_IDS" "701,702")))
    ("tests/unit/iter_request.metta" "UNIT_SUBMISSION_LIMIT_OK" (("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/health.json")))
    ("tests/unit/iter_request.metta" "UNIT_ITER_SKILLS_LIMIT_OK"
     (("ITER_SKILLS_CASE" "{home}/skills-case") ("MAX_SKILLS" "2") ("MAX_CONTEXT_TRANSFORMATIONS" "1")))
    ("tests/unit/standalone_mode_config.metta" "UNIT_STANDALONE_MODE_CONFIG_OK")
    ("tests/unit/context_registry.metta" "UNIT_NATIVE_CONTEXT_REGISTRY_OK")
    ("tests/unit/context_capacity.metta" "UNIT_CONTEXT_CAPACITY_OK"
     (("METTACLAW_ENGINE_STATE_PATH" "{home}/state/engine")))
    ("tests/unit/mcp_reply_slot.metta" "UNIT_MCP_REPLY_SLOT_OK")
    ("tests/unit/native_pin_admission.metta" "UNIT_NATIVE_PIN_ADMISSION_OK" (("METTACLAW_REQUIRE_NATIVE_CORE" "1")))
    ("tests/unit/coding_report_mail.metta" "UNIT_NATIVE_CODING_REPORT_MAIL_OK"
     (("METTACLAW_MAIL_SOCKET" "{home}/s") ("METTACLAW_WORK_MAIL" "/unused/bin/claw-mail")))
    ("tests/unit/tool_output.metta" "UNIT_TOOL_OUTPUT_OK"
     (("METTACLAW_TOOL_OUTPUT_DIR" "{home}/artifacts") ("METTACLAW_MCP_MAX_OUTPUT_CHARS" "100")))
    ("tests/unit/claude_client.metta" "UNIT_NATIVE_CLAUDE_CLIENT_OK"
     (("METTACLAW_CLAUDE_TIMEOUT_SECONDS" "0.1") ("METTACLAW_TOOL_OUTPUT_DIR" "{home}/artifacts")))
    ("tests/unit/native_components.metta" "UNIT_NATIVE_COMPONENT_DRIVER_OK"
     (("NATIVE_COMPONENT_CASE" "{home}/components")))
    ("tests/unit/native_clients.metta" "UNIT_NATIVE_CLIENTS_OK"
     (("NATIVE_CASE_ROOT" "{home}")))
    ("tests/unit/turn_frame.metta" "UNIT_NATIVE_TURN_FRAME_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_OBSERVED_STRATEGY" "1")
      ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/health.json") ("METTACLAW_RECYCLE_REQUEST_PATH" "{home}/recycle.requested")
      ("METTACLAW_LIFECYCLE_PATH" "{home}/lifecycle.json")))
    ("tests/unit/local_models.metta" "UNIT_LOCAL_MODELS_OK"
     (("METTACLAW_MODEL_MENU_PATH" "{home}/local-models.json")
      ("METTACLAW_PROVIDER_OBSERVATION_PATH" "{home}/provider-observations.json")
      ("METTACLAW_MODEL_STATE_PATH" "{home}/model-selection.metta")))
    ("tests/unit/model_menu.metta" "UNIT_MODEL_MENU_KEYED_OK"
     (("METTACLAW_PROVIDER_OBSERVATION_PATH" "{home}/state/provider-observations.json")
      ("ANTHROPIC_API_KEY" "unit-anthropic") ("ANTHROPIC_MODELS" " claude-unit-a , ,claude-unit-b") ("KIMI_API_KEY" "unit-kimi")
      ("METTACLAW_CHATGPT_POLICY_PATH" "{home}/chatgpt.json")
      ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/state/health.json") ("SYNTHETIC_BASE_URL" "http://127.0.0.1:9/openai/v1")
      ("SYNTHETIC_API_KEY" "synthetic-fixture") ("KIMI_BASE_URL" "http://127.0.0.1:9/v1")
      ("ANTHROPIC_BASE_URL" "http://127.0.0.1:9/v1")))
    ("tests/unit/model_menu.metta" "UNIT_MODEL_MENU_UNKEYED_OK"
     (("METTACLAW_PROVIDER_OBSERVATION_PATH" "{home}/state/provider-observations.json")
      ("METTACLAW_MODEL_STATE_PATH" "{home}/missing/model-state")))
    ("tests/unit/model_window_refresh.metta" "UNIT_MODEL_WINDOW_REFRESH_OK"
     (("METTACLAW_PROVIDER_OBSERVATION_PATH" "{home}/state/provider-observations.json")
      ("METTACLAW_MODEL_STATE_PATH" "{home}/state/model.metta")
      ("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")
      ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/state/health.json")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/state/engine")
      ("METTACLAW_OBSERVED_STRATEGY" "1")
      ("ANTHROPIC_MODELS" "claude-sonnet-5-5,claude-opus-5-5")))
    ("tests/unit/inert_value_formatting.metta" "UNIT_INERT_VALUE_FORMATTING_OK")
    ("tests/unit/loop_host.metta" "UNIT_LOOP_HOST_OK")
    ("tests/unit/history_records.metta" "UNIT_HISTORY_RECORDS_OK")
    ("tests/unit/commentary_contract.metta" "UNIT_COMMENTARY_ON_OK" (("METTACLAW_MODEL_COMMENTARY" "1")))
    ("tests/unit/commentary_contract.metta" "UNIT_COMMENTARY_OFF_OK" (("METTACLAW_MODEL_COMMENTARY" "0")))
    ("tests/unit/native_call.metta" "UNIT_NATIVE_CALL_KINDS_OK")
    ("tests/unit/native_call.metta" "UNIT_NATIVE_CALL_CAUSE_OK")
    ("tests/unit/call_failure.metta" "UNIT_CALL_FAILURE_FACTS_OK")
    ("tests/unit/call_failure.metta" "UNIT_CALL_FAILURE_LINE_OK")
    ("tests/unit/call_failure.metta" "UNIT_CALL_FAILURE_CAUSES_OK")
    ("tests/unit/structured_request.metta" "UNIT_STRUCTURED_REFUSALS_OK")
    ("tests/unit/completion_effects.metta" "UNIT_COMPLETION_EFFECTS_OK")
    ("tests/unit/effort_and_thinking.metta" "UNIT_USAGE_LINE_AND_VIEW_OK")
    ("tests/unit/rejection_gate.metta" "UNIT_REJECTION_GATE_OK")
    ("tests/group_wake_probe.metta" "GROUP_WAKE_OK"
     (("METTACLAW_OBSERVED_STRATEGY" "0") ("METTACLAW_STRATEGY_PATH" "{home}/state.sqlite3")
      ("METTACLAW_WORKING_SET_PATH" "{home}/working.json") ("METTACLAW_TELEGRAM_SERVICE_SOCKET" "")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine") ("METTACLAW_TELEGRAM_LOG_PATH" "{home}/updates.jsonl")
      ("METTACLAW_TELEGRAM_GROUP_WAKE_EVERY" "-100:3, -200:x") ("METTACLAW_TELEGRAM_BOT_USERNAME" "GodelTestBot"))
     (no-error-values))
    ("tests/ecan_essential.metta" "ECAN_DUPLICATE_TARGETS_OK" (("ECAN_SNAPSHOT_PATH" "{home}/snapshot.metta")) (no-error-values))
    ("tests/ecan_arguments.metta" "ECAN_ARGUMENT_TESTS_OK" (("ECAN_SNAPSHOT_PATH" "{home}/snapshot.metta")) (no-error-values))
    ("tests/ecan_policy.metta" "ECAN_POLICY_TESTS_OK" (("ECAN_SNAPSHOT_PATH" "{home}/snapshot.metta")) (no-error-values))
    ("tests/ecan_snapshot.metta" "ECAN_SNAPSHOT_WRITTEN"
     (("ECAN_SNAPSHOT_PATH" "{run}/ecan-snapshot.metta") ("ECAN_SNAPSHOT_PHASE" "write")) (no-error-values))
    ("tests/ecan_snapshot.metta" "ECAN_SNAPSHOT_RESTORED"
     (("ECAN_SNAPSHOT_PATH" "{run}/ecan-snapshot.metta") ("ECAN_SNAPSHOT_PHASE" "read")) (no-error-values))
    ("tests/unit/native_idle_backoff.metta" "IDLE_BACKOFF_OK"
     (("METTACLAW_IDLE_RETRY_SECONDS" "30") ("METTACLAW_TELEGRAM_SERVICE_SOCKET" "{home}/absent.sock")))
    ("tests/unit/metta_parse_only.metta" "UNIT_METTA_PARSE_ONLY_OK")
    ("tests/unit/native_iter_process.metta" "UNIT_NATIVE_ITER_PROCESS_OK")
    ("tests/unit/dispatch_stopped.metta" "UNIT_DISPATCH_STOPPED_OK")
    ("tests/unit/dispatch_admission.metta" "UNIT_DISPATCH_ADMISSION_OK")
    ("tests/unit/shadow_effect_config.metta" "UNIT_SHADOW_EFFECT_CONFIG_OK")
    ("tests/unit/shadow_effect.metta" "UNIT_SHADOW_EFFECT_OK")
    ("tests/unit/task_phase.metta" "UNIT_TASK_PHASE_OK" (("METTACLAW_TASK_PHASE_PATH" "{home}/task-phase.json")))
    ("tests/unit/pins.metta" "UNIT_PINS_OK" (("METTACLAW_PINS_PATH" "{home}/pins.txt")))
    ("tests/unit/llm_admission.metta" "UNIT_LLM_ADMISSION_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_LLM_POLICY" "managed")))
    ("tests/unit/runtime_event_identity.metta" "UNIT_RUNTIME_EVENT_IDENTITY_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_OBSERVED_STRATEGY" "1")))
    ("tests/unit/ledger_reads.metta" "UNIT_LEDGER_READS_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_OBSERVED_STRATEGY" "1")))
    ("tests/unit/input_ledger_service.metta" "UNIT_INPUT_LEDGER_SERVICE_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")))
    ("tests/unit/input_ledger_processes.metta" "UNIT_INPUT_LEDGER_PROCESSES_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")))
    ("tests/unit/input_ledger_replay.metta" "UNIT_INPUT_LEDGER_REPLAY_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")))
    ("tests/unit/input_ledger_verbs.metta" "UNIT_INPUT_LEDGER_VERBS_OK")
    ("tests/unit/effect_receipt_replay.metta" "UNIT_EFFECT_RECEIPT_REPLAY_OK")
    ("tests/unit/effect_receipt_contract.metta" "UNIT_EFFECT_RECEIPT_CONTRACT_OK"
     (("METTACLAW_EFFECT_RECEIPT_PATH" "{home}/receipts.jsonl") ("METTACLAW_PUBLIC_WORK_DIR" "{home}/public-work")))
    ("tests/unit/effect_receipt_contract.metta" "UNIT_EFFECT_RECEIPT_NO_PATH_OK")
    ("tests/unit/receipt_dispatch.metta" "UNIT_RECEIPT_DISPATCH_OK")
    ("tests/unit/receipt_writers.metta" "UNIT_RECEIPT_WRITERS_OK")
    ("tests/unit/long_cwd.metta" "UNIT_LONG_CWD_OK")
    ("tests/unit/input_ledger_requests.metta" "UNIT_INPUT_LEDGER_REQUESTS_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_STRATEGY_PATH" "{home}/state")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine") ("METTACLAW_OBSERVED_STRATEGY" "1")))
    ("tests/unit/input_ledger_checkpoints.metta" "UNIT_INPUT_LEDGER_CHECKPOINTS_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_OBSERVED_STRATEGY" "1")
      ("METTACLAW_WORKING_SET_PATH" "{home}/working_set.json")))
    ("tests/unit/benchmark_statistics.metta" "UNIT_BENCHMARK_STATISTICS_OK")
    ("tests/unit/growth_statistics.metta" "UNIT_GROWTH_STATISTICS_OK")
    ("tests/unit/progress_receipt.metta" "UNIT_PROGRESS_RECEIPT_OK"
     (("METTACLAW_PROGRESS_PATH" "{home}/state/progress.json") ("WATCHDOG_USEC" "1000000")))
    ("tests/unit/coding_performance.metta" "UNIT_CODING_PERFORMANCE_OK")
    ("tests/unit/call_gate.metta" "UNIT_CALL_GATE_OK")
    ("tests/unit/call_gate.metta" "UNIT_CALL_GATE_RECYCLING_OK" (("METTACLAW_ACTIVE_LOOP_MODE" "coding")))
    ("tests/unit/strategy_broker.metta" "UNIT_STRATEGY_BROKER_OK")
    ("tests/unit/stream_cursors.metta" "UNIT_STREAM_CURSORS_OK")
    ("tests/unit/ledger_result.metta" "UNIT_LEDGER_RESULT_OK")
    ("tests/unit/coding_launch.metta" "UNIT_CODING_LAUNCH_OK")
    ("tests/unit/activity_runtime.metta" "UNIT_ACTIVITY_RUNTIME_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("CETTA_ACTIVITY_SERVICE" "{env}")
      ("CETTA_ACTIVITY_REPLAY_SECONDS" "{env}")))
    ("tests/unit/activity_source.metta" "UNIT_ACTIVITY_SOURCE_LEDGER_OK")
    ("tests/unit/activity_worker.metta" "UNIT_ACTIVITY_WORKER_OK"
     (("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer")))
    ("tests/unit/native_transport.metta" "UNIT_NATIVE_TRANSPORT_OK")
    ("tests/unit/runtime_events.metta" "UNIT_RUNTIME_EVENTS_OK")
    ("tests/unit/input_notice.metta" "UNIT_INPUT_NOTICE_OK" (("METTACLAW_INSTANCE" "unit")))
    ("tests/unit/sibling.metta" "UNIT_SIBLING_OK"
     (("PATH" "{home}/bin:/usr/bin:/bin") ("METTACLAW_SIBLING_START_SETTLE_SECONDS" "0")))
    ("tests/unit/irc_channel.metta" "UNIT_IRC_CHANNEL_OK" (("METTACLAW_CHAT_SPOOL_ROOT" "{home}/chat")))
    ("tests/unit/mattermost_channel.metta" "UNIT_MATTERMOST_CHANNEL_OK" (("METTACLAW_CHAT_SPOOL_ROOT" "{home}/chat")))
    ("tests/unit/journal_retention.metta" "UNIT_JOURNAL_RETENTION_OK" (("PATH" "{home}/bin:/usr/bin:/bin")))
    ("tests/unit/control_io.metta" "UNIT_CONTROL_IO_OK"
     (("METTACLAW_TELEGRAM_SERVICE_SOCKET" "{home}/cwp.sock") ("METTACLAW_MODE_STATE_ROOT" "{home}/modes")))
    ("tests/unit/failure_notice.metta" "UNIT_FAILURE_NOTICE_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/health.json")
      ("METTACLAW_MODE_STATE_ROOT" "{home}/modes") ("METTACLAW_TELEGRAM_PRIMARY_CHAT_ID" "42")))
    ("tests/unit/failure_notice.metta" "UNIT_FAILURE_NOTICE_NO_LEDGER_OK"
     (("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/health.json") ("METTACLAW_MODE_STATE_ROOT" "{home}/modes")
      ("METTACLAW_TELEGRAM_PRIMARY_CHAT_ID" "42")))
    ("tests/unit/telegram_files.metta" "UNIT_TELEGRAM_FILES_OK"
     (("PATH" "{home}/bin:/usr/bin:/bin") ("PYTHONHOME" "{home}/python") ("TMPDIR" "{home}/tmp")))
    ("tests/unit/runtime_health.metta" "UNIT_RUNTIME_HEALTH_OK"
     (("PATH" "{home}/bin:/usr/bin:/bin")
      ("METTACLAW_TELEGRAM_HEALTH_PATH" "{home}/telegram-health.json") ("METTACLAW_WORKING_SET_PATH" "{home}/working.json")
      ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/cognitive.json") ("METTACLAW_LOOP_MODE_PATH" "{home}/mode.json")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine") ("METTACLAW_LIFECYCLE_PATH" "{home}/lifecycle.json")
      ("METTACLAW_FUEL_MODE_PATH" "{home}/fuel.json") ("METTACLAW_ENGINE_FAILURE_PATH" "{home}/engine-failure")
      ("METTACLAW_MEMORY_BACKEND_CONFIG" "{home}/memory.json") ("METTACLAW_DEPLOYED_COMMIT" "abcdef0123456789")
      ("METTACLAW_COGNITIVE_STALE_SECONDS" "300")))
    ("tests/unit/display.metta" "UNIT_DISPLAY_OK"
     (("METTACLAW_STREAM_DIR" "{home}/display") ("METTACLAW_INSTANCE" "unit")
      ("METTACLAW_ACTIVITY_CALL_SCOPE" "coding a/b") ("METTACLAW_STREAM_PARENT" "parent-1")))
    ("tests/unit/display.metta" "UNIT_DISPLAY_OFF_OK")
    ("tests/unit/display_records_native.metta" "UNIT_DISPLAY_RECORDS_NATIVE_OK"
     (("METTACLAW_STREAM_DIR" "{home}/display")
      ("METTACLAW_INSTANCE" "drn")
      ("METTACLAW_EFFECT_RECEIPT_PATH" "{home}/receipts.jsonl")))
    ("tests/unit/commentary_observer.metta" "UNIT_COMMENTARY_OBSERVER_OK"
     (("METTACLAW_MODEL_COMMENTARY" "1") ("METTACLAW_PUBLIC_WORK_DIR" "{home}/worklog")))
    ("tests/unit/strategy_attempts.metta" "UNIT_STRATEGY_ATTEMPTS_OK"
     (("METTACLAW_STREAM_DIR" "{home}/display") ("METTACLAW_INSTANCE" "unit")
      ("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_PROGRESS_PATH" "{home}/state/progress.json")))
    ("tests/unit/host_io.metta" "UNIT_NATIVE_HOST_IO_OK")
    ("tests/unit/host_io_files.metta" "UNIT_NATIVE_HOST_FILES_OK")
    ("tests/unit/native_json_cursor.metta" "UNIT_NATIVE_JSON_CURSOR_OK")
    ("tests/unit/native_editor.metta" "UNIT_NATIVE_EDITOR_OK")
    ("tests/unit/native_terminal.metta" "UNIT_NATIVE_TERMINAL_OK")
    ("tests/unit/native_gateway_queue.metta" "UNIT_NATIVE_GATEWAY_QUEUE_OK")
    ("tests/unit/native_gateway_host.metta" "UNIT_NATIVE_GATEWAY_HOST_OK")
    ("tests/unit/native_gateway_lifecycle.metta" "UNIT_NATIVE_GATEWAY_LIFECYCLE_OK")
    ("tests/unit/native_gateway_fault.metta" "UNIT_NATIVE_GATEWAY_FAULT_OK")
    ("tests/unit/native_read_adapter_values.metta" "UNIT_NATIVE_READ_ADAPTER_VALUES_OK")
    ("tests/unit/native_gateway_growth.metta" "UNIT_NATIVE_GATEWAY_GROWTH_OK")
    ("tests/unit/memory_monitor.metta" "UNIT_NATIVE_MEMORY_MONITOR_OK")
    ("tests/unit/runtime_watch.metta" "UNIT_RUNTIME_WATCH_OK")
    ("tests/unit/native_examples.metta" "UNIT_NATIVE_EXAMPLES_OK")
    ("tests/unit/completion_recovery_checker.metta" "UNIT_COMPLETION_RECOVERY_CHECKER_OK")
    ("tests/unit/public_tree_audit.metta" "UNIT_PUBLIC_TREE_AUDIT_OK")
    ("tests/unit/runtime_protocol_probe.metta" "UNIT_RUNTIME_PROTOCOL_PROBE_OK")
    ("tests/unit/boot_state_contract.metta" "UNIT_BOOT_STATE_CONTRACT_OK")
    ("tests/unit/cetta_build_profile.metta" "UNIT_CETTA_BUILD_PROFILE_OK")
    ("tests/unit/cetta_source_snapshot.metta" "UNIT_CETTA_SOURCE_SNAPSHOT_OK")
    ("tests/unit/cetta_engine_builder.metta" "UNIT_CETTA_ENGINE_BUILDER_OK")
    ("tests/unit/semantic_memory_incremental.metta" "UNIT_SEMANTIC_MEMORY_INCREMENTAL_OK"
     (("METTACLAW_MEMORY_BACKEND_CONFIG" "{home}/backend.json")
      ("METTACLAW_ATTENTION_PATH" "{home}/attention.metta")
      ("METTACLAW_WORKSPACES_PATH" "{home}/workspaces.metta")))
    ("tests/unit/housekeeping.metta" "UNIT_NATIVE_HOUSEKEEPING_OK")
    ("tests/unit/operator_tools_native.metta" "UNIT_OPERATOR_TOOLS_NATIVE_OK")
    ("tests/unit/native_worklog_cli.metta" "UNIT_NATIVE_WORKLOG_CLI_OK")
    ("tests/unit/observatory.metta" "UNIT_NATIVE_OBSERVATORY_OK")
    ("tests/unit/observatory_parity.metta" "UNIT_OBSERVATORY_PARITY_OK")
    ("tests/unit/observatory_stream.metta" "UNIT_OBSERVATORY_STREAM_OK")
    ("tests/unit/observatory_publication.metta" "UNIT_OBSERVATORY_PUBLICATION_OK")
    ("tests/unit/observatory_qualification.metta" "UNIT_OBSERVATORY_QUALIFICATION_OK")
    ("tests/unit/viewer_scope.metta" "UNIT_VIEWER_SCOPE_OK")
    ("tests/unit/worklog_view_native.metta" "UNIT_WORKLOG_VIEW_IN_FLIGHT_OK")
    ("tests/unit/skill_first_line.metta" "UNIT_SKILL_FIRST_LINE_OK")
    ("tests/unit/audit_scope.metta" "UNIT_AUDIT_CORE_OK" (("NATIVE_AUDIT_PART" "core")))
    ("tests/unit/audit_scope.metta" "UNIT_AUDIT_SCOPE_OK" (("NATIVE_AUDIT_PART" "scope")))
    ("tests/unit/python_reference.metta" "UNIT_PYTHON_REFERENCE_OK")
    ("tests/unit/native_mail_channel.metta" "UNIT_NATIVE_MAIL_CHANNEL_OK")
    ("tests/unit/mail_install.metta" "UNIT_MAIL_INSTALL_OK")
    ("tests/unit/claw_mail_codex.metta" "UNIT_CLAW_MAIL_CODEX_OK" () (no-error-values))
    ("tests/unit/turn_additions_shape.metta" "UNIT_TURN_ADDITIONS_SHAPE_OK")
    ("tests/unit/initialize_concurrent.metta" "UNIT_INITIALIZE_CONCURRENT_OK")
    ("tests/unit/first_start.metta" "UNIT_FIRST_START_OK")
    ("tests/unit/project_task.metta" "UNIT_PROJECT_TASK_OK" (("NATIVE_CORE_PEER_HTTP" "{run}/native-http-peer")))
    ("tests/unit/recycle_request.metta" "UNIT_RECYCLE_REQUEST_OK")
    ("tests/unit/git_import_arguments.metta" "UNIT_GIT_IMPORT_ARGUMENTS_OK")
    ("tests/unit/service_cycles.metta" "UNIT_SERVICE_CYCLES_OK")
    ("tests/unit/event_turns.metta" "UNIT_EVENT_TURNS_OK")
    ("tests/unit/reactor.metta" "UNIT_REACTOR_OK")
    ("tests/unit/intentions.metta" "UNIT_INTENTIONS_OK")
    ("tests/unit/iteration.metta" "UNIT_ITERATION_OK")
    ("tests/unit/iteration_module.metta" "UNIT_ITERATION_MODULE_OK")
    ("tests/unit/iter_proofs.metta" "UNIT_ITER_PROOFS_OK")
    ("tests/unit/iteration_channel.metta" "UNIT_ITERATION_CHANNEL_OK")
    ("tests/unit/iteration_history.metta" "UNIT_ITERATION_HISTORY_OK")
    ("tests/unit/iteration_resume.metta" "UNIT_ITERATION_RESUME_OK")
    ("tests/unit/iteration_progress.metta" "UNIT_ITERATION_PROGRESS_OK" (("NATIVE_CORE_PEER_HTTP" "{run}/native-http-peer")))
    ("tests/unit/streaming_process.metta" "UNIT_STREAMING_PROCESS_OK")
    ("tests/unit/iter_process.metta" "UNIT_ITER_PROCESS_OK")
    ("tests/unit/energy_settings.metta" "UNIT_ENERGY_SETTINGS_OK")
    ("tests/unit/api_module.metta" "UNIT_API_MODULE_OK")
    ("tests/unit/retry_wake_compiler_native.metta" "UNIT_RETRY_WAKE_COMPILER_OK" () (no-error-values))
    ("tests/unit/native_state.metta" "UNIT_NATIVE_STATE_OK")
    ("tests/unit/recall_copies_model.metta" "UNIT_RECALL_COPIES_MODEL_OK")
    ("tests/unit/shell_engine.metta" "UNIT_SHELL_ENGINE_OK")
    ("tests/unit/native_jobs.metta" "UNIT_NATIVE_JOBS_OK")
    ("tests/unit/child_environment.metta" "UNIT_CHILD_ENVIRONMENT_OK"
     (("NOTIFY_SOCKET" "/run/fixture/notify") ("METTACLAW_JOBS_DIR" "{home}/jobs")))
    ("tests/unit/mode_sources.metta" "UNIT_MODE_SOURCES_OK")
    ("tests/unit/mail_k4.metta" "UNIT_MAIL_K4_OK")
    ("tests/unit/human_wake.metta" "UNIT_HUMAN_WAKE_OK")
    ("tests/unit/iter_authoring.metta" "UNIT_ITER_AUTHORING_OK")
    ("tests/unit/context_continuity.metta" "UNIT_CONTEXT_CONTINUITY_OK")
    ("tests/unit/loop_retry_safety.metta" "UNIT_LOOP_RETRY_SAFETY_OK")
    ("tests/unit/host_text.metta" "UNIT_HOST_TEXT_OK")
    ("tests/unit/control_input.metta" "UNIT_CONTROL_INPUT_OK")
    ("tests/unit/control_answers.metta" "UNIT_CONTROL_ANSWERS_OK")
    ("tests/unit/native_libraries.metta" "UNIT_NATIVE_LIBRARIES_OK")
    ("tests/unit/effect_receipts_source.metta" "UNIT_EFFECT_RECEIPTS_SOURCE_OK")
    ("tests/unit/engine_launcher.metta" "UNIT_ENGINE_LAUNCHER_OK")
    ("tests/test_nal.metta" "NAL_OK")
    ("tests/attention_graph_probe.metta" "ATTENTION_GRAPH_OK")
    ("tests/activity_carrier_probe.metta" "ACTIVITY_CARRIER_OK")
    ("tests/unit/provider_store.metta" "UNIT_PROVIDER_STORE_OK")
    ("tests/unit/provider_indexes.metta" "UNIT_PROVIDER_INDEXES_OK")
    ("tests/unit/provider_views.metta" "UNIT_PROVIDER_VIEWS_OK")
    ("tests/unit/provider_domain.metta" "UNIT_PROVIDER_DOMAIN_OK")
    ("tests/unit/provider_admission.metta" "UNIT_PROVIDER_ADMISSION_OK")
    ("tests/unit/provider_claims.metta" "UNIT_PROVIDER_CLAIMS_OK")
    ("tests/unit/provider_settlement.metta" "UNIT_PROVIDER_SETTLEMENT_OK")
    ("tests/unit/knowledge_store.metta" "UNIT_KNOWLEDGE_STORE_OK")
    ("tests/unit/provider_order.metta" "UNIT_PROVIDER_ORDER_OK")
    ("tests/unit/provider_index_store.metta" "UNIT_PROVIDER_INDEX_STORE_OK")
    ("tests/unit/provider_constraint_store.metta" "UNIT_PROVIDER_CONSTRAINT_STORE_OK")
    ("tests/unit/provider_policy.metta" "UNIT_PROVIDER_POLICY_OK"
     (("PROVIDER_POLICY_CASES" "{env}") ("PROVIDER_POLICY_EVIDENCE" "{env}")))
    ("tests/unit/coding_estate_native.metta" "UNIT_CODING_ESTATE_NATIVE_OK")
    ("tests/unit/hierarchy_store.metta" "UNIT_HIERARCHY_STORE_OK")
    ("tests/unit/shared_mail.metta" "UNIT_SHARED_MAIL_OK")
    ("tests/unit/sql_value.metta" "UNIT_SQL_VALUE_OK")
    ("tests/unit/scoped_observation.metta" "UNIT_SCOPED_OBSERVATION_OK")
    ("tests/unit/unicode_tables.metta" "UNIT_UNICODE_TABLES_OK")
    ("tests/unit/replay_evaluation.metta" "UNIT_REPLAY_EVALUATION_OK")
    ("tests/unit/telegram_reply_target.metta" "UNIT_TELEGRAM_REPLY_TARGET_OK")
    ("tests/unit/tmux.metta" "UNIT_TMUX_OK")
    ("tests/unit/tmux_qualification_native.metta" "UNIT_TMUX_QUALIFICATION_NATIVE_OK")
    ("tests/unit/streaming_benchmark_native.metta" "UNIT_STREAMING_BENCHMARK_NATIVE_OK")
    ("tests/unit/file_tools.metta" "UNIT_FILE_TOOLS_OK")
    ("tests/unit/file_read.metta" "UNIT_FILE_READ_OK")
    ("tests/unit/small_views.metta" "UNIT_SMALL_VIEWS_OK")
    ("tests/unit/command_arity.metta" "UNIT_COMMAND_ARITY_OK")
    ("tests/unit/command_arguments.metta" "UNIT_COMMAND_ARGUMENTS_TABLE_OK"
     (("METTACLAW_LIFECYCLE_PATH" "{home}/lifecycle.json") ("METTACLAW_EFFECT_RECEIPT_PATH" "{home}/receipts.jsonl")
      ("METTACLAW_OBSERVED_STRATEGY" "0") ("METTACLAW_WORKING_SET_PATH" "{home}/working.json")
      ("METTACLAW_JOBS_DIR" "{home}/jobs") ("METTACLAW_SHELL_TIMEOUT_SECONDS" "120")))
    ("tests/unit/answer_reading.metta" "UNIT_ANSWER_READING_OK")
    ("tests/unit/memory_health.metta" "UNIT_MEMORY_HEALTH_OK" (("METTACLAW_MEMORY_BACKEND_CONFIG" "{home}/cfg.json")))
    ("tests/unit/rest_timer.metta" "UNIT_REST_TIMER_OK")
    ("tests/unit/rest_commands.metta" "UNIT_REST_COMMANDS_OK"
      (("METTACLAW_WORKING_SET_PATH" "{home}/working.json")
       ("METTACLAW_HEARTBEAT_INTERVAL_SECONDS" "1800")))
    ("tests/unit/loop_controls.metta" "UNIT_LOOP_CONTROLS_OK"
      (("METTACLAW_LOOP_MODE_PATH" "{home}/mode.json") ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine")
       ("METTACLAW_RECYCLE_REQUEST_PATH" "{home}/recycle") ("METTACLAW_WAKE_REQUEST_PATH" "{home}/wake")))
    ("tests/unit/lifecycle_latch.metta" "UNIT_LIFECYCLE_LATCH_OK")
    ("tests/unit/fuel_policy_replay.metta" "UNIT_FUEL_POLICY_REPLAY_OK"
      (("METTACLAW_FUEL_MODE_PATH" "{home}/fuel/state.json")))
    ("tests/unit/mode_channel_boundary.metta" "UNIT_MODE_CHANNEL_BOUNDARY_OK"
      (("METTACLAW_MODE_STATE_ROOT" "{home}") ("METTACLAW_TELEGRAM_PRIMARY_CHAT_ID" "42")
       ("METTACLAW_TELEGRAM_SERVICE_SOCKET" "{home}/unreachable.sock")))
    ("tests/unit/durable_wake.metta" "UNIT_DURABLE_WAKE_OK")
    ("tests/unit/wake_vitals.metta" "UNIT_WAKE_VITALS_OK")
    ("tests/unit/control_menu_pages.metta" "UNIT_CONTROL_MENU_PAGES_OK")
    ("tests/unit/goal_write.metta" "UNIT_GOAL_WRITE_OK")
    ("tests/unit/goal_stack.metta" "UNIT_GOAL_STACK_OK")
    ("tests/unit/goal_stack_replay.metta" "UNIT_GOAL_STACK_REPLAY_OK")
    ("tests/unit/context_projection.metta" "UNIT_CONTEXT_PROJECTION_OK")
    ("tests/unit/pins_context.metta" "UNIT_PINS_CONTEXT_OK")
    ("tests/unit/action_window.metta" "UNIT_ACTION_WINDOW_OK"
      (("METTACLAW_HISTORY_PATH" "{home}/writer-history.metta")))
    ("tests/unit/context_caller.metta" "UNIT_CONTEXT_CALLER_OK")
    ("tests/unit/iter_authoring_receipts.metta" "UNIT_ITER_AUTHORING_RECEIPTS_OK")
    ("tests/unit/present_continuity.metta" "UNIT_PRESENT_CONTINUITY_OK")
    ("tests/unit/native_gateway_contract.metta" "UNIT_NATIVE_GATEWAY_CONTRACT_OK")
    ("tests/unit/json_failure_values.metta" "UNIT_JSON_FAILURE_VALUES_OK")
    ("tests/unit/turn_health_replay.metta" "UNIT_TURN_HEALTH_REPLAY_OK")
    ("tests/unit/request_capture.metta" "UNIT_REQUEST_CAPTURE_OK")
    ("tests/unit/sse_framing.metta" "UNIT_SSE_FRAMING_OK")
    ("tests/unit/responses_stream.metta" "UNIT_RESPONSES_STREAM_OK")
    ("tests/unit/commentary_classify.metta" "UNIT_COMMENTARY_CLASSIFY_OK" (("METTACLAW_MODEL_COMMENTARY" "1")))
    ("tests/unit/iter_request_roles.metta" "UNIT_ITER_REQUEST_ROLES_OK" (("METTACLAW_MODEL_COMMENTARY" "1")))
    ("tests/unit/case_catch_alls.metta" "UNIT_CASE_CATCH_ALLS_OK")
    ("tests/unit/completion_recovery_cases.metta" "UNIT_COMPLETION_RECOVERY_CASES_OK")
    ("tests/unit/task_context_claims.metta" "UNIT_TASK_CONTEXT_CLAIMS_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_STRATEGY_PATH" "{home}/state")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine")))
    ("tests/unit/public_work_dispatch.metta" "UNIT_PUBLIC_WORK_DISPATCH_OK")
    ("tests/unit/checkpoint_ledger.metta" "UNIT_CHECKPOINT_LEDGER_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")))
    ("tests/unit/cognition_ledger_reads.metta" "UNIT_COGNITION_LEDGER_READS_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_STRATEGY_PATH" "{home}/state")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine")))
    ("tests/unit/ledger_pages.metta" "UNIT_LEDGER_PAGES_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_STRATEGY_PATH" "{home}/state")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine")))
    ("tests/unit/context_failure_feedback.metta" "UNIT_CONTEXT_FAILURE_FEEDBACK_OK"
     (("METTACLAW_STRATEGY_PATH" "{home}/state") ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine")
      ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/health.json") ("METTACLAW_OBSERVED_STRATEGY" "1")))
    ("tests/unit/input_envelopes.metta" "UNIT_INPUT_ENVELOPES_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_STRATEGY_PATH" "{home}/state")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine")))
    ("tests/unit/llm_ledger_records.metta" "UNIT_LLM_LEDGER_RECORDS_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/health.json")
      ("METTACLAW_ACTIVE_LOOP_MODE" "godelclaw") ("METTACLAW_INSTANCE" "fixture")
      ("METTACLAW_ACTIVITY_CALL_CAPACITY" "2") ("METTACLAW_ACTIVITY_INTERACTIVE_RESERVE" "1")))
    ("tests/unit/llm_policy_replay.metta" "UNIT_LLM_POLICY_REPLAY_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")))
    ("tests/unit/model_call_lifetime.metta" "UNIT_MODEL_CALL_LIFETIME_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_LLM_POLICY_PATH" "{home}/policy.json")
      ("METTACLAW_TELEGRAM_HEALTH_PATH" "{home}/telegram/health.json")))
    ("tests/unit/provider_choices.metta" "UNIT_PROVIDER_CHOICES_OK"
     (("METTACLAW_PROVIDER_OBSERVATION_PATH" "{home}/state/provider-observations.json")
      ("ANTHROPIC_API_KEY" "unit-anthropic") ("KIMI_API_KEY" "kimi-fixture")
      ("KIMI_BASE_URL" "https://kimi.example.invalid/v1")))
    ("tests/unit/chatgpt_subscription.metta" "UNIT_CHATGPT_SUBSCRIPTION_OK"
     (("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer")))
    ("tests/unit/coding_guidance.metta" "UNIT_CODING_GUIDANCE_OK"
     (("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer")))
    ("tests/unit/coding_launch_verbs.metta" "UNIT_CODING_LAUNCH_VERBS_OK"
     (("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer")))
    ("tests/unit/coding_estate_verbs.metta" "UNIT_CODING_ESTATE_VERBS_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")))
    ("tests/unit/coding_estate_io.metta" "UNIT_CODING_ESTATE_IO_OK")
    ("tests/unit/coding_beside.metta" "UNIT_CODING_BESIDE_OK"
     (("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer")))
    ("tests/unit/coding_work_loop.metta" "UNIT_CODING_WORK_LOOP_OK"
     (("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer")
      ("XDG_RUNTIME_DIR" "{env}") ("DBUS_SESSION_BUS_ADDRESS" "{env}")))
    ("tests/unit/notice_cleanup.metta" "UNIT_NOTICE_CLEANUP_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")))
    ("tests/unit/notice_lifecycle_native.metta" "UNIT_NOTICE_LIFECYCLE_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_MODE_STATE_ROOT" "{home}/modes")
      ("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer")))
    ("tests/unit/observed_strategy.metta" "UNIT_OBSERVED_STRATEGY_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")))
    ("tests/unit/observe_shown_history.metta" "UNIT_OBSERVE_SHOWN_HISTORY_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")))
    ("tests/unit/request_lifecycle.metta" "UNIT_REQUEST_LIFECYCLE_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_STRATEGY_PATH" "{home}/state")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine") ("METTACLAW_OBSERVED_STRATEGY" "1")))
    ("tests/unit/runtime_context_facts.metta" "UNIT_RUNTIME_CONTEXT_FACTS_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/health.json")
      ("METTACLAW_MODE_STATE_ROOT" "{home}/modes") ("METTACLAW_EFFECT_RECEIPT_PATH" "{home}/receipts.jsonl")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine") ("METTACLAW_STRATEGY_PATH" "{home}/strategy")
      ("METTACLAW_OBSERVED_STRATEGY" "1") ("METTACLAW_CONTEXT_WINDOW_TOKENS" "100000")
      ("METTACLAW_LIFECYCLE_PATH" "{home}/lifecycle.json")))
    ("tests/unit/room_rules.metta" "UNIT_ROOM_RULES_OK")
    ("tests/unit/room_ledger.metta" "UNIT_ROOM_LEDGER_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")))
    ("tests/unit/task_context_ledger.metta" "UNIT_TASK_CONTEXT_LEDGER_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")))
    ("tests/unit/turn_host_claims.metta" "UNIT_TURN_HOST_CLAIMS_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_STRATEGY_PATH" "{home}/state")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine") ("METTACLAW_OBSERVED_STRATEGY" "1")
      ("METTACLAW_TELEGRAM_PRIMARY_CHAT_ID" "primary") ("METTACLAW_LIFECYCLE_PATH" "{home}/lifecycle.json")
      ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/health.json")
      ("METTACLAW_PROVIDER_OBSERVATION_PATH" "{home}/observations.json") ("METTACLAW_MODEL_STATE_PATH" "{home}/model.metta")))
    ("tests/unit/turn_checkpoint.metta" "UNIT_TURN_CHECKPOINT_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_STRATEGY_PATH" "{home}/state")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine") ("METTACLAW_WORKING_SET_PATH" "{home}/working.json")
      ("METTACLAW_OBSERVED_STRATEGY" "1")))
    ("tests/unit/turn_effect_claims.metta" "UNIT_TURN_EFFECT_CLAIMS_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_STRATEGY_PATH" "{home}/state")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine") ("METTACLAW_OBSERVED_STRATEGY" "1")))
    ("tests/unit/runtime_context_replay.metta" "UNIT_RUNTIME_CONTEXT_REPLAY_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")))
    ("tests/unit/task_context_projection.metta" "UNIT_TASK_CONTEXT_PROJECTION_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_STRATEGY_PATH" "{home}/state")
      ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine") ("METTACLAW_OBSERVED_STRATEGY" "1")))
    ("tests/unit/context_budget_usage.metta" "UNIT_CONTEXT_BUDGET_USAGE_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine")
      ("METTACLAW_OBSERVED_STRATEGY" "1")))
    ("tests/unit/mode_trace_replay.metta" "UNIT_MODE_TRACE_REPLAY_OK")
    ("tests/unit/help_arity_replay.metta" "UNIT_HELP_ARITY_REPLAY_OK")
    ("tests/unit/omega_port_utils.metta" "UNIT_OMEGA_PORT_UTILS_OK")
    ("tests/unit/omega_port_logger.metta" "UNIT_OMEGA_PORT_LOGGER_OK"
     (("OMEGA_DIR" "{home}/omega")))
    ("tests/unit/omega_port_helper.metta" "UNIT_OMEGA_PORT_HELPER_OK"
     (("OMEGA_DIR" "{home}/omega")))
    ("tests/unit/omega_port_fileio.metta" "UNIT_OMEGA_PORT_FILEIO_OK"
     (("OMEGA_DIR" "{home}/omega")))
    ("tests/unit/omega_port_providers.metta" "UNIT_OMEGA_PORT_PROVIDERS_OK")
    ("tests/unit/omega_port_config.metta" "UNIT_OMEGA_PORT_CONFIG_OK"
     (("OMEGA_DIR" "{home}/omega")))
    ("tests/unit/omega_port_plugin.metta" "UNIT_OMEGA_PORT_PLUGIN_OK"
     (("OMEGA_DIR" "{home}/omega")))
    ("tests/unit/omega_port_small.metta" "UNIT_OMEGA_PORT_SMALL_OK")
    ("tests/unit/omega_port_llm.metta" "UNIT_OMEGA_PORT_LLM_OK"
     (("OMEGA_DIR" "{home}/omega") ("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer")))
    ("tests/unit/omega_port_auth.metta" "UNIT_OMEGA_PORT_AUTH_OK"
     (("OMEGA_DIR" "{home}/omega") ("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer") ("OMEGA_AUTH_SECRET" " s3cret é ")))
    ("tests/unit/omega_port_irc.metta" "UNIT_OMEGA_PORT_IRC_OK" (("OMEGA_DIR" "{home}/omega") ("OMEGA_AUTH_SECRET" "s3cret")))
    ("tests/unit/omega_port_irc.metta" "UNIT_OMEGA_PORT_IRC_OK" (("OMEGA_DIR" "{home}/omega")))
    ("tests/unit/omega_port_slack.metta" "UNIT_OMEGA_PORT_SLACK_OK"
     (("OMEGA_DIR" "{home}/omega") ("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer") ("SL_BOT_TOKEN" "T") ("OMEGA_AUTH_SECRET" "s3cret")))
    ("tests/unit/omega_port_slack.metta" "UNIT_OMEGA_PORT_SLACK_OK"
     (("OMEGA_DIR" "{home}/omega") ("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer") ("SL_BOT_TOKEN" "T")))
    ("tests/unit/omega_port_mattermost.metta" "UNIT_OMEGA_PORT_MATTERMOST_OK"
     (("OMEGA_DIR" "{home}/omega") ("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer") ("OMEGA_AUTH_SECRET" "s3cret")))
    ("tests/unit/omega_port_mattermost.metta" "UNIT_OMEGA_PORT_MATTERMOST_OK"
     (("OMEGA_DIR" "{home}/omega") ("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer")))
    ("tests/unit/omega_port_wschat.metta" "UNIT_OMEGA_PORT_WSCHAT_OK" (("OMEGA_DIR" "{home}/omega")))
    ("tests/unit/omega_port_background.metta" "UNIT_OMEGA_PORT_BACKGROUND_OK"
     (("OMEGA_DIR" "{home}/omega") ("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer")))
    ("tests/unit/omega_port_telegram.metta" "UNIT_OMEGA_PORT_TELEGRAM_OK"
     (("OMEGA_DIR" "{home}/omega") ("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer") ("TG_BOT_TOKEN" "T") ("OMEGA_AUTH_SECRET" "s3cret")))
    ("tests/unit/omega_port_telegram.metta" "UNIT_OMEGA_PORT_TELEGRAM_OK"
     (("OMEGA_DIR" "{home}/omega") ("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer") ("TG_BOT_TOKEN" "T")))
    ("tests/unit/omega_port_auth_state.metta" "UNIT_OMEGA_PORT_AUTH_STATE_OK"
     (("OMEGA_DIR" "{home}/omega") ("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer") ("TG_BOT_TOKEN" "T")))
    ("tests/unit/omega_port_mock.metta" "UNIT_OMEGA_PORT_MOCK_OK" (("OMEGA_DIR" "{home}/omega")))
    ("tests/unit/omega_port_openclaw.metta" "UNIT_OMEGA_PORT_OPENCLAW_OK"
     (("OMEGA_DIR" "{home}/omega") ("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer")))
    ("tests/unit/omega_port_channels.metta" "UNIT_OMEGA_PORT_CHANNELS_OK"
     (("OMEGA_DIR" "{home}/omega")))
    ("tests/unit/omega_port_rag.metta" "UNIT_OMEGA_PORT_RAG_OK")
    ("tests/unit/omega_port_memory.metta" "UNIT_OMEGA_PORT_MEMORY_OK"
     (("OMEGA_DIR" "{home}/omega") ("METTACLAW_MEMORY_BACKEND_CONFIG" "{home}/backend.json")
      ("METTACLAW_ATTENTION_PATH" "{home}/attention.metta") ("METTACLAW_WORKSPACES_PATH" "{home}/workspaces.metta")))
    ("tests/unit/omega_port_staged.metta" "UNIT_OMEGA_PORT_STAGED_OK")
    ("tests/unit/omega_port_agent.metta" "UNIT_OMEGA_PORT_AGENT_OK")
    ("tests/unit/omega_port_turn.metta" "UNIT_OMEGA_PORT_TURN_OK"
     (("NATIVE_TEST_HTTP_FIXTURE" "{run}/native-http-peer") ("METTACLAW_MEMORY_BACKEND_CONFIG" "{home}/backend.json")
      ("METTACLAW_ATTENTION_PATH" "{home}/attention.metta") ("METTACLAW_WORKSPACES_PATH" "{home}/workspaces.metta")))
    ("tests/unit/omega_port_policy.metta" "UNIT_OMEGA_PORT_POLICY_OK"
     (("OMEGA_DIR" "{home}/omega")))
    ("tests/unit/omega_port_bridge.metta" "UNIT_OMEGA_PORT_BRIDGE_OK")
    ("tests/unit/omega_port_prolog.metta" "UNIT_OMEGA_PORT_PROLOG_OK"
     (("OMEGA_DIR" "{home}/omega")))
    ("tests/unit/provider_rejection.metta" "UNIT_PROVIDER_REJECTION_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("FIXTURE_API_KEY" "fixture-private-token")))
    ("tests/unit/stream_assembly.metta" "UNIT_STREAM_ASSEMBLY_OK")
    ("tests/unit/usage_history.metta" "UNIT_USAGE_HISTORY_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_LLM_POLICY" "managed")
      ("METTACLAW_INSTANCE" "fixture-agent") ("METTACLAW_ACTIVITY_CALL_SCOPE" "work-fixture")
      ("METTACLAW_LLM_COMPLETION_PATH" "{home}/completion.json")))
    ("tests/unit/working_state.metta" "UNIT_WORKING_STATE_LEDGER_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock")
      ("METTACLAW_OBSERVED_STRATEGY" "1")))
    ("tests/unit/configuration_render.metta" "UNIT_CONFIGURATION_RENDER_OK")
    ("tests/unit/native_console_presentation.metta" "UNIT_NATIVE_CONSOLE_PRESENTATION_OK")
    ("tests/unit/console_release_native.metta" "UNIT_CONSOLE_RELEASE_NATIVE_OK")
    ("tests/unit/cold_boot_lazy_modules.metta" "UNIT_COLD_BOOT_LAZY_OK"
     (("METTACLAW_ITER_TRANSFORM_DIR" "{home}/iter-transforms")
      ("METTACLAW_CLAUDE_AUTH_PATH" "{home}/no-claude-auth")
      ("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/no-ledger.sock")))
    ("tests/unit/native_console.metta" "UNIT_NATIVE_CONSOLE_OK"
     (("CETTA_SHARED_MAIL_SOCKET" "{home}/s")))
    ("tests/unit/conversation_index.metta" "UNIT_CONVERSATION_INDEX_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_ENGINE_STATE_PATH" "{home}/engine")))
    ("tests/unit/conversation_index_differential.metta" "UNIT_CONVERSATION_INDEX_DIFFERENTIAL_OK")
    ("tests/unit/receipt_observation.metta" "UNIT_RECEIPT_OBSERVATION_OK"
     (("METTACLAW_INPUT_LEDGER_SOCKET" "{home}/l.sock") ("METTACLAW_OBSERVED_STRATEGY" "1")
      ("METTACLAW_COGNITIVE_HEALTH_PATH" "{home}/health.json") ("METTACLAW_RECYCLE_REQUEST_PATH" "{home}/recycle.requested")
      ("METTACLAW_LIFECYCLE_PATH" "{home}/lifecycle.json")))))

(= (units:env $directory)
   (let $base (nt:environment $directory)
     (preq-free:append
       (("SYNTHETIC_MODEL" "unit-configured-model")
        ("METTACLAW_MODEL_STATE_PATH" (nt:join $directory "model-state"))
        ("METTACLAW_HEARTBEAT_INTERVAL_SECONDS" " 45 ") ("METTACLAW_COMMAND_BATCH_LIMIT" "0")
        ("METTACLAW_HISTORY_PATH" (nt:join $directory "journal/history.metta"))
        ("NATIVE_TEST_CORE" (nt:required-env "NATIVE_TEST_CORE"))
        ("NATIVE_CORE_BIN" (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
        ("CETTA_BIN" (path:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
        ("TEST_REPOSITORY" (system:getcwd))
        ("TEST_PTY_FIXTURE" (path:join (nt:required-env "NATIVE_TEST_ARTIFACTS") "native-pty"))
        ("METTACLAW_CONSOLE_CONTROL_ENTRY" (path:join (system:getcwd) "tests/fixtures/console_control_native.metta"))
        ("NATIVE_CORE_PEER" (path:join (nt:required-env "NATIVE_TEST_ARTIFACTS") "native-core-peer"))
        ("METTACLAW_CLAUDE_BIN" (path:join (nt:required-env "NATIVE_TEST_ARTIFACTS") "native-core-peer")))
       $base)))
; A setting may name a path in the unit's own scratch directory as "{home}/...",
; or in the run's artifacts as "{run}/..." to pass state between units that
; run in sequence (one process writes, the next reads). "{env}" passes the
; runner's own value of the same name, empty when it has none.
(= (units:homed $settings $directory $artifacts)
   (map-atom $settings $setting
     (let ($name $value) $setting
       ($name (if (== $value "{env}") (system:getenv-or-default $name "") (if (== $value "{home}") $directory
                (if (str:starts-with $value "{home}/")
                  (nt:join $directory (str:byte-slice $value 7 (str:byte-length $value)))
                  (if (str:starts-with $value "{run}/")
                    (nt:join $artifacts (str:byte-slice $value 6 (str:byte-length $value))) $value))))))))
(= (preq-free:append $front $back)
   (if (== $front ()) $back (cons-atom (car-atom $front) (preq-free:append (cdr-atom $front) $back))))
(= (units:override $base $extra)
   (let $keys (map-atom $extra $entry (car-atom $entry))
     (preq-free:append $extra (filter-atom $base $entry (not (units:member? (car-atom $entry) $keys))))))
(= (units:member? $key $keys)
   (if (== $keys ()) False (if (== $key (car-atom $keys)) True (units:member? $key (cdr-atom $keys)))))

; A case is (file marker), (file marker settings) or (file marker settings
; checks); the check no-error-values also refuses output that shows an
; (Error ...) value anywhere, not only a missing marker.
(= (units:one $root $engine $artifacts ($file $marker))
   (units:one $root $engine $artifacts ($file $marker () ())))
(= (units:one $root $engine $artifacts ($file $marker $extra))
   (units:one $root $engine $artifacts ($file $marker $extra ())))
; A unit that fails is named with the end of what it printed, and the others
; still run.
!(bind! &units-failed (new-state ()))
(= (units:failed $file $why)
   (let* (($_ (println! (UNIT_FAILED $file $why))) ($_ (change-state! &units-failed (cons-atom $file (get-state &units-failed))))) 0))
(= (units:ending $text)
   (let $length (str:char-length $text) (str:char-slice $text (max 0 (- $length 1500)) $length)))
(= (units:one $root $engine $artifacts ($file $marker $extra $checks))
   (let* (($directory (nt:join $artifacts (str:concat "u-" (str:byte-slice (system:uuid4-hex) 0 10))))
          ($_ (fs:make-directories $directory 448))
          ($ran (proc:run ($engine "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk" "--quiet" $file)
                          $root (units:override (units:env $directory) (units:homed $extra $directory $artifacts)) 600000 1048576)))
     (case $ran
       (((proc:exited 0 $output $noise)
          (let $_ (units:record-passes $file $output)
            (if (not (nt:contains $output $marker)) (units:failed $file (units:ending $output))
              (if (and (units:member? no-error-values $checks) (nt:contains $output "(Error "))
                (units:failed $file "it printed an error value")
                (let $_ (println! (UNIT_PASSED $file)) 1)))))
        ((proc:exited $status $output $noise) (units:failed $file (str:join "" ((units:ending $output) (units:ending $noise)))))
        ($other (units:failed $file $other))))))

;; A requirement whose case came back empty never ran and printed no PASS,
;; and the marker alone would pass it. So every requirement a unit's own code
;; writes, (nt:require NAME ...) outside string literals, must have printed
;; its PASS in at least one of the file's registrations (several registrations
;; of a file may each enable different cases), or its SKIP with the reason
;; this host cannot exercise it (nt:skip); every skip is listed at the end.
;; (nt:require NAME False), a failure path, is not counted. A requirement
;; inside a string belongs to a program the unit writes for a child, whose
;; marker it checks.
!(bind! &units-require (new-state (re:compile "\\(nt:require ([^\\s()\"]+)")))
!(bind! &units-pass (new-state (re:compile "\\(PASS ([^\\s()\"]+)\\)")))
!(bind! &units-skip (new-state (re:compile "\\(SKIP ([^\\s()\"]+) ")))
; (nt:require NAME False) marks a failure path, as on a wait's timeout: it
; never passes, by design.
!(bind! &units-failure-only (new-state (re:compile "\\(nt:require [^\\s()\"]+ False\\)")))
!(bind! &units-string (new-state (re:compile "\"(?:[^\"\\\\]|\\\\.)*\"")))
!(bind! &units-seen (new-space))
(= (units:names $pattern $text)
   (case (re:find-all $pattern $text)
     (((re:matches $matches) (unique-atom (units:group-texts $matches $text)))
      ($none ()))))
(= (units:required-names $source)
   (let* (($code (re:replace-literal (get-state &units-string) $source "\"\""))
          ($checked (re:replace-literal (get-state &units-failure-only) $code "")))
     (units:names (get-state &units-require) $checked)))
(= (units:record-passes $file $output)
   (let* (($passed (map-atom (units:names (get-state &units-pass) $output) $name
                     (let $seen (UnitPassedV1 $file $name) (add-atom &units-seen $seen))))
          ($skipped (map-atom (units:names (get-state &units-skip) $output) $skip
                      (let* (($reached (UnitPassedV1 $file $skip)) ($_ (add-atom &units-seen $reached))
                             ($noted (UnitSkippedV1 $file $skip))) (add-atom &units-seen $noted)))))
     $passed))
(= (units:skipped) (unique-atom (collapse (match &units-seen (UnitSkippedV1 $file $name) ($file $name)))))
(= (units:never-ran $root $files)
   (filter-atom
     (map-atom $files $file
       (let $required (units:required-names (fs:read-text (nt:join $root $file)))
         ($file (filter-atom $required $name
                  (== (collapse (match &units-seen (UnitPassedV1 $file $name) True)) ())))))
     $row (let ($file $missing) $row (not (== $missing ())))))
(= (units:group-texts $matches $source)
   (case $matches
     (((LCons $match $rest) (cons-atom (re:group-text $match $source 1) (units:group-texts $rest $source)))
      ($end ()))))

(= (units:selected $all $only)
   (if (== $all ()) ()
     (let ($case $rest) ((car-atom $all) (cdr-atom $all))
       (if (or (== $only "") (nt:contains (car-atom $case) $only))
         (cons-atom $case (units:selected $rest $only))
         (units:selected $rest $only)))))

(= (units:run $root $engine $artifacts $cases $count)
   (if (== $cases ()) $count
     (let $_ (units:one $root $engine $artifacts (car-atom $cases))
       (units:run $root $engine $artifacts (cdr-atom $cases) (+ $count 1)))))
; NATIVE_UNIT_SHARD, as "2/8", runs every eighth file from the third on, so that
; eight runs side by side cover them all.
(= (units:sharded $cases $shard)
   (if (== $shard "") $cases
     (let* ((($mine $count) (map-atom (str:split "/" $shard) $digits (str:string->number $digits)))
            ($files (unique-atom (map-atom $cases $case (car-atom $case)))))
       (units:files-of $cases $files $mine $count 0))))
(= (units:files-of $cases $files $mine $count $at)
   (if (== $files ()) ()
     (let* (($file (car-atom $files)) ($rest (units:files-of $cases (cdr-atom $files) $mine $count (+ $at 1))))
       (if (== (% $at $count) $mine)
         (append (filter-atom $cases $case (== (car-atom $case) $file)) $rest) $rest))))
(= (units:from $cases $start)
   (if (or (== $start "") (== $cases ())) $cases
     (if (nt:contains (car-atom (car-atom $cases)) $start) $cases
       (units:from (cdr-atom $cases) $start))))

(= (units:main)
   (let* (($root (system:cwd)) ($engine (nt:join (nt:required-env "NATIVE_TEST_CORE") "cetta"))
          ($artifacts (nt:required-env "NATIVE_TEST_ARTIFACTS"))
          ($peer (path:join $artifacts "native-core-peer"))
          ($_ (nt:exit-ok (proc:run ("cc" "-std=c11" "-O2" "-Wall" "-Wextra" "-Werror"
                        "tests/fixtures/native_core_peer.c" "-o" $peer) $root (nt:environment $artifacts) 30000 65536)))
          ($pty (path:join $artifacts "native-pty"))
          ($_ (nt:exit-ok (proc:run ("cc" "-std=c11" "-O2" "-Wall" "-Wextra" "-Werror"
                        "tests/fixtures/native_pty.c" "-o" $pty) $root (nt:environment $artifacts) 30000 65536)))
          ; units that name "{run}/native-http-peer" talk to this fixture
          ($http (path:join $artifacts "native-http-peer"))
          ($_ (nt:exit-ok (proc:run ("cc" "-std=c11" "-O2" "-Wall" "-Wextra" "-Werror"
                        "tests/fixtures/native_http_peer.c" "-o" $http) $root (nt:environment $artifacts) 30000 65536)))
          ($only (system:getenv-or-default "NATIVE_UNIT" ""))
          ($cases (units:sharded (units:selected (units:from (units:all) (system:getenv-or-default "NATIVE_UNIT_START" "")) $only)
                                 (system:getenv-or-default "NATIVE_UNIT_SHARD" "")))
          ($_ (nt:require unit-selection-nonempty (not (== $cases ())))))
     (let* (($count (units:run $root $engine $artifacts $cases 0))
            ($never (units:never-ran $root (unique-atom (map-atom $cases $case (car-atom $case)))))
            ($_ (map-atom $never $row (println! (UNIT_REQUIREMENTS_NEVER_RAN $row))))
            ($_ (map-atom (units:skipped) $skip (println! (UNIT_REQUIREMENT_SKIPPED $skip))))
            ($failed (get-state &units-failed))
            ($_ (nt:require every-unit-passed (== $failed ())))
            ($_ (nt:require every-unit-requirement-ran (== $never ()))))
       $count)))
!(let $count (units:main) (println! (NATIVE_UNITS_PASSED $count)))
