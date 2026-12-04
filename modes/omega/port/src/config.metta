; Port of upstream Omega's src/config.py (88c84bee21): a setting resolved from
; the command line, then the environment (OMEGA_<key>), then the YAML
; configuration file, then the caller's default, and kept once resolved.
!(import! &self (library str))
!(import! &self (library float))
!(import! &self py.metta)
!(import! &self pyyaml.metta)
!(import! &self logging.metta)
!(import! &self omega.metta)

(= (config.logger-name) "config")
(= (config.info $message) (let $_ (logging.emit (config.logger-name) 20 $message) None))

; The module's three dicts, each (Dict ((key value) ...)) in insertion order.
!(bind! &config-state (new-state (ConfigState (Dict ()) (Dict ()) (Dict ()))))
(= (config.state) (get-state &config-state))
(= (config.cache) (let (ConfigState $cache $line $file) (config.state) $cache))
(= (config.command-line) (let (ConfigState $cache $line $file) (config.state) $line))
(= (config.file) (let (ConfigState $cache $line $file) (config.state) $file))
(= (config.set-cache $new)
   (let (ConfigState $cache $line $file) (config.state) (change-state! &config-state (ConfigState $new $line $file))))

; ---------------------------------------------------------------- the command line
; command_line_to_dict: "key=value" sets key to the text after the first "=";
; a word without "=" sets it to True; a later word for a key wins in place.
(= (config.command_line_to_dict $words) (config.words-to-dict $words (Dict ())))
(= (config.words-to-dict $words $dict)
   (if (== $words ()) $dict
     (let* (($word (py.str (car-atom $words)))
            ($at (str:find $word "=")))
       (config.words-to-dict (cdr-atom $words)
         (if (== $at (TextNotFound "="))
             (py.dict-put $dict $word True)
             (py.dict-put $dict (str:byte-slice $word 0 $at)
                              (str:byte-slice $word (+ $at 1) (str:byte-length $word))))))))

; _command_line_value: an integer literal ^[+-]?(0|[1-9][0-9]*)$ is an int, a
; float literal (digits with a point or an exponent, no leading 0 before a
; digit) a float, anything else stays text.
(= (config._command_line_value $value)
   (let $cps (str:python-codepoints $value)
     (if (config.integer-literal? $cps) (str:string->number $value)
       (if (config.float-literal? $cps) (float:parse $value) $value))))
(= (config.digit? $c) (if (>= $c 48) (<= $c 57) False))
(= (config.drop-sign $cps)
   (if (== $cps ()) () (if (or (== (car-atom $cps) 43) (== (car-atom $cps) 45)) (cdr-atom $cps) $cps)))
(= (config.all-digits? $cps)
   (if (== $cps ()) True (if (config.digit? (car-atom $cps)) (config.all-digits? (cdr-atom $cps)) False)))
(= (config.integer-literal? $cps)
   (let $body (config.drop-sign $cps)
     (if (== $body ()) False
       (if (== $body (48)) True
         (if (== (car-atom $body) 48) False (config.all-digits? $body))))))
; [0-9]+\.[0-9]*  |  \.[0-9]+  , then an optional exponent;  or  [0-9]+[eE]...
; and not 0 followed by a digit at the start.
(= (config.float-literal? $cps)
   (let $body (config.drop-sign $cps)
     (if (== $body ()) False
       (if (if (== (car-atom $body) 48)
               (if (== (cdr-atom $body) ()) False (config.digit? (car-atom (cdr-atom $body))))
               False)
           False
           (let ($int-digits $after-int) (config.split-digits $body ())
             (if (and (!= $after-int ()) (== (car-atom $after-int) 46))
                 (let ($frac-digits $after-frac) (config.split-digits (cdr-atom $after-int) ())
                   (if (and (== $int-digits ()) (== $frac-digits ())) False (config.exponent-or-end? $after-frac)))
                 (if (== $int-digits ()) False
                   (if (== $after-int ()) False (config.exponent? $after-int)))))))))
(= (config.split-digits $cps $taken)
   (if (if (== $cps ()) False (config.digit? (car-atom $cps)))
       (config.split-digits (cdr-atom $cps) (cons-atom (car-atom $cps) $taken))
       ((py.reverse $taken) $cps)))
(= (config.exponent-or-end? $cps) (if (== $cps ()) True (config.exponent? $cps)))
(= (config.exponent? $cps)
   (if (or (== (car-atom $cps) 101) (== (car-atom $cps) 69))
       (let $rest (config.drop-sign (cdr-atom $cps))
         (if (== $rest ()) False (config.all-digits? $rest)))
       False))

