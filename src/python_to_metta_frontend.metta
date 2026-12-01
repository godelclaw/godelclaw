!(import! &self ./python_to_metta_compiler.metta)
!(import! &self ./state_file_cetta.metta)
!(import! &self (library proc))

(= (python-to-metta:read-data $path)
   (case (fs:read-text-result $path 0 "raw")
     ((("ok" $text) (parse $text))
      ($error (PythonTranslationRefusedV1 input-file $path $error)))))
(= (pyn:file-spec $value)
   (case $value
     (((PythonFilesV2 $_ $_) $value)
      ($files (PythonFilesV2 $files ())))))
(= (python-to-metta:native $frontend $manifest)
   (let (PythonFilesV2 $files $contracts) (pyn:file-spec $manifest)
     (case (pyn:parse-files $frontend $files)
       (((PythonSourcesV1 $sources) (python-to-metta:compile $sources $contracts)) ($failure $failure)))))
(= (python-to-metta:native-program $frontend $manifest $entry)
   (let (PythonFilesV2 $files $contracts) (pyn:file-spec $manifest)
     (case (pyn:parse-files $frontend $files)
       (((PythonSourcesV1 $sources) (python-to-metta:program $entry $sources $contracts)) ($failure $failure)))))
(= (pyn:parse-files $frontend $files)
   (case $files
     (((PythonTranslationRefusedV1 $why $path $error) (PythonTranslationRefusedV1 $why $path $error))
      ($rows (pyn:sources $frontend $rows ())))))
(= (pyn:sources $frontend $files $sources)
   (if (== $files ()) (PythonSourcesV1 (list:reverse $sources))
     (let ($file $rest) (decons-atom $files)
       (case $file
         (((PythonFileV1 $module $path)
           (case (pyn:ast $frontend $module $path)
             (((PythonSourceV2 $name $ast $scope)
               (pyn:sources $frontend $rest (cons-atom (PythonSourceV2 $name $ast $scope) $sources)))
              ($error $error))))
          ($invalid (PythonTranslationRefusedV1 file-manifest $invalid)))))))
(= (pyn:ast (NativePythonFrontendV1 $binary $driver $core) $module $path)
   (case (proc:run ($binary "--no-results" "--lang" "petta" "--profile" "extended" "--import-mode" "ancestor-walk"
                    $driver "parse-source" $core $path) ())
     (((proc:result (proc:exited 0) proc:normal $ast ""
                    (proc:capture $length $length 0 0 proc:eof proc:eof $_))
        (case (parse $ast)
          (((PythonFrontendV1 $tree $scope) (PythonSourceV2 $module $tree $scope))
           ($bad (PythonTranslationRefusedV1 native-frontend-artifact $path $bad)))))
      ($error (PythonTranslationRefusedV1 native-frontend $path $error)))))
(= (pyn:library-fragment "file-write-utf8")
   "!(import! &self (library fs))\n(= (translated:file-write-utf8 $path $text) (case (fs:write $path $text) ((() (str:char-length $text)) ($error $error))))\n")
(= (pyn:library-fragment "print")
   "!(import! &self (library system))\n(= (translated:print $texts $separator $end) (case (system:write stdout (str:concat (str:join $separator $texts) $end)) (((Error $where $why) (Error $where $why)) ($_ None))))\n")
(= (pyn:library-fragment "integer-divmod")
   "!(import! &self (library math))\n(= (translated:integer-divmod $mode $a $b) (case (math:integer-divmod $a $b) (((IntegerDivmodV1 $q $r) (if (== $mode quotient) $q $r)) ($error $error))))\n")
(= (pyn:library-fragment "repeat-text")
   "!(import! &self (library math))\n(= (translated:repeat-text $text $count $out) (if (or (<= $count 0) (== $text \"\")) $out (case (math:integer-divmod $count 2) (((IntegerDivmodV1 $q $r) (let $next (if (== $r 0) $out (str:concat $out $text)) (if (== $q 0) $next (translated:repeat-text (str:concat $text $text) $q $next)))) ($error $error)))))\n")
