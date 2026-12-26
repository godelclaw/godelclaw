; Prepare persistent mode data without replacing an existing identity or memory.
!(import! &self ./tool_io_cetta.metta)
!(import! &self ../src/text_cetta.metta)
(= (mode-prepare:copy $source $destination)
   (case (fs:read-text-result $source 0 "raw")
     ((("ok" $bytes) (sf:replace $destination $bytes 432 True))
      ($bad (Error mode-prepare (Fault (unreadable-seed $source)))))))
(= (mode-prepare:seed $source $destination)
   (if (fs:exists $destination) True (mode-prepare:copy $source $destination)))
(= (mode-prepare:tree $source $destination)
   (let* (($_ (fs:make-directories $destination 504))
          ($results (map-atom (fs:entries $source) $name
            (let* (($from (path:join $source $name)) ($to (path:join $destination $name)))
              (if (mode-tool:directory? $from) (mode-prepare:tree $from $to)
                (mode-prepare:seed $from $to))))))
     (if (== (filter-atom $results $result (!= $result True)) ()) True
       (Error mode-prepare (Incomplete seed-not-durable)))))
(= (mode-prepare:identity)
   (let* (($addition (system:getenv-or-default "METTACLAW_MODE_PROMPT_ADDITION" ""))
          ($agent (system:getenv-or-default "METTACLAW_AGENT_ROOT" (mode-tool:app-root)))
          ($path (if (!= $addition "") $addition
                   (system:getenv-or-default "METTACLAW_PROMPT_PATH" (path:join $agent "memory/soul.md"))))
          ($fallback (path:join $agent "identity/default-soul.md")))
     (if (and (mode-host:standalone?) (== $addition "")) ""
       (claw-text:prompt
         (if (fs:is-file $path) (fs:read-text $path)
           (if (fs:is-file $fallback) (fs:read-text $fallback) ""))))))
; Adapt only the upstream seed's two host references. A user addition,
; existing prompt or another mode's prompt passes through untouched.
(= (mode-prepare:base-prompt $source)
   (let $text (fs:read-text $source)
     (if (!= $source (path:join (mode-tool:app-root) "modes/iter/upstream/prompt.txt")) $text
       (let $native (str:join "You are an Iter agent running on CeTTa."
                      (str:split "You are an Iter agent ran by iter.py." $text))
         (str:join "To add tools and context transformations, see reprogramming-native.txt."
           (str:split "To add ./tools/, ./channels/, and context ./transformations/ to yourself, please see reprogramming.txt." $native))))))
(= (mode-prepare:prompt $source $destination)
   (mode-prepare:prompt $source $destination ""))
(= (mode-prepare:prompt $source $destination $channel-note)
   (if (fs:exists $destination) True
     (let* (($base (mode-prepare:base-prompt $source)) ($identity (mode-prepare:identity))
            ($text (str:concat $base (if (== $identity "") ""
                     (str:join "" ("\n\nAgent identity and standing instructions:\n" $identity $channel-note))))))
       (sf:replace $destination $text 432 True))))
(= (mode-prepare:iter-tool $name)
   (let* (($root (mode-tool:app-root)) ($runtime (mode-host:root))
          ($legacy (path:join (path:join $runtime "tools") (str:concat $name ".py")))
          ($current (path:join (path:join $runtime "tools") (str:concat $name ".metta")))
          ($pinned (mode-prepare:legacy-entry $name))
          ($template (path:join (path:join $root "modes/iter/templates") (str:concat $name ".metta"))))
     (if (fs:exists $current) True
       (if (and (fs:exists $legacy) (not (mode-prepare:legacy-known? $legacy $pinned)))
         (Error mode-prepare (Forbidden (modified-legacy-tool-needs-native-component $name)))
         (mode-prepare:seed $template $current)))))
(= (mode-prepare:hash-matches? $path $digest)
   (case (fs:sha256-file $path)
     (((fs:hashed-v1 $digest $_) True) ($bad False))))
; The old and current unedited tools can both be migrated.
(= (mode-prepare:legacy-known? $path $entry)
   (or (mode-prepare:hash-matches? $path (sf:get $entry "sha256" ""))
       (mode-prepare:hash-matches? $path (sf:get $entry "previous_sha256" ""))))
(= (mode-prepare:legacy-entry $name)
   (let* (($manifest (sf:native-object (path:join (mode-tool:app-root) "modes/iter/upstream-manifest.json")))
          ($wanted (str:join "" ("tools/" $name ".py")))
          ($rows (filter-atom (mode-host:array $manifest "files") $row (== (sf:get $row "path" "") $wanted))))
     (if (== (size-atom $rows) 1) (car-atom $rows)
       (Error mode-prepare (Unsolvable pinned-tool-not-declared)))))
