; The room: what the work sessions of one agent know of each other. It is a
; collection of the ledger's store, served by the same server
; (src/input_ledger.metta hands its verbs on):
;
;   (Now <topic> <count>)           how many entries the topic has
;   (Said <topic> <count> (Entry <who> <seen> <at> <what>))
;                                   the entry that made it so many
;   (Here <who> <folder> <owner> <space> <since>)
;                                   a session at work; <owner> names its process
;
; What a session does is a deed: it names what it rests on, each topic with
; the count the session had read, and what it writes. The rules of
; src/Room.module, as src/room_rules.metta has them, do it or give it back, in
; one transaction. Nothing here looks at who asks.
;
; Every entry goes under the topic "room", so its count numbers all of them,
; and <seen> is the count its writer knew: what it was decided on. Reading
; from an entry back over those numbers gives what it rested on.
;
; The room is there while sessions are at work side by side. A session that is
; alone writes nothing. The first that comes when nobody is alive starts it
; anew, so its counts and what rests on them hold for one such time together. A
; deed sent again under the same request is done once; under a new one it is a
; new deed.
!(import! &self (library db))
!(import! &self (library list))
!(import! &self (library lib_transform))
!(import! &self ./process_identity_cetta.metta)
!(import! &self ./room_rules.metta)

(= (room:ensure $db)
   (db:ensure $db room ((SpaceIndexV1 3 0) (SpaceIndexV1 3 1) (SpaceIndexV1 4 0) (SpaceIndexV1 4 1)
                        (SpaceIndexV1 6 0) (SpaceIndexV1 6 1))))

(= (room:count $space $topic)
   (case (collapse (match $space (Now $topic $n) $n)) ((() 0) (($n) $n))))
; The entries of the room after the first SEEN that others than WHO wrote, oldest first.
(= (room:entries $space $who $seen)
   (msort
     (collapse (let ($n $by $at $what) (match $space (Said "room" $n (Entry $by $was $at $what)) ($n $by $at $what))
                 (if (and (> $n $seen) (not (== $by $who))) ($n $by $at $what) (empty))))))
; The others at work, as (who folder space since). One whose process is gone is not.
(= (room:others $space $who)
   (collapse (let ($by $folder $owner $where $since)
                  (match $space (Here $by $folder $owner $where $since) ($by $folder $owner $where $since))
               (if (or (== $by $who) (not (process:alive? $owner))) (empty) ($by $folder $where $since)))))
(= (room:news $space $who $seen)
   (News (room:count $space "room") (room:entries $space $who $seen) (room:others $space $who)))

; ---- the rules on one deed ----

; Tries the rules until none applies. At most one ever does, so their order changes nothing.
(= (room:settle $space) (room:settle $space (room:rule-names) 0 (size-atom (room:rule-names))))
(= (room:settle $space $rules $idle $all)
   (if (== $idle $all) done
     (if (== (collapse (room:rule (car-atom $rules) $space)) ())
         (room:settle $space (append (cdr-atom $rules) ((car-atom $rules))) (+ $idle 1) $all)
         (room:settle $space $rules 0 $all))))
; BASIS and WRITES are lists of (topic count) and (topic note).
(= (room:basis $pairs)
   (if (== $pairs ()) (Bare) (let ($topic $n) (car-atom $pairs) (On $topic $n (room:basis (cdr-atom $pairs))))))
(= (room:writes $pairs)
   (if (== $pairs ()) (Mute) (let ($topic $note) (car-atom $pairs) (Write $topic $note (room:writes (cdr-atom $pairs))))))
; Entry counts a topic up, so the topic has to be there first.
(= (room:open-topics $space $pairs)
   (if (== $pairs ()) done
     (let* (($topic (car-atom (car-atom $pairs)))
            ($_ (if (== (collapse (match $space (Now $topic $n) $n)) ()) (add-atom $space (Now $topic 0)) done)))
       (room:open-topics $space (cdr-atom $pairs)))))