(= (pyn:library-fragment "slice-bound")
   "(= (translated:slice-bound $index $length $default) (if (== $index None) $default (min $length (max 0 (if (< $index 0) (+ $length $index) $index)))))\n")
(= (pyn:library-fragment "text-slice")
   "(= (translated:text-slice $text $left $right) (let $length (str:char-length $text) (str:char-slice $text (translated:slice-bound $left $length 0) (translated:slice-bound $right $length $length))))\n")
(= (pyn:library-fragment "vector")
   (str:join "\n" (
     "(= (translated:vector $values)"
     "   (let $vector (TranslatedVector (new-space))"
     "     (foldl-atom $values $vector $owner $value"
     "       (let $_ (translated:vector-append $owner $value) $owner))))"
     "(= (translated:vector-size (TranslatedVector $owner)) (space-len $owner))"
     "(= (translated:vector-append (TranslatedVector $owner) $value)"
     "   (let $index (space-len $owner) (let $_ (add-atom $owner ($index $value)) None)))"
     "(= (translated:vector-at (TranslatedVector $owner) $index)"
     "   (match $owner ($index $value) $value))"
     "(= (translated:vector-copy-range $source $index $last $target)"
     "   (if (>= $index $last) $target"
     "     (let $_ (translated:vector-append $target (translated:vector-at $source $index))"
     "       (translated:vector-copy-range $source (+ $index 1) $last $target))))"
     "(= (translated:vector-slice $source $left $right)"
     "   (let $length (translated:vector-size $source)"
     "     (translated:vector-copy-range $source (translated:slice-bound $left $length 0)"
     "       (translated:slice-bound $right $length $length) (TranslatedVector (new-space)))))"
     "")))
(= (pyn:library-fragment "record-fields")
   "(= (translated:record-get $owner $name) (case (collapse (match $owner (TranslatedField $name $value) $value)) ((($one) $one) ($bad (Error record-field $name)))))\n(= (translated:record-set $owner $name $value) (let* (($old (collapse (match $owner (TranslatedField $name $previous) $previous))) ($_ (map-atom $old $entry (remove-atom $owner (TranslatedField $name $entry)))) ($_ (add-atom $owner (TranslatedField $name $value)))) None))\n")
(= (python-to-metta:render (PythonTranslationV1 $source $libraries))
   (str:join "" ("!(import! &self (library str))\n"
     (str:join "" (map-atom $libraries $name (pyn:library-fragment $name))) $source "\n")))

;; A source is read once. Both the fingerprint and the files passed to the
;; frontend come from that snapshot. Paths preserve identity in the manifest.
(= (pyn:snapshot $files $rows)
   (if (== $files ()) (PluginSourcesV1 (list:reverse $rows))
     (let ($entry $rest) (decons-atom $files)
       (case $entry
         (((PythonFileV1 $module $path)
           (case (fs:read-text-result $path 0 "raw")
             ((("ok" $text) (pyn:snapshot $rest (cons-atom (PluginSourceV1 $module $path $text) $rows)))
              ($failure (PythonTranslationRefusedV1 plugin-source $path $failure)))))
          ($bad (PythonTranslationRefusedV1 file-manifest $bad)))))))
(= (pyn:key $identity $sources)
   (str:sha256 (repr (PluginCompilationV1 $identity
     (map-atom $sources $row
       (let (PluginSourceV1 $module $path $text) $row ($module $path (str:sha256 $text))))))))
(= (pyn:stage $directory $source)
   (let* (((PluginSourceV1 $module $_ $text) $source)
          ($target (path:join $directory (str:join "" ("source-" (system:uuid4-hex) ".py")))))
     (case (sf:replace $target $text 384 False)
       ((True (PythonFileV1 $module $target))
        ($failure (PythonTranslationRefusedV1 source-snapshot $target $failure))))))
