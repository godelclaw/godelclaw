; The others at work beside a session, and what they change meanwhile.
;
; The sessions of one agent share its ledger, and in it a room
; (src/room_ledger.metta). A session comes in when it starts. Before a call
; that can change something it asks there whether anything has happened that
; its model did not know when it decided on the call. What touches the files
; of the call holds it back: the call is not run, its result says what is
; new, and the model decides again. Sent again, it runs. Nothing is locked and
; nobody has precedence. A command that only reads is no such call: it runs at
; once and nobody hears of it, but its session is told who else works there.
;
; Nor does anybody have it by talking much. A change that holds a call back
; got somebody further, talk does not, nor does a command that is only running.
; So these hold a session back a few times at most until a call of its own has
; run: what others say once, and that their commands use a file twice, for they
; may have said in between that they are done with it. What they changed holds
; back each time, for a call could undo it unseen. So could a patch: it takes
; lines for its own that differ in their indentation. And while one patch of a
; file is being applied no other call goes at it, unless that takes longer than
; a minute. The requester's word holds back each time too: it is the task.
;
; While nobody else is at work a call costs one read of
; the ledger before it and one after. An agent without a ledger has no room,
; and its sessions work as if they were alone. A ledger that does not answer is
; something else: nothing is taken from its silence, neither that nobody is
; there nor that somebody has ended. It holds a call back once, as news does.
;
; A call that ran says afterwards which files it changed, sixty of them by
; name. For a shell command those are the files its text names that changed
; while it ran, and those of the folders it worked in, so far as they can be
; searched. Two commands that already run at the same time are not kept apart;
; each of the two sessions is told afterwards. Nor is it known then which of
; them changed a file, so it is told as changed while the command ran. It is
; no news to a session when nobody has written to the file since its own patch
; did. So of two sessions whose calls changed one file at least one is told,
; at its next step, while both are still at work.
;
; Sessions write to each other with the tool tell. A message goes into the
; other's inbox.jsonl, where the requester's go too, as {"from", "text"}; a
; question that is waited for has an "asks" of its own, and a message says in
; "answers" which questions its writer had been told when it wrote. So only
; what rests on the question answers it, and a session that ended answers no
; more: nobody waits for it.
;
; What this process knows of the room:
;   (Outside <dir> <folder>)                       it has not come in yet
;   (Open <me> <folder>)                           it has come in
;   (Unseen)                                       a call was held back for want of a look
;   (Turn <kind>)                                  what it does (do) or says (say) was held back: the next is its turn
;   (Seen <count>)                                 how many entries it has read
;   (Running <who> <start> <files> <at>)           a call of another, not ended
;   (Changed <start> <who> <files> <more> <at>)    a change its model was not told
;   (Known <who>)                                  one its model knows to be here
;   (Uses <who> <file> <call>)                     a call that was held back since commands of another use the file
;   (Warned <file>)                                each time that one was, until a call has run
;   (Aside <who> <start> <line>)                   one more such command, to be told at the next step
;   (Mine <start> <executions> <since> <folders> <files>)   its own call, not ended
;   (Wrote <file> <stamp>)                         the file as its last patch of it left it
;   (Place <path>)                                 where it works: its folder, those of its calls, and what they changed elsewhere
;   (Large <folder>)                               one that is too large to be searched
;   (Asked <who> <question>)                       a question of its own, not answered
;   (Owed <who> <question>)                        one its model was told, not answered
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library proc))
!(import! &self (library re))
!(import! &self (library str))
!(import! &self (library system))
!(import! &self (library list))
!(import! &self ./src/apply_patch_cetta.metta)
!(import! &self ./src/coding_values.metta)
!(import! &self ./src/coding_checkpoint.metta)
!(import! &self ./src/ledger_client.metta)
!(import! &self ./src/process_identity_cetta.metta)

!(bind! &beside (new-space))
!(bind! &beside-separators (new-state (re:compile "[\\s'\"`;|&<>(){}$=,:\\\\]+")))

(= (beside:socket) (system:getenv-or-default "METTACLAW_INPUT_LEDGER_SOCKET" ""))
; What the ledger answers, or Unread. One that is not there is asked for five
; seconds, longer than it takes to start anew. A write carries its request id,
; so asking again does it once.
(= (beside:patience) 20)
(= (beside:ask $verb $arguments) (beside:ask $verb $arguments (beside:patience)))
(= (beside:ask $verb $arguments $left)
   (let $answer (catch (ledger-client:call (beside:socket) $verb $arguments))
     (case $answer
       (((Error $where $why)
          (if (and (> $left 0) (ledger-client:lost $answer))
              (let $_ (sleep 0.25) (beside:ask $verb $arguments (- $left 1))) Unread))
        ($given $given)))))
(= (beside:request) (system:uuid4-hex))
(= (beside:me) (case (collapse (match &beside (Open $me $folder) $me)) ((($me) $me) ($none none))))
(= (beside:folder) (case (collapse (match &beside (Open $me $folder) $folder)) ((($folder) $folder) ($none ""))))
(= (beside:seen) (case (collapse (match &beside (Seen $n) $n)) ((($n) $n) ($none 0))))
(= (beside:drop $row) (let $rows (collapse (match &beside $row $row)) (beside:drop-all $rows)))
(= (beside:drop-all $rows)
   (if (== $rows ()) done
     (let* (($row (car-atom $rows)) ($_ (remove-atom &beside $row))) (beside:drop-all (cdr-atom $rows)))))

