; One scenario of omega_port_plugin.metta; "loader" checks loadPythonPlugin.
!(import! &self ../omega_port_support.metta)
!(import! &self ../../modes/omega/port/src/plugin.metta)
!(import! &self omega_port_plugin_oracle.metta)

; A YAML error's repr, in a message or a log line, as the oracle writes it.
(= (opp:clean $text)
   (let $parts (str:split "YAMLError(" $text)
     (if (== (cdr-atom $parts) ()) $text (str:concat (car-atom $parts) "{yaml-error}"))))
(= (opp:clean-answer $answer)
   (case $answer (((Raises $class $message) (Raises $class (opp:clean $message))) ($value $value))))

(= (opp:scenario $words $target $want $logs)
   (let* (($root (omega.root))
          ($_ (config.init_config (ops:texts $words $root)))
          ($_ (ops:start-capture))
          ($answer (opp:clean-answer (ops:answer (if (== $target List) (plugin.listPlugins)
                                                   (plugin.parsePluginConfig (path:join $root $target))))))
          ($lines (ops:lines))
          ($seen (map-atom $lines $line (opp:clean $line))))
     (if (== $answer (ops:expected $want $root))
         (if (== $seen (ops:texts $logs $root)) ok (logs $seen))
         (answer $answer))))

; ---------------------------------------------------------------- the loader
!(bind! &runs (new-state 0))
(= (opp:load) (let $_ (change-state! &runs (+ 1 (get-state &runs))) None))
(= (opp:fail) (py.raise "ValueError" "no token"))
(= (opp:check $name $got $want) (if (== $got $want) ok ($name $got)))
(= (opp:loader)
   (let* (($_ (plugin.module! "good" "channels/good.py" opp:load))
          ($_ (plugin.module! "bad" "channels/bad.py" opp:fail))
          ($root (omega.root))
          ($good-path (path:join $root "channels/good.py"))
          ($_ (ops:start-capture))
          ($first (ops:answer (plugin.loadPythonPlugin "good" "{REPO}/channels")))
          ($first-lines (ops:lines))
          ($again (ops:answer (plugin.loadPythonPlugin "good" "{REPO}/channels")))
          ($runs (get-state &runs))
          ($elsewhere (ops:answer (plugin.loadPythonPlugin "good" "{REPO}/other")))
          ($failed (ops:answer (plugin.loadPythonPlugin "bad" "{REPO}/channels")))
          ($failed-again (ops:answer (plugin.loadPythonPlugin "bad" "")))
          ($missing (ops:answer (plugin.loadPythonPlugin "none" "{REPO}/channels")))
          ($unknown (ops:answer (plugin.loadPythonPlugin "none" "")))
          ($_ (fs:make-directories (path:join $root "mine") 493))
          ($_ (fs:write (path:join $root "mine/own.py") "x = 1\n"))
          ($unported (ops:answer (plugin.loadPythonPlugin "own" "{REPO}/mine")))
          ($_ (fs:write (path:join $root "again.yaml") "- {name: good, loader: python}\n"))
          ($listed (ops:answer (plugin.parsePluginConfig (path:join $root "again.yaml"))))
          ($verdicts (collapse (superpose
            ((opp:check listed $listed
               (Raises "RuntimeError"
                 (str:join "" ("parsePluginConfig: name 'good' is not unique, file: " (path:join $root "again.yaml")
                               ", index: 0"))))
             (opp:check path (ops:answer (plugin.addLocationToPath "{REPO}/x")) (Value None))
             (opp:check path-error (ops:answer (plugin.addLocationToPath "{X}")) (Raises "KeyError" "'X'"))
             (opp:check path-part (ops:answer (plugin.addLocationToPath "{REPO.parent}"))
               (Raises "NotImplementedError" "format field 'REPO.parent' is not ported"))
             (opp:check first $first (Value None))
             (opp:check first-lines $first-lines
               ((str:join "" ("INFO plugin _initPythonPlugin: loading good plugin from " $good-path
                              " using Python module loader"))))
             (opp:check again $again (Value None))
             (opp:check runs $runs 1)
             (opp:check elsewhere $elsewhere
               (Raises "RuntimeError"
                 (str:join "" ("_initPythonPlugin: Plugin name 'good' is already used by another importable module ("
                               $good-path "); cannot load " (path:join $root "other/good.py")
                               "; choose a different plugin name"))))
             (opp:check failed $failed (Raises "ValueError" "no token"))
             (opp:check failed-again $failed-again (Raises "ValueError" "no token"))
             (opp:check missing $missing
               (Raises "FileNotFoundError"
                 (str:join "" ("[Errno 2] No such file or directory: '" (path:join $root "channels/none.py") "'"))))
             (opp:check unknown $unknown (Raises "ModuleNotFoundError" "No module named 'none'"))
             (opp:check unported $unported
               (Raises "NotImplementedError"
                 (str:join "" ("plug-in " (path:join $root "mine/own.py") " is Python code that is not ported")))))))))
     (ops:verdict $verdicts 14)))

!(let* (($id (ops:scenario-id))
        ($_ (logging.basic-config 10 "%(levelname)s %(name)s %(message)s" "%Y-%m-%d %H:%M:%S"))
        ($found (if (== $id "loader") ((opp:loader))
                  (collapse (match &self (OraclePlugin $id $files $words $target $answer $logs)
                              (opp:scenario $words $target $answer $logs))))))
   (println! (Scenario (if (== $found ()) (missing $id) (car-atom $found)))))
