; Port of upstream Omega's src/fileio.py (88c84bee21): the functions that work
; by path (make_dirs, validate_file_or_folder_name, write_file, append_file,
; write_file_b64, delete_file), the readback that verifies their writes, and
; the research workflow's files, walked by descriptor below the memory root.
; A raised exception is a py.raise value; every function here catches what
; upstream catches and answers its result string or boolean.
!(import! &self (library str))
!(import! &self (library fs))
!(import! &self (library crypto))
!(import! &self (library binary))
!(import! &self py.metta)
!(import! &self logging.metta)

; logger = get_logger(__name__): PeTTa imports ./src/fileio.py as "fileio".
(= (fileio.logger-name) "fileio")
(= (fileio.info $message) (let $_ (logging.emit (fileio.logger-name) 20 $message) None))
(= (fileio.error $message) (let $_ (logging.emit (fileio.logger-name) 40 $message) None))

(= (fileio.SNIPPET_BYTES) 80)
(= (fileio.HASH_MAX_BYTES) 2000000)

(= (fileio.cat $parts) (str:join "" $parts))

; ---------------------------------------------------------------- make_dirs
; os.makedirs(path, exist_ok=True); OSError and ValueError are logged and
; answer False.
(= (fileio.make_dirs $path0)
   (let* (($path (py.str $path0)) ($made (py.os-makedirs $path 511 True)))
     (if (py.raised? $made)
         (let $_ (fileio.error (fileio.cat ("[FILE_IO] mkdir failed path=" $path " err=" (py.exc-text $made))))
           False)
         (let $_ (fileio.info (fileio.cat ("[FILE_IO] mkdir ok path=" $path))) True))))

; ---------------------------------------------------------------- names
; re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}", name) and no "..": one
; ASCII path segment of at most 128 characters.
(= (fileio.validate_file_or_folder_name $name)
   (let* (($text (py.str $name)) ($cps (str:python-codepoints $text)))
     (if (== $cps ()) False
       (if (> (size-atom $cps) 128) False
         (if (py.contains $text "..") False
           (fileio.name-codepoints $cps True))))))
(= (fileio.alnum? $c)
   (if (< $c 48) False
     (if (<= $c 57) True
       (if (< $c 65) False
         (if (<= $c 90) True
           (if (< $c 97) False (<= $c 122)))))))
(= (fileio.name-char? $c)
   (if (fileio.alnum? $c) True (if (== $c 95) True (if (== $c 46) True (== $c 45)))))
(= (fileio.name-codepoints $cps $first)
   (if (== $cps ()) True
     (let $c (car-atom $cps)
       (if (if $first (fileio.alnum? $c) (fileio.name-char? $c))
           (fileio.name-codepoints (cdr-atom $cps) False)
           False))))

; ---------------------------------------------------------------- reading back
; BufferedReader.read(n): up to n bytes, fewer only at the end of the file.
(= (fileio.read-up-to $owner $n) (fileio.read-up-to-onto $owner $n ""))
(= (fileio.read-up-to-onto $owner $n $acc)
   (if (<= $n 0) $acc
     (let $chunk (fs:read-chunk $owner $n)
       (if (py.fs-failed? $chunk) (py.oserror-unnamed $chunk)
         (if (== (car-atom $chunk) fs:chunk)
             (let (fs:chunk $bytes $offset) $chunk
               (if (== $bytes "") $acc
                 (fileio.read-up-to-onto $owner (- $n (str:byte-length $bytes)) (str:concat $acc $bytes))))
             $acc)))))

(= (fileio.stat-size (fs:stat-observed $kind $mode $size $identity $nlink $uid $gid)) $size)

; The last SNIPPET_BYTES bytes: stream.seek(-80, SEEK_END) and read(80).
(= (fileio.read-tail $owner)
   (let $sought (fs:seek $owner (- 0 (fileio.SNIPPET_BYTES)) end)
     (if (py.fs-failed? $sought) (py.oserror-unnamed $sought)
       (fileio.read-up-to $owner (fileio.SNIPPET_BYTES)))))

; hashlib.sha256(stream.read()) after stream.seek(0): the first 16 hex digits.
(= (fileio.digest-from-start $owner)
   (let $sought (fs:seek $owner 0 set)
     (if (py.fs-failed? $sought) (py.oserror-unnamed $sought)
       (let* (($sha (crypto:sha256-new)) ($fed (fileio.hash-rest $owner $sha)))
         (if (py.raised? $fed) $fed (str:char-slice (crypto:sha256-hexdigest $sha) 0 16))))))
(= (fileio.hash-rest $owner $sha)
   (let $chunk (fs:read-chunk $owner 65536)
     (if (py.fs-failed? $chunk) (py.oserror-unnamed $chunk)
       (if (== (car-atom $chunk) fs:chunk)
           (let (fs:chunk $bytes $offset) $chunk
             (let $_ (crypto:sha256-update $sha $bytes) (fileio.hash-rest $owner $sha)))
           done))))

