; Algorithmic points and port status of src/fileio.py, and of the parts of
; Python's os, os.path, pathlib, open() and base64 it relies on
; (modes/omega/port/src/fileio.metta, py.metta).  A point no deterministic
; scenario can reach (a race window or an injected fault) is (Reviewed why).

(OmegaPoint "src/fileio.py" "make_dirs" makedirs-order
  "os.makedirs(path, exist_ok=True): a missing parent is made first (mode 0o777 under the umask), a parent's FileExistsError is ignored, a final '.' component ends once its parent exists, and an existing directory or a link to one is success.  A failure names the directory whose mkdir failed, which is the parent when a deep path runs under a file (Path.mkdir would name the deepest path)."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "make_dirs" makedirs-result
  "OSError and ValueError are logged as 'mkdir failed' with str() of the error and answer False; success logs 'mkdir ok' and answers True.  A NUL in a later component is refused only when its mkdir is reached, after the parents before it were made: 'mkdir: embedded null character in path'."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "validate_file_or_folder_name" name-shape
  "str(name) must match [a-zA-Z0-9][a-zA-Z0-9_.-]{0,127} in full, ASCII only and without a trailing newline, and contain no '..'."
  (Test "tests/unit/omega_port_fileio.metta" names-match-upstream))
(OmegaPoint "src/fileio.py" "_write" write-then-verify
  "The data is written by open(path, 'wb' or 'ab') (O_CREAT, mode 0o666 under the umask, following a final link, a dangling link creating its target), closed, then read back through a second open(path, 'rb'); any exception, including a failed readback after the data landed, answers WORD-FAILED file=path: str(e), and str(e) of an OSError is '[Errno N] strerror: ' with the path as repr() quotes and escapes it."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "_readback" readback-bounds
  "The size is fstat's; head is the first 80 bytes; tail is the last 80 bytes only when the size exceeds 160; the digest is the first 16 hex digits of the SHA-256 of the whole file up to 2,000,000 bytes, else 'skipped(large)'.  Reads continue until the count or the end, as BufferedReader.read(n) does."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "_snippet" snippet-escapes
  "Bytes are decoded as UTF-8 with errors='replace' (one U+FFFD per maximal invalid subpart), then backslash, carriage return and newline are escaped in that order."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "append_file" append-existing
  "Only a path that exists after following links is appended to; a dangling link, a NUL path or a missing file answers 'file does not exist' and writes nothing.  The text gets a trailing newline, and a leading one unless the file is empty, already ends with a newline byte, or cannot be stat'ed, opened or read; a write-only file therefore keeps the appended data and still answers APPEND-FAILED from the readback."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "write_file_b64" strict-base64
  "Whitespace as str.isspace() knows it is removed; the rest must be ASCII and pass CPython 3.12's strict a2b_base64, whose refusals come in its order with its messages (leading padding, excess padding, a character outside the alphabet, discontinuous padding, data after the final padding, one dangling data character, incorrect padding).  Non-canonical trailing bits are accepted.  A refusal writes nothing."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "delete_file" delete-checks
  "lexists first (a dangling link exists), then isdir following links (a link to a directory is refused as a directory), then os.remove, then exists: DELETE-VERIFIED only when the path is gone afterwards; each refusal is logged and answers DELETE-FAILED with its reason."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "*" log-lines
  "Every outcome logs one line through the logger 'fileio', INFO for ok and ERROR for failed, with upstream's text."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))

