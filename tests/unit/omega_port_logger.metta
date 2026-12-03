; Unit tests of the Omega port's logger (modes/omega/port/src/logger.metta) and
; its logging subset.  The expected lines are what upstream's logger.py wrote
; under CPython 3.12 for the same calls, with {asctime} for the timestamp and
; {root} for the Omega tree; the configuration is upstream's logging.conf.
!(import! &self ../native_test_support.metta)
!(import! &self ../../modes/omega/port/src/logger.metta)

(= (opl:conf) "[loggers]
keys=root,httpx,httpcore

[handlers]
keys=console

[formatters]
keys=default

[logger_root]
level=INFO
handlers=console

[logger_httpx]
level=WARNING
handlers=
qualname=httpx
propagate=1

[logger_httpcore]
level=WARNING
handlers=
qualname=httpcore
propagate=1

[handler_console]
class=StreamHandler
level=NOTSET
formatter=default
args=(sys.stderr,)

[formatter_default]
format=%(asctime)s | %(levelname)-8s | %(name)s | %(message)s
datefmt=%Y-%m-%d %H:%M:%S")
(= (opl:expected-file) ("early warning" "{asctime} | INFO     | loop | hello" "{asctime} | WARNING  | httpx | careful" "{asctime} | ERROR    | loop | a 1 ['b', \"c'd\"]" "{asctime} | INFO     | metta | default module"))
(= (opl:expected-fallback) ("{asctime} | WARNING  | logger | Logging config file {root}/config/logging.conf not found; using basic logging fallback." "{asctime} | INFO     | loop | after fallback"))
(= (opl:clock) 1764768600250000000)
(= (opl:fill $line)
   (let* (($stamp (system:format-time "%Y-%m-%d %H:%M:%S" (/ (opl:clock) 1000000000.0) local))
          ($a (str:join $stamp (str:split "{asctime}" $line))))
     (str:join (omega.root) (str:split "{root}" $a))))
(= (opl:captured $i $n)
   (if (>= $i $n) ()
     (let $t (collapse (match &omega-logging (Captured $i $s $text) $text))
       (list:append (str:split "\n" (car-atom $t)) (opl:captured (+ $i 1) $n)))))
(= (opl:lines)
   (let (Capture $n) (logging.one (Capture $c) (Capture 0))
     (let $all (opl:captured 0 $n) (collapse (let $l (superpose $all) (if (== $l "") (empty) $l))))))
(= (opl:start-capture)
   (let* (($_ (logging.drop (Captured $a $b $c))) ($_ (logging.drop (Capture $d))) ($_ (logging.drop (Clock $e)))
          ($_ (add-atom &omega-logging (Capture 0))))
     (let $t (opl:clock) (add-atom &omega-logging (Clock $t)))))
(= (opl:conf-path) (path:join (path:join (omega.root) "config") "logging.conf"))

!(let* (($_ (fs:make-directories (path:join (omega.root) "config") 448))
        ($_ (fs:write (opl:conf-path) (opl:conf)))
        ($_ (opl:start-capture))
        ($_ (logger.log_info "before setup" "config"))
        ($_ (logger.log_warning "early warning" "config"))
        ($_ (logger.setup_logging ""))
        ($_ (logger.log_info "hello" "loop"))
        ($_ (logger.log_debug "hidden" "loop"))
        ($_ (logger.log_warning "careful" "httpx"))
        ($_ (logger.log_info "quiet" "httpx._client"))
        ($_ (logger.log_error ("a" 1 ("b" "c'd")) "loop"))
        ($_ (logger.log_info "default module"))
        ($file (opl:lines))
        ($_ (nt:require file-config-lines-match-cpython
              (== $file (let $e (opl:expected-file) (collapse (let $l (superpose $e) (opl:fill $l)))))))
        ($_ (logging.reset))
        ($_ (fs:remove (opl:conf-path)))
        ($_ (opl:start-capture))
        ($_ (logger.setup_logging ""))
        ($_ (logger.log_info "after fallback" "loop"))
        ($fallback (opl:lines))
        ($_ (nt:require fallback-lines-match-cpython
              (== $fallback (let $e (opl:expected-fallback) (collapse (let $l (superpose $e) (opl:fill $l)))))))
        ($_ (logging.reset))
        ($_ (opl:start-capture))
        ($_ (logging.set-level "probe" 10))
        ($_ (logging.emit "probe" 20 "info without handlers"))
        ($_ (logging.emit "probe" 30 "warning without handlers"))
        ($_ (nt:require last-resort-takes-warning-and-above (== (opl:lines) ("warning without handlers"))))
        ($_ (nt:require empty-config-paths
              (and (logger._is_empty_config_path "  (empty) ") (and (logger._is_empty_config_path None)
                   (not (logger._is_empty_config_path "x.conf")))))))
   (println! "UNIT_OMEGA_PORT_LOGGER_OK"))
