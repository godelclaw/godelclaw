;; From a model's answer to the list of commands it holds. Shared by live and
;; shadow turns. It owns no authority: it reads, and the effect broker decides.
!(import! &self ./src/answer_reading_cetta.metta)

(= (model-response-read $response)
   (catch (sread (utils:decode-safe $response))))

(= (model-response-commands $parsed)
   (case $parsed
     (((Error $a $b) ())
      ($commands $commands))))
