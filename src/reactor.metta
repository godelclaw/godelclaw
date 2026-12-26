; One outstanding wait owns one continuation. The reply space is private,
; the id names a single observation, and only the owner reads the answers.
; Nothing in the waiting rule polls or takes a thread while the owner sleeps.
!(import! &self (library waiting))
!(import! &self (library io))

(= (reactor:park $interest $ms $resume)
   (let $reply (new-space)
     (case (catch (io:submit (io:when-ready $interest $ms) $reply))
       (((io:pending $watch)
          (await (transform $reply (take (io:event $watch $notice))
                   ($resume $notice))))
        ($failure (Error reactor:park $failure))))))
(= (reactor:after $milliseconds $resume)
   (reactor:park (io:ids) $milliseconds $resume))

; The synchronous interface is useful for calling a single cycle directly.
(= (reactor:reply $to $value)
   (if (== $to Synchronous) $value ($to $value)))
