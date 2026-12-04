;Configured at runtime memory and history in amount of characters:
(= (maxFeedback) (empty))
(= (maxRecallItems) (empty))
(= (maxEpisodeRecallLines) (empty))
(= (maxHistory) (empty))
(= (embeddingprovider) (empty))

(= (initMemory)
   (progn (log INFO "memory" "Initializing memory")
          (omega.configure maxFeedback 50000)
          (omega.configure maxRecallItems 20)
          (omega.configure maxEpisodeRecallLines 20)
          (omega.configure maxHistory 30000)
          (omega.configure embeddingprovider Local) ;OpenAI, ASICloud or Local
          (if (== (embeddingprovider) Local)
              (py.returned (call.lib_llm_ext.initLocalEmbedding)) _)))

(= (getPrompt $provider)
   (let $model_prompt
         (library Omega (py-str ("./memory/prompt_" $provider ".txt")))
     (if (omega.exists-file $model_prompt)
         (omega.read-file $model_prompt)
         (let $default_prompt ;Safely read the default prompt. Return an empty string if the file does not exist.
               (library Omega ./memory/prompt.txt)
           (if (omega.exists-file $default_prompt)
               (omega.read-file $default_prompt)
               "")))))

(= (upstream.getHistory)
   (let $history_file
         (library Omega ./memory/history.metta)
     (if (omega.exists-file $history_file) ;Safely read the history. Return an empty string if the file does not exist.
         (read_file_tail $history_file (maxHistory))
         "")))

(= (addToHistory $lastmessage $response $msgnew)
   (if $msgnew
       (if (== (get-state &error) ())
           (appendToHistory $response ((omega.get_time_as_string) (omega.newline) "HUMAN_MESSAGE: " $lastmessage (omega.newline) $response (omega.newline)))
           (appendToHistory $response ((omega.get_time_as_string) (omega.newline) "HUMAN_MESSAGE: " $lastmessage (omega.newline) $response (omega.newline) ERROR_FEEDBACK: (get-state &error))))
       (if (== (get-state &error) ())
           (appendToHistory $response ((omega.get_time_as_string) (omega.newline) $response (omega.newline)))
           (appendToHistory $response ((omega.get_time_as_string) (omega.newline) $response (omega.newline) ERROR_FEEDBACK: (get-state &error))))))

(= (embed $str)
   (if (== (embeddingprovider) Local)
       (py.returned (call.lib_llm_ext.useLocalEmbedding (omega.string-safe $str)))
       (py.returned (call.rag.cloud_embed (omega.string-safe $str)))))

(= (appendToHistory $addition)
   (append-file-raw (library Omega ./memory/history.metta) (omega.swrite $addition)))

(= (upstream.remember $str)
   (case (catch (py.returned (call.lib_chromadb.remember $str (embed $str) (omega.get_time_as_string))))
     (((Error $type $details)
       (Error remember
         (string_concat
           "Memory write failed. Do not ignore the user's request. Tell the user that the data was not stored. Do not claim to have remembered it. Details: "
           (omega.swrite (Error $type $details)))))
      ($result REMEMBER-SUCCESS))))

(= (upstream.query $str)
   (case (catch (py.returned (call.lib_chromadb.query (embed $str) (maxRecallItems))))
     (((Error $type $details)
       (Error query
         (string_concat
           "Memory query failed. Do not ignore the user's request. Tell the user that memory could not be searched. Details: "
           (omega.swrite (Error $type $details)))))
      ($result $result))))

(= (upstream.episodes $time)
   (py.returned (call.helper.around_time $time (maxEpisodeRecallLines))))