; ---- what the room says ----

(= (beside:take-in $count $entries)
   (let* (($_ (map-atom $entries $entry (beside:take-one $entry)))
          ($_ (beside:drop (Seen $n))) ($_ (add-atom &beside (Seen $count)))) done))
(= (beside:take-one $entry)
   (let ($n $who $at $what) $entry
     (case $what
       (((Start $start $files) (add-atom &beside (Running $who $start $files $at)))
        ((End $start $files $more)
          (let* (($_ (beside:drop (Running $who $start $f $a))) ($_ (beside:drop (Aside $who $start $line)))
                 ($news (filter-atom $files $file (not (beside:as-written? $file)))))
            (if (== $news ()) done (add-atom &beside (Changed $start $who $news $more $at)))))
        ($other done)))))
(= (beside:as-written? $file)
   (case (collapse (match &beside (Wrote $file $stamp) $stamp)) ((($stamp) (== (patch:stamp $file) $stamp)) ($none False))))
(= (beside:wrote $file $stamp) (let $_ (beside:drop (Wrote $file $old)) (add-atom &beside (Wrote $file $stamp))))
; Reads what is new. Answers the others at work, as (who folder space since),
; or Unread.
(= (beside:read)
   (case (beside:ask "room-read" ((beside:me) (beside:seen)))
     (((News $count $entries $others) (let $_ (beside:take-in $count $entries) $others))
      ($unread Unread))))

; The conversation a session works for, as its task records it.
(= (beside:task-of $dir) (coding:json-file (coding:file $dir "task.json") (JsonObject ())))
(= (beside:space $dir) (coding:text (coding:field (beside:task-of $dir) "chat")))
(= (beside:enter $dir $workdir)
   (let* (($_ (beside:drop-all (collapse (match &beside $row $row))))
          ($_ (if (== (beside:socket) "") alone (add-atom &beside (Outside $dir $workdir)))))
     (beside:come-in)))
; Comes in, if it is still outside: at its start, and when that failed at each
; step and call after it.
(= (beside:come-in)
   (case (collapse (match &beside (Outside $dir $workdir) ($dir $workdir)))
     (((($dir $workdir))
       (let $me (last (str:split "/" $dir))
         (case (beside:ask "room-come" ($me $workdir (process:owner) (beside:space $dir) (system:wall-time) (beside:request)))
           (((News $count $entries $others)
             (let* (($_ (beside:drop (Outside $d $w))) ($_ (add-atom &beside (Open $me $workdir))) ($_ (beside:works-in ($workdir (beside:whole $workdir)))) ($_ (beside:take-in $count $entries))
                    ($_ (map-atom $others $other (beside:find-running $dir $other)))) here))
            ($unread Unread)))))
      ($none done))))
(= (beside:apart?) (and (== (beside:me) none) (== (collapse (match &beside (Outside $dir $workdir) $dir)) ())))
; A session that was alone told nobody of the command it runs now; the record
; of the command in its folder does.
(= (beside:find-running $dir $other)
   (let* ((($who $folder $space $since) $other)
          ($records (path:join (path:join (path:dirname $dir) $who) "executions")))
     (case (proc:run ("bash" "-c" "cd -- \"$1\" 2>/dev/null && grep -lE '\"status\": ?\"dispatching\"' -- *.json" "found" $records)
                     "/" inherit 5000 65536 "merged")
       (((proc:exited 0 $out $err)
         (map-atom (filter-atom (str:split "\n" $out) $line (not (== $line ""))) $name
           (let* (($path (path:join $records $name)) ($record (coding:json-file $path (JsonObject ())))
                  ($files (beside:named $folder (coding:text (coding:field $record "command"))))
                  ($at (coding:number (coding:field $record "started") 0)))
             (add-atom &beside (Running $who (Found $path) $files $at)))))
        ($none ())))))
(= (beside:runs? $start)
   (case $start
     (((Found $path) (== (coding:text (coding:field (coding:json-file $path (JsonObject ())) "status")) "dispatching"))
      ($told True))))
(= (beside:leave)
   (if (== (beside:me) none) done
     (let* (($_ (beside:settle True)) ($_ (beside:ask "room-leave" ((beside:me) (beside:request)))))
       (beside:drop (Open $me $folder)))))

; ---- the files of a call ----

(= (beside:under? $folder $path)
   (or (== $folder "/") (or (== $path $folder) (str:starts-with $path (str:concat $folder "/")))))
(= (beside:near? $one $other) (or (beside:under? $one $other) (beside:under? $other $one)))
(= (beside:works-in $paths) (map-atom $paths $path (if (beside:within? $path) () (add-atom &beside (Place $path)))))
(= (beside:within? $path)
   (not (== (collapse (let $place (match &beside (Place $place) $place) (if (beside:under? $place $path) yes (empty)))) ())))
(= (beside:around? $folder)
   (not (== (collapse (let $place (match &beside (Place $place) $place) (if (beside:near? $place $folder) yes (empty)))) ())))