; _readback(stream): (Readback size digest head tail) of a reader at its
; start, or the raised error.  The tail is read only past twice the snippet
; length and the digest only up to HASH_MAX_BYTES.
(= (fileio._readback $owner)
   (let $stat (fs:fd-stat $owner)
     (if (py.fs-failed? $stat) (py.oserror-unnamed $stat)
       (let* (($size (fileio.stat-size $stat))
              ($head (fileio.read-up-to $owner (fileio.SNIPPET_BYTES))))
         (if (py.raised? $head) $head
           (let $tail (if (> $size (* 2 (fileio.SNIPPET_BYTES))) (fileio.read-tail $owner) "")
             (if (py.raised? $tail) $tail
               (let $digest (if (<= $size (fileio.HASH_MAX_BYTES)) (fileio.digest-from-start $owner) "skipped(large)")
                 (if (py.raised? $digest) $digest (Readback $size $digest $head $tail))))))))))

; bytes.decode("utf-8", errors="replace"), backslashes escaped first so a
; literal \n in the content stays distinguishable from a newline.
(= (fileio._snippet $raw)
   (let* (($decoder (str:utf8-new replace))
          ($decoded (str:utf8-feed $decoder $raw True)))
     (let (Utf8DecodedV1 $text $state) $decoded
       (let* (($slashes (str:join "\\\\" (str:split "\\" $text)))
              ($returns (str:join "\\r" (str:split "\r" $slashes))))
         (str:join "\\n" (str:split "\n" $returns))))))

(= (fileio._verified_result $word $path (Readback $size $digest $head $tail))
   (let* (($bytes (str:number->string $size))
          ($_ (fileio.info (fileio.cat ("[FILE_IO] " (str:lower $word) " ok file=" $path " bytes=" $bytes " sha256=" $digest)))))
     (fileio.cat ($word "-VERIFIED file=" $path " bytes=" $bytes " sha256=" $digest
                  " head='" (fileio._snippet $head) "' tail='" (fileio._snippet $tail) "'"))))

; The newline that starts a new line at the end of path: none when the file
; is empty, already ends with one, or cannot be stat'ed, opened or read (the
; OSError is caught).  The last byte is read raw, so a multi-byte character
; at the end is not decoded from its middle.
(= (fileio._line_separator $path)
   (let $stat (fs:stat-at cwd $path follow)
     (if (py.fs-failed? $stat) ""
       (if (== (fileio.stat-size $stat) 0) ""
         (let $reader (fs:open-read $path file)
           (if (py.fs-failed? $reader) ""
             (let* (($last (fileio.last-byte $reader)) ($_ (fs:close $reader)))
               (if (py.raised? $last) "" (if (== $last "\n") "" "\n")))))))))
(= (fileio.last-byte $reader)
   (let $sought (fs:seek $reader -1 end)
     (if (py.fs-failed? $sought) (py.oserror-unnamed $sought) (fileio.read-up-to $reader 1))))

; ---------------------------------------------------------------- writing
; _write: open(path, "ab" or "wb"), write, close, then open(path, "rb") and
; verify; any exception becomes WORD-FAILED with str() of it.
(= (fileio._write $path0 $data0 $append)
   (let* (($path (py.str $path0))
          ($word (if $append "APPEND" "WRITE"))
          ($data (if $append (fileio.cat ((fileio._line_separator $path) $data0 "\n")) $data0))
          ($outcome (fileio.write-then-read $path $data $append)))
     (if (py.raised? $outcome)
         (fileio.write-failed $word $path (py.exc-text $outcome))
         (fileio._verified_result $word $path $outcome))))
(= (fileio.write-then-read $path $data $append)
   (if (py.nul-path? $path) (py.embedded-null)
     (let $writer (fs:open-write $path (if $append ("create" "append") ("create" "truncate")) 438)
       (if (py.fs-failed? $writer) (py.oserror $writer $path)
         (let* (($written (fs:write-all $writer $data))
                ($closed (fs:close $writer)))
           (if (py.fs-failed? $written) (py.oserror-unnamed $written)
             (if (py.fs-failed? $closed) (py.oserror-unnamed $closed)
               (let $reader (fs:open-read $path file)
                 (if (py.fs-failed? $reader) (py.oserror $reader $path)
                   (let* (($readback (fileio._readback $reader)) ($_ (fs:close $reader)))
                     $readback))))))))))
(= (fileio.write-failed $word $path $reason)
   (let $_ (fileio.error (fileio.cat ("[FILE_IO] " (str:lower $word) " failed file=" $path " err=" $reason)))
     (fileio.cat ($word "-FAILED file=" $path ": " $reason))))

; str(content).encode("utf-8"): the port's texts are UTF-8 already.
(= (fileio.write_file $path $content) (fileio._write $path (py.str $content) False))

(= (fileio.append_file $path0 $content)
   (let $path (py.str $path0)
     (if (py.os-path-exists $path)
         (fileio._write $path (py.str $content) True)
         (let $_ (fileio.error (fileio.cat ("[FILE_IO] append failed file=" $path " err=file does not exist")))
           (fileio.cat ("APPEND-FAILED file=" $path ": file does not exist"))))))

