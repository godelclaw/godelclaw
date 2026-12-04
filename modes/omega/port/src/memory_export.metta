; Port of upstream Omega's src/memory_export.py (88c84bee21): the
; /memory-export command a channel message may carry.  The export itself is the
; memory_portability package's; memory_export._export waits for it.
!(import! &self (library str))
!(import! &self py.metta)
!(import! &self config.metta)
!(import! &self logging.metta)

(= (memory_export._VALID_COMPONENTS) ("history" "ltm" "both"))
(= (memory_export.is_export_enabled)
   (let $value (config.config_get_by_key "memoryExportEnabled" False)
     (if (== (py.type-name $value) "bool") $value
       (if (== (py.type-name $value) "str") (== (str:python-lower (py.strip $value)) "true") False))))

; text.strip().split(None, 1): the first word, and the rest after white space.
(= (memory_export.words $text) (py.split (py.strip $text) 1))
(= (memory_export.is_export_command $text)
   (let $words (memory_export.words $text)
     (if (== $words ()) False
       (let $name (str:python-lower (car-atom $words))
         (if (== $name "/memory-export") True (str:starts-with $name "/memory-export@"))))))
(= (memory_export._command_arguments $text)
   (let $words (memory_export.words $text)
     (if (== (size-atom $words) 2) (py.strip (car-atom (cdr-atom $words))) "")))

(= (memory_export.handle_export_command $text) (memory_export.handle_export_command $text None))
(= (memory_export.handle_export_command $text $user)
   (if (memory_export.is_export_command $text)
       (if (memory_export.is_export_enabled)
           (if (py.truthy $user)
               (let $component (str:python-lower (memory_export._command_arguments $text))
                 (if (py.in $component (memory_export._VALID_COMPONENTS)) (memory_export._export $component)
                   "Unknown /memory-export command. Use: /memory-export history|ltm|both"))
               "Memory export denied: an authenticated user is required.")
           None)
       None))
(= (memory_export._export $component)
   (let* (($error (py.raise "ModuleNotFoundError" "No module named 'memory_portability'"))
          ($_ (logging.emit "src.memory_export" 40 (str:concat "memory_export: export failed: " (py.exc-text $error)))))
     (str:concat "Memory export failed: " (py.exc-text $error))))
(= (memory_export._format_export $result)
   (str:join "" ("Memory export complete\nFile:     " (py.str (py.dict-get $result "filename" None))
                 "\nSize:     " (py.str (py.dict-get $result "size" None))
                 " bytes\nSHA-256:  " (py.str (py.dict-get $result "sha256" (py.dict-get $result "checksum" None)))
                 "\nRecords:  " (py.str (py.dict-get $result "record_count" None)))))