(= (beside:whole $path)
   (case (fs:resolve-path $path non-strict) (((fs:resolved $whole) $whole) ($failed $path))))
(= (beside:is-folder $path) (case (fs:metadata $path follow) (((fs:info directory $_ $_) True) ($other False))))
(= (beside:some $most $items) (list:take $most $items))

; The files a command's text names, from where it runs or from a folder it
; names. What stands between quotes may be one name, spaces and all.
(= (beside:words $text)
   (let* (($words (case (re:replace-literal (get-state &beside-separators) $text " ")
                    (((re:replaced $plain $count) (unique-atom (str:split-whitespace $plain)))
                     ($other (if (== (get-type $other) String) (unique-atom (str:split-whitespace $other)) ())))))
          ($pieces (str:split "'" (str:join "'" (str:split "\"" $text))))
          ($spaced (filter-atom $pieces $piece (> (size-atom (str:split " " $piece)) 1))))
     (beside:some 200 (append (filter-atom $words $word (not (str:starts-with $word "-"))) $spaced))))
(= (beside:folders $cwd $words)
   (cons-atom $cwd (beside:some 4 (filter-atom (map-atom $words $word (coding:within $cwd $word)) $path (beside:is-folder $path)))))
(= (beside:files-in $folders $words)
   (unique-atom (collapse (let* (($folder (superpose $folders)) ($word (superpose $words))
                                 ($path (coding:within $folder $word)))
                            (if (fs:is-file $path) (beside:whole $path) (empty))))))
(= (beside:named $cwd $text)
   (let* (($words (beside:words $text)) ($folders (beside:folders $cwd $words))) (beside:files-in $folders $words)))
(= (beside:patched $workdir $patch)
   (let $lines (str:split "\n" $patch)
   (collapse (let* (($line (superpose $lines))
                    ($mark (superpose ("*** Add File: " "*** Update File: " "*** Delete File: " "*** Move to: "))))
               (if (str:starts-with $line $mark)
                   (beside:whole (coding:within $workdir (str:trim (str:char-slice $line (str:char-length $mark) (str:char-length $line)))))
                   (empty))))))
(= (beside:cwd $workdir $args)
   (let $given (coding:text (coding:field $args "workdir")) (if (== $given "") $workdir (coding:within $workdir $given))))
; What a call may touch, as (FOLDERS FILES): those it works in, the widest
; first, and the files it names. A patch names all of its files, new ones too.
(= (beside:scope $workdir $name $args)
   (if (== $name "apply_patch")
       (let $files (beside:patched $workdir (coding:text (coding:field $args "patch"))) (() $files))
     (let* (($words (beside:words (coding:text (coding:field $args "cmd"))))
            ($folders (beside:folders (beside:cwd $workdir $args) $words))
            ($files (beside:files-in $folders $words))
            ($whole (unique-atom (map-atom (cons-atom $workdir $folders) $folder (beside:whole $folder))))
            ($sized (msort (map-atom $whole $folder (let $size (str:char-length $folder) ($size $folder)))))
            ($wide (map-atom $sized $one (index-atom $one 1))))
       ($wide $files))))
(= (beside:common $some $others) (filter-atom $some $file (is-member $file $others)))
(= (beside:without $some $others) (filter-atom $some $file (not (is-member $file $others))))
(= (beside:there $files) (filter-atom $files $file (fs:is-file $file)))

; Whether a command line surely only reads: each of its commands is a known
; reader, and it writes to no file. What is not surely one counts as changing.
!(bind! &beside-nowhere (new-state (re:compile "[012&]?>>?[ ]*/dev/null(?=[\\s;|&)]|$)|[12]?>&[12](?=[\\s;|&)]|$)")))
!(bind! &beside-writes (new-state (re:compile "[>`]|<[<(]|\\$\\(|(?:^|[^&])&(?:[^&]|$)|\\s['\"\\\\]?-(?:exec|execdir|ok|okdir|delete|fls|fprint0?|fprintf|-pre|-hostname-bin|-output|-ext-diff)(?:[='\"\\s]|$)")))
!(bind! &beside-between (new-state (re:compile "&&|\\|\\|?|;")))
!(bind! &beside-reader (new-state (re:compile (str:join "" (
  "\\s*(?:(?:\\[|cat|cd|cmp|cut|df|diff|dirname|du|echo|basename|egrep|false|fgrep|find|grep|head|id|jq|ls|md5sum|nl|paste|printf|ps|pwd|readlink|realpath|rev|rg|seq|sha256sum|stat|tail|test|tr|true|uname|wc|which|whoami)(?:\\s.*)?"
  "|git\\s+(?:-C\\s+\\S+\\s+)?(?:blame|diff|log|ls-files|rev-parse|show|status)(?:\\s.*)?"
  "|sed\\s+-n\\s+['\"]?[0-9,$ ]+p['\"]?(?:\\s+[^-'\"\\\\\\s]\\S*)*\\s*"
  "|sort(?:\\s+(?:[^-'\"\\\\\\s]\\S*|-[bdfghiMnRruVcCz]+|-k\\s*\\S+))*\\s*|uniq(?:\\s+-[cdiuDz]+)*\\s*|date(?:\\s+['\"]?\\+.*)?)")))))