; base64.b64decode(re.sub(r"\s+", "", str(content_b64)), validate=True): \s
; is str.isspace(), so MIME-wrapped base64 decodes; any refusal answers
; WRITE-FAILED with the decoder's message.  The path is formatted, not str()'d.
(= (fileio.write_file_b64 $path $content_b64)
   (let* (($kept (filter-atom (str:python-codepoints (py.str $content_b64)) $c (not (py.isspace-cp $c))))
          ($check (fileio.b64-check $kept)))
     (if (== $check ok)
         (let* (($compact (str:from-python-codepoints $kept))
                ($tensor (binary:base64-decode $compact))
                ($bytes (binary:from-raw-bytes $tensor)))
           (fileio._write $path $bytes False))
         (let $_ (fileio.error (fileio.cat ("[FILE_IO] write failed file=" (py.str $path) " err=invalid base64")))
           (fileio.cat ("WRITE-FAILED file=" (py.str $path) ": invalid base64 (" $check ")"))))))

; A str must be ASCII, then CPython 3.12's binascii.a2b_base64 in strict mode,
; whose refusals are checked in its order: ok or the refusal's message.
(= (fileio.b64-check $cps)
   (if (fileio.any-non-ascii $cps) "string argument should contain only ASCII characters"
     (if (== $cps ()) ok
       (if (== (car-atom $cps) 61) "Leading padding not allowed"
         (fileio.b64-scan $cps 0 0 False 0)))))
(= (fileio.any-non-ascii $cps)
   (if (== $cps ()) False (if (> (car-atom $cps) 127) True (fileio.any-non-ascii (cdr-atom $cps)))))
(= (fileio.b64-alphabet? $c)
   (if (fileio.alnum? $c) True (if (== $c 43) True (== $c 47))))
; quad: data characters in the current group; pads: padding counted since
; the last data character (only once two data characters lead the group);
; padded: padding has started; data: data characters so far.
(= (fileio.b64-scan $cps $quad $pads $padded $data)
   (if (== $cps ())
       (if (== $quad 0) ok
         (if (== $quad 1)
             (fileio.cat ("Invalid base64-encoded string: number of data characters ("
                          (str:number->string $data) ") cannot be 1 more than a multiple of 4"))
             "Incorrect padding"))
       (let* (($c (car-atom $cps)) ($rest (cdr-atom $cps)))
         (if (== $c 61)
             (if (== $quad 0) "Excess padding not allowed"
               (if (< $quad 2) (fileio.b64-scan $rest $quad $pads True $data)
                 (if (>= (+ $quad (+ $pads 1)) 4)
                     (if (== $rest ()) ok "Excess data after padding")
                     (fileio.b64-scan $rest $quad (+ $pads 1) True $data))))
             (if (not (fileio.b64-alphabet? $c)) "Only base64 data is allowed"
               (if $padded "Discontinuous padding not allowed"
                 (fileio.b64-scan $rest (% (+ $quad 1) 4) 0 False (+ $data 1))))))))

; ---------------------------------------------------------------- deleting
(= (fileio.delete_file $path0)
   (let $path (py.str $path0)
     (if (not (py.os-path-lexists $path))
         (fileio.delete-failed $path "file does not exist")
         (if (py.os-path-isdir $path)
             (fileio.delete-failed $path "path is a directory")
             (let $removed (py.os-remove $path)
               (if (py.raised? $removed)
                   (fileio.delete-failed $path (py.exc-text $removed))
                   ; a race may recreate it between remove() and this check
                   (if (py.os-path-exists $path)
                       (let $_ (fileio.error (fileio.cat ("[FILE_IO] delete verification failed file=" $path " still exists after remove")))
                         (fileio.cat ("DELETE-FAILED file=" $path ": file still exists after removal")))
                       (let $_ (fileio.info (fileio.cat ("[FILE_IO] delete ok file=" $path)))
                         (fileio.cat ("DELETE-VERIFIED file=" $path))))))))))
(= (fileio.delete-failed $path $reason)
   (let $_ (fileio.error (fileio.cat ("[FILE_IO] delete failed file=" $path " err=" $reason)))
     (fileio.cat ("DELETE-FAILED file=" $path ": " $reason))))

; ================================================================ research files
; The research workflow's files lie below the workflow directory, which lies
; below the memory directory.  Directories are walked from a descriptor of the
; canonical memory root without following a symbolic link (O_NOFOLLOW), and
; every name the agent supplies is checked against its canonical parent first.
; Each step answers (Ok value owners) or (Failed error owners); owners are the
; descriptors opened so far, closed on every path as upstream's ExitStack
; closes them.
(= (fileio.ok? $result) (== (car-atom $result) Ok))
(= (fileio.result-owners $result) (car-atom (cdr-atom (cdr-atom $result))))
(= (fileio.close-all $owners)
   (if (== $owners ()) () (let $_ (fs:close (car-atom $owners)) (fileio.close-all (cdr-atom $owners)))))

(= (fileio.stat-kind (fs:stat-observed $kind $mode $size $identity $nlink $uid $gid)) $kind)
(= (fileio.stat-mode (fs:stat-observed $kind $mode $size $identity $nlink $uid $gid)) $mode)
(= (fileio.stat-identity (fs:stat-observed $kind $mode $size $identity $nlink $uid $gid)) $identity)
(= (fileio.stat-nlink (fs:stat-observed $kind $mode $size $identity $nlink $uid $gid)) $nlink)
(= (fileio.stat-uid (fs:stat-observed $kind $mode $size $identity $nlink $uid $gid)) $uid)
(= (fileio.stat-gid (fs:stat-observed $kind $mode $size $identity $nlink $uid $gid)) $gid)

