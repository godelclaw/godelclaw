!(import! &self fs)
!(import! &self str)
!(import! &self system)
; The native writer expands user paths. Resolve the same spelling before
; every read and before the writer checks the target's file authority.
; Bare relative paths keep their working directory, including ./~/name.
(= (file-io:path $path)
   (if (!= (get-type $path) String) $path
     (let* (($file (if (str:starts-with $path "~") (system:expanduser $path) $path))
            ($root (system:getenv-or-default "METTACLAW_PROJECT_ROOT" "")))
       (if (or (== $root "") (path:is-absolute $file)) $file (path:join $root $file)))))
(= (file-io:read $path $max-bytes)
   (fs:read-text-result (file-io:path $path) $max-bytes "replace"))
(= (file-io:join $parts) (str:join "" $parts))
(= (file-io:number $value) (str:number->string $value))

!(import! &self (library path))
(= (file-io:lines $path $start $count) (fs:line-window (file-io:path $path) $start $count))
(= (file-io:tree $path $depth $limit $offset $skips) (fs:tree-page (file-io:path $path) $depth $limit $offset $skips))
(= (file-io:grep $pattern $path $limit $offset $skips) (fs:grep-page $pattern (file-io:path $path) $limit $offset $skips))
(= (file-io:exists $path) (fs:is-file (file-io:path $path)))
(= (file-io:update $path $op $first $second)
   (let* (($state (system:getenv-or-default "XDG_STATE_HOME" "~/.local/state"))
          ($cwd (system:cwd))
          ($instance (system:getenv-or-default "METTACLAW_INSTANCE" ""))
          ($name (if (== $instance "") (car-atom (path:reverse-atom-expr (str:split "/" $cwd))) $instance))
          ($backup (file-io:join ($state "/" $name "/file-backups"))))
      (fs:update-text $path $op $first $second $backup)))