(= (beside:replaced $pattern $text $with)
   (case (re:replace-literal $pattern $text $with) (((re:replaced $done $count) $done) ($done $done))))
(= (beside:only-reads? $command)
   (let $plain (beside:replaced (get-state &beside-nowhere) $command " ")
     (if (re:is-match (get-state &beside-writes) $plain) False
       (== (filter-atom (str:split "\n" (beside:replaced (get-state &beside-between) $plain "\n")) $part
             (if (== (str:trim $part) "") False (case (re:full-match (get-state &beside-reader) $part) ((re:no-match True) ($match False)))))
           ()))))

(= (beside:looks $workdir $args)
   (if (beside:apart?) done (let ($folders $files) (beside:scope $workdir "exec_command" $args) (let $_ (beside:works-in $folders) done))))

; ---- what is said to the model ----

(= (beside:clock $at) (system:format-time "%H:%M:%S" $at "local"))
(= (beside:clip $text $most)
   (if (<= (str:char-length $text) $most) $text (str:concat (str:char-slice $text 0 $most) " …")))
(= (beside:shown $file)
   (let $folder (beside:folder)
     (if (str:starts-with $file (str:concat $folder "/"))
         (str:char-slice $file (+ 1 (str:char-length $folder)) (str:char-length $file)) $file)))
(= (beside:list-files $files $more)
   (let $names (str:join ", " (map-atom $files $file (beside:shown $file)))
     (if (== $more 0) $names (str:join "" ($names " and " (repr $more) " more")))))
(= (beside:line $parts) (str:join "" (cons-atom "- " $parts)))
; A patch is known to have changed its files, which its id says. Of a command
; it is known that they changed while it ran.
(= (beside:patch? $start) (if (== (get-type $start) String) (str:starts-with $start "patch-") False))
(= (beside:changed-line $start $who $files $more $at)
   (let $patch (beside:patch? $start)
     (beside:line (append (if $patch ($who " changed " (beside:list-files $files $more)) ((beside:list-files $files $more) " changed while " $who " ran a command"))
                          (" (" (beside:clock $at) ")")))))

; ---- before a call and after it ----

; Of news, given as (ROW LINE REST …), the row is told. Takes it out and puts
; back the rest, a row with the files that were not named to the model.
(= (beside:is-told $news)
   (let $_ (beside:drop-all (map-atom $news $one (car-atom $one)))
     (map-atom $news $one (map-atom (index-atom $one 2) $row (add-atom &beside $row)))))
; What is new, touches FILES and holds CALL back, as (ROW LINE REST KNOWN).
; Each thing does so once: then it is told. That commands of another use a file
; holds the same call back once, however many of them run one after the other,
; until that one writes or ends. One more of them is told at the next step, if
; it still runs then; so is each that uses a file of which the model was told
; twice, since a call of its own ran, that it is in use. A patch that another is
; applying holds back each time until it has ended, for it takes no time. One
; that has not after a minute is like a command: who began it hangs, or died and
; is here again.
(= (beside:reasons $call $files $others)
   (let* (($here (map-atom $others $other (car-atom $other)))
          ($changed (collapse (let* (((Changed $start $who $theirs $more $at) (match &beside (Changed $start $who $theirs $more $at) (Changed $start $who $theirs $more $at)))
                                     ($common (beside:common $files $theirs)) ($rest (beside:without $theirs $common)))
                                (if (== $common ()) (empty)
                                  ((Changed $start $who $theirs $more $at) (beside:changed-line $start $who $common (if (== $rest ()) $more 0) $at)
                                   (if (== $rest ()) () ((Changed $start $who $rest $more $at))) ())))))
          ($running (collapse (let* (((Running $who $start $theirs $at) (match &beside (Running $who $start $theirs $at) (Running $who $start $theirs $at)))
                                     ($patch (beside:patch? $start)) ($now (and $patch (< (- (system:wall-time) $at) 60)))
                                     ($common (beside:common $files $theirs)) ($rest (if $now $theirs (beside:without $theirs $common))))
                                (if (or (== $common ()) (not (is-member $who $here))) (empty)
                                  (if (not (beside:runs? $start)) (empty)
                                    ((Running $who $start $theirs $at)
                                     (beside:line ($who (if $patch " is patching " " is running a command that uses ") (beside:list-files $common 0) ", since " (beside:clock $at)))
                                     (if (== $rest ()) () ((Running $who $start $rest $at)))
                                     (let $new (if $now $common (filter-atom $common $file (not (beside:knows-use? $who $file $call))))
                                       (append (map-atom $new $file (Uses $who $file $call)) (if $now () (map-atom $new $file (Warned $file)))))))))))
          ($again (filter-atom $running $one (== (index-atom $one 3) ())))
          ($_ (map-atom $again $one (let ((Running $who $start $theirs $at) $line $rest $none) $one (add-atom &beside (Aside $who $start $line)))))
          ($_ (beside:is-told $again)))
     (append $changed (filter-atom $running $one (not (== (index-atom $one 3) ()))))))