; safe_subpath(base_dir, folder, *children): each validated name is joined to
; its canonical parent and canonicalized again, and must stay strictly below
; that parent.  Missing names are allowed.  "" for anything refused.
(= (fileio.safe_subpath $base_dir0 $segments)
   (let $base_dir (py.str $base_dir0)
     (if (== $base_dir "") ""
       (let $parent (py.os-path-realpath $base_dir False)
         (if (py.raised? $parent) "" (fileio.safe-segments $parent $segments))))))
(= (fileio.safe-segments $parent $segments)
   (if (== $segments ()) $parent
     (let $segment (py.str (car-atom $segments))
       (if (not (fileio.validate_file_or_folder_name $segment)) ""
         (let $target (py.os-path-realpath (py.posix-join $parent $segment) False)
           (if (py.raised? $target) ""
             (if (fileio.strictly-below? $target $parent)
                 (fileio.safe-segments $target (cdr-atom $segments))
                 "")))))))
(= (fileio.strictly-below? $target $parent)
   (if (== $target $parent) False (str:starts-with $target (str:concat (py.rstrip-slashes $parent) "/"))))

; _relative_target(base, *segments): (target parts), the parts below base, or
; the ValueError.
(= (fileio._relative_target $base $segments)
   (let $target (fileio.safe_subpath $base $segments)
     (if (== $target "") (py.raise "ValueError" "unsafe path")
       (let $parts (py.pathlib-relative-parts (py.pathlib-str $target) (py.pathlib-str (py.str $base)))
         (if (py.raised? $parts) $parts
           (if (== $parts ()) (py.raise "ValueError" "empty path") ($target $parts)))))))

; _open_dirs: each part opened below the last with O_RDONLY | O_DIRECTORY |
; O_NOFOLLOW, made first when create (FileExistsError passes).
(= (fileio._open_dirs $owners $parent $parts $create)
   (if (== $parts ()) (Ok $parent $owners)
     (let* (($part (car-atom $parts))
            ($made (if $create (fileio.mkdir-existing-ok $parent $part) ())))
       (if (py.raised? $made) (Failed $made $owners)
         (let $opened (py.os-open-directory $parent $part)
           (if (py.raised? $opened) (Failed $opened $owners)
             (fileio._open_dirs (cons-atom $opened $owners) $opened (cdr-atom $parts) $create)))))))
(= (fileio.mkdir-existing-ok $parent $part)
   (let $made (py.os-mkdir-at $parent $part 511)
     (if (py.raised? $made) (if (== (py.exc-class $made) "FileExistsError") () $made) ())))

; _workflow_directory: (Ok (path fd) owners) for the workflow directory, its
; path spelled from the canonical memory root.  Both directories are taken
; absolute; the workflow must lie strictly below the memory directory.
(= (fileio._workflow_directory $memory_dir0 $workflow_dir0 $create)
   (let* (($memory_dir (py.str $memory_dir0)) ($workflow_dir (py.str $workflow_dir0)))
     (if (or (== $memory_dir "") (== $workflow_dir ""))
         (Failed (py.raise "ValueError" "empty memory or workflow directory") ())
         (let* (($memory_path (py.pathlib-str (py.abspath $memory_dir)))
                ($workflow_path (py.pathlib-str (py.abspath $workflow_dir)))
                ($real (py.os-path-realpath $memory_path True)))
           (if (py.raised? $real) (Failed $real ())
             (let* (($base (py.pathlib-str $real))
                    ($parts (fileio.workflow-parts $memory_path $workflow_path $base)))
               (if (py.raised? $parts) (Failed $parts ())
                 (if (== $parts ())
                     (Failed (py.raise "ValueError" "workflow directory must be below the memory directory") ())
                     (fileio.open-workflow $base $parts $create)))))))))
; Paths can share a spelling such as /var even when the trusted root itself is
; an alias: when the workflow is not spelled below the memory directory, only
; the ancestors the two share are resolved.
(= (fileio.workflow-parts $memory_path $workflow_path $base)
   (if (py.pathlib-is-relative-to $workflow_path $memory_path)
       (py.pathlib-relative-parts $workflow_path $memory_path)
       (let* (($shared (py.pathlib-str (py.posix-commonpath $memory_path $workflow_path)))
              ($shared-real (py.os-path-realpath $shared True)))
         (if (py.raised? $shared-real) $shared-real
           (let $below (py.pathlib-relative-parts $workflow_path $shared)
             (if (py.raised? $below) $below
               (py.pathlib-relative-parts (py.pathlib-join-names (py.pathlib-str $shared-real) $below) $base)))))))
(= (fileio.open-workflow $base $parts $create)
   (let $base-fd (py.os-open-directory cwd $base)
     (if (py.raised? $base-fd) (Failed $base-fd ())
       (let $opened (fileio._open_dirs ($base-fd) $base-fd $parts $create)
         (if (fileio.ok? $opened)
             (let (Ok $fd $owners) $opened (Ok ((py.posix-join-names $base $parts) $fd) $owners))
             $opened)))))

