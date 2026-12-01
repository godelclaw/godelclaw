!(import! &self (library system))
!(import! &self (library str))
!(import! &self (library math))

(= (pys:argument $index)
   (let $value (system:arg $index)
     (if (== (get-type $value) String) $value (str:symbol->string $value))))
(= (pys:items (LNil)) ())
(= (pys:items (LCons $one $rest)) (cons-atom $one (pys:items $rest)))

;; The stage exports the CPython-style symbol table. Its scope code is above
;; the low flag bits. Keep semantic binding classes independent of flag bits.
(= (pys:scope-class $flags)
   (math:floor-div $flags 4096))
(= (pys:names $symbols $classes)
   (foldl-atom (pys:items $symbols) () $out $symbol
     (let (st:osym $name $flags) $symbol
       (if (!= (filter-atom $classes $class (== $class (pys:scope-class $flags))) ())
         (cons-atom $name $out) $out))))
(= (pys:scopes (st:otable $kind $name $line $symbols $children))
   (let $nested (foldl-atom (pys:items $children) () $out $child
                  (union-atom $out (pys:scopes $child)))
     (if (== $kind (st:function))
       (cons-atom (PythonFunctionScopeV1 $name $line (pys:names $symbols (1 5)) (pys:names $symbols (2 4))) $nested)
       $nested)))

(= (pys:refuse $failure)
   (let $_ (system:write stderr (str:concat (repr $failure) "\n")) (system:exit 1)))
(= (pys:validated $ast $scope $path)
   (case $scope
     (((st:otable (st:module) $_ $_ $_ $_)
       (case (python:core-of-ast $ast $path)
         (((c:code $_ $_ $_ $_ $_ $_ $_ $_ $_)
           (system:write stdout (str:concat (repr (PythonFrontendV1 $ast (pys:scopes $scope))) "\n")))
          ($failure (pys:refuse $failure)))))
      ($failure (pys:refuse $failure)))))
(= (pys:parse $path)
   (case (python:ast-of-file $path)
     (((py:Module $tree $ignores)
       (let $ast (py:Module $tree $ignores)
         (pys:validated $ast (python:scope-of-ast $ast) $path)))
      ($failure (pys:refuse $failure)))))

!(case ((pys:argument 0) (system:argc))
   ((("parse-source" 3)
     (let $core (pys:argument 1)
       (case (collapse (catch (import! &self $core)))
         (((true) (pys:parse (pys:argument 2)))
          ((True) (pys:parse (pys:argument 2)))
          ($failure (pys:refuse (PythonFrontendImportFailed $failure)))))))
    ($other (pys:refuse (PythonFrontendUsage "parse-source CORE SOURCE")))))
