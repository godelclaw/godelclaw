; Algorithmic points and port status of src/fileio.py, and of the parts of
; Python's os, os.path, open() and base64 it relies on
; (modes/omega/port/src/fileio.metta, py.metta).

(OmegaPoint "src/fileio.py" "make_dirs" makedirs-order
  "os.makedirs(path, exist_ok=True): a missing parent is made first (mode 0o777 under the umask), a parent's FileExistsError is ignored, a final '.' component ends once its parent exists, and an existing directory or a link to one is success.  A failure names the directory whose mkdir failed, which is the parent when a deep path runs under a file (Path.mkdir would name the deepest path)."
  (Test "tests/unit/omega_port_fileio.metta" by-path-calls-match-upstream))
(OmegaPoint "src/fileio.py" "make_dirs" makedirs-result
  "OSError and ValueError are logged as 'mkdir failed' with str() of the error and answer False; success logs 'mkdir ok' and answers True.  A NUL in a later component is refused only when its mkdir is reached, after the parents before it were made: 'mkdir: embedded null character in path'."
  (Test "tests/unit/omega_port_fileio.metta" by-path-calls-match-upstream))
(OmegaPoint "src/fileio.py" "validate_file_or_folder_name" name-shape
  "str(name) must match [a-zA-Z0-9][a-zA-Z0-9_.-]{0,127} in full, ASCII only and without a trailing newline, and contain no '..'."
  (Test "tests/unit/omega_port_fileio.metta" names-match-upstream))
(OmegaPoint "src/fileio.py" "_write" write-then-verify
  "The data is written by open(path, 'wb' or 'ab') (O_CREAT, mode 0o666 under the umask, following a final link, a dangling link creating its target), closed, then read back through a second open(path, 'rb'); any exception, including a failed readback after the data landed, answers WORD-FAILED file=path: str(e), and str(e) of an OSError is '[Errno N] strerror: ' with the path as repr() quotes and escapes it."
  (Test "tests/unit/omega_port_fileio.metta" by-path-calls-match-upstream))
(OmegaPoint "src/fileio.py" "_readback" readback-bounds
  "The size is fstat's; head is the first 80 bytes; tail is the last 80 bytes only when the size exceeds 160; the digest is the first 16 hex digits of the SHA-256 of the whole file up to 2,000,000 bytes, else 'skipped(large)'.  Reads continue until the count or the end, as BufferedReader.read(n) does."
  (Test "tests/unit/omega_port_fileio.metta" by-path-calls-match-upstream))
(OmegaPoint "src/fileio.py" "_snippet" snippet-escapes
  "Bytes are decoded as UTF-8 with errors='replace' (one U+FFFD per maximal invalid subpart), then backslash, carriage return and newline are escaped in that order."
  (Test "tests/unit/omega_port_fileio.metta" by-path-calls-match-upstream))
(OmegaPoint "src/fileio.py" "append_file" append-existing
  "Only a path that exists after following links is appended to; a dangling link, a NUL path or a missing file answers 'file does not exist' and writes nothing.  The text gets a trailing newline, and a leading one unless the file is empty, already ends with a newline byte, or cannot be stat'ed, opened or read; a write-only file therefore keeps the appended data and still answers APPEND-FAILED from the readback."
  (Test "tests/unit/omega_port_fileio.metta" by-path-calls-match-upstream))
(OmegaPoint "src/fileio.py" "write_file_b64" strict-base64
  "Whitespace as str.isspace() knows it is removed; the rest must be ASCII and pass CPython 3.12's strict a2b_base64, whose refusals come in its order with its messages (leading padding, excess padding, a character outside the alphabet, discontinuous padding, data after the final padding, one dangling data character, incorrect padding).  Non-canonical trailing bits are accepted.  A refusal writes nothing."
  (Test "tests/unit/omega_port_fileio.metta" by-path-calls-match-upstream))
(OmegaPoint "src/fileio.py" "delete_file" delete-checks
  "lexists first (a dangling link exists), then isdir following links (a link to a directory is refused as a directory), then os.remove, then exists: DELETE-VERIFIED only when the path is gone afterwards; each refusal is logged and answers DELETE-FAILED with its reason."
  (Test "tests/unit/omega_port_fileio.metta" by-path-calls-match-upstream))
(OmegaPoint "src/fileio.py" "*" log-lines
  "Every outcome logs one line through the logger 'fileio', INFO for ok and ERROR for failed, with upstream's text."
  (Test "tests/unit/omega_port_fileio.metta" by-path-calls-match-upstream))

(PortStatus "src/fileio.py" "make_dirs" (Ported "fileio.make_dirs"))
(PortStatus "src/fileio.py" "validate_file_or_folder_name" (Ported "fileio.validate_file_or_folder_name"))
(PortStatus "src/fileio.py" "_snippet" (Ported "fileio._snippet"))
(PortStatus "src/fileio.py" "_readback" (Ported "fileio._readback"))
(PortStatus "src/fileio.py" "_verified_result" (Ported "fileio._verified_result"))
(PortStatus "src/fileio.py" "_line_separator" (Ported "fileio._line_separator"))
(PortStatus "src/fileio.py" "_write" (Ported "fileio._write"))
(PortStatus "src/fileio.py" "write_file" (Ported "fileio.write_file"))
(PortStatus "src/fileio.py" "append_file" (Ported "fileio.append_file"))
(PortStatus "src/fileio.py" "write_file_b64" (Ported "fileio.write_file_b64"))
(PortStatus "src/fileio.py" "delete_file" (Ported "fileio.delete_file"))