; prepare_workflow_directory: makes the workflow directory and every missing
; directory above it below the memory root; a refusal is logged and False.
(= (fileio.prepare_workflow_directory $memory_dir $workflow_dir)
   (let* (($opened (fileio._workflow_directory $memory_dir $workflow_dir True))
          ($_ (fileio.close-all (fileio.result-owners $opened))))
     (if (fileio.ok? $opened) True
       (let (Failed $error $owners) $opened
         (let $_ (fileio.error (fileio.cat ("[FILE_IO] workflow directory unavailable path=" (py.str $workflow_dir) " err=" (py.exc-text $error))))
           False)))))

; research_directory: the canonical path of research/ below the workflow
; directory when it opens as a directory, else "".
(= (fileio.research_directory $memory_dir $workflow_dir)
   (let $opened (fileio._workflow_directory $memory_dir $workflow_dir False)
     (if (fileio.ok? $opened)
         (let (Ok ($base $fd) $owners) $opened
           (let* (($found (fileio.research-below $base $fd $owners))
                  ($_ (fileio.close-all (fileio.result-owners $found))))
             (if (fileio.ok? $found) (let (Ok $path $all) $found $path) "")))
         (let $_ (fileio.close-all (fileio.result-owners $opened)) ""))))
(= (fileio.research-below $base $fd $owners)
   (let $target (fileio._relative_target $base ("research"))
     (if (py.raised? $target) (Failed $target $owners)
       (let ($path $parts) $target
         (let $opened (fileio._open_dirs $owners $fd $parts False)
           (if (fileio.ok? $opened)
               (let (Ok $last $all) $opened (Ok $path $all))
               $opened))))))

; _research_project: (Ok (path fd) owners) for research/<project>, made when
; create.
(= (fileio._research_project $memory_dir $workflow_dir $project $create)
   (let $opened (fileio._workflow_directory $memory_dir $workflow_dir False)
     (if (fileio.ok? $opened)
         (let (Ok ($base $fd) $owners) $opened
           (let $target (fileio._relative_target $base ("research" $project))
             (if (py.raised? $target) (Failed $target $owners)
               (let ($path $parts) $target
                 (let $inner (fileio._open_dirs $owners $fd $parts $create)
                   (if (fileio.ok? $inner)
                       (let (Ok $project-fd $all) $inner (Ok ($path $project-fd) $all))
                       $inner))))))
         $opened)))

; _research_target: (Ok (path parent-fd name) owners) for a filename of
; /-separated names below the project; only its directories are opened.
(= (fileio._research_target $project-path $project-fd $filename $owners)
   (let $target (fileio._relative_target $project-path (str:split "/" (py.str $filename)))
     (if (py.raised? $target) (Failed $target $owners)
       (let ($path $parts) $target
         (let $inner (fileio._open_dirs $owners $project-fd (py.drop-last $parts) False)
           (if (fileio.ok? $inner)
               (let (Ok $parent-fd $all) $inner (Ok ($path $parent-fd (car-atom (py.reverse $parts))) $all))
               $inner))))))

; _regular_file: name below parent opened with O_NOFOLLOW | O_NONBLOCK and
; the access given; anything but a regular file is a ValueError.
(= (fileio._regular_file $parent $name $access)
   (if (py.nul-path? $name) (py.os-embedded-null "open")
     (let $opened (fs:open-at $parent $name $access ("no-follow" "non-block") 0)
       (if (py.fs-failed? $opened) (py.oserror $opened $name)
         (let $stat (fs:fd-stat $opened)
           (if (py.fs-failed? $stat) (let $_ (fs:close $opened) (py.oserror-unnamed $stat))
             (if (== (fileio.stat-kind $stat) regular) $opened
               (let $_ (fs:close $opened) (py.raise "ValueError" "expected a regular file")))))))))

; _copy_access_acl(source, target): macOS copies with fcopyfile(COPYFILE_ACL);
; elsewhere each ACL attribute is copied, one the filesystem does not support
; skipped, and one the source lacks removed from the target, which may have
; inherited it from its directory.
(= (fileio._copy_access_acl $source $target)
   (if (== (system:platform) "darwin")
       (let $copied (fs:fd-copy-acl $source $target)
         (if (py.fs-failed? $copied) (py.oserror-unnamed $copied) ()))
       (fileio.copy-acls $source $target ("system.posix_acl_access" "system.nfs4_acl"))))
(= (fileio.copy-acls $source $target $names)
   (if (== $names ()) ()
     (let $copied (fileio.copy-acl $source $target (car-atom $names))
       (if (py.raised? $copied) $copied (fileio.copy-acls $source $target (cdr-atom $names))))))
(= (fileio.copy-acl $source $target $name)
   (let $value (fs:fd-getxattr $source $name)
     (if (py.fs-failed? $value)
         (if (== (py.failed-errno $value) (system:errno-value "ENOTSUP")) ()
           (if (!= (py.failed-errno $value) (system:errno-value "ENODATA")) (py.oserror-fd $value $source)
             (let $removed (fs:fd-removexattr $target $name)
               (if (py.fs-failed? $removed)
                   (if (== (py.failed-errno $removed) (system:errno-value "ENODATA")) () (py.oserror-fd $removed $target))
                   ()))))
         (let (fs:xattr-value $acl) $value
           (let $set (fs:fd-setxattr $target $name $acl)
             (if (py.fs-failed? $set) (py.oserror-fd $set $target) ()))))))