(= (pyn:discard-source (PythonFileV1 $_ $path)) (fs:remove $path))
(= (pyn:discard-source (PythonTranslationRefusedV1 $_ $_ $_)) ())
(= (pyn:publish $frontend $cache $path $sources)
   (let* (($files (map-atom $sources $row (pyn:stage $cache $row)))
          ($compiled (python-to-metta:native $frontend $files))
          ($_ (map-atom $files $file (pyn:discard-source $file))))
     (case $compiled
       (((PythonTranslationV1 $code $flags)
         (case (sf:replace $path (python-to-metta:render (PythonTranslationV1 $code $flags)) 384 False)
           ((True (PythonCompiledArtifactV1 $path compiled))
            ($failure (PythonTranslationRefusedV1 artifact $path $failure)))))
        ($other $other)))))

(= (python-to-metta:cached $frontend $files $cache $identity)
   (case (pyn:snapshot $files ())
     (((PluginSourcesV1 $sources)
       (let $path (path:join $cache (str:concat (pyn:key $identity $sources) ".metta"))
         (if (fs:is-file $path) (PythonCompiledArtifactV1 $path reused)
           (pyn:publish $frontend $cache $path $sources))))
      ($failure $failure))))

(= (pyn:import-names $statement)
   (case $statement
     (((py:ImportFrom $module $_ 0 $_ $_ $_ $_ $_) ($module))
      ((py:Import $aliases 0 $_ $_ $_ $_)
       (map-atom (pym:items $aliases) $alias (let (py:alias $module $_ $_ $_ $_ $_) $alias $module)))
      ($other ()))))
(= (pyn:imports (PythonSourceV2 $_ (py:Module $statements $_) $_))
   (unique-atom (foldl-atom (pym:items $statements) () $imports $statement
                  (list:append $imports (pyn:import-names $statement)))))

;; The first directory that provides a package or module owns its children.
;; Keeping this resolution result makes a newly added shadow invalidate a
;; cached closure, even when every formerly selected source is unchanged.
(= (pyn:directory? $path)
   (case (fs:metadata $path follow)
     (((fs:info directory $_ $_) True) ($other False))))
(= (pyn:find-import $roots $member $portions)
   (if (== $roots ())
     (if (== $portions ()) Unavailable (NamespacePaths (list:reverse $portions)))
     (let ($root $rest) (decons-atom $roots)
       (let* (($directory (path:join $root $member))
              ($package (path:join $directory "__init__.py"))
              ($file (str:concat $directory ".py")))
         (if (fs:is-file $package) (PackagePath $directory $package)
           (if (fs:is-file $file) (ModulePath $file)
             (pyn:find-import $rest $member
               (if (pyn:directory? $directory) (cons-atom $directory $portions) $portions))))))))
(= (pyn:import-paths $roots $parts $previous $paths)
   (let ($member $rest) (decons-atom $parts)
     (let* (($name (if (== $previous "") $member (str:join "." ($previous $member))))
            ($source (pyn:find-import $roots $member ())))
       (case $source
         (((PackagePath $directory $file)
           (let $next (cons-atom (PythonFileV1 $name $file) $paths)
             (if (== $rest ()) (ImportFilesV1 (list:reverse $next))
               (pyn:import-paths ($directory) $rest $name $next))))
          ((ModulePath $file)
           (if (== $rest ()) (ImportFilesV1 (list:reverse (cons-atom (PythonFileV1 $name $file) $paths)))
             (PythonTranslationRefusedV1 plugin-source not-a-package $name)))
          ((NamespacePaths $portions)
           (let $next (cons-atom (PythonNamespaceV1 $name $portions) $paths)
             (if (== $rest ()) (ImportFilesV1 (list:reverse $next))
               (pyn:import-paths $portions $rest $name $next))))
          (Unavailable
           (if (and (== $name "pathlib") (== $rest ())) (ImportFilesV1 ())
             (PythonTranslationRefusedV1 plugin-source missing-import $name))))))))
