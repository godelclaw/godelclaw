!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library system))
!(import! &self ./src/state_ledger.metta)
!(import! &self ./src/gateway_client_cetta.metta)
!(import! &self ./src/mcp_bridge_cetta.metta)
!(import! &self ./src/mode_state.metta)
!(import! &self ./src/skills_help.metta)
!(import! &self ./src/iter_authoring_cetta.metta)
!(import! &self ./src/claude_bridge_cetta.metta)
; What the agent can do, as it reads it: grouped, each command in its own words.
(= (getLegacySkills)
   ("(help \"name\") explains any command in full. (check \"(command ...)\") reads a command without running it."
    ""
    "## Shell and files"
    "(shell \"command\" [timeout])  Run a command and wait for it, 120 seconds unless you say otherwise; 0 waits to the end. What takes longer goes on in the background, and you are woken when it ends."
    "(watch \"name\" \"command\" [\"place\"])  Start or replace a job that returns after restart. See new lines together, or send each to a place (reply for this person) without another model call. Flush lines. Use job-stop with the name."
    "(background \"command\")  Run something long; you are woken when it ends, with its exit status and last output. (jobs) lists what runs, (job-output \"id\") shows the end of one's output, (job-stop \"id\") stops it."
    "(read-file \"path\" [max-bytes])  The whole file, up to 2000000 bytes; 0 sets no limit. A picture (PNG, JPEG, GIF, WebP) is shown to you. (read-lines \"path\" start count) reads a part."
    "(write-file \"path\" \"content\")  Write a whole file; the earlier one is kept as a backup. (append-file \"path\" \"line\") adds a line. (edit-file \"path\" \"old string\" \"new string\") replaces a text that occurs exactly once."
    "(ls-tree \"dir\" depth)  What a folder holds, with sizes. (grep-files \"pattern\" \"dir\") finds text in its files."
    "(metta \"expression\")  Evaluate MeTTa. In the shell, cetta --list-languages names the dialects."
    "(vitals)  The machine and you: uptime, load, memory, the heaviest processes."
    "(tmux-windows)  The tmux windows of this account. (tmux-peek \"session:window\" lines) reads one, (tmux-send \"session:window\" \"text\") types into one."
    ""
    "## People and other agents"
    "(send \"message\")  Reply to the person. (send \"place\" \"message\") addresses terminal, telegram, telegram:CHAT_ID, mail:NAME, or the configured IRC or Mattermost channel."
    "(send-file \"path\" \"caption\")  Send a file. (send-image \"path\" \"caption\") shows a picture in the chat; an .svg is turned into a .png."
    "(recent-messages \"chat\" message-count)  The last messages of a chat, named by its title or id, from both sides."
    "(delete-my-recent \"chat id\" message-count)  Take back your own last messages. (delete-message-exact \"chat id\" message-id) takes back one."
    "Mail arrives by itself. (mail-receive) looks now."
    "(energy)  How many steps each person's message gives you. (energy-set \"default|name|id\" \"full|mid|light\") changes it."
    ""
    "## The web"
    "(search \"question\" [\"question\" ...])  Search, up to six questions at once. (search-ddg \"question\") and (search-tavily \"question\") use one engine."
    "(read-url \"address\" [\"words\"])  A page as text; with words, the passages around them. (find-in-url \"address\" \"words\") does the same."
    "(browse \"open\" \"address\")  Use a page: it comes back as an outline whose elements have names such as @e12, for (browse \"click\" \"@e12\") and the like."
    ""
    "## Longer work"
    "(work \"task\" [\"workdir\" [\"model\" [\"effort\"]]])  Start a coding session that plans, edits and tests until it is done and then mails you its report, while you stay free. (work-status [\"id\"]) shows sessions, (work-steer \"id\" \"guidance\") adds guidance, (work-resume \"id\" [\"current\"]) continues one, (work-stop \"id\"), (work-hold \"id\" \"reason\" [\"review date\"]), (work-archive \"id\" \"reason\")."
    "(claude-code \"question\")  One question to Claude Code, where that has been switched on."
    ""
    "## Rest"
    "(rest)  Rest until somebody writes or something you started ends."
    "(rest duration [\"intention\"])  Rest for so many seconds; with 0 until somebody writes. (rest duration (quote (command ...))) runs one command at the end of it without another step of yours."
    "(nop)  End this burst without resting."
    ""
    "## Goals"
    "(goals)  Your goals, with how much attention each has. (goal-write (goal name Area sti:0.8 lti:0.3 vibes:(a b) blocked-by:none last-verified:never note:why it matters)) adds or changes one. (goal-focus \"name\") says which one you are working on, \"\" none."
    "(goal-edit \"name\" [\"note\" [\"blocked-by\"]])  Change only the fields you give. Use () to keep the note, none to clear a blocker or until-YYYY-MM-DD to wait for a date."
    "(goal-intent \"name~.8\")  How much your present work serves a goal in area Root. (goal-drop \"name\" \"reason\") ends one; goal-write can bring it back."
    ""
    "## Memory and notes"
    "(remember \"memory\")  Keep something for later. (query \"phrase\" [count] [\"similarity|attention|hybrid\"]) finds it again. (memory-read \"id\"), (memory-edit \"id\" \"replacement\"), (memory-history \"id\"), (forget \"id\" [\"reason\"])."
    "(pin \"note\")  A short note that stays in view. (pins) shows all, (unpin \"fragment\") removes the one that holds it."
    "(task-note \"text\")  A note on the work at hand; it stays in view when older steps have been summarized."
    "(task-history [\"id\" from count])  Your earlier steps. (task-read \"id\" [offset]) shows a whole result."
    "(topics)  Your working topics. (topic-select \"name\") changes to one, (topic-note \"notes\") keeps its notes."
    "(memory-open \"id\" [depth])  A tree of memories. (memory-find \"phrase\" [\"root\"]), (memory-node \"id\" kind \"title\" \"text\" [children] [sources]), (memory-link \"parent\" \"child\"), (memory-summary \"id\" \"text\"), (memory-original \"id\" revision), (memory-retire \"id\" [\"reason\"]), (memory-focus \"id\" [depth]) keeps one in view, (memory-window characters) sets how much of it."
    "(memory-health)  Whether memory works. (memory-pending) shows what is not stored yet, (memory-retry) tries again."
    ""
    "## Yourself"
    "(llm-models)  The models you can run on. (llm-set-model \"name\") changes yours, (llm-usage [count]) shows your recent calls, (llm-quota [\"all\"]) shows the current budget or all supported providers."
    "(mode)  The loop you run in. (modes) lists them, (mode-set \"name\") changes it."
    "(settings [\"group\"])  What can be set. (setting \"group\" \"key\" [value]) reads or changes one. (context-policy) shows how much of your past is in view; (context-policy tokens) and (context-policy \"full\") change it."
    "(command-receipts [\"cursor\"])  What your commands did. (model-result \"id\") shows an answer of yours that was not read. (model-jobs), (requests), (request-page offset), (request-status \"id\"), (request-read \"id\" offset)."
    "(iter-transformations)  MeTTa you have written that changes your next request. (iter-transform-write \"10_name.metta\" \"(= (iter-transform $visible) (success $visible))\"), (iter-transform-disable \"10_name.metta\"), (iter-transform-enable \"10_name.metta\")."
    "(sibling-status)  The other agent beside you. (sibling-on), (sibling-off \"reason\")."
    "(mcp-servers)  Tools from MCP servers. (mcp-tools \"server\"), (mcp-tool-info \"server\" \"tool\"), (mcp-call \"server\" \"tool\" \"{json}\")."))

