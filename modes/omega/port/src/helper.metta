; Port of upstream Omega's src/helper.py (88c84bee21).
!(import! &self (library str))
!(import! &self (library fs))
!(import! &self (library proc))
!(import! &self py.metta)
!(import! &self omega.metta)
!(import! &self logging.metta)
!(import! &self datetime.metta)

; logger = get_logger(__name__): PeTTa imports ./src/helper.py as the module
; "helper", so that is the logger's name.
(= (helper.logger-name) "helper")

; around_time reads this path, relative to the working directory.
(= (helper.HISTORY) "repos/Omega/memory/history.metta")

; TS_RE = ^\("(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})" with re.search: only at
; the start of the line, \d any Unicode decimal digit.  The group, or None.
(= (helper._ts_group $line)
   (if (not (str:starts-with $line "(\"")) None
     (let* (($head (str:char-slice $line 0 22))
            ($cps (str:python-codepoints $head)))
       (if (helper._ts_shape (cdr-atom (cdr-atom $cps)) (-1 -1 -1 -1 45 -1 -1 45 -1 -1 32 -1 -1 58 -1 -1 58 -1 -1 34))
           (str:char-slice $head 2 21)
           None))))
; -1 in the pattern stands for \d.
(= (helper._ts_shape $cps $pattern)
   (if (== $pattern ()) True
     (if (== $cps ()) False
       (let* (($c (car-atom $cps)) ($p (car-atom $pattern)))
         (if (if (== $p -1) (>= (py.nd-value $c) 0) (== $c $p))
             (helper._ts_shape (cdr-atom $cps) (cdr-atom $pattern))
             False)))))

; extract_timestamp: the line's leading timestamp as (DateTime ...), or None.
; A timestamp strptime refuses is logged as an error.
(= (helper.extract_timestamp $line)
   (let $text (helper._ts_group $line)
     (if (== $text None) None
       (let $parsed (datetime.parse-ymdhms $text)
         (if (== (car-atom $parsed) DateTimeRefused)
             (let (DateTimeRefused $reason) $parsed
               (let $_ (logging.emit (helper.logger-name) 40
                         (str:concat "Line does not carry a parsable timestamp: " $reason))
                 None))
             $parsed)))))

; around_time: the history lines within k lines of the one whose timestamp is
; closest to the needle (the first such line on a tie), each prefixed with
; its number and a colon; None when no line has a timestamp.
(= (helper.around_time $needle_time_str $k)
   (helper._around_time_in (helper.HISTORY) $needle_time_str $k))
(= (helper._around_time_in $filename $needle_time_str $k)
   (if (not (py.str-like $needle_time_str))
       (py.raise "AttributeError" (str:concat (str:concat "'" (py.type-name $needle_time_str)) "' object has no attribute 'replace'"))
       (let* (($needle (str:strip-python (helper._unquote (py.str $needle_time_str))))
              ($target (datetime.parse-ymdhms $needle)))
         (if (== (car-atom $target) DateTimeRefused)
             (let (DateTimeRefused $reason) $target (py.raise "ValueError" $reason))
             (let $read (fs:read-text-result $filename 0 "replace")
               (if (== (car-atom $read) "ok")
                   (let $text (car-atom (cdr-atom $read))
                     (helper._around_lines (py.universal-newlines $text) (datetime.seconds $target) $k))
                   (py.open-error $read $filename)))))))

; needle.replace(r'\"', '').replace('"', '')
(= (helper._unquote $s)
   (let $a (str:join "" (str:split "\\\"" $s))
     (str:join "" (str:split "\"" $a))))

; Line i of the file is piece i of the text split at LF, with its LF when
; one follows; a final empty piece is no line.  A timestamp needs 22
; characters before any LF, so a piece has the timestamp its line has.
(= (helper._around_lines $text $target $k)
   (let* (($pieces (str:split "\n" $text))
          ($count (size-atom $pieces))
          ($lines (if (== (index-atom $pieces (- $count 1)) "") (- $count 1) $count))
          ($found (foldl-atom $pieces (Closest 0 None None) $acc $piece (helper._closer $acc $piece $target))))
     (let (Closest $_ $best $_diff) $found
       (if (== $best None) None
         (helper._window $pieces $count $lines $best $k)))))
(= (helper._closer (Closest $i $best $best_diff) $piece $target)
   (let $ts (helper.extract_timestamp $piece)
     (if (== $ts None) (Closest (+ $i 1) $best $best_diff)
       (let $diff (abs-math (- (datetime.seconds $ts) $target))
         (if (if (== $best_diff None) True (< $diff $best_diff))
             (Closest (+ $i 1) $i $diff)
             (Closest (+ $i 1) $best $best_diff))))))

; buffer[max(0, best - k):min(len(buffer), best + k + 1)] with Python's
; slice semantics, so a negative k still selects what Python selects.  A bool
; k counts as 0 or 1.  With a float k, max and min return their int operand
; when it is not exceeded (0 >= best - k, len <= best + k + 1); a float that
; reaches the slice raises TypeError.
(= (helper._window $pieces $count $lines $best $k)
   (let $type (py.type-name $k)
     (if (== $type "bool") (helper._window $pieces $count $lines $best (if (== $k True) 1 0))
       (if (== $type "int") (helper._render $pieces $count $lines (if (> (- $best $k) 0) (- $best $k) 0)
                                            (if (< $lines (+ (+ $best $k) 1)) $lines (+ (+ $best $k) 1)))
         (if (== $type "float")
             (if (> (- $best $k) 0) (helper._float_slice)
               (if (> $lines (+ (+ $best $k) 1)) (helper._float_slice)
                 (helper._render $pieces $count $lines 0 $lines)))
             (py.raise "TypeError" (str:concat (str:concat "unsupported operand type(s) for -: 'int' and '" $type) "'")))))))
(= (helper._float_slice)
   (py.raise "TypeError" "slice indices must be integers or None or have an __index__ method"))
(= (helper._render $pieces $count $lines $start $end)
   (let (Bounds $lo $hi) (py.slice-bounds $lines $start $end)
     (if (>= $lo $hi) ""
       (let $numbered (map-atom (list:range $lo $hi) $i (helper._numbered $pieces $count $i))
         (str:join "" $numbered)))))
(= (helper._numbered $pieces $count $i)
   (let $line (index-atom $pieces $i)
     (str:concat (str:concat (str:number->string (+ $i 1)) ":")
                 (if (< (+ $i 1) $count) (str:concat $line "\n") $line))))

; normalize_string: str(x) without what UTF-8 cannot encode (lone
; surrogates), as str(x).encode("utf-8", errors="ignore").decode() leaves it.
(= (helper.normalize_string $x)
   (let* (($text (py.str $x))
          ($decoder (str:utf8-new ignore))
          ($decoded (str:utf8-feed $decoder $text True)))
     (let (Utf8DecodedV1 $valid $_) $decoded $valid)))

; joinPath: os.path.join(*parts).
(= (helper.joinPath $parts)
   (if (== (get-metatype $parts) Expression) (helper._join $parts)
     (if (py.str-like $parts)
         (let* (($cps (str:python-codepoints (py.str $parts)))
                ($chars (map-atom $cps $c (str:from-python-codepoints ($c)))))
           (helper._join $chars))
         (py.raise "TypeError" (str:concat "posixpath.join() argument after * must be an iterable, not " (py.type-name $parts))))))
(= (helper._join $parts)
   (if (== $parts ()) (py.raise "TypeError" "join() missing 1 required positional argument: 'a'")
     (let $first (car-atom $parts)
       (if (py.str-like $first)
           (helper._join_rest (py.str $first) (cdr-atom $parts))
           (py.raise "TypeError" (str:concat "expected str, bytes or os.PathLike object, not " (py.type-name $first)))))))
(= (helper._join_rest $path $rest)
   (if (== $rest ()) $path
     (let $b (car-atom $rest)
       (if (py.str-like $b)
           (helper._join_rest (py.posix-join $path (py.str $b)) (cdr-atom $rest))
           (py.raise "TypeError" (str:concat (str:concat "join() argument must be str, bytes, or os.PathLike object, not '" (py.type-name $b)) "'"))))))

; projectRootDirectory: dirname(dirname(abspath(__file__))) for __file__ at
; src/helper.py in the Omega tree that OMEGA_DIR names.
(= (helper.projectRootDirectory) (helper._root_from (omega.root)))
(= (helper._root_from $dir)
   (py.dirname (py.dirname (py.abspath (py.posix-join (py.posix-join $dir "src") "helper.py")))))

; omega_version: `git describe --tags --dirty --always` in the tree when it
; has a .git entry and git answers within 3 seconds with text, else the
; stripped version file, else "unknown".  A version file that is not UTF-8
; raises UnicodeDecodeError, as read_text does.
(= (helper.omega_version) (helper.omega_version None))
(= (helper.omega_version $repo_root)
   (let $root (if (== $repo_root None) (py.pathlib-str (helper.projectRootDirectory)) (py.pathlib-str (py.str $repo_root)))
     (let $described (helper._describe $root)
       (if (!= $described "") $described (helper._version_file $root)))))
(= (helper._describe $root)
   (if (not (fs:exists (py.pathlib-join $root ".git"))) ""
     (let $run (proc:run ("git" "-C" $root "describe" "--tags" "--dirty" "--always") "." inherit 3000 0)
       (if (== (car-atom $run) proc:exited)
           (let (proc:exited $code $out $err) $run
             (if (== $code 0) (str:strip-python (py.universal-newlines $out)) ""))
           ""))))
(= (helper._version_file $root)
   (let $read (fs:read-text-result (py.pathlib-join $root "version") 0 "raw")
     (if (!= (car-atom $read) "ok") "unknown"
       (let* (($raw (car-atom (cdr-atom $read)))
              ($decoder (str:utf8-new strict))
              ($decoded (str:utf8-feed $decoder $raw True)))
         (if (== (car-atom $decoded) Utf8DecodedV1)
             (let $version (str:strip-python (py.universal-newlines $raw))
               (if (== $version "") "unknown" $version))
             (py.raise "UnicodeDecodeError" "'utf-8' codec can't decode the version file"))))))
