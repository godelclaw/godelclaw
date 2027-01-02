; Keep the command tree inside the foreground job's lifetime, including
; when the agent process dies. Only the child program writes reports.
!(import! &self (library lib_import))
!(import! &self (library proc))
!(import! &self (library system))
!(import! &self (library str))
!(let* ((($out $log $cmd) (map-atom (system:args) $arg (str:symbol->string $arg)))
        ($shell "umask 077; export PYTHONUNBUFFERED=1; line=(); if command -v stdbuf >/dev/null; then line=(stdbuf -oL); fi; exec \"${line[@]}\" bash -c \"$3\" >>\"$1\" 2>>\"$2\"")
        ($result (proc:run ("bash" "-c" $shell "watch" $out $log $cmd) ((lifetime owner)))))
   (case $result
     (((proc:result (proc:exited $n) proc:normal $_ $_ $_) (system:exit $n))
      ($other (progn (system:write stderr (repr $other)) (system:exit 1))))))