; A code search that only some machines have: listed where its command is installed.
(= (skills:code-search)
   (if (fs:is-file (path:join (system:getenv-or-default "HOME" "") ".local/bin/mycode"))
     ("mycode, in the shell: search your own running code, its callers and recent changes: (shell \"mycode search|get|uses|calls|changed|status ...\"); (help \"mycode\") says more.")
     ()))

(= (getSkills) (union-atom (union-atom (getLegacySkills) (skills:code-search)) (api:prompt-lines)))

;; Background jobs return immediately, and the
;; runtime wakes the agent when a job ends.  Vitals are read on demand.

(= (vitals) (runtime-support:vitals))

;; Shared execution code, separate agent-owned queues. These requests never
;; start a gateway and do not replace any existing skill implicitly.
(= (gateway-tools) (gateway:tools))
(= (gateway-start $id $tool $json)
   (gateway:start $id $tool (utils:decode-safe $json)))
(= (gateway-status $id) (gateway:status $id))
(= (gateway-cancel $id) (gateway:cancel $id))

!(import! &self ./src/file_io)
!(import! &self ./src/shell_io)
!(import! &self ./src/hierarchical_memory)


(= (metta $str)
   (let* (($read (sread $str)) ($code (metta:calm $read)))
        (eval $code)))