(= (pyn:resolve-import $roots $name)
   (if (pym:module-name? $name) (pyn:import-paths $roots (str:split "." $name) "" ())
     (PythonTranslationRefusedV1 import-name $name $roots)))
(= (pyn:discover-imports $frontend $cache $roots $imports $ancestors (ResolvedSourcesV2 $sources $seen $resolutions))
   (if (== $imports ()) (ResolvedSourcesV2 $sources $seen $resolutions)
     (let ($name $rest) (decons-atom $imports)
       (case (pyn:resolve-import $roots $name)
         (((ImportFilesV1 $files)
           (let $pending (filter-atom $files $file (pyn:needs-visit? $ancestors $name $file))
             (case (pyn:discover $frontend $cache $roots $pending $ancestors
                   (ResolvedSourcesV2 $sources $seen (cons-atom (ImportResolutionV1 $name $files) $resolutions)))
             (((ResolvedSourcesV2 $parsed $available $choices)
               (pyn:discover-imports $frontend $cache $roots $rest $ancestors (ResolvedSourcesV2 $parsed $available $choices)))
              ($failure $failure)))))
          ($failure $failure))))))

(= (pyn:needs-visit? $ancestors $target (PythonFileV1 $module $_))
   (or (== $module $target) (== (filter-atom $ancestors $current (== $current $module)) ())))
(= (pyn:needs-visit? $_ $_ (PythonNamespaceV1 $_ $_)) True)
(= (pyn:namespace $name (ResolvedSourcesV2 $sources $seen $choices))
   (let $matching (filter-atom $sources $entry (let (PythonSourceV2 $name $_ $_) $entry True))
     (if (== $matching ())
       (ResolvedSourcesV2 (cons-atom (PythonSourceV2 $name (py:Module (LNil) (LNil)) ()) $sources) $seen $choices)
       (ResolvedSourcesV2 $sources $seen $choices))))

(= (pyn:resolved? $seen $name $path)
   (!= (filter-atom $seen $row (let (PluginSourceV1 $name $path $_) $row True)) ()))
(= (pyn:has-name? $seen $name)
   (!= (filter-atom $seen $row (let (PluginSourceV1 $name $_ $_) $row True)) ()))
(= (pyn:discover $frontend $cache $roots $files $ancestors $state)
   (if (== $files ()) $state
     (let ($file $rest) (decons-atom $files)
       (case $file
         (((PythonFileV1 $name $path)
           (case (pyn:visit $frontend $cache $roots $name $path $ancestors $state)
             (((ResolvedSourcesV2 $parsed $available $choices)
                (pyn:discover $frontend $cache $roots $rest $ancestors (ResolvedSourcesV2 $parsed $available $choices)))
              ($failure $failure))))
          ((PythonNamespaceV1 $name $_)
           (pyn:discover $frontend $cache $roots $rest $ancestors (pyn:namespace $name $state)))
          ($invalid $invalid))))))
(= (pyn:visit $frontend $cache $roots $name $path $ancestors (ResolvedSourcesV2 $sources $seen $choices))
   (if (!= (filter-atom $ancestors $module (== $module $name)) ())
     (PythonTranslationRefusedV1 import-cycle $path $ancestors)
     (if (pyn:resolved? $seen $name $path) (ResolvedSourcesV2 $sources $seen $choices)
       (if (pyn:has-name? $seen $name) (PythonTranslationRefusedV1 ambiguous-module $name $path)
         (case (fs:read-text-result $path 0 "raw")
           ((("ok" $text)
             (let* (($raw (PluginSourceV1 $name $path $text))
                    ($staged (pyn:stage $cache $raw)))
               (pyn:visit-ast $frontend $cache $roots $raw $staged $ancestors (ResolvedSourcesV2 $sources $seen $choices))))
            ($failure (PythonTranslationRefusedV1 plugin-source $path $failure))))))))