(= (beside:knows-use? $who $file $call)
   (or (not (== (collapse (match &beside (Uses $who $file $call) $file)) ())) (> (size-atom (collapse (match &beside (Warned $file) $file))) 1)))
(= (beside:hold $reasons)
   (let* (($_ (beside:is-told $reasons))
          ($known (unique-atom (collapse (let* (($reason (superpose $reasons)) ($rows (index-atom $reason 3))) (superpose $rows)))))
          ($_ (map-atom $known $row (add-atom &beside $row)))
          ($lines (map-atom $reasons $reason (index-atom $reason 1))))
     (str:join "\n" ("Not run. This was not known when the call was decided:" (str:join "\n" $lines)
                     "Look again, for which read_batch and commands that only read are never held back, and decide anew. Sent again, the call runs, unless something else is new by then."))))
; No look at the others: that holds a call back once too. The next one runs
; without, and so do those after it until one has been entered again.
(= (beside:unseen $why)
   (if (== (collapse (match &beside (Unseen) unseen)) ())
       (let $_ (add-atom &beside (Unseen))
         (Hold (str:join "" ("Not run. " $why " What the others at work here do now is not known. Sent again, the call runs."))))
       (Go none (system:wall-time))))
(= (beside:no-answer) (if (== (beside:socket) "") "This agent has no ledger." "The agent's ledger does not answer."))

; Whose turn it is. The kinds of calls, do and say, that were held back last.
(= (beside:turns) (collapse (match &beside (Turn $kind) $kind)))
(= (beside:next-turn $kind) (let $_ (beside:drop (Turn $kind)) (add-atom &beside (Turn $kind))))
(= (beside:had-turn $kind) (let $_ (beside:drop (Turn $kind)) (if (== $kind do) (beside:drop (Warned $file)) done)))
; What came since the model read its messages up to READ, as why its call is
; not run, or "".
(= (beside:overtaken $dir $read $kind $turns)
   (let $come (coding:drop (coding:json-lines (coding:file $dir "inbox.jsonl")) $read)
     (if (== $come ()) ""
       (if (not (== (filter-atom $come $line (== (coding:text (coding:field $line "from")) "")) ()))
           "Not run: a message came after this was decided. It follows below; decide again with it."
         (if (is-member $kind $turns) ""
           (let $_ (beside:next-turn $kind)
             "Not run: a message came after this was decided. It follows below; decide again with it. What you decide then is not held back for messages from other sessions."))))))

; Before a call that can change something: (Go START SINCE), or (Hold TEXT).
(= (beside:before $workdir $name $args)
   (if (beside:apart?) (Go none 0)
     (let* (($_ (beside:come-in)) ($others (if (== (beside:me) none) Unread (beside:read))))
       (if (== $others Unread) (beside:unseen (beside:no-answer))
         ; What one changed who has ended since is news all the same.
         (if (and (== $others ()) (== (collapse (match &beside (Changed $start $who $files $more $at) $start)) ()))
             (let $_ (beside:drop (Unseen)) (Go none (system:wall-time)))
           (let* ((($folders $files) (beside:scope $workdir $name $args)) ($_ (beside:works-in $folders)))
             (beside:try (json-stringify $args) $folders $files $others 20)))))))
(= (beside:try $call $folders $files $others $left)
   (let $reasons (beside:reasons $call $files $others)
     (if (or (not (== $reasons ())) (== $others ()))
         (if (== $reasons ()) (let $_ (beside:drop (Unseen)) (Go none (system:wall-time))) (Hold (beside:hold $reasons)))
       (let* (($seen (beside:seen)) ($start (str:concat (if (== $folders ()) "patch-" "") (beside:request))) ($since (system:wall-time)))
         (case (beside:ask "room-do" ((beside:me) $seen (("room" $seen)) (("room" (Start $start $files))) $since $start))
           (((Did (News $count $entries $here))
             (let* (($_ (beside:take-in $count $entries)) ($_ (beside:drop (Unseen))) ($there (beside:there $files))
                    ($_ (add-atom &beside (Mine $start () $since $folders $there)))) (Go $start $since)))
            (((Again $topic) (News $count $entries $here))
             (let $_ (beside:take-in $count $entries)
               (if (> $left 0) (beside:try $call $folders $files $here (- $left 1))
                   (beside:unseen "Too much happened here at once for the call to be entered."))))
            (Alone (let $_ (beside:drop (Unseen)) (Go none $since)))
            ; It may stand there as begun; it is taken back once the ledger answers.
            ($unread (let $answer (beside:unseen (beside:no-answer))
                       (case $answer
                         (((Hold $text) (let $_ (add-atom &beside (Mine $start () $since $folders NotRun)) $answer))
                          ((Go $none $now)
                            (let* (($there (beside:there $files)) ($_ (add-atom &beside (Mine $start () $since $folders $there))))
                              (Go $start $since)))))))))))))