; MeTTa's own test and assert end the whole process when they fail. Here they
; say what they found.
(: metta:calm (-> Atom %Undefined%))
(= (metta:calm $code)
   (case (get-metatype $code)
     ((Variable $code)
      (Expression (if (== $code ()) ()
        (let* (($head (car-atom $code)) ($tail (cdr-atom $code)) ($first (metta:calm $head)) ($rest (metta:calm $tail)))
          (cons-atom $first $rest))))
      ($single (if (== $code test) metta:same (if (== $code assert) metta:true $code))))))
(= (metta:same $is $should) (if (=alpha $is $should) (is $is as it should) (is $is but should be $should)))
(= (metta:true $claim) (if (== $claim True) true (assertion failed)))

;; This is Iter's mutable developmental seam, deliberately distinct from
;; proposal-bound edits to stable source.  A captured in-flight request is
;; never rewritten.
(= (iter-transformations)
   (author:list))

(= (iter-transform-write $name $source)
   (author:run "write" $name $source))

(= (iter-transform-disable $name)
   (author:run "disable" $name ""))

(= (iter-transform-enable $name)
   (author:run "enable" $name ""))

;; Rest is a pause, not a spend. The budget still held is banked by the loop
;; and handed back when the rest ends, so a short nap no longer costs a whole
;; breath. The loop does the banking because only it can see the periphery.
(= (rest:duration $seconds)
   (case (erv:int (erv:cross $seconds))
     (((ErFailure $class $message $_) (Error rest (Unsolvable ($class $message))))
      ($number (if (== (get-type $number) Number) (if (== $number 0) 0 (max 1 $number))
                 (Error rest (Unsolvable invalid-duration)))))))

;; A rest that takes effect ends the stretch of work before it as well
;; (src/goal_bookkeeping_cetta.metta).
(= (rest:take-effect)
   (progn (gk:rested) (loop-directive-set rest-request 1)))
(= (rest)
   (progn (working:rest-cancel)
          (loop-directive-set rest-await-input 1)
          (rest:take-effect)
          (loop-directive-set pending-continuation (quote no-continuation))
          (RESTING budget-banked)))

;; With 0 seconds a rest lasts like a bare one, until somebody writes.
(= (rest:until-heard $why)
   (progn (rest)
          (working:intent-save (utils:decode-safe $why))
          (RESTING budget-banked intent (utils:decode-safe $why))))
(= (rest $seconds)
   ;; Rest duration remains the agent's decision. An authenticated owner
   ;; message or /wake may deliberately end it; other activity queues.
   (let $n (rest:duration $seconds)
     (if (or (turn:failed? $n) (== $n 0)) (if (== $n 0) (rest) $n)
        (progn (working:rest-cancel)
               (working:rest-hold $n)
               (loop-directive-set rest-await-input 0)
               (rest:take-effect)
               (loop-directive-set sleep-interval $n)
               (loop-directive-set pending-continuation
                                   (quote no-continuation))
               (RESTING budget-banked sleep-interval-seconds $n)))))

(= (rest-command $seconds $continuation)
   ;; The opaque constructor keeps the command inert when it is read from the
   ;; generic coordinate store.  The wait adapter is the sole consumer that
   ;; unwraps it after the timer expires.
   (let* (($given (rest:duration $seconds)) ($n (if (== $given 0) 1 $given)))
     (if (turn:failed? $n) $n
        (progn (working:rest-schedule $n (quote $continuation))
               (working:rest-hold $n)
               (loop-directive-set rest-await-input 0)
               (rest:take-effect)
               (loop-directive-set sleep-interval $n)
               (loop-directive-set pending-continuation
                                   (continuation-value $continuation))
               (RESTING budget-banked
                        sleep-interval-seconds $n
                        continuation (quote $continuation))))))

