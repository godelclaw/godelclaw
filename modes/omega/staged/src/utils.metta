!(omega.import_prolog_function atomic_list_concat)
!(omega.import_prolog_function split_string)
!(omega.import_prolog_function read_line_to_string)
!(omega.import_prolog_function get_time)
!(omega.import_prolog_function string_length)
!(omega.import_prolog_function sub_string)
!(omega.import_prolog_function swrite)
!(omega.import_prolog_function sread)
!(omega.import_prolog_function string_concat)
!(omega.import_prolog_function make_directory)

(= (omega.sleep $t)
   (progn (prolog.goal (prolog.sleep $t))
          True))

(: empty-to-bool (-> Atom Bool))
(= (empty-to-bool $predicate)
   (case (eval $predicate)
     ((Empty False)
      (True True))))

(= (omega.exists-file $path)
   (empty-to-bool (prolog.goal (exists_file $path))))

(= (exists-directory $path)
   (empty-to-bool (prolog.goal (exists_directory $path))))

(= (make-directory $path)
  (let $rc (catch (((prolog.goal (make_directory $path)))))
    (return-on-error $rc True)))

(= (omega.string-replace $str $a $b)
   (omega.atomic_list_concat (split_string $str $a "") $b))

(= (omega.string-safe $str)
   (omega.string-replace (omega.string-replace (omega.string-replace $str "\"\"" "_quote_") "\n" "_newline_") "'" "_apostrophe_"))

(= (omega.get_time_as_string)
   (progn (prolog.goal (format_time (Predicate (string $String)) "%Y-%m-%d %H:%M:%S" (omega.get_time)))
          $String))

(= (omega.last_chars $String $N)
   (let $Len (omega.string_length $String)
        (sub_string $String (max 0 (- $Len $N)) $_ 0)))

(= (omega.take $k ()) ())
(= (omega.take $k (cons $h $t))
   (if (== $k 0)
       ()
       (cons $h (omega.take (- $k 1) $t))))

(= (omega.newline)
   (progn (prolog.goal (atom_codes $NL (10)))
          $NL))

(= (atom_to_number $str)
   (let $res (collapse (progn (prolog.goal (atom_number $str $num)) $num))
        (if (== () $res)
            $str
            (car-atom $res))))

(= (argk $Prefix)
   (let $Atom (prolog.argv $1)
         (let $KeyEq (omega.string_concat $Prefix "=")
            (progn
               (prolog.goal (atom_string $Atom $Str))
               (prolog.goal (sub_string $Str 0 $KeyLen $After $KeyEq))
               (prolog.goal (sub_string $Str $KeyLen $After 0 $Value))
               (prolog.goal (atom_string $Res $Value))
               (atom_to_number $Res)))))

(= (argk $Prefix $default)
   (let $res (collapse (argk $Prefix))
        (if (== $res ())
            $default
            (car-atom $res))))

(= (command-line)
   (collapse (prolog.argv $_)))

(= (join $sep $strings)
   (if (== $strings ())
     ""
     (let* (($head (car-atom $strings))
            ($tail (cdr-atom $strings)))
       (join $sep $tail $head))))

(= (join $sep $strings $prefix)
   (if (== $strings ())
     $prefix
     (let* (($head (car-atom $strings))
            ($tail (cdr-atom $strings)))
       (join $sep $tail (omega.string_concat (omega.string_concat $prefix $sep) $head)))))

(= (strings-concat $strings)
   (join "" $strings))

(= (atom-concat $a $b)
   (omega.atomic_list_concat ($a $b)))

(= (projectRootDirectory)
   (py.returned (call.helper.projectRootDirectory)))

(= (joinPath $parts)
   (progn
     (let $path (py.returned (call.helper.joinPath $parts)) ())
     (omega.swrite $path)))