; The files that changed since a time: the named ones that did or are gone,
; and those of the folders that did, without what git ignores there. Of
; folders in each other the widest is searched. One that takes more than four
; seconds is left out from then on, as a home folder is, where others write as
; well.
(= (beside:changed-since $since $folders $files)
   (let* (($script (str:join "\n" (
            "t=$1; n=$2; shift 2; f=(\"${@:n+1}\"); s=()"
            "[ ${#f[@]} -eq 0 ] || find \"${f[@]}\" -maxdepth 0 -type f -newerct \"@$t\" -print 2>/dev/null"
            "for x in \"${f[@]}\"; do [ -e \"$x\" ] || printf '%s\\n' \"$x\"; done"
            "for d in \"${@:1:n}\"; do [ $SECONDS -lt 8 ] || break"
            "  for x in \"${s[@]}\"; do case $d in \"$x\"/*) continue 2;; esac; done"
            "  cd -- \"$d\" 2>/dev/null || continue"
            "  g=git; ! git check-ignore -q . 2>/dev/null || g=true"
            "  p=(-name .git); while IFS= read -r -d '' x; do case $x in */) p+=(-o -path \"./${x%/}\");; esac"
            "  done < <(timeout 4 $g ls-files -z -oi --exclude-standard --directory 2>/dev/null)"
            "  l=$(timeout 4 find . \\( \"${p[@]}\" \\) -prune -o -type f -newerct \"@$t\" -printf '%P\\n' 2>/dev/null)"
            "  [ $? -ne 124 ] || { printf 'large %s\\n' \"$d\"; continue; }"
            "  s+=(\"$d\"); [ -n \"$l\" ] || continue"
            "  i=$(printf '%s\\n' \"$l\" | $g check-ignore --stdin 2>/dev/null)"
            "  [ -z \"$i\" ] || l=$(printf '%s\\n' \"$l\" | grep -vxFf <(printf '%s\\n' \"$i\"))"
            "  [ -z \"$l\" ] || printf '%s\\n' \"$l\" | head -n 2000 | while IFS= read -r f; do printf '%s/%s\\n' \"$d\" \"$f\"; done"
            "done"
            "exit 0")))
          ($small (filter-atom $folders $folder (== (collapse (match &beside (Large $folder) $folder)) ())))
          ; A file's time is that of the last clock tick, a little before the clock.
          ($from (repr (- $since 0.02)))
          ($argv (append ("bash" "-c" $script "changed" $from (repr (size-atom $small))) (append $small $files))))
     (case (proc:run $argv "/" inherit 20000 1048576 "merged")
       (((proc:exited 0 $out $err)
         (let* (($lines (str:split "\n" $out))
                ($_ (map-atom (filter-atom $lines $line (str:starts-with $line "large ")) $line
                      (let $folder (str:char-slice $line 6 (str:char-length $line)) (add-atom &beside (Large $folder))))))
           (unique-atom (filter-atom $lines $line (str:starts-with $line "/")))))
        ($failed ())))))
(= (beside:after $workdir $name $args $start $since $running)
   (if (beside:apart?) done
     (if (beside:alone? $start $running) done
       (let* ((($folders $named) (beside:scope $workdir $name $args)) ($now (beside:there $named))
              ($before (collapse (match &beside (Mine $start $none $was $where $there) (superpose $there))))
              ($files (unique-atom (append $now $before)))
              ($_ (if (== $name "apply_patch")
                      (map-atom (get-state &patch-wrote) $one (let ($target $stamp) $one (let $file (beside:whole $target) (beside:wrote $file $stamp)))) ()))
              ($_ (if (== $start none) done (beside:drop (Mine $start $none $was $where $there))))
              ($_ (add-atom &beside (Mine $start $running $since $folders $files))))
         (beside:settle False)))))
; Whether nobody was there when a call began, nor is now that it has ended.
(= (beside:alone? $start $running)
   (if (and (== $start none) (== $running ())) (if (== (beside:me) none) False (== (beside:read) ())) False))
; Tells the others which files the call changed, or answers Unread. A folder is
; searched when another is at home near it, or when it lies outside the own home:
; so where both work, one of the two searches.
(= (beside:note $start $since $folders $files)
   (let $others (beside:read)
     (if (or (== $others Unread) (== $others ())) $others
       (let* (($home (beside:folder))
              ($near (filter-atom $folders $folder
                       (or (not (beside:under? $home $folder))
                           (not (== (filter-atom $others $other (beside:near? $folder (index-atom $other 1))) ())))))
              ($changed (if (== $files NotRun) () (beside:changed-since $since $near $files))) ($_ (beside:works-in $changed))
              ($first (beside:some 60 $changed)) ($more (- (size-atom $changed) (size-atom $first)))
              ($seen (beside:seen)) ($id (if (and (== $start none) (== $folders ())) "patch-" $start)))
         (if (and (== $start none) (== $changed ())) done
           (case (beside:ask "room-do" ((beside:me) $seen () (("room" (End $id $first $more))) (system:wall-time) (beside:request)))
             ((Unread Unread)
              (($did (News $count $entries $here)) (beside:take-in $count $entries))
              ($alone done))))))))
; What is not told yet is told now: a call that has just ended, a command that
; went on after its call once it has ended, or at the end of the session all.
(= (beside:settle $all)
   (if (== (beside:me) none) done
     (let $open (collapse (match &beside (Mine $start $running $since $folders $files) (Mine $start $running $since $folders $files)))
       (beside:settle-each $all $open))))
