; A catch-all case branch is a fresh variable wherever it runs. One equation
; is one clause, so a bare-variable branch whose variable an earlier pattern
; on the same path already bound matches only that value: the "anything else"
; branch silently stops matching and the case answers nothing. This unit reads
; every MeTTa file of the repository as tokens, builds each form's tree, and
; walks it in evaluation order: let* bindings and let bind in sequence, if and
; case branches are alternatives, collapse and lambdas keep their bindings
; inside. A catch-all that names its own scrutinee, or one an earlier
; catch-all bound from the same scrutinee, always matches and is not counted;
; a structured pattern naming a bound variable is an equality test and is not
; counted either. Fixture snippets show the walk finds a clash and accepts
; each of those forms.
!(import! &self ../native_test_support.metta)
!(import! &self (library re))
!(import! &self (library list))

!(bind! &cc-lexer (new-state (re:compile ";[^\n]*|\"(?:\\\\.|[^\"\\\\])*\"|[()]|[^\\s();\"]+")))
!(bind! &cc-reports (new-state ()))
!(bind! &cc-sources (new-state ()))

; Tokens: comments dropped, strings one token each (their text is not code).
(= (cc:tokens $text)
   (case (re:find-all (get-state &cc-lexer) $text)
     (((re:matches $matches) (cc:collect $matches $text ())) ($unlexed ()))))
(= (cc:collect $matches $text $done)
   (case $matches
     ((LNil (list:reverse $done))
      ((LCons $match $rest)
       (let $token (re:group-text $match $text 0)
         (cc:collect $rest $text
           (if (str:starts-with $token ";") $done
             (cons-atom (if (str:starts-with $token "\"") "\"str\"" $token) $done))))))))
; The top-level forms, built with an explicit stack: each frame is a reversed
; list of the children read so far.
(= (cc:forms $tokens) (cc:build $tokens (()) ()))
(= (cc:build $tokens $stack $forms)
   (if (== $tokens ()) (list:reverse $forms)
     (let* (($token (car-atom $tokens)) ($rest (cdr-atom $tokens)))
       (if (== $token "(") (cc:build $rest (cons-atom () $stack) $forms)
         (if (== $token ")")
           (let* (($done (list:reverse (car-atom $stack))) ($parents (cdr-atom $stack)))
             (if (== $parents ()) (cc:build $rest (()) $forms)
               (if (== (cdr-atom $parents) ())
                 (cc:build $rest $parents (cons-atom $done $forms))
                 (let $parent (cons-atom $done (car-atom $parents))
                   (cc:build $rest (cons-atom $parent (cdr-atom $parents)) $forms)))))
           (let $top (cons-atom $token (car-atom $stack))
             (cc:build $rest (cons-atom $top (cdr-atom $stack)) $forms)))))))

; A token: and evaluates both sides, so a list never reaches the string test.
(= (cc:var? $node) (if (== (get-metatype $node) Grounded) (and (str:starts-with $node "$") (!= $node "$_")) False))
(= (cc:list? $node) (== (get-metatype $node) Expression))
(= (cc:member? $x $items) (if (== $items ()) False (if (== (car-atom $items) $x) True (cc:member? $x (cdr-atom $items)))))
(= (cc:add $x $items) (if (cc:member? $x $items) $items (cons-atom $x $items)))
(= (cc:union $a $b) (if (== $a ()) $b (cc:union (cdr-atom $a) (cc:add (car-atom $a) $b))))
; Every variable a pattern names.
(= (cc:vars $node $out)
   (if (cc:list? $node)
     (if (== $node ()) $out (cc:vars (cdr-atom $node) (cc:vars (car-atom $node) $out)))
     (if (cc:var? $node) (cc:add $node $out) $out)))

(= (cc:report $where $name)
   (change-state! &cc-reports (cons-atom ($where $name) (get-state &cc-reports))))
(= (cc:source-of $where $name $default)
   (cc:lookup (get-state &cc-sources) ($where $name) $default))
(= (cc:lookup $rows $key $default)
   (if (== $rows ()) $default
     (let ($k $v) (car-atom $rows) (if (== $k $key) $v (cc:lookup (cdr-atom $rows) $key $default)))))
