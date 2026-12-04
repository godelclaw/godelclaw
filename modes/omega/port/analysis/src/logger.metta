; Algorithmic points and port status of src/logger.py and the part of Python's
; logging it relies on (modes/omega/port/src/logging.metta).

(OmegaPoint "src/logger.py" "setup_logging" config-choice
  "An empty path ('', '()', '(empty)', 'empty', 'None', None) or a path that does not exist selects config/logging.conf in the Omega tree; when that is missing too, basic stderr logging at INFO with the default format, and a WARNING from the logger named 'logger' naming the path."
  (Test "tests/unit/omega_port_logger.metta" fallback-lines-match-cpython))
(OmegaPoint "src/logger.py" "setup_logging" file-config-subset
  "fileConfig as Python applies it: formatters, stream handlers on stderr or stdout, logger levels, handlers, qualname and propagate, root handlers replaced. Records below a logger's effective level (the nearest set level up the dotted hierarchy) are dropped; handlers up the chain see the record while loggers propagate. A configuration outside this subset is refused, not partly applied."
  (Test "tests/unit/omega_port_logger.metta" file-config-lines-match-cpython))
(OmegaPoint "src/logger.py" "setup_logging" last-resort
  "Before any configuration the root is at WARNING with no handlers; a record that reaches no handler goes to stderr as its bare message only at WARNING or above. Omega's config module logs at INFO before setup_logging runs, and those lines are never printed."
  (Test "tests/unit/omega_port_logger.metta" last-resort-takes-warning-and-above))
(OmegaPoint "src/logger.py" "_normalize_msg" list-messages
  "A list is its items' str() joined by spaces; a nested list prints as Python's repr, quotes chosen as Python chooses them."
  (Test "tests/unit/omega_port_logger.metta" file-config-lines-match-cpython))
(OmegaPoint "src/logger.py" "log_exception" exception-line
  "A record of a handled exception ends with its traceback. Its last line, which names the exception and its module, is kept everywhere upstream logs one; the Python frames before it have no counterpart. Called with no exception in hand, as from MeTTa, Python writes NoneType: None."
  (Test "tests/unit/omega_port_llm.metta" conversations-match-upstream)
  (Deviation "the frames of a Python traceback"))
(OmegaPoint "src/logger.py" "REPO_ROOT" omega-root
  "Python finds the Omega tree from logger.py's own location; the port reads it from OMEGA_DIR, which staging sets, and refuses to guess when it is missing.")

(PortStatus "src/logger.py" "_normalize_msg" (Ported "logger._normalize_msg"))
(PortStatus "src/logger.py" "_is_empty_config_path" (Ported "logger._is_empty_config_path"))
(PortStatus "src/logger.py" "setup_logging" (Ported "logger.setup_logging"))
(PortStatus "src/logger.py" "get_logger" (Ported "logger.get_logger"))
(PortStatus "src/logger.py" "log_debug" (Ported "logger.log_debug"))
(PortStatus "src/logger.py" "log_info" (Ported "logger.log_info"))
(PortStatus "src/logger.py" "log_warning" (Ported "logger.log_warning"))
(PortStatus "src/logger.py" "log_error" (Ported "logger.log_error"))
(PortStatus "src/logger.py" "log_exception" (Ported "logger.log_exception"))
