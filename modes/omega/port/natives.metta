; Which CeTTa native or library each Python library call in Omega's helpers
; becomes, as (PortNative python native note).  A call with no native is
; (PortNative python Missing note) and has a failing test until one lands.
; Notes name what must match: errors, flags, ordering, encodings.

; ---------------------------------------------------------------- text and paths
(PortNative "str.strip(), str.isspace()" "str:strip-python" "Python's whitespace set.")
(PortNative "len, slicing and indexing of str" "str:python-codepoints, str:char-slice" "Code points, not bytes.")
(PortNative "re \\d, int() of a decimal digit" "py.nd-value over str:unicode-category" "Unicode Nd, CPython 3.12 tables.")
(PortNative "bytes.decode('utf-8', errors='replace') of a file" "fs:read-text-result PATH 0 \"replace\"" "One U+FFFD per maximal invalid subpart, as CPython.")
(PortNative "bytes.decode('utf-8') strict" "str:utf8-new strict, str:utf8-feed" "Bind the decoder before feeding: Atom-typed argument.")
(PortNative "str.encode('utf-8', errors='ignore')" "str:utf8-new ignore, str:utf8-feed" "Drops lone surrogates as CPython drops them.")
(PortNative "text-mode file reads (newline=None)" "py.universal-newlines" "CRLF and CR read as LF; only LF ends a line.")
(PortNative "os.path.join, normpath, dirname, abspath" "py.posix-join, py.normpath, py.dirname, py.abspath" "posixpath semantics, two leading slashes kept.")
(PortNative "str(pathlib.PurePosixPath(p)), Path / name" "py.pathlib-str, py.pathlib-join" "")
(PortNative "os.path.realpath(p, strict=...)" "fs:resolve-path PATH non-strict|strict" "Path.resolve(strict=...), which is os.path.realpath in Python 3.12; a symbolic-link cycle answers (fs:failed ... fs:loop).")
(PortNative "os.getcwd()" "system:cwd" "")
(PortNative "os.environ.get" "system:getenv-or-default" "")

; ---------------------------------------------------------------- files by name
(PortNative "os.makedirs(p, mode, exist_ok)" "py.os-makedirs over fs:make-directory" "os.makedirs's own order: missing parents first, a parent's FileExistsError ignored; a refusal names the directory whose mkdir failed.")
(PortNative "Path.mkdir(parents=True, exist_ok=True)" "fs:make-directories" "Python 3.12's Path.mkdir: unlike os.makedirs, a refusal names the deepest path.")
(PortNative "os.mkdir(p, mode)" "py.os-mkdir over fs:make-directory" "Raw mkdir(2): errno kept; a NUL path is 'mkdir: embedded null character in path'.")
(PortNative "open(p).read() whole" "fs:read-text-result" "Structured result: missing, directory, denied, error.")
(PortNative "Path.exists()" "fs:exists" "Follows a final link.  A NUL path answers (Error ... expected filename) where Python answers False.")
(PortNative "os.path.exists, os.path.lexists, os.path.isdir" "py.os-path-exists, py.os-path-lexists, py.os-path-isdir over fs:stat-at" "False for any failed stat and for a NUL path, as genericpath catches OSError and ValueError.")
(PortNative "open(p, 'wb' | 'ab')" "fs:open-write PATH (\"create\" \"truncate\" | \"append\") 438" "O_CREAT with mode 0o666 under the umask; follows a final link.")
(PortNative "open(p, 'rb')" "fs:open-read PATH file" "Refuses a directory with EISDIR, as io.FileIO does after opening it.")
(PortNative "os.replace(a, b)" "fs:rename" "Same filesystem only; atomic visibility.")
(PortNative "os.remove(p)" "py.os-remove over fs:remove" "unlink(2); a NUL path is 'remove: embedded null character in path'.")
(PortNative "OSError subclass of an errno" "py.errno-class over system:errno-value" "Keyed by errno name as CPython maps them (PEP 3151), so the numbers are the platform's.")

