; Common tool schema and process carrier for the mode hosts.
!(import! &self ./runtime_host_cetta.metta)
(= (mode-tool:app-root)
   (system:getenv-or-default "METTACLAW_RUNTIME_ROOT" (system:getenv-or-default "METTACLAW_AGENT_ROOT" (system:getcwd))))
(= (mode-tool:schema $name $description $parameters)
   (JsonObject ((JsonPair "type" "function") (JsonPair "function" (JsonObject
     ((JsonPair "name" (turn:text $name)) (JsonPair "description" $description)
      (JsonPair "parameters" (JsonObject
        ((JsonPair "type" "object")
         (JsonPair "properties" (JsonObject (map-atom $parameters $parameter
           (JsonPair (turn:text $parameter) (JsonObject ((JsonPair "type" "string")))))))
         (JsonPair "required" (JsonArray (map-atom $parameters $parameter (turn:text $parameter))))
         (JsonPair "additionalProperties" False))))))))))
(= (mode-tool:cwd) (system:getenv-or-default "METTACLAW_PROJECT_ROOT" (system:getcwd)))
(= (mode-tool:shell $command) (mode-tool:shell $command 5000))
(= (mode-tool:shell $command $timeout)
   (let $result (proc:run ("/bin/sh" "-c" $command) (mode-tool:cwd) inherit $timeout 0)
     (case $result
       (((proc:exited 0 $out $err) (str:join "" ("SUCCESS, RETURN: " $out $err)))
        ((proc:exited $code $out $err)
          (str:join "" ("Tool failed (exit " (repr $code) "): " $out $err)))
        ((proc:timed-out $out $err)
          (Error component-call (Incomplete (timeout $timeout $out $err))))
        ($bad (Error component-call (Fault process-failed)))))))
(= (mode-tool:directory? $path)
   (case (fs:metadata $path no-follow)
     (((fs:info directory $_ $_) True) ($other False))))