; _replace_research_file: the data goes to a fresh .research-<hex>.tmp beside
; name (O_EXCL; mode 0o600 when replacing, else 0o666), which takes the
; replaced file's owner, mode bits and access ACL, is synced and read back,
; then renamed over name.  Once the temporary file exists, any failure
; unlinks it again.
(= (fileio._replace_research_file $parent $name $data $existing)
   (let* (($temporary (fileio.cat (".research-" (crypto:random-hex 16) ".tmp")))
          ($fd (fs:open-at $parent $temporary read-write ("create" "exclusive") (if (== $existing None) 438 384))))
     (if (py.fs-failed? $fd) (py.oserror $fd $temporary)
       (let* (($staged (fileio.stage-temporary $fd $data $existing))
              ($_ (fs:close $fd)))
         (if (py.raised? $staged) (fileio.unlink-temporary $parent $temporary $staged)
           (let $replaced (fs:rename-at $parent $temporary $parent $name)
             (if (py.fs-failed? $replaced)
                 (fileio.unlink-temporary $parent $temporary (py.oserror2 $replaced $temporary $name))
                 $staged)))))))
(= (fileio.stage-temporary $fd $data $existing)
   (let $written (fs:write-all $fd $data)
     (if (py.fs-failed? $written) (py.oserror-unnamed $written)
       (let $adopted (if (== $existing None) () (fileio.adopt-metadata $fd $existing))
         (if (py.raised? $adopted) $adopted
           (let $synced (fs:sync $fd)
             (if (py.fs-failed? $synced) (py.oserror-unnamed $synced)
               (let $sought (fs:seek $fd 0 set)
                 (if (py.fs-failed? $sought) (py.oserror-unnamed $sought) (fileio._readback $fd))))))))))
; The staged file takes the replaced file's owner when it differs, its mode
; bits (st_mode & 0o777) and its access ACL.
(= (fileio.adopt-metadata $fd $existing)
   (let* (($metadata (fs:fd-stat $existing)) ($staged (fs:fd-stat $fd)))
     (if (py.fs-failed? $metadata) (py.oserror-unnamed $metadata)
       (if (py.fs-failed? $staged) (py.oserror-unnamed $staged)
         (let $owned (if (and (== (fileio.stat-uid $staged) (fileio.stat-uid $metadata))
                              (== (fileio.stat-gid $staged) (fileio.stat-gid $metadata)))
                         ()
                         (fileio.fchown $fd (fileio.stat-uid $metadata) (fileio.stat-gid $metadata)))
           (if (py.raised? $owned) $owned
             (let $moded (fs:set-mode $fd (% (fileio.stat-mode $metadata) 512))
               (if (py.fs-failed? $moded) (py.oserror-unnamed $moded)
                 (fileio._copy_access_acl $existing $fd)))))))))
(= (fileio.fchown $fd $uid $gid)
   (let $owned (fs:set-owner $fd $uid $gid) (if (py.fs-failed? $owned) (py.oserror-unnamed $owned) ())))
; with suppress(FileNotFoundError): os.unlink(temporary, dir_fd=parent); raise
(= (fileio.unlink-temporary $parent $temporary $error)
   (let $removed (fs:remove-at $parent $temporary)
     (if (py.fs-failed? $removed)
         (let $unlinked (py.oserror $removed $temporary)
           (if (== (py.exc-class $unlinked) "FileNotFoundError") $error $unlinked))
         $error)))

; shutil.copyfileobj(source, target) from source's position.
(= (fileio.copy-stream $source $target)
   (let $chunk (fs:read-chunk $source 65536)
     (if (py.fs-failed? $chunk) (py.oserror-unnamed $chunk)
       (if (== (car-atom $chunk) fs:chunk)
           (let (fs:chunk $bytes $offset) $chunk
             (let $written (fs:write-all $target $bytes)
               (if (py.fs-failed? $written) (py.oserror-unnamed $written) (fileio.copy-stream $source $target))))
           ()))))
; _overwrite_open_file(fd, source): from the start, then truncated where the
; copy ended.  The source is the new data, or the backup from its start.
(= (fileio._overwrite_open_file $fd $source)
   (let $sought (fs:seek $fd 0 set)
     (if (py.fs-failed? $sought) (py.oserror-unnamed $sought)
       (let $copied (if (== (get-type $source) String)
                        (let $written (fs:write-all $fd $source) (if (py.fs-failed? $written) (py.oserror-unnamed $written) ()))
                        (fileio.copy-stream $source $fd))
         (if (py.raised? $copied) $copied
           (let $cut (fs:truncate $fd current)
             (if (py.fs-failed? $cut) (py.oserror-unnamed $cut) ())))))))

; _update_existing_research_file: when the file cannot be replaced, it is
; rewritten in place, keeping its inode and with it its permissions, but only
; while it is the one file of that name with a single link.  A backup taken
; first is written back if the update fails.
(= (fileio._update_existing_research_file $existing $parent $name $data)
   (let* (($metadata (fs:fd-stat $existing))
          ($current (fs:stat-at $parent $name no-follow)))
     (if (py.fs-failed? $metadata) (py.oserror-unnamed $metadata)
       (if (py.fs-failed? $current) (py.oserror $current $name)
         (if (if (!= (fileio.stat-nlink $metadata) 1) True
               (!= (fileio.stat-identity $metadata) (fileio.stat-identity $current)))
             (py.oserror-named "EBUSY" "Cannot update a replaced or multiply linked research file")
             (let $backup (fs:open-temp-file default -1)
               (if (py.fs-failed? $backup) (py.oserror-unnamed $backup)
                 (let* (($answer (fileio.update-with-backup $existing $name $data $backup))
                        ($_ (fs:close $backup)))
                   $answer))))))))
