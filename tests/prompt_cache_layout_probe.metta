!(import! &self (library lib_import))
!(import! &self ./lib_mettaclaw)
!(import! &self ./tests/prompt_checks.metta)

(= (assertEqual $A $B) (assert (== $A $B)))

;; Two turns that differ only in how things stand must send requests that are
;; the same up to their last message, since that is what a provider may reuse.
;; The agent and the coding mode both build theirs through the turnRequest the
;; loop sends.
!(initMemory)
!(configure commchannel telegram)

(= (layout-sound $mode)
   (let* (($_ (loop-mode:set $mode))
          ($first-turn (process-periphery (initLoop)))
          ($second-turn
            (coordinate-set loops 7
              (coordinate-set last-results "a different result"
                $first-turn)))
          ($first
            (coding-request-prompt
              (turnRequest $first-turn (NEW_ACTIVITY: "first"))))
          ($second
            (coding-request-prompt
              (turnRequest $second-turn (NEW_ACTIVITY: "second")))))
     (let* (($text (request:render $first))
            ((Packet $messages) (pc:packet $text))
            ($trusted (pc:contents (pc:with-roles $messages ("system"))))
            ($authored (identity:prompt (getPrompt) (model:current syn:large:text))))
       (and (pc:layout-sound? $text (request:render $second))
            (str:starts-with (str:join "\n\n" $trusted) $authored)))))

!(let* (($_ (assertEqual (layout-sound "godelclaw") True))
        ($_ (assertEqual (layout-sound "coding") True)))
    (println! PROMPT_CACHE_LAYOUT_OK))
