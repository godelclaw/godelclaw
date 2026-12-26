; One outstanding wait owns one continuation. The reply space is private,
; the id names a single observation, and only the owner reads the answers.
!(import! &self (library waiting))
!(import! &self (library io))

; A single request gets either a refusal before issue or its own
; correlated event. The owner interprets the result and decides what
; to do next. Neither path retries the operation.
(= (reactor:submit $request $receive)
   (let $reply (new-space)
     (case (collapse (once (catch (io:submit $request $reply))))
       ((((io:pending $id))
         (await (transform $reply (take (io:event $id $answer))
                          ($receive (io:event $id $answer)))))
        ($failure ($receive (io:refused $failure)))))))

; If a new watcher cannot be allocated, make the same bounded observation
; in place. Neither path claims an event or resubmits the underlying work.
(= (reactor:arm $interest $ms $reply)
   (case (collapse (once (catch (io:submit (io:when-ready $interest $ms) $reply))))
     ((((io:pending $watch)) (io:pending $watch))
      ($refusal (reactor:fallback $interest $ms)))))
(= (reactor:fallback $interest $ms)
   (case (collapse (once (catch (io:wait-ready $interest $ms))))
     ((((io:ready $ids)) (Immediate (io:ready $ids)))
      (((io:idle)) (Immediate (io:idle)))
      ($failure (Immediate (WatchFailed $failure))))))
(= (reactor:park $interest $ms $resume)
   (let $reply (new-space)
     (case (reactor:arm $interest $ms $reply)
       (((io:pending $watch)
          (await (transform $reply (take (io:event $watch $notice))
                   ($resume $notice))))
        ((Immediate $notice) (par ($resume $notice)))))))
(= (reactor:after $milliseconds $resume)
   (reactor:park (io:ids) $milliseconds $resume))

; The synchronous interface is useful for calling a single cycle directly.
(= (reactor:reply $to $value)
   (if (== $to Synchronous) $value (par ($to $value))))

; Protect only setup. The owner either parked its continuation, or it
; gets one failure. A resumed turn runs outside this error boundary.
(= (reactor:guard $to $setup)
   (if (== $to Synchronous) ($setup ())
     (case (collapse (once (catch ($setup ()))))
       ((((Error $where $why)) ($to (WatchFailed ($where $why))))
        (($one) $one)
        ($missing ($to (WatchFailed no-wait-result)))))))