; `key in` the file's settings and .get(key): a dict's keys, a list's items,
; a str's substrings; anything else is not iterable.  Only a dict has .get.
(= (config.file-has? $file $key)
   (let $type (py.type-name $file)
     (if (== $type "dict") (py.dict-has? $file $key)
       (if (== $type "list") (config.list-has? $file $key)
         (if (== $type "str") (py.contains $file (py.str $key))
           (py.raise "TypeError" (str:join "" ("argument of type '" $type "' is not iterable"))))))))
(= (config.list-has? $items $key)
   (if (== $items ()) False (if (== (car-atom $items) $key) True (config.list-has? (cdr-atom $items) $key))))
(= (config.file-get $file $key)
   (if (== (py.type-name $file) "dict") (py.dict-get $file $key None)
     (py.raise "AttributeError" (str:join "" ("'" (py.type-name $file) "' object has no attribute 'get'")))))

; ---------------------------------------------------------------- resolution
; _cache_config: the value is kept and the resolution logged.
(= (config._cache_config $key $value $source)
   (let* (($_ (config.set-cache (py.dict-put (config.cache) $key $value)))
          ($_ (config.info (str:join "" ("Configuration item resolved using " $source ": " (py.str $key) "=" (py.str $value))))))
     $value))

; config_get_by_key(key, default): the command line first, a numeric setting
; (an int or float default, else the file's value) read as a number, and a
; bare word refused for it; a value resolved before, of the same type and
; equal, is returned as kept.  Then the cache, the environment, the file and
; the default, each kept once resolved.
(= (config.config_get_by_key $key) (config.config_get_by_key $key None))
(= (config.config_get_by_key $key $default)
   (if (py.dict-has? (config.command-line) $key)
       (config.from-command-line $key $default)
       (if (py.dict-has? (config.cache) $key) (py.dict-get (config.cache) $key None)
         (let $env-name (str:concat "OMEGA_" (py.str $key))
           (if (!= (system:env-state $env-name) absent)
               (config._cache_config $key (system:env-ordinary $env-name "") "environment variable")
             (let $in-file (config.file-has? (config.file) $key)
               (if (py.raised? $in-file) $in-file
                 (if $in-file
                     (let $value (config.file-get (config.file) $key)
                       (if (py.raised? $value) $value (config._cache_config $key $value "config file")))
                     (config._cache_config $key $default "defaults")))))))))
(= (config.from-command-line $key $default)
   (let* (($given (py.dict-get (config.command-line) $key None))
          ($expected (if (== $default None) (config.file-get (config.file) $key) $default))
          ($numeric (or (== (py.type-name $expected) "int") (== (py.type-name $expected) "float")))
          ($value (if $numeric
                      (if (== $given True)
                          (py.raise "ValueError" (str:join "" ((py.str $key) " requires a numeric value; use " (py.str $key) "=<number>")))
                          (config._command_line_value $given))
                      $given)))
     (if (py.raised? $expected) $expected
       (if (py.raised? $value) $value
         (if (config.kept-same? $key $value) (py.dict-get (config.cache) $key None)
           (config._cache_config $key $value "command line"))))))
(= (config.kept-same? $key $value)
   (if (py.dict-has? (config.cache) $key)
       (let $kept (py.dict-get (config.cache) $key None)
         (and (== (py.type-name $kept) (py.type-name $value)) (== $kept $value)))
       False))

; ---------------------------------------------------------------- the file
; init_config(command_line): the cache emptied, the command line read, and
; the file named by the "config" setting (default config/config.yaml in the
; Omega tree) loaded with yaml.safe_load; an empty document is {}.  Any
; failure is logged and leaves the file's settings empty.
; The command line, for the processes that Omega starts.
!(bind! &config-command-line (new-state ()))
(= (config.init_config $command-line)
   (let* (($_ (change-state! &config-command-line $command-line))
          ($_ (change-state! &config-state (ConfigState (Dict ()) (config.command_line_to_dict $command-line) (Dict ()))))
          ($root (py.pathlib-str (py.os-path-realpath (omega.root) False)))
          ($default-path (py.pathlib-join (py.pathlib-join $root "config") "config.yaml"))
          ($path (py.str (config.config_get_by_key "config" $default-path)))
          ($_ (config.info (str:concat "Loading configuration from " $path)))
          ($loaded (yaml.safe_load-file $path)))
     (if (py.raised? $loaded)
         (let $_ (logging.exception (config.logger-name) (str:concat "Could not load configuration file " $path) $loaded) None)
         (let (ConfigState $cache $line $file) (config.state)
           (change-state! &config-state (ConfigState $cache $line (if (py.truthy $loaded) $loaded (Dict ()))))))))
