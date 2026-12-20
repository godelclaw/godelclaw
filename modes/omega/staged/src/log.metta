!(omega.import_prolog_function swrite)

(= (logConfigPath) (empty))

(= (initLogger)
   (progn
     (omega.configure logConfigPath "")
     (py.returned (call.logger.setup_logging (logConfigPath)))))

(= (upstream.log $type $module $msg)
   (let $str (omega.swrite $msg)
     (case $type 
        ((INFO (py.returned (call.logger.log_info $str $module)))
        (DEBUG (py.returned (call.logger.log_debug $str $module)))
        (WARNING (py.returned (call.logger.log_warning $str $module)))
        (ERROR (py.returned (call.logger.log_error $str $module)))
        ($else ERROR-LOGGER-TYPE-UNIDENTIFIED)))))
