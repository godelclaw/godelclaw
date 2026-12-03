; Algorithmic points and port status of src/helper.py, and of the parts of
; Python's datetime, posixpath and pathlib it relies on
; (modes/omega/port/src/datetime.metta, py.metta).

(OmegaPoint "src/helper.py" "extract_timestamp" timestamp-shape
  "A line carries a timestamp only when it begins with (\" followed by DDDD-DD-DD DD:DD:DD and a quote, D any Unicode decimal digit (re's \\d); nothing later in the line counts."
  (Test "tests/unit/omega_port_helper.metta" extract-timestamp-matches-upstream))
(OmegaPoint "src/helper.py" "extract_timestamp" strptime-acceptance
  "strptime's own pattern decides next: an ASCII-only month, a day of 3[01], [12]\\d, 0[1-9] or [1-9], an hour of 2[0-3], [01]\\d or \\d, a minute of [0-5]\\d or \\d, a second of 6[01], [0-5]\\d or \\d; then text left over, year 0, a day past the month's end (leap years included) and second 60 or 61 are refused in that order, each logged at ERROR on the logger 'helper' and read as no timestamp."
  (Test "tests/unit/omega_port_helper.metta" strptime-matches-cpython))
(OmegaPoint "src/helper.py" "around_time" closest-first
  "The chosen line is the one whose timestamp is nearest the needle in absolute seconds; on equal distance the earliest line wins (strict comparison)."
  (Test "tests/unit/omega_port_helper.metta" around-time-matches-upstream))
(OmegaPoint "src/helper.py" "around_time" window
  "The answer is lines max(0, best - k) to min(n, best + k + 1) by Python's slice rules, numbered from 1 as 'n:line' with each line's newline; a negative k gives what Python's slice gives, a bool k counts as 0 or 1, and a float k raises TypeError unless max and min return their int operands. No timestamped line answers None."
  (Test "tests/unit/omega_port_helper.metta" around-time-matches-upstream))
(OmegaPoint "src/helper.py" "around_time" needle
  "The needle loses every backslash-quote pair, then every quote, then surrounding whitespace, and must parse as \"%Y-%m-%d %H:%M:%S\" (single-digit fields and any run of whitespace between date and time accepted); otherwise ValueError, before the file is opened. A needle that is not text raises AttributeError."
  (Test "tests/unit/omega_port_helper.metta" around-time-matches-upstream))
(OmegaPoint "src/helper.py" "around_time" history-file
  "The file is repos/Omega/memory/history.metta relative to the working directory, read whole with malformed UTF-8 replaced as errors='replace' replaces it (one U+FFFD per maximal invalid subsequence) and with CRLF and CR read as LF; lines split only at LF, so VT, FF, U+0085, U+2028 and U+2029 stay inside a line. Open failures raise FileNotFoundError, IsADirectoryError or PermissionError."
  (Test "tests/unit/omega_port_helper.metta" around-time-missing-file))
(OmegaPoint "src/helper.py" "normalize_string" str-then-drop-unencodable
  "str() of the bridged value (a list as Python's repr of it) without lone surrogates. The bytes branch and the except branch are unreachable from MeTTa: the bridge never passes bytes, and str() of a bridged value does not raise."
  (Test "tests/unit/omega_port_helper.metta" normalize-string-matches-upstream))
(OmegaPoint "src/helper.py" "joinPath" posix-join
  "os.path.join(*parts): an absolute part restarts the path, a slash is added only where the path does not already end with one, a text argument is joined character by character, and non-text parts raise TypeError as Python does."
  (Test "tests/unit/omega_port_helper.metta" join-path-matches-upstream))
(OmegaPoint "src/helper.py" "projectRootDirectory" tree-root
  "dirname(dirname(abspath(__file__))) with __file__ at src/helper.py of the tree OMEGA_DIR names: normalized as posixpath.normpath does, exactly two leading slashes kept."
  (Test "tests/unit/omega_port_helper.metta" root-matches-cpython))
(OmegaPoint "src/helper.py" "omega_version" version-sources
  "git describe --tags --dirty --always runs only when the tree has a .git entry and answers when it exits 0 within 3 seconds with non-blank output; otherwise the stripped version file (strict UTF-8, universal newlines: undecodable raises UnicodeDecodeError, unreadable reads as absent); otherwise 'unknown'. The port names the error kind; its message text differs."
  (Test "tests/unit/omega_port_helper.metta" version-from-git-describe))

(PortStatus "src/helper.py" "extract_timestamp" (Ported "helper.extract_timestamp"))
(PortStatus "src/helper.py" "around_time" (Ported "helper.around_time"))
(PortStatus "src/helper.py" "normalize_string" (Ported "helper.normalize_string"))
(PortStatus "src/helper.py" "joinPath" (Ported "helper.joinPath"))
(PortStatus "src/helper.py" "projectRootDirectory" (Ported "helper.projectRootDirectory"))
(PortStatus "src/helper.py" "omega_version" (Ported "helper.omega_version"))
(PortStatus "src/helper.py" "test_omega_version" (Dropped "upstream's own test; its cases are in tests/unit/omega_port_helper.metta"))
