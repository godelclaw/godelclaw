; Algorithmic points and port status of src/config.py
; (modes/omega/port/src/config.metta), over CeTTa's (library yaml).

(OmegaPoint "src/config.py" "config_get_by_key" lookup-order
  "The command line first, then a value kept from an earlier lookup, then the environment variable OMEGA_<key> (set counts, even empty), then the file's settings, then the caller's default; each resolution is kept and logged as 'Configuration item resolved using <source>: <key>=<value>' with str() of the value."
  (Test "tests/unit/omega_port_config.metta" config-matches-upstream))
(OmegaPoint "src/config.py" "config_get_by_key" numeric-command-line
  "When the default, or failing one the file's value, is exactly an int or a float (a bool is neither), the command-line text is read as an int literal ^[+-]?(0|[1-9][0-9]*)$ or a float literal, and stays text otherwise; a bare flag raises ValueError '<key> requires a numeric value; use <key>=<number>'."
  (Test "tests/unit/omega_port_config.metta" config-matches-upstream))
(OmegaPoint "src/config.py" "config_get_by_key" kept-same-type
  "A command-line value equal in type and value to the kept one returns the kept one; any other is kept anew, so a numeric default turns '5' into 5 and a later lookup without one turns it back."
  (Test "tests/unit/omega_port_config.metta" config-matches-upstream))
(OmegaPoint "src/config.py" "command_line_to_dict" words
  "'key=value' splits at the first '=', a word without '=' is True, and a later word for a key replaces it in place."
  (Test "tests/unit/omega_port_config.metta" config-matches-upstream))
(OmegaPoint "src/config.py" "init_config" file-loading
  "The cache is emptied and the command line read; the file the 'config' setting names (default config/config.yaml in the resolved Omega tree) is read as text and loaded with yaml.safe_load; a falsy document is {}; any failure is logged as 'Could not load configuration file <path>' and leaves no file settings."
  (Test "tests/unit/omega_port_config.metta" config-matches-upstream))
(OmegaPoint "src/config.py" "config_get_by_key" non-mapping-document
  "A document that is not a mapping stays the file's value: 'key in' tests a list's items or a str's substrings and raises TypeError for a number, and a hit then raises AttributeError from .get."
  (Test "tests/unit/omega_port_config.metta" config-matches-upstream))
(OmegaPoint "src/config.py" "config_get_by_key" protected-environment
  "Upstream logs every resolved value, a token from the environment included. A variable protected by the launcher's dotenv stays on the host side: the setting is (system:env-protected NAME), and that is what is logged."
  (Reviewed "A deliberate difference: a secret never reaches a log line"))
(OmegaPoint "src/config.py" "init_config" yaml-objects
  "safe_load gives a date, a time, binary data, a set or an ordered map as a Python object; the port keeps the library's value for it (YamlTemporalV1 ...), which str() in a log line would not write as Python does."
  (Reviewed "Omega's configuration holds no such value"))

(PortStatus "src/config.py" "init_config" (Ported "config.init_config"))
(PortStatus "src/config.py" "config_get_by_key" (Ported "config.config_get_by_key"))
(PortStatus "src/config.py" "_cache_config" (Ported "config._cache_config"))
(PortStatus "src/config.py" "_command_line_value" (Ported "config._command_line_value"))
(PortStatus "src/config.py" "command_line_to_dict" (Ported "config.command_line_to_dict"))