; ---------------------------------------------------------------- files by descriptor
(PortNative "os.open(name, O_RDONLY|O_DIRECTORY|O_NOFOLLOW, dir_fd=d)" "fs:open-directory-at OWNER NAME (\"no-follow\")" "OWNER is cwd or a directory owner.")
(PortNative "os.mkdir(name, dir_fd=d)" "fs:make-directory-at OWNER NAME MODE" "Raw mkdirat(2); FileExistsError is EEXIST.")
(PortNative "os.open(name, flags, mode, dir_fd=d)" "fs:open-at OWNER NAME read|write|read-write FLAGS MODE" "FLAGS: append, create, truncate, exclusive, no-follow, non-block.")
(PortNative "os.fstat(fd)" "fs:fd-stat" "(fs:stat-observed KIND MODE SIZE (fs:identity DEV INO) NLINK UID GID).")
(PortNative "os.stat(name, dir_fd=d, follow_symlinks=False)" "fs:stat-at OWNER NAME no-follow" "")
(PortNative "os.path.samestat(a, b)" "equal (fs:identity DEV INO)" "")
(PortNative "os.replace(a, b, src_dir_fd=d, dst_dir_fd=d)" "fs:rename-at" "renameat(2).")
(PortNative "os.unlink(name, dir_fd=d)" "fs:remove-at" "unlinkat(2).")
(PortNative "fcntl.flock(fd, LOCK_EX | LOCK_SH)" "fs:lock OWNER exclusive|shared" "Waits for a conflicting holder; closing releases.")
(PortNative "os.fsync(fd)" "fs:sync" "")
(PortNative "os.fchmod(fd, mode)" "fs:set-mode" "Given a path it is os.chmod and follows links.")
(PortNative "os.fchown(fd, uid, gid)" "fs:set-owner" "-1 leaves a field unchanged.")
(PortNative "os.getxattr, os.setxattr, os.removexattr on a descriptor" "fs:fd-getxattr, fs:fd-setxattr, fs:fd-removexattr" "ENOTSUP and ENODATA kept for the ACL copy.")
(PortNative "tempfile.TemporaryFile()" "fs:open-temp-file" "Lifetime to check against CPython.")
(PortNative "stream.seek, tell, truncate, flush" "fs:seek, fs:tell, fs:truncate, fs:flush" "")
(PortNative "stream.read(n), stream.write(b)" "fs:read-chunk, fs:write-all" "read-chunk may answer fewer bytes than asked and (fs:end N) at the end; BufferedReader.read(n) reads until n or the end (fileio.read-up-to).")
(PortNative "fcntl copyfile ACL on macOS (fcopyfile COPYFILE_ACL)" Missing "Linux xattr path is ported; macOS needs fcopyfile.")

; ---------------------------------------------------------------- data
(PortNative "secrets.token_hex(n)" "crypto:random-hex" "")
(PortNative "hashlib.sha256 incremental" "crypto:sha256-new, crypto:sha256-update, crypto:sha256-hexdigest" "")
(PortNative "base64.b64decode(s, validate=True)" "fileio.b64-check, then binary:base64-decode" "The native refuses with one fault, so CPython 3.12's strict checks and messages run first; it accepts non-canonical trailing bits as CPython does.")
(PortNative "bytes of a decoded byte vector" "binary:from-raw-bytes" "A U8 vector to a String of the same bytes; binary:raw-bytes is the reverse.")
(PortNative "time.strftime / datetime formatting" "system:format-time" "")
(PortNative "subprocess.run(argv, timeout=t, stdout=PIPE)" "proc:run ARGV CWD inherit TIMEOUT-MS 0" "Output read as UTF-8 with U+FFFD; Python would raise on invalid text.")
(PortNative "logging (getLogger, basicConfig, fileConfig)" "logging.metta" "The subset the helpers use.")
