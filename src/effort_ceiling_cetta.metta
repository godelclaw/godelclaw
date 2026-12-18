; SPDX-License-Identifier: MIT
; An agent's configured reasoning effort is a ceiling. A model whose levels are
; recorded here is sent the strongest level it accepts that does not exceed it,
; so switching among them never sends a refused level: max stays max on Claude
; Opus 5.5, Kimi and DeepSeek, and becomes high on a route that stops at high. A level
; outside the order (default, none, minimal) passes as it is.
!(import! &self (library str))

(= (effort:order) ("low" "medium" "high" "xhigh" "max"))
; The levels a model accepts: a list, () when it takes no effort parameter, or
; Any when they vary by model in ways not recorded here, so the configured
; level is sent as it is (OpenAI and ChatGPT models list their own).
(= (effort:levels $provider $model)
   (if (== $provider "anthropic") (effort:claude-levels $model)
     (if (or (== $provider "kimi") (== $provider "deepseek")) ("low" "high" "max")
       (if (== $provider "synthetic") ("low" "medium" "high")
         Any))))
; Anthropic's models: Claude 3, Claude 4 and 4.1, Sonnet 4.5 and Haiku 4.5 take
; no effort; Opus 4.5 takes low to high; Opus and Sonnet 4.6 add max; later
; models take all five.
(= (effort:claude-levels $model)
   (if (effort:prefixed? $model ("claude-3" "claude-haiku-4-5" "claude-sonnet-4-5" "claude-opus-4-0" "claude-opus-4-1"
                                 "claude-sonnet-4-0" "claude-opus-4-2025" "claude-sonnet-4-2025"))
     ()
     (if (effort:prefixed? $model ("claude-opus-4-5")) ("low" "medium" "high")
       (if (effort:prefixed? $model ("claude-opus-4-6" "claude-sonnet-4-6")) ("low" "medium" "high" "max")
         ("low" "medium" "high" "xhigh" "max")))))
(= (effort:prefixed? $text $prefixes)
   (if (== $prefixes ()) False
     (if (str:starts-with $text (car-atom $prefixes)) True (effort:prefixed? $text (cdr-atom $prefixes)))))
(= (effort:rank $level) (effort:rank-in $level (effort:order) 0))
(= (effort:rank-in $level $order $at)
   (if (== $order ()) -1
     (if (== (car-atom $order) $level) $at (effort:rank-in $level (cdr-atom $order) (+ $at 1)))))
; The accepted level of highest rank not above the ceiling, else None.
(= (effort:highest-within $levels $ceiling $best)
   (if (== $levels ()) $best
     (let* (($level (car-atom $levels)) ($rank (effort:rank $level))
            ($better (if (> $rank $ceiling) False
                       (if (== $best None) True (> $rank (effort:rank $best))))))
       (effort:highest-within (cdr-atom $levels) $ceiling (if $better $level $best)))))
; The level sent to MODEL on PROVIDER for a configured REQUESTED level:
; "default" (none sent) when the model takes no effort, and the model's lowest
; level when REQUESTED is below it.
(= (effort:for $provider $model $requested)
   (let* (($ceiling (effort:rank $requested)) ($levels (effort:levels $provider $model)))
     (if (or (< $ceiling 0) (== $levels Any)) $requested
       (if (== $levels ()) "default"
         (let $best (effort:highest-within $levels $ceiling None)
           (if (== $best None) (car-atom $levels) $best))))))