(= (rest $seconds $why)
   ;; Preserve the original intention-bearing rest.  Unlike a quoted command,
   ;; text is context for the next waking rather than executable data.
   (let $n (rest:duration $seconds)
     (if (or (turn:failed? $n) (== $n 0)) (if (== $n 0) (rest:until-heard $why) $n)
        (progn (working:rest-cancel)
               (working:rest-hold $n)
               (loop-directive-set rest-await-input 0)
               (rest:take-effect)
               (loop-directive-set sleep-interval $n)
               (loop-directive-set pending-continuation
                                   (quote no-continuation))
               (working:intent-save
                          (utils:decode-safe $why))
               (RESTING budget-banked
                        sleep-interval-seconds $n
                        intent (utils:decode-safe $why))))))

;; What the work since the last rest came to, goal by goal, is handed to the
;; goals once the rest has taken effect. A text that cannot be read is answered
;; and never stands in the way of the rest.
(= (rest $seconds $why $helped)
   (rest:reported (if (== $why "") (rest $seconds) (rest $seconds $why)) $helped))
(= (rest:reported $rested $helped)
   (if (turn:failed? $rested) $rested
     (append $rested (gk:rest-report (utils:decode-safe $helped)))))

;; A burst ends at its step bound or via nop. Ending a burst is a pacing
;; decision; protected work remains active until its task checker accepts.
(= (nop)
   (progn (loop-directive-set loops 0)
          (loop-directive-set burst-end nop)
          (BURST_COMPLETE loops-left 0)))

(= (mode) (mode:view))
(= (modes) (mode:list-view))
(= (requests) (turn:view))
(= (request-status $request) (turn:request-status $request))
(= (request-focus $request) (turn:focus-request $request))
(= (request-page $offset) (turn:request-page $offset))
(= (request-page $offset $count) (turn:request-page $offset $count))
(= (request-read $request $offset) (turn:request-read $request $offset))
(= (request-disposition $request $disposition $reason)
   (turn:request-disposition $request $disposition $reason))
(= (mode-set $name) (mode:set $name))

;; Telegram file/image delivery. The result string says what happened —
;; "sent <name> (<n> bytes) to chat <id>" or the actual failure reason.
;; send-image previews inline; SVG is rasterized to PNG when a converter
;; exists, otherwise delivered as a file (Telegram cannot preview SVG).
(= (send-file $path) (tg:send-file (format-args "{}" (cons-atom $path ())) "" ""))
(= (send-file $path $caption)
   (tg:send-file (format-args "{}" (cons-atom $path ())) (utils:decode-safe $caption) ""))
(= (send-image $path) (tg:send-image (format-args "{}" (cons-atom $path ())) "" ""))
(= (send-image $path $caption)
   (tg:send-image (format-args "{}" (cons-atom $path ())) (utils:decode-safe $caption) ""))

;; Filesystem awareness: line-numbered reads, exact-string edits with
;; uniqueness enforced, bounded tree/search. Result strings are the
;; verification — no blind writes, no re-reading to check what landed.

;; Autonomic goal-stack (to-mama spec v0.2): kernel math runs at wake events;
;; these skills are the semantic interface (appraisal, birth, death-review).
!(import! &self ./src/goal_views.metta)
!(import! &self ./src/goal_bookkeeping.metta)
(= (goals) (goal-view:skill))
(= (goal-edit $name) "goal-edit rejected: supply a note or blocked-by")
(= (goal-edit $name $note) (goal-edit $name $note ()))
; As a tool its arguments are texts: there () for the note comes as "()".
(= (goal-edit $name $note $block) (gk:edit (gv:path) $name (if (== $note "()") () $note) $block))
; A goal record is data, including any calls mentioned inside its note.
; A caller may also supply an expression that computes the record.
(: goal-write (-> Atom %Undefined%))
(= (goal-write $atom)
   (if (and (== (get-metatype $atom) Expression)
            (and (!= $atom ()) (== (car-atom $atom) goal)))
     (gk:goal-write (repr $atom))
     (gk:goal-write (eval $atom))))