(= (beside:settle-each $all $open)
   (if (== $open ()) done
     (let* ((($mine $rest) (decons-atom $open)) ((Mine $start $running $since $folders $files) $mine))
       (if (not (or $all (== (filter-atom $running $id (not (== (coding:execution $id) ()))) ())))
           (beside:settle-each $all $rest)
         (if (== (beside:note $start $since $folders $files) Unread) Unread
             (let $_ (remove-atom &beside $mine) (beside:settle-each $all $rest)))))))

; ---- at each step ----

; What the model is told of the others before it goes on, as one message, or
; nothing. A change where it does not work stays untold, for the call that names
; the file.
(= (beside:fold $dir $messages)
   (let $_ (beside:come-in)
     (if (== (beside:me) none) $messages
       (let* (($_ (beside:settle False)) ($others (beside:read))
              ($lines (if (== $others Unread) () (beside:news-lines $dir $others))))
         (if (== $lines ()) $messages
           (let (JsonObject $fields) (coding:message "user" (str:join "\n" (cons-atom "From the sessions at work beside you:" $lines)))
             (append $messages ((coding:record $dir (JsonObject (cons-atom (JsonPair "_coding_beside" (JsonBool True)) $fields)))))))))))
(= (beside:news-lines $dir $others)
   (let* (($near (filter-atom $others $other (beside:around? (index-atom $other 1))))
          ($here (map-atom $near $other (car-atom $other)))
          ($known (collapse (match &beside (Known $who) $who)))
          ($came (filter-atom $near $other (not (is-member (car-atom $other) $known))))
          ($gone (filter-atom $known $who (not (is-member $who $here))))
          ($changes (collapse (let* (((Changed $start $who $files $more $at) (match &beside (Changed $start $who $files $more $at) (Changed $start $who $files $more $at)))
                                     ($mine (filter-atom $files $file (beside:within? $file))))
                                (if (== $mine ()) (empty)
                                  ((Changed $start $who $files $more $at) (beside:changed-line $start $who $mine $more $at)
                                   (let $rest (beside:without $files $mine) (if (== $rest ()) () ((Changed $start $who $rest 0 $at)))))))))
          ($_ (map-atom $came $other (let $who (car-atom $other) (add-atom &beside (Known $who)))))
          ($_ (map-atom $gone $who (beside:forget-of $who)))
          ($_ (beside:is-told $changes))
          ($asides (collapse (match &beside (Aside $who $start $line) (Aside $who $start $line)))) ($_ (beside:drop-all $asides)))
     (append (map-atom $came $other (beside:came-line $dir $other))
       (append (append (map-atom $changes $change (index-atom $change 1)) (map-atom $asides $aside (index-atom $aside 3)))
               (map-atom $gone $who (beside:line ($who " has ended.")))))))
; Another's task is told only when both work for the same conversation, and
; never what it runs.
(= (beside:elsewhere $dir $space) (if (== $space (beside:space $dir)) "" " for another conversation"))
(= (beside:came-line $dir $other)
   (let* ((($who $folder $space $since) $other)
          ($where (if (== $folder (beside:folder)) "in the same folder" (str:concat "in " $folder)))
          ($task (if (or (== $space "") (not (== $space (beside:space $dir)))) ""
                   (str:concat " Its task: " (beside:clip (coding:text (coding:field (beside:task-of (path:join (path:dirname $dir) $who)) "task")) 400)))))
     (beside:line ($who " is at work " $where (beside:elsewhere $dir $space) ", since " (beside:clock $since) "." $task))))
(= (beside:forget-of $who) (let $_ (beside:drop (Known $who)) (beside:drop (Uses $who $file $call))))
; After the history was made shorter, who is here is told again.
(= (beside:forget-told) (beside:forget-of $who))

; ---- words between sessions ----

; A line of the inbox that another session wrote, as its reader is told it;
; "" for one of the requester's.
(= (beside:told $dir $line)
   (let $who (coding:text (coding:field $line "from"))
     (if (== $who "") ""
       (let* (($asks (coding:text (coding:field $line "asks"))) ($_ (beside:drop (Uses $who $file $call)))
              ($_ (if (== $asks "") done (add-atom &beside (Owed $who $asks))))
              ($_ (map-atom (coding:items (coding:field $line "answers")) $answer
                    (let $question (coding:text $answer) (beside:drop (Asked $who $question))))))
         (str:join "" ("From " $who ", at work beside you" (beside:elsewhere $dir (coding:text (coding:field $line "chat"))) ": "
                       (case (coding:text (coding:field $line "text"))
                         (("" "it waits until you write to it: use tell.")
                          ($text (str:concat $text (if (== $asks "") "" "\n(It waits for your answer: use tell.)")))))))))))
(= (beside:write $dir $who $text $asks)
   (let* (($owed (collapse (match &beside (Owed $who $question) $question)))
          ($line (json-stringify (JsonObject (
                   (JsonPair "from" (JsonString (last (str:split "/" $dir)))) (JsonPair "chat" (JsonString (beside:space $dir)))
                   (JsonPair "text" (JsonString $text)) (JsonPair "asks" (JsonString $asks))
                   (JsonPair "answers" (JsonArray (map-atom $owed $question (JsonString $question))))))))
          ($_ (cio:append-line (path:join (path:join (path:dirname $dir) $who) "inbox.jsonl") $line))
          ($_ (beside:drop (Owed $who $question))))
     (if (== $asks "") done (add-atom &beside (Asked $who $asks)))))

