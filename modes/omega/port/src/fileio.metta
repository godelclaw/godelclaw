; Port of upstream Omega's src/fileio.py (88c84bee21): the functions that work
; by path (make_dirs, validate_file_or_folder_name, write_file, append_file,
; write_file_b64, delete_file) and the readback that verifies their writes.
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