(= (goal-focus $name) (gk:goal-focus $name))
(= (goal-intent $text) (gk:goal-intent $text))
(= (goal-drop $name $reason) (gk:goal-drop $name $reason))
(= (goal-review-save $digest $entries)
   (turn:goal-review-save $digest (utils:decode-safe $entries)))

;; Claude Code bridge + tmux interface. Headless claude-code remains gated by
;; the owner's switch. Every window on this Unix user's tmux server is shared
;; agent workspace, so tmux-send needs no separate authorization layer.
(= (claude-code $prompt)
   (claude:ask (utils:decode-safe $prompt)))
!(import! &self ./src/tmux_io)

;; Progressive disclosure: one-line catalog above, full page on demand.
;; check parses with the loop's OWN reader (sread), so its verdict is the
;; loop's verdict — nothing is executed either way.
(= (help) (string_concat (help:index) (api:help-index)))
; A skill name is syntax: asking for help must never invoke that skill.
(: help (-> Atom %Undefined%))
(= (help $name)
   (case (catch (str:symbol->string $name))
     (((Error $_ $_) (if (== (get-type (quote $name)) String)
                         (help:page (utils:decode-safe $name))
                         "help: expected a skill name"))
      ($text (help:page $text)))))
(= (check $str)
   ;; repr BEFORE the bridge: a caught syntax_error compound cannot cross
   ;; janus (Domain error: py_term) — as a string it always can.
   ;; A call of the right arity is then checked for its argument kinds, as
   ;; the dispatcher checks it.
   (let $decoded (utils:decode-safe $str)
        (let $parsed (catch (sread $decoded))
             (let $verdict (case (api:check $parsed)
                             (((APINotRegistered $name)
                               (let $rendered (repr $parsed)
                                 (help:verdict $decoded $rendered)))
                              ($answer $answer)))
               (cargs:verdict $parsed $verdict)))))

;; Pins: real, persisted working memory (previously catalog-only — the call
;; just echoed itself into results feedback and vanished on restart).
!(import! &self ./src/state_io)

;; Arming energy (persisted per-sender loop tiers) and sibling-claw control.
;; sibling-on/off always handle the watchdog pause marker too, so a stop
;; STAYS stopped and a start is not raced by the reviver.
(= (energy) (energy:view))
(= (energy-set $who $tier)
   (energy:set $who $tier))
!(import! &self ./src/sibling_cetta.metta)
(= (sibling-status) (sibling:status))
(= (sibling-on) (sibling:on))
(= (sibling-off $reason) (sibling:off (utils:decode-safe $reason)))

;; LLM API introspection: budget, model list, model switch (src/model_menu_cetta.metta).
(= (memory-health) (semantic:health))
!(import! &self ./src/model_menu_cetta.metta)
(= (llm-quota) (model:quota))
(= (llm-quota $scope) (model:quota $scope))
(= (llm-usage) (effects:usage-view 5))
(= (llm-usage $count) (effects:usage-view (effects:view-count $count)))
(= (llm-models) (model:models))
(= (llm-set-model $name) (model:set $name))

;; Generic MCP bridge. Servers are configured in .mcp.json; arguments are JSON.
(= (mcp-servers) (mcp:servers))
(= (mcp-tools $server) (mcp:tools $server))
(= (mcp-tool-info $server $tool) (mcp:tool-info $server $tool))
(= (mcp-call $server $tool $json)
   (let $args (utils:decode-safe $json)
        (mcp:call-tool $server $tool $args)))

(= (command-receipts) (turn:command-receipts))
(= (command-receipts $cursor) (turn:command-receipts $cursor))
(= (model-jobs) (model-receipts:jobs))
(= (model-result $id) (model-receipts:result $id))
(= (model-result $id $offset) (model-receipts:result $id $offset))

!(import! &self ./src/command_dispatch)