; Did, or (Again topic). Anything else than one answer with the room free again
; undoes the whole step.
(= (room:deed $space $deed $basis $writes)
   (let* (($_ (room:open-topics $space (append $basis $writes)))
          ($_ (add-atom $space (Free)))
          ($on (room:basis $basis))
          ($entries (room:writes $writes))
          ($_ (add-atom $space (Want $deed $on $entries)))
          ($_ (room:settle $space)))
     (case ((collapse (match $space (Free) free)) (collapse (match $space (Look $l $b $w) $l))
            (collapse (match $space (Did $d) $d)) (collapse (match $space (Again $a $x) ($a $x))))
       ((((free) () ($deed) ())
         (let* (($_ (remove-atom $space (Free))) ($_ (remove-atom $space (Did $deed)))) Did))
        (((free) () () (($deed $topic)))
         (let* (($_ (remove-atom $space (Free))) ($_ (remove-atom $space (Again $deed $topic)))) (Again $topic)))))))

; ---- the verbs ----

(= (room:remove-all $space $rows)
   (if (== $rows ()) done
     (let* (($row (car-atom $rows)) ($_ (remove-atom $space $row))) (room:remove-all $space (cdr-atom $rows)))))
; WHO, and everyone whose process is gone, is at work no more; with nobody
; left the entries go too.
(= (room:part $space $who)
   (let* (($gone (collapse (let (Here $by $folder $owner $where $since)
                                (match $space (Here $by $folder $owner $where $since) (Here $by $folder $owner $where $since))
                             (if (or (== $by $who) (not (process:alive? $owner)))
                                 (Here $by $folder $owner $where $since) (empty)))))
          ($_ (room:remove-all $space $gone)))
     (if (== (collapse (match $space (Here $by $folder $owner $where $since) $by)) ())
         (room:remove-all $space (collapse (match $space $row $row))) done)))

(= (room:come-in $space $who $folder $owner $where $now)
   (let* (($_ (room:part $space $who))
          ($_ (add-atom $space (Here $who $folder $owner $where $now))))
     (room:news $space $who 0)))
; What a session decided on, SEEN, stands in each entry that it writes.
(= (room:entry $write $who $seen $now)
   (let ($topic $what) $write ($topic (Entry $who $seen $now $what))))
(= (room:do-in $space $deed $who $seen $basis $writes $now)
   (let* (($entries (map-atom $writes $write (room:entry $write $who $seen $now)))
          ($answer (room:deed $space $deed $basis $entries))
          ($news (room:news $space $who $seen)))
     ($answer $news)))

(= (room:read $db $body)
   (case (db:snapshot $db room)
     (((Error $where $why) (Error $where $why))
      ($view (let* (($answer ($body $view)) ($_ (db:close $view))) $answer)))))

;   (room-come WHO FOLDER OWNER SPACE NOW REQUEST)   the session is at work
;   (room-read WHO SEEN)                             what is new to it
;       both answer (News COUNT ((count who at what) ...) ((who folder space since) ...))
;   (room-do WHO SEEN BASIS WRITES NOW REQUEST)      a deed: (Did NEWS), ((Again TOPIC) NEWS),
;                                                    or Alone, and nothing is written
;   (room-leave WHO REQUEST)                         it has ended
(= (room:perform $db $verb $arguments)
   (case ($verb $arguments)
     ((("room-come" ($who $folder $owner $where $now $rq))
       (llm-ledger:write-to $db room room-come ($who $folder $owner $where $now) $rq
         (|-> ($space) (room:come-in $space $who $folder $owner $where $now))))
      (("room-read" ($who $seen)) (room:read $db (|-> ($view) (room:news $view $who $seen))))
      (("room-do" ($who $seen $basis $writes $now $rq))
       (case (room:read $db (|-> ($view) (room:others $view $who)))
         ((() Alone)
          ((Error $where $why) (Error $where $why))
          ($others (llm-ledger:write-to $db room room-do ($who $seen $basis $writes $now) $rq
                     (|-> ($space) (room:do-in $space $rq $who $seen $basis $writes $now)))))))
      (("room-leave" ($who $rq))
       (llm-ledger:write-to $db room room-leave ($who) $rq
         (|-> ($space) (let $_ (room:part $space $who) done))))
      ($other (llm-ledger:perform $db $verb $arguments)))))
