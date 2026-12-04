; Port of upstream Omega's src/plugin.py (88c84bee21): the plug-ins that
; config/plugins.yaml and the file customPluginsConfigPath names list, and the
; loader for those whose code is a helper module.  Python imports such a module
; from its file; here it is a module of the port, which names itself with
; plugin.module!.
!(import! &self (library str))
!(import! &self py.metta)
!(import! &self pyyaml.metta)
!(import! &self logging.metta)
!(import! &self omega.metta)
!(import! &self config.metta)

(= (plugin.log $level $message) (let $_ (logging.emit "plugin" $level $message) None))
(= (plugin._LOADERS) ("python" "metta"))
(= (plugin._REPO) (py.pathlib-resolve (omega.root)))

; _plugins: the plug-ins loaded so far, (PluginLoaded name path).  &port-modules:
; (PortModule name path function), path relative to the Omega tree.
!(bind! &plugins (new-space))
!(bind! &port-modules (new-space))
(= (plugin.module! $name $path $function) (add-atom &port-modules (PortModule $name $path $function)))
(= (plugin.loaded-path $name) (collapse (match &plugins (PluginLoaded $name $path) $path)))

(= (plugin._error $function $text)
   (let* (($error (str:join "" ($function ": " $text))) ($_ (plugin.log 40 $error)))
     (py.raise "RuntimeError" $error)))

; location.format(REPO=_REPO), resolved.
(= (plugin.place $location)
   (let $formatted (py.format-named $location (("REPO" (plugin._REPO))))
     (if (py.raised? $formatted) $formatted (py.pathlib-resolve $formatted))))

; ---------------------------------------------------------------- the lists
; parsePluginConfig(config_path): the file's plug-ins as [loader, name,
; location]; the first entry that is not well formed raises.
(= (plugin.parsePluginConfig $config-path)
   (let $content (yaml.safe_load-file $config-path)
     (if (py.raised? $content)
         (plugin._error "parsePluginConfig" (str:join "" ("failed to read " $config-path ": " (py.exc-repr $content))))
         (if (== (py.type-name $content) "list")
             (let $_ (if (== $content ())
                         (plugin.log 30 (str:join "" ("parsePluginConfig: plugin config " $config-path
                                                      " is empty. This file declares no plugins and will be skipped.")))
                         None)
               (plugin.parse-entries $content 0 $config-path () ()))
             (plugin._error "parsePluginConfig"
               (str:join "" ("invalid plugin config format in " $config-path ": expected a list of plugins")))))))
(= (plugin.parse-entries $entries $index $config-path $names $plugins)
   (if (== $entries ()) (py.reverse $plugins)
     (let $plugin (plugin.parse-entry (car-atom $entries) $index $config-path $names)
       (if (py.raised? $plugin) $plugin
         (plugin.parse-entries (cdr-atom $entries) (+ $index 1) $config-path
           (cons-atom (str:python-casefold (car-atom (cdr-atom $plugin))) $names) (cons-atom $plugin $plugins))))))
(= (plugin.parse-entry $entry $index $config-path $names)
   (let $where (str:join "" (", file: " $config-path ", index: " (py.str $index)))
     (if (!= (py.type-name $entry) "dict")
         (plugin._error "parsePluginConfig"
           (str:join "" ("invalid plugin config format in " $config-path ": expected a dict for each plugin, got "
                         (py.type-repr $entry) " at index " (py.str $index))))
         (let $name (py.dict-get $entry "name" None)
           (if (if (py.truthy $name) (== (str:strip-python (py.str $name) PythonWhitespace) "") True)
               (plugin._error "parsePluginConfig" (str:concat "'name' field is empty" $where))
             (if (!= (py.type-name $name) "str")
                 (plugin._error "parsePluginConfig" (str:concat "'name' field is not a string" $where))
               (if (if (== (plugin.loaded-path $name) ()) (py.in (str:python-casefold $name) $names) True)
                   (plugin._error "parsePluginConfig" (str:join "" ("name '" $name "' is not unique" $where)))
                   (plugin.parse-rest $entry $name $where))))))))
