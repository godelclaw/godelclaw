; Indexes the knowledge directory in a process of its own (rag.start-background).
; Its arguments: the embedding selection, then Omega's command line.
!(import! &self (library system))
!(import! &self config.metta)
!(import! &self logger.metta)
!(import! &self rag.metta)
!(let* (($arguments (system:args))
        ($_ (config.init_config (cdr-atom $arguments)))
        ($_ (logger.setup_logging (config.config_get_by_key "logConfigPath" "")))
        ($answer (rag._index_knowledge (car-atom $arguments))))
   (rag.log 20 $answer))
