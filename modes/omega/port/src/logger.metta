; Port of upstream Omega's src/logger.py (88c84bee21).
!(import! &self (library str))
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self py.metta)
!(import! &self omega.metta)
!(import! &self logging.metta)

(= (logger.DEFAULT_LOG_CONFIG) (path:join (path:join (omega.root) "config") "logging.conf"))
(= (logger.DEFAULT_LOG_FORMAT) "%(asctime)s | %(levelname)-8s | %(name)s | %(message)s")
(= (logger.DEFAULT_DATE_FORMAT) "%Y-%m-%d %H:%M:%S")

; A list or tuple is its items' str() joined by spaces; anything else its str().
(= (logger._normalize_msg $msg)
   (if (== (get-metatype $msg) Expression)
     (str:join " " (collapse (let $m (superpose $msg) (py.str $m))))
     (py.str $msg)))

(= (logger._is_empty_config_path $config_path)
   (if (== $config_path None) True
     (let $text (str:strip-python (py.str $config_path))
       (or (== $text "") (or (== $text "()") (or (== $text "(empty)") (or (== $text "empty") (== $text "None"))))))))

; The given INI file, else config/logging.conf; when neither exists, basic
; stderr logging and a warning from the logger named "logger".
(= (logger.setup_logging) (logger.setup_logging None))
(= (logger.setup_logging $config_path)
   (let $path (if (logger._is_empty_config_path $config_path) (logger.DEFAULT_LOG_CONFIG)
                (let $given (py.str $config_path) (if (fs:exists $given) $given (logger.DEFAULT_LOG_CONFIG))))
     (if (fs:exists $path)
       (let $_ (logging.file-config $path) None)
       (let* (($_ (logging.basic-config 20 (logger.DEFAULT_LOG_FORMAT) (logger.DEFAULT_DATE_FORMAT)))
              ($_ (logging.emit "logger" 30
                    (str:join "" ("Logging config file " $path " not found; using basic logging fallback.")))))
         None))))

(= (logger.get_logger $name) (PyLogger $name))

(= (logger.log_debug $msg) (logger.log_debug $msg "metta"))
(= (logger.log_debug $msg $module) (let $_ (logging.emit (py.str $module) 10 (logger._normalize_msg $msg)) None))
(= (logger.log_info $msg) (logger.log_info $msg "metta"))
(= (logger.log_info $msg $module) (let $_ (logging.emit (py.str $module) 20 (logger._normalize_msg $msg)) None))
(= (logger.log_warning $msg) (logger.log_warning $msg "metta"))
(= (logger.log_warning $msg $module) (let $_ (logging.emit (py.str $module) 30 (logger._normalize_msg $msg)) None))
(= (logger.log_error $msg) (logger.log_error $msg "metta"))
(= (logger.log_error $msg $module) (let $_ (logging.emit (py.str $module) 40 (logger._normalize_msg $msg)) None))
; Python appends the active exception's traceback; MeTTa has no traceback, so
; the record is the message alone (a recorded deviation).
(= (logger.log_exception $msg) (logger.log_exception $msg "metta"))
(= (logger.log_exception $msg $module) (let $_ (logging.emit (py.str $module) 40 (logger._normalize_msg $msg)) None))