(= (cc:remember $where $name $scrutinee)
   (if (== (cc:source-of $where $name CcNone) CcNone)
     (change-state! &cc-sources (cons-atom (($where $name) $scrutinee) (get-state &cc-sources))) True))

; Walk an evaluated expression; answer the variables bound after it.
(= (cc:walk $node $bound $params $where)
   (if (not (cc:list? $node)) $bound
     (if (== $node ()) $bound
       (let $head (car-atom $node)
         (if (and (== $head "let*") (>= (size-atom $node) 3)) (cc:walk-let* $node $bound $params $where)
           (if (and (== $head "let") (>= (size-atom $node) 4))
             (let* (($b (cc:walk (index-atom $node 2) $bound $params $where))
                    ($b2 (cc:vars (index-atom $node 1) $b)))
               (cc:walk (index-atom $node 3) $b2 $params $where))
             (if (and (== $head "if") (>= (size-atom $node) 4))
               (let* (($b (cc:walk (index-atom $node 1) $bound $params $where))
                      ($then (cc:walk (index-atom $node 2) $b $params $where))
                      ($else (cc:walk (index-atom $node 3) $b $params $where)))
                 (cc:union $then $else))
               ; and evaluates both sides: index only a node long enough.
               (if (and (== $head "case") (>= (size-atom $node) 3))
                 (if (cc:list? (index-atom $node 2)) (cc:walk-case $node $bound $params $where) (cc:walk-all $node $bound $params $where))
                 (if (and (== $head "collapse") (>= (size-atom $node) 2))
                   (let $inner (cc:walk (index-atom $node 1) $bound $params $where) $bound)
                   (if (and (or (== $head "map-atom") (== $head "filter-atom")) (>= (size-atom $node) 4))
                     (let* (($b (cc:walk (index-atom $node 1) $bound $params $where))
                            ($lambda (cc:walk (index-atom $node 3) (cc:vars (index-atom $node 2) $b) $params $where)))
                       $b)
                     (cc:walk-all $node $bound $params $where)))))))))))
(= (cc:walk-all $nodes $bound $params $where)
   (if (== $nodes ()) $bound
     (let $b (cc:walk (car-atom $nodes) $bound $params $where)
       (cc:walk-all (cdr-atom $nodes) $b $params $where))))
(= (cc:walk-let* $node $bound $params $where)
   (let $b (cc:walk-bindings (index-atom $node 1) $bound $params $where)
     (cc:walk (index-atom $node 2) $b $params $where)))
(= (cc:walk-bindings $bindings $bound $params $where)
   (if (or (not (cc:list? $bindings)) (== $bindings ())) $bound
     (let $binding (car-atom $bindings)
       (if (and (cc:list? $binding) (== (size-atom $binding) 2))
         (let* (($b (cc:walk (index-atom $binding 1) $bound $params $where))
                ($b2 (cc:vars (index-atom $binding 0) $b)))
           (cc:walk-bindings (cdr-atom $bindings) $b2 $params $where))
         (cc:walk-bindings (cdr-atom $bindings) $bound $params $where)))))
(= (cc:walk-case $node $bound $params $where)
   (let* (($scrutinee (index-atom $node 1))
          ($b (cc:walk $scrutinee $bound $params $where))
          ($text (repr $scrutinee)))
     (cc:walk-branches (index-atom $node 2) $b $b $params $where $scrutinee $text)))
(= (cc:walk-branches $branches $b $out $params $where $scrutinee $text)
   (if (== $branches ()) $out
     (let $branch (car-atom $branches)
       (if (not (and (cc:list? $branch) (>= (size-atom $branch) 2)))
         (cc:walk-branches (cdr-atom $branches) $b $out $params $where $scrutinee $text)
         (let* (($pattern (index-atom $branch 0))
                ($checked (if (cc:var? $pattern)
                            (let $flagged (if (and (cc:member? $pattern $b)
                                                   (and (not (cc:member? $pattern $params))
                                                        (and (!= $pattern $scrutinee)
                                                             (!= (cc:source-of $where $pattern $text) $text))))
                                            (cc:report $where $pattern) True)
                              (cc:remember $where $pattern $text))
                            True))
                ($inner (cc:walk (index-atom $branch 1) (cc:vars $pattern $b) $params $where)))
           (cc:walk-branches (cdr-atom $branches) $b (cc:union $inner $out) $params $where $scrutinee $text))))))