(= (mode-prepare:iter)
   (let* (($root (mode-tool:app-root)) ($runtime (mode-host:root))
          ($_ (map-atom ("tools" "channels" "memory" "skills" "transformations") $name
                 (fs:make-directories (path:join $runtime $name) 504)))
          ($tools (map-atom ("shell" "send" "python" "nop") $name (mode-prepare:iter-tool $name)))
          ($shared (if (mode-host:standalone?) ()
                     (map-atom ("remember" "query" "episodes") $name
                       (mode-prepare:seed (path:join (path:join $root "modes/iter/templates") (str:concat $name ".metta"))
                                          (path:join (path:join $runtime "tools") (str:concat $name ".metta"))))))
          ($prompt (mode-prepare:prompt (path:join $root "modes/iter/upstream/prompt.txt") (path:join $runtime "prompt.txt")
                     (if (mode-host:standalone?) ""
                       "\nThis mode's Telegram channel is named telegram. Keep your own identity.\n")))
          ($guidance (mode-prepare:copy (path:join $root "modes/iter/reprogramming-native.txt") (path:join $runtime "reprogramming-native.txt"))))
     (if (and (== (filter-atom (list:append $tools $shared) $result (!= $result True)) ()) (and (== $prompt True) (== $guidance True)))
       True (Error mode-prepare (Incomplete iter-preparation-failed)))))
(= (mode-prepare:omega)
   (let* (($source (path:join (mode-tool:app-root) "modes/omega/upstream/memory"))
          ($memory (path:join (mode-host:root) "repos/Omega/memory"))
          ($_ (fs:make-directories $memory 504))
          ($prompt (mode-prepare:prompt (path:join $source "prompt.txt") (path:join $memory "prompt.txt"))))
     (if (== $prompt True) (mode-prepare:tree $source $memory) $prompt)))
; Upstream Omega's data: its prompts and history once. An agent's configuration comes from each
; release; at a terminal it is copied once, and the changes a person makes to it stay.
(= (mode-prepare:upstream-omega)
   (let* (($omega (path:join (mode-tool:app-root) "modes/omega"))
          ($source (path:join $omega "port/upstream/memory"))
          ($settings (path:join $omega "staged/config"))
          ($data (path:join (mode-host:root) "repos/Omega"))
          ($memory (path:join $data "memory")) ($config (path:join $data "config"))
          ($_ (fs:make-directories $memory 504)) ($_ (fs:make-directories $config 504))
          ($prompt (mode-prepare:prompt (path:join $source "prompt.txt") (path:join $memory "prompt.txt")))
          ($copied (map-atom (fs:entries $settings) $name
             (let* (($from (path:join $settings $name)) ($to (path:join $config $name)))
               (if (mode-host:standalone?) (mode-prepare:seed $from $to) (mode-prepare:copy $from $to))))))
     (if (!= $prompt True) $prompt
       (if (== (filter-atom $copied $result (!= $result True)) ()) (mode-prepare:tree $source $memory)
         (Error mode-prepare (Incomplete omega-configuration-not-durable))))))
(= (mode-prepare:run)
   (let* (($runtime (mode-host:root))
          ($ledger-path (path:join $runtime "adapter-ledger.json"))
          ($previous (sf:native-object $ledger-path))
          ($expected (system:getenv-or-default "METTACLAW_MODE_PROFILE" "supervised"))
          ($profile (sf:get $previous "profile" $expected)))
     (if (!= $profile $expected) (Error mode-prepare (Forbidden state-belongs-to-another-profile))
       (let $result (if (== (mode-host:name) "iter") (mode-prepare:iter)
                      (if (== (system:getenv-or-default "OMEGA_CORE" "native") "upstream") (mode-prepare:upstream-omega)
                        (mode-prepare:omega)))
         (if (!= $result True) $result
           (sf:replace $ledger-path
             (turn:json (sf:put-all $previous
               ((JsonPair "profile" $expected) (JsonPair "native_cognitive_core" True)
                (JsonPair "mode" (mode-host:name)) (JsonPair "checkpoint_schema" 1)
                (JsonPair "tool_protocol" "modes/protocol/ToolCalls.module"))))
             432 True))))))
!(let $prepared (mode-prepare:run)
   (if (== $prepared True) True
     (let $_ (system:write stderr (str:concat (diagnostic:text $prepared 1200) "\n")) (system:exit 2))))