(= (fileio.update-with-backup $existing $name $data $backup)
   (let $sought (fs:seek $existing 0 set)
     (if (py.fs-failed? $sought) (py.oserror-unnamed $sought)
       (let $saved (fileio.copy-stream $existing $backup)
         (if (py.raised? $saved) $saved
           (let $updated (fileio.overwrite-and-read $existing $data)
             (if (py.raised? $updated)
                 (let $_ (fileio.restore-from $existing $backup $name) $updated)
                 $updated)))))))
(= (fileio.overwrite-and-read $existing $data)
   (let $overwritten (fileio._overwrite_open_file $existing $data)
     (if (py.raised? $overwritten) $overwritten
       (let $synced (fs:sync $existing)
         (if (py.fs-failed? $synced) (py.oserror-unnamed $synced)
           (let $sought (fs:seek $existing 0 set)
             (if (py.fs-failed? $sought) (py.oserror-unnamed $sought) (fileio._readback $existing))))))))
; logger.exception also logs the traceback, which has no counterpart here.
(= (fileio.restore-from $existing $backup $name)
   (let $sought (fs:seek $backup 0 set)
     (let $restored (if (py.fs-failed? $sought) (py.oserror-unnamed $sought)
                      (let $overwritten (fileio._overwrite_open_file $existing $backup)
                        (if (py.raised? $overwritten) $overwritten
                          (let $synced (fs:sync $existing) (if (py.fs-failed? $synced) (py.oserror-unnamed $synced) ())))))
       (if (py.raised? $restored)
           (fileio.error (fileio.cat ("[FILE_IO] failed to restore research file " (py.str $name))))
           ()))))

; _write_research_file: (Ok verified-result owners) or (Failed error owners).
; An existing regular file is locked exclusively and must still be the file
; of that name; it is replaced, or updated in place when replacing it is not
; permitted.
(= (fileio._write_research_file $project-path $project-fd $filename $content $owners)
   (let* (($data (py.str $content))
          ($target (fileio._research_target $project-path $project-fd $filename $owners)))
     (if (fileio.ok? $target)
         (let (Ok ($path $parent $name) $all) $target
           (let $existing (fileio._regular_file $parent $name read-write)
             (if (py.raised? $existing)
                 (if (== (py.exc-class $existing) "FileNotFoundError")
                     (fileio.write-research-target $path $parent $name $data None $all)
                     (Failed $existing $all))
                 (fileio.write-research-target $path $parent $name $data $existing (cons-atom $existing $all)))))
         $target)))
(= (fileio.write-research-target $path $parent $name $data $existing $owners)
   (let $locked (if (== $existing None) () (fileio.lock-unreplaced $existing $parent $name))
     (if (py.raised? $locked) (Failed $locked $owners)
       (let* (($replaced (fileio._replace_research_file $parent $name $data $existing))
              ($readback (if (py.raised? $replaced)
                             (if (== (py.exc-class $replaced) "PermissionError")
                                 (if (== $existing None) $replaced
                                   (fileio._update_existing_research_file $existing $parent $name $data))
                                 $replaced)
                             $replaced)))
         (if (py.raised? $readback) (Failed $readback $owners)
           (Ok (fileio._verified_result "WRITE" $path $readback) $owners))))))
(= (fileio.lock-unreplaced $existing $parent $name)
   (let $locked (fs:lock $existing exclusive)
     (if (py.fs-failed? $locked) (py.oserror-unnamed $locked)
       (let $current (fs:stat-at $parent $name no-follow)
         (if (py.fs-failed? $current) (py.oserror $current $name)
           (let $mine (fs:fd-stat $existing)
             (if (py.fs-failed? $mine) (py.oserror-unnamed $mine)
               (if (== (fileio.stat-identity $mine) (fileio.stat-identity $current)) ()
                 (py.oserror-named "EBUSY" "Research file was replaced during the write")))))))))

(= (fileio.write_research_file $memory_dir $workflow_dir $project $filename $content)
   (let* (($project-dir (fileio._research_project $memory_dir $workflow_dir $project False))
          ($written (if (fileio.ok? $project-dir)
                        (let (Ok ($path $fd) $owners) $project-dir
                          (fileio._write_research_file $path $fd $filename $content $owners))
                        $project-dir))
          ($_ (fileio.close-all (fileio.result-owners $written))))
     (if (fileio.ok? $written)
         (let (Ok $result $all) $written $result)
         (let (Failed $error $all) $written
           (fileio.cat ("WRITE-FAILED file=" (py.str $project) "/" (py.str $filename) ": " (py.exc-text $error)))))))

