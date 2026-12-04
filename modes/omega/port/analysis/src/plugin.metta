; Algorithmic points and port status of src/plugin.py
; (modes/omega/port/src/plugin.metta).

(OmegaPoint "src/plugin.py" "parsePluginConfig" entry-checks
  "An entry is a dict with a name that is a non-blank str, not loaded yet and unique in its file by casefold, a loader that is 'python' or 'metta', and a location that is a str or absent; the first entry that fails is logged and raised as RuntimeError with the file and index. An empty list is a warning, an empty document an error."
  (Test "tests/unit/omega_port_plugin.metta" plugin-lists-match-upstream))
(OmegaPoint "src/plugin.py" "parsePluginConfig" location-format
  "location.format(REPO=tree), then Path.resolve: {{ and }} are braces, any other field raises as str.format does, links resolve, a link loop raises RuntimeError, and an empty location is the working directory."
  (Test "tests/unit/omega_port_plugin.metta" plugin-lists-match-upstream))
(OmegaPoint "src/plugin.py" "parsePluginConfig" yaml-error-text
  "Upstream's message ends in the repr of PyYAML's exception, which holds object addresses; the port's ends in libyaml's own words with line and column."
  (Reviewed "No caller reads the text after 'failed to read'"))
(OmegaPoint "src/plugin.py" "listPlugins" core-before-custom
  "config/plugins.yaml first, then the file customPluginsConfigPath names; a custom name equal to a core name by casefold raises, so a custom list never replaces a core plug-in."
  (Test "tests/unit/omega_port_plugin.metta" plugin-lists-match-upstream))
(OmegaPoint "src/plugin.py" "loadPythonPlugin" runs-once
  "A module's loadOmegaPlugin runs once; a second load of the same module does nothing, and one that raises leaves the plug-in unloaded and raises again."
  (Test "tests/unit/omega_port_plugin.metta" plugin-loader-runs-a-module-once))
(OmegaPoint "src/plugin.py" "loadPythonPlugin" modules-of-the-port
  "Python imports the module from its file. The port's modules name themselves (plugin.module!): a name used for another path is refused as upstream refuses it, a missing file raises as importing it does, and Python code the port lacks is refused by name."
  (Test "tests/unit/omega_port_plugin.metta" plugin-loader-runs-a-module-once))

(PortStatus "src/plugin.py" "_error" (Ported "plugin._error"))
(PortStatus "src/plugin.py" "parsePluginConfig" (Ported "plugin.parsePluginConfig"))
(PortStatus "src/plugin.py" "listPlugins" (Ported "plugin.listPlugins"))
(PortStatus "src/plugin.py" "PythonPlugin.__init__" (Dropped "The registry holds the module's path; nothing else of the object is read"))
(PortStatus "src/plugin.py" "addLocationToPath" (Ported "plugin.addLocationToPath"))
(PortStatus "src/plugin.py" "loadPythonPlugin" (Ported "plugin.loadPythonPlugin"))