; The tool. READ is how far the model has read its messages. "all" are those
; whose folder is this session's, lies in it or around it, whichever
; conversation they work for. An empty text with wait goes on waiting for what
; was asked; if nothing was, it asks for a word, so whoever is waited for
; always knows of it. While somebody waits for this session's answer it does not
; wait like that: it is told who, so nobody waits in a circle.
(= (beside:tell $dir $args $read)
   (let* (($to (coding:text (coding:field $args "to"))) ($text (str:trim (coding:text (coding:field $args "text"))))
          ($wait (== (coding:field $args "wait") (JsonBool True))) ($_ (beside:come-in))
          ($others (if (== (beside:me) none) Unread (beside:read)))
          ($open (collapse (match &beside (Asked $who $question) $who)))
          ($goes-on (if (== $to "all") (not (== $open ())) (is-member $to $open)))
          ($writes (or (not (== $text "")) (and $wait (not $goes-on)))))
     (if (and (== $others Unread) $writes)
         (str:join "" ("Not told: " (beside:no-answer) " Who is at work beside you is not known just now."))
       (beside:tell $dir $to $text $wait $writes $read (if (== $others Unread) () $others)))))
(= (beside:tell $dir $to $text $wait $writes $read $others)
   (let* (($folder (beside:folder))
          ($here (map-atom (filter-atom $others $other (beside:near? $folder (index-atom $other 1))) $other (car-atom $other)))
          ($named (if (== $to "all") $here (filter-atom (map-atom $others $other (car-atom $other)) $who (== $who $to))))
          ($owed (filter-atom (map-atom $others $other (car-atom $other)) $who (not (== (collapse (match &beside (Owed $who $question) $question)) ())))))
     (if (and (== $text "") (or (not $wait) (not (== $owed ()))))
         (if $wait (str:join "" ("Not waiting: your answer to " (str:join ", " $owed) " is still due. Write it first.")) "Not told: the text is empty.")
     (if (and (== $named ()) $writes)
         (str:join "" ("Not told: " (if (== $to "all") "nobody is" (str:concat $to " is not")) " at work beside you."
                       (if (or (== $here ()) (== $to "all")) "" (str:concat " At work: " (str:join ", " $here)))))
       (let* (($asks (if (and $wait $writes) (beside:request) ""))
              ($_ (if $writes (map-atom $named $who (beside:write $dir $who $text $asks)) done))
              ($told (if $writes (str:join "" ("Told " (str:join ", " $named) (if (== $text "") " that you wait. " ". "))) "")))
         (if $wait (str:concat $told (beside:wait $dir $read 600)) (str:trim $told)))))))

; Waits until each that was asked has answered or ended, up to so many
; seconds. Anything else that comes, a stop, the requester or another's
; question, ends the wait too: two that wait for each other hear each other.
; So does a ledger that does not answer; what was asked stays open then.
(= (beside:wait $dir $read $seconds)
   (let* (($_ (coding:harvest)) ($others (beside:read)) ($unread (== $others Unread))
          ($here (if $unread () (map-atom $others $other (car-atom $other))))
          ($lines (coding:drop (coding:json-lines (coding:file $dir "inbox.jsonl")) $read))
          ($answered (collapse (let* (($line (superpose $lines)) ($given (coding:items (coding:field $line "answers")))
                                      ($answer (superpose $given))) ((coding:text (coding:field $line "from")) (coding:text $answer)))))
          ($open (unique-atom (collapse (let ($who $question) (match &beside (Asked $who $question) ($who $question))
                                          (if (is-member ($who $question) $answered) (empty) $who)))))
          ($gone (if $unread () (filter-atom $open $who (not (is-member $who $here)))))
          ($left (if $unread $open (filter-atom $open $who (is-member $who $here))))
          ($asks (filter-atom $lines $line (not (== (coding:text (coding:field $line "asks")) ""))))
          ($other (if (== $asks ()) (filter-atom $lines $line (== (coding:items (coding:field $line "answers")) ())) $asks))
          ($ended (if (== $gone ()) "" (str:concat (str:join ", " $gone) " ended without an answer. ")))
          ($below (if (== $lines ()) "" "What came follows below. ")))
     (if (== $left ())
         (let $_ (map-atom $gone $who (beside:drop (Asked $who $question)))
           (str:trim (str:join "" ((if (== $lines ()) "Nobody else is waited for. " "Everyone asked has answered or ended. ") $ended $below))))
       (if (or (or $unread (fs:is-file (coding:file $dir "stop"))) (or (not (== $other ())) (<= $seconds 0)))
           (str:trim (str:join "" ("Not answered yet: " (str:join ", " $left) ". " $ended
                                   (if $unread (str:concat (beside:no-answer) " Whether they are still at work is not known just now. ") "") $below
                                   (if (== $asks ()) "To go on waiting, call tell with wait and an empty text." ""))))
         (let $_ (sleep 1) (beside:wait $dir $read (- $seconds 1)))))))