(OmegaPoint "src/fileio.py" "safe_subpath" containment
  "Each name must be one valid segment; joined to its canonical parent and canonicalized again (os.path.realpath, not strict), it must lie strictly below that parent, so '..', a link out of the tree and a link to the parent itself are refused, while missing names are allowed.  The equality test decides only when the parent is the filesystem root; below it the prefix test refuses the parent too."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "safe_subpath" link-cycle
  "A symbolic-link cycle below the parent: Python 3.12's realpath leaves it unresolved, the name passes, and the open that follows fails (ENOTDIR for a directory, ELOOP for a file)."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "_workflow_directory" workflow-below-memory
  "Both directories are taken absolute and the memory root is canonicalized strictly.  A workflow spelled below the memory directory takes its names lexically; otherwise only the ancestors the two share are canonicalized, so an alias shared by both resolves and one only in the workflow's spelling does not.  It must lie strictly below the canonical root, else ValueError."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "_open_dirs" descriptor-walk
  "Every directory is opened from the previous descriptor with O_RDONLY | O_DIRECTORY | O_NOFOLLOW, starting at the canonical memory root, so no link below the root is followed; when creating, an existing directory is fine; every descriptor opened is closed on every path."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "prepare_workflow_directory" prepare-result
  "True once every directory to the workflow directory opens (made when missing); otherwise the error is logged as 'workflow directory unavailable' and the answer is False."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "research_directory" research-path
  "The canonical path of research/ when it opens as a directory below the workflow directory, which a link inside the workflow may redirect; '' otherwise."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "_write_research_file" lock-then-check
  "An existing regular file is opened O_RDWR | O_NOFOLLOW | O_NONBLOCK and locked exclusively, and must then still be the file of that name: a writer that renamed another file over it while holding the lock makes the write refuse with EBUSY."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "_replace_research_file" atomic-replace
  "The data goes to a fresh O_EXCL temporary .research-<32 hex digits>.tmp (0o600 when replacing, 0o666 when new) that takes the old file's owner, mode bits and access ACL, or loses an ACL it inherited when the old file had none; it is synced, read back and renamed over the name, so a reader sees the old file or the new one."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "_update_existing_research_file" in-place-update
  "When replacing is not permitted and the file exists, it is rewritten in place, keeping its inode, only while it has one link and is still the named file (else EBUSY)."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "_write_research_file" race-and-fault-paths
  "O_NOFOLLOW on the final name guards a link swapped in after the name was checked; the temporary is unlinked when anything fails after it exists; a failed in-place update writes the backup back, and a failed restore is logged (without the traceback logger.exception adds).  The port keeps each step."
  (Reviewed "reaching them needs a change inside a race window or an injected I/O fault"))
(OmegaPoint "src/fileio.py" "_copy_access_acl" acl-linux
  "Off macOS the system.posix_acl_access and system.nfs4_acl attributes are copied, one the filesystem does not support skipped and one the source lacks removed from the target."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "_copy_access_acl" acl-macos
  "On macOS (sys.platform 'darwin') the ACL is copied with fcopyfile(COPYFILE_ACL) through fs:fd-copy-acl."
  (Reviewed "only a macOS host reaches it, and setfacl, which the scenarios use, is Linux's"))
(OmegaPoint "src/fileio.py" "start_research" start-result
  "research/<project> and its src, data, runs and figures are made and the topic is written to topic.txt; there a ValueError answers 'ERROR: unsafe research topic path' and an OSError WRITE-FAILED, and any earlier failure 'ERROR: could not create research project directories'."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "write_research_file" write-result
  "WRITE-VERIFIED as the by-path writes report it, else WRITE-FAILED file=<project>/<filename>: str(e).  The filename may hold /-separated names, whose directories must already exist."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))
(OmegaPoint "src/fileio.py" "read_research_instructions" read-result
  "One valid name; the file is opened read-only with O_NOFOLLOW | O_NONBLOCK, must be regular, and is read whole under a shared lock (waiting for a writer) and decoded strictly as UTF-8.  Errors answer by class: FileNotFoundError 'file not found', UnicodeDecodeError 'must be UTF-8', ValueError 'path traversal rejected', any other OSError 'could not read'."
  (Test "tests/unit/omega_port_fileio.metta" calls-match-upstream))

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
(PortStatus "src/fileio.py" "safe_subpath" (Ported "fileio.safe_subpath"))
(PortStatus "src/fileio.py" "_relative_target" (Ported "fileio._relative_target"))
(PortStatus "src/fileio.py" "_open_dirs" (Ported "fileio._open_dirs"))
(PortStatus "src/fileio.py" "_workflow_directory" (Ported "fileio._workflow_directory"))
(PortStatus "src/fileio.py" "prepare_workflow_directory" (Ported "fileio.prepare_workflow_directory"))
(PortStatus "src/fileio.py" "research_directory" (Ported "fileio.research_directory"))
(PortStatus "src/fileio.py" "_research_project" (Ported "fileio._research_project"))
(PortStatus "src/fileio.py" "_research_target" (Ported "fileio._research_target"))
(PortStatus "src/fileio.py" "_regular_file" (Ported "fileio._regular_file"))
(PortStatus "src/fileio.py" "_copy_access_acl" (Ported "fileio._copy_access_acl"))
(PortStatus "src/fileio.py" "_replace_research_file" (Ported "fileio._replace_research_file"))
(PortStatus "src/fileio.py" "_overwrite_open_file" (Ported "fileio._overwrite_open_file"))
(PortStatus "src/fileio.py" "_update_existing_research_file" (Ported "fileio._update_existing_research_file"))
(PortStatus "src/fileio.py" "_write_research_file" (Ported "fileio._write_research_file"))
(PortStatus "src/fileio.py" "write_research_file" (Ported "fileio.write_research_file"))
(PortStatus "src/fileio.py" "start_research" (Ported "fileio.start_research"))
(PortStatus "src/fileio.py" "read_research_instructions" (Ported "fileio.read_research_instructions"))