; Each equation of a file, walked from its parameters.
(= (cc:form $form $where)
   (if (and (cc:list? $form) (and (== (size-atom $form) 3) (== (car-atom $form) "=")))
     (let $params (cc:vars (index-atom $form 1) ())
       (let $walked (cc:walk (index-atom $form 2) $params $params $where) True))
     True))
(= (cc:forms-of $forms $where $index)
   (if (== $forms ()) True
     (let $checked (cc:form (car-atom $forms) (str:concat $where (str:concat "#" (repr $index))))
       (cc:forms-of (cdr-atom $forms) $where (+ $index 1)))))
(= (cc:check-text $text $where) (cc:forms-of (cc:forms (cc:tokens $text)) $where 0))
(= (cc:clashes-in $text)
   (let* (($cleared (change-state! &cc-reports ())) ($done (cc:check-text $text "fixture")))
     (get-state &cc-reports)))

!(nt:require a-bound-catch-all-on-the-same-path-is-found
   (== (size-atom (cc:clashes-in "(= (f $x $y) (let* (($a (case $x ((1 one) ($bad two)))) ($b (case $y ((2 two) ($bad three))))) ($a $b)))")) 1))
!(nt:require benign-forms-are-accepted
   (and (and (== (cc:clashes-in "(= (f $rows) (case $rows (((Refused $why) none) ($rows $rows))))") ())
             (== (cc:clashes-in "(= (f $t) (let $a (case $t ((1 one) ($f many))) (case $t ((2 two) ($f $a)))))") ()))
        (and (and (== (cc:clashes-in "(= (f $file $before) (case $file (((File $d $i) (case $before (((File $d $i) same) ($other moved)))))))") ())
                  (== (cc:clashes-in "(= (f $x) (let $a (collapse (case $x ((1 one) ($bad two)))) (case $x ((2 two) ($bad three)))))") ()))
             (== (cc:clashes-in "(= (f $x $y) (if $x (case $y ((1 one) ($bad two))) (case $y ((2 two) ($bad three)))))") ()))))

; Every MeTTa file of the repository, outside build output.
(= (cc:directory? $path)
   (case (fs:metadata $path follow-observed)
     (((fs:info-v2 directory $size $identity $modified $changed $mode $blocks) True) ($not-a-directory False))))
(= (cc:files $dir)
   (let $entries (fs:entries $dir)
     (cc:files-in $dir $entries ())))
(= (cc:files-in $dir $entries $out)
   (if (== $entries ()) $out
     (let* (($name (car-atom $entries)) ($path (path:join $dir $name)))
       (if (str:starts-with $name ".") (cc:files-in $dir (cdr-atom $entries) $out)
         (if (cc:directory? $path)
           (if (or (== $name "runtime") (or (== $name "node_modules") (== $name "__pycache__")))
             (cc:files-in $dir (cdr-atom $entries) $out)
             (cc:files-in $dir (cdr-atom $entries) (list:append (cc:files $path) $out)))
           (cc:files-in $dir (cdr-atom $entries) (if (str:ends-with $name ".metta") (cons-atom $path $out) $out)))))))
!(let* (($repo (nt:required-env "TEST_REPOSITORY"))
        ($files (cc:files $repo))
        ($cleared (change-state! &cc-reports ()))
        ($walked (map-atom $files $file (cc:check-text (fs:read-text $file) (str:byte-slice $file (+ (str:byte-length $repo) 1) (str:byte-length $file)))))
        ($reports (get-state &cc-reports))
        ($shown (if (== $reports ()) True (println! (CATCH_ALL_CLASHES $reports)))))
   (nt:require no-catch-all-is-already-bound-on-its-path
     (and (> (size-atom $files) 300) (== $reports ()))))

!(println! UNIT_CASE_CATCH_ALLS_OK)