(= (pyn:visit-ast $frontend $cache $roots (PluginSourceV1 $name $path $text) $staged $ancestors
     (ResolvedSourcesV2 $sources $seen $choices))
   (case $staged
     (((PythonFileV1 $_ $snapshot)
       (let* (($parsed (pyn:ast $frontend $name $snapshot))
              ($_ (pyn:discard-source $staged)))
         (case $parsed
           (((PythonSourceV2 $_ $_ $_)
             (pyn:discover-imports $frontend $cache $roots (pyn:imports $parsed) (cons-atom $name $ancestors)
               (ResolvedSourcesV2 (cons-atom $parsed $sources)
                 (cons-atom (PluginSourceV1 $name $path $text) $seen) $choices)))
            ($failure $failure)))))
      ($failure $failure))))

(= (pyn:same-import? $roots (ImportResolutionV1 $name $files))
   (== (pyn:resolve-import $roots $name) (ImportFilesV1 $files)))
(= (pyn:recorded-artifact $cache $pointer $identity $roots)
   (case (python-to-metta:read-data $pointer)
     (((RootClosureV2 $files $choices $key $digest)
       (if (== (filter-atom $choices $choice (not (pyn:same-import? $roots $choice))) ())
         (case (pyn:snapshot $files ())
           (((PluginSourcesV1 $sources)
             (if (== (pyn:key $identity $sources) $key)
               (let $path (path:join $cache (str:concat $key ".metta"))
                 (case (fs:sha256-file $path)
                   (((fs:hashed-v1 $digest $_) (PythonCompiledArtifactV1 $path reused)) ($bad Refresh))))
               Refresh))
            ($unavailable Refresh)))
         Refresh))
      ($no-record Refresh))))
(= (pyn:save-discovery $cache $pointer $identity (ResolvedSourcesV2 $parsed $reverse-sources $choices))
   (let* (($sources (list:reverse $reverse-sources))
          ($key (pyn:key $identity $sources))
          ($path (path:join $cache (str:concat $key ".metta")))
          ($files (map-atom $sources $source
                    (let (PluginSourceV1 $module $origin $_) $source (PythonFileV1 $module $origin)))))
     (case (python-to-metta:compile (list:reverse $parsed))
       (((PythonTranslationV1 $code $flags)
         (let $text (python-to-metta:render (PythonTranslationV1 $code $flags))
           (case (sf:replace $path $text 384 False)
             ((True
                (case (sf:replace $pointer (repr (RootClosureV2 $files (unique-atom $choices) $key (str:sha256 $text))) 384 False)
                  ((True (PythonCompiledArtifactV1 $path compiled))
                   ($problem (PythonTranslationRefusedV1 closure-record $pointer $problem)))))
              ($failure (PythonTranslationRefusedV1 artifact $path $failure))))))
        ($failure $failure)))))
(= (python-to-metta:cached-root $frontend $name $file $cache $identity)
   (python-to-metta:cached-root $frontend $name $file ((path:dirname $file)) $cache $identity))
(= (python-to-metta:cached-root $frontend $name $file $roots $cache $identity)
   (let $pointer (path:join $cache (str:concat (str:sha256 (repr (PluginRootV2 $identity $name $file $roots))) ".closure"))
     (case (pyn:recorded-artifact $cache $pointer $identity $roots)
       ((Refresh
         (case (pyn:discover $frontend $cache $roots ((PythonFileV1 $name $file)) () (ResolvedSourcesV2 () () ()))
           (((ResolvedSourcesV2 $sources $seen $choices)
             (pyn:save-discovery $cache $pointer $identity (ResolvedSourcesV2 $sources $seen $choices)))
            ($failure $failure))))
        ($artifact $artifact)))))