; start_research: research/<project> with src, data, runs and figures, and
; the topic written to topic.txt.
(= (fileio.start_research $memory_dir $workflow_dir $project $topic)
   (let* (($project-dir (fileio._research_project $memory_dir $workflow_dir $project True))
          ($started (if (fileio.ok? $project-dir)
                        (let (Ok ($path $fd) $owners) $project-dir (fileio.start-in $path $fd $topic $owners))
                        $project-dir))
          ($_ (fileio.close-all (fileio.result-owners $started))))
     (if (fileio.ok? $started)
         (let (Ok $message $all) $started $message)
         (let (Failed $error $all) $started
           (fileio.cat ("ERROR: could not create research project directories for " (py.str $project) ": " (py.exc-text $error)))))))
(= (fileio.start-in $path $fd $topic $owners)
   (let $made (fileio.make-folders $path $fd ("src" "data" "runs" "figures"))
     (if (py.raised? $made) (Failed $made $owners)
       (let $written (fileio._write_research_file $path $fd "topic.txt" $topic $owners)
         (if (fileio.ok? $written)
             (let (Ok $result $all) $written
               (Ok (fileio.cat ("Created project: " $path "\nFolders: src/ data/ runs/ figures/")) $all))
             (let (Failed $error $all) $written
               (Ok (if (== (py.exc-class $error) "ValueError") "ERROR: unsafe research topic path"
                     (fileio.cat ("WRITE-FAILED file=" $path "/topic.txt: " (py.exc-text $error))))
                   $all)))))))
(= (fileio.make-folders $path $fd $folders)
   (if (== $folders ()) ()
     (let $target (fileio._relative_target $path ((car-atom $folders)))
       (if (py.raised? $target) $target
         (let ($folder-path $parts) $target
           (let* (($opened (fileio._open_dirs () $fd $parts True))
                  ($_ (fileio.close-all (fileio.result-owners $opened))))
             (if (fileio.ok? $opened)
                 (fileio.make-folders $path $fd (cdr-atom $folders))
                 (let (Failed $error $none) $opened $error))))))))

; read_research_instructions: ("ok" text) for a project's file of one valid
; name, read under a shared lock and decoded strictly as UTF-8, else ("error"
; message) by the class of what was raised.
(= (fileio.read_research_instructions $memory_dir $workflow_dir $project $filename)
   (let $outcome (if (fileio.validate_file_or_folder_name $filename)
                     (fileio.read-instructions $memory_dir $workflow_dir $project $filename)
                     (py.raise "ValueError" "invalid filename"))
     (if (py.raised? $outcome)
         ("error" (fileio.instructions-error $outcome (fileio.cat ((py.str $project) "/" (py.str $filename)))))
         ("ok" $outcome))))
(= (fileio.instructions-error $error $where)
   (let $class (py.exc-class $error)
     (if (== $class "FileNotFoundError") (fileio.cat ("ERROR: file not found: " $where))
       (if (== $class "UnicodeDecodeError") (fileio.cat ("ERROR: instructions must be UTF-8: " $where))
         (if (== $class "ValueError") (fileio.cat ("ERROR: path traversal rejected for " $where))
           (fileio.cat ("ERROR: could not read " $where ": " (py.exc-text $error))))))))
(= (fileio.read-instructions $memory_dir $workflow_dir $project $filename)
   (let* (($project-dir (fileio._research_project $memory_dir $workflow_dir $project False))
          ($read (if (fileio.ok? $project-dir)
                     (let (Ok ($path $fd) $owners) $project-dir (fileio.read-target $path $fd $filename $owners))
                     $project-dir))
          ($_ (fileio.close-all (fileio.result-owners $read))))
     (if (fileio.ok? $read) (let (Ok $text $all) $read $text) (let (Failed $error $all) $read $error))))
(= (fileio.read-target $path $fd $filename $owners)
   (let $target (fileio._research_target $path $fd $filename $owners)
     (if (fileio.ok? $target)
         (let (Ok ($file-path $parent $name) $all) $target
           (let $stream (fileio._regular_file $parent $name read)
             (if (py.raised? $stream) (Failed $stream $all)
               (let $locked (fs:lock $stream shared)
                 (if (py.fs-failed? $locked) (Failed (py.oserror-unnamed $locked) (cons-atom $stream $all))
                   (let $text (fileio.read-utf8 $stream)
                     (if (py.raised? $text) (Failed $text (cons-atom $stream $all)) (Ok $text (cons-atom $stream $all)))))))))
         $target)))
; stream.read().decode("utf-8"): the whole file, strictly decoded.
(= (fileio.read-utf8 $stream)
   (let $raw (fileio.read-all $stream ())
     (if (py.raised? $raw) $raw
       (let* (($decoder (str:utf8-new strict)) ($decoded (str:utf8-feed $decoder $raw True)))
         (if (== (car-atom $decoded) Utf8DecodedV1)
             (let (Utf8DecodedV1 $text $state) $decoded $text)
             (py.raise "UnicodeDecodeError" "invalid UTF-8"))))))
(= (fileio.read-all $stream $chunks)
   (let $chunk (fs:read-chunk $stream 65536)
     (if (py.fs-failed? $chunk) (py.oserror-unnamed $chunk)
       (if (== (car-atom $chunk) fs:chunk)
           (let (fs:chunk $bytes $offset) $chunk (fileio.read-all $stream (cons-atom $bytes $chunks)))
           (str:join "" (py.reverse $chunks))))))