(= (plugin.parse-rest $entry $name $where)
   (let* (($loader (py.dict-get $entry "loader" None)) ($location (py.dict-get $entry "location" None)))
     (if (py.in $loader (plugin._LOADERS))
         (if (== $location None) ($loader $name "")
           (if (== (py.type-name $location) "str")
               (let $place (plugin.place $location) (if (py.raised? $place) $place ($loader $name $place)))
               (plugin._error "parsePluginConfig"
                 (str:join "" ("'location' must be a string for plugin '" $name "'" $where)))))
         (plugin._error "parsePluginConfig"
           (str:join "" ("plugin '" $name "' requires a 'loader' from " (py.repr (plugin._LOADERS)) ", got "
                         (py.repr $loader) $where))))))

; listPlugins(): the core list, then the custom one, whose names differ from
; every core name.
(= (plugin.listPlugins)
   (let* (($core-path (py.pathlib-join (py.pathlib-join (plugin._REPO) "config") "plugins.yaml"))
          ($custom-path (config.config_get_by_key "customPluginsConfigPath"))
          ($core (if (py.raised? $custom-path) $custom-path (plugin.parsePluginConfig $core-path)))
          ($custom (if (py.raised? $core) $core
                     (if (py.truthy $custom-path) (plugin.parsePluginConfig $custom-path) ()))))
     (if (py.raised? $custom) $custom
       (let* (($core-names (map-atom $core $plugin (str:python-casefold (car-atom (cdr-atom $plugin)))))
              ($clashes (collapse (let $plugin2 (superpose $custom)
                                    (if (py.in (str:python-casefold (car-atom (cdr-atom $plugin2))) $core-names)
                                        (car-atom (cdr-atom $plugin2)) (empty))))))
         (if (== $clashes ()) (list:append $core $custom)
           (plugin._error "listPlugins"
             (str:join "" ("custom plugin '" (car-atom $clashes) "' in " (py.str $custom-path)
                           " conflicts with core plugin in " $core-path))))))))

; ---------------------------------------------------------------- the loader
; addLocationToPath(location): Python's import path; the port's modules are
; imported by name, so only the location's own errors remain.
(= (plugin.addLocationToPath $location)
   (let $place (plugin.place (py.str $location)) (if (py.raised? $place) $place None)))

; loadPythonPlugin(name, location): the module's loadOmegaPlugin runs once; a
; failed one leaves the plug-in unloaded.
(= (plugin.loadPythonPlugin $name $location)
   (let* (($plugin (py.str $name))
          ($place (if (py.truthy $location) (plugin.place (py.str $location)) "")))
     (if (py.raised? $place) $place
       (let* (($path (if (== $place "") "PYTHONPATH" (py.pathlib-join $place (str:concat $plugin ".py"))))
              ($_ (plugin.log 20 (str:join "" ("_initPythonPlugin: loading " $plugin " plugin from " $path
                                               " using Python module loader"))))
              ($modules (collapse (match &port-modules (PortModule $plugin $file $function)
                                    ((py.pathlib-join (plugin._REPO) $file) $function)))))
         (if (== $modules ()) (plugin.no-module $plugin $path)
           (let ($module-path $loader) (car-atom $modules)
             (if (if (== $place "") True (== $path $module-path))
                 (plugin.run-loader $plugin $module-path $loader)
                 (plugin._error "_initPythonPlugin"
                   (str:join "" ("Plugin name '" $plugin "' is already used by another importable module ("
                                 $module-path "); cannot load " $path "; choose a different plugin name"))))))))))
; A module Python would not find, or one it would run that the port lacks.
(= (plugin.no-module $name $path)
   (if (== $path "PYTHONPATH")
       (py.raise "ModuleNotFoundError" (str:join "" ("No module named " (py.repr-text $name))))
       (if (== (fs:exists $path) True)
           (py.raise "NotImplementedError" (str:join "" ("plug-in " $path " is Python code that is not ported")))
           (py.raise "FileNotFoundError"
             (str:concat "[Errno 2] No such file or directory: " (py.repr-text $path))))))
(= (plugin.run-loader $name $path $loader)
   (if (== (plugin.loaded-path $name) ())
       (let* (($_ (add-atom &plugins (PluginLoaded $name $path)))
              ($result (reduce ($loader))))
         (if (py.raised? $result)
             (let $_ (remove-atom &plugins (PluginLoaded $name $path)) $result)
             None))
       None))
