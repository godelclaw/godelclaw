; With model commentary on, the agent gives its commands through the metta tool
; and may put a public word beside them; these are the words that say so, in
; place of those for a plain answer. With commentary off every text is
; unchanged. Only the first occurrence of each clause is the authored
; instruction; later quotations of it in somebody's text stay byte for byte.
!(import! &self (library json))
!(import! &self (library str))
!(import! &self (library system))

(: commentary:enabled? (-> Bool))
(= (commentary:enabled?) (== (system:getenv-or-default "METTACLAW_MODEL_COMMENTARY" "0") "1"))

(: commentary:replace-first (-> String String String String))
(= (commentary:replace-first $text $old $new)
   (case (str:find $text $old)
     (((TextNotFound $missing) $text)
      ($at (str:concat (str:concat (str:byte-slice $text 0 $at) $new)
             (str:byte-slice $text (+ $at (str:byte-length $old)) (str:byte-length $text)))))))

(= (commentary:legacy-output-clause)
   "Write nothing before or after it; there is no other way to call a command.")
(= (commentary:legacy-batch-clause) "Each of your answers is one expression with the commands to run, in order:")
(= (commentary:batch-clause)
   "Use the metta tool exactly once; its program field is one expression with the commands to run, in order. Text beside it is a short public word on what you are doing, never private reasoning, credentials or personal details:")
(= (commentary:instruction)
   "If there is no metta tool, answer with {\"commentary\":\"a short public word, or nothing\",\"commands\":\"((command ...) ...)\"} instead.")
(= (commentary:tool-schema-text)
   "{\"type\":\"function\",\"function\":{\"name\":\"metta\",\"description\":\"Run your commands, in order. What a person should read goes in one of the commands that write to people.\",\"parameters\":{\"type\":\"object\",\"properties\":{\"program\":{\"type\":\"string\",\"description\":\"One expression with the commands: ((command ...) (command ...))\"}},\"required\":[\"program\"],\"additionalProperties\":false}}}")

(: commentary:rewrite (-> String String))
(= (commentary:rewrite $text)
   (if (commentary:enabled?)
     (commentary:replace-first
       (commentary:replace-first $text (commentary:legacy-output-clause)
         "Give it to the metta tool.")
       (commentary:legacy-batch-clause) (commentary:batch-clause))
     $text))
(: commentary:instruction-tail (-> String))
(= (commentary:instruction-tail) (if (commentary:enabled?) (commentary:instruction) ""))
(: commentary:prompt (-> String String))
(= (commentary:prompt $text) (str:concat (commentary:rewrite $text) (commentary:instruction-tail)))
