!(import! &self (library json))
!(import! &self (library list))
!(import! &self (library proc))
!(import! &self (library str))

; Generic YAML-to-native value contract over libyaml --graph JSON output.
; Implements PyYAML safe_load (YAML 1.1) scalar resolution, alias DAG
; expansion, merge keys (<<), Python-exact duplicate-key overwrite semantics,
; and explicit refusals for cycles, unsafe/unsupported tags, and malformed
; scalars or merges.

; ---------------------------------------------------------------------------
; Public entrypoints
; ---------------------------------------------------------------------------

(= (yaml:load $decoder $file)
   (case (proc:run ($decoder "--graph" $file) ())
     (((proc:result (proc:exited 0) proc:normal $text ""
                    (proc:capture $length $length 0 0 proc:eof proc:eof $_))
       (yaml:load-graph (json:parse $text)))
      ($failure (YamlRefusedV1 decoder-failed $failure)))))

(= (yaml:load-graph $tree)
   (case $tree
     ((JsonNull (YamlValueV1 YamlNull))
      ((JsonArray ($root-id (JsonArray $nodes)))
       (if (yaml:valid-node-id? $nodes $root-id)
         (yaml:eval-node $nodes $root-id ())
         (YamlRefusedV1 invalid-graph $tree)))
      ($other (YamlRefusedV1 invalid-graph $other)))))

; ---------------------------------------------------------------------------
; Public value accessors and lossless tagged JSON serialization
; ---------------------------------------------------------------------------

(= (yaml:seq-items (YamlSeq $items)) $items)
(= (yaml:map-pairs (YamlMap $pairs)) $pairs)
(= (yaml:map-keys (YamlMap $pairs)) (yaml:pairs-keys $pairs ()))

(= (yaml:pairs-keys $pairs $acc)
   (if (== $pairs ())
     (list:reverse $acc)
     (let ($head $rest) (decons-atom $pairs)
       (case $head
         (((YamlPair $k $_) (yaml:pairs-keys $rest (cons-atom $k $acc)))
          ($_ (yaml:pairs-keys $rest $acc)))))))

(= (yaml:map-has? (YamlMap $pairs) $key)
   (yaml:pairs-has? $pairs $key))

(= (yaml:pairs-has? $pairs $key)
   (if (== $pairs ())
     False
     (let ($head $rest) (decons-atom $pairs)
       (case $head
         (((YamlPair $k $_)
           (if (yaml:key-eq? $k $key) True (yaml:pairs-has? $rest $key)))
          ($_ (yaml:pairs-has? $rest $key)))))))

(= (yaml:map-get (YamlMap $pairs) $key $default)
   (yaml:pairs-get $pairs $key $default))

(= (yaml:pairs-get $pairs $key $default)
   (if (== $pairs ())
     $default
     (let ($head $rest) (decons-atom $pairs)
       (case $head
         (((YamlPair $k $v)
           (if (yaml:key-eq? $k $key) $v (yaml:pairs-get $rest $key $default)))
          ($_ (yaml:pairs-get $rest $key $default)))))))

(= (yaml:to-tagged-json $value)
   (case $value
     ((YamlNull (JsonArray ("null")))
      ((YamlBool True) (JsonArray ("bool" true)))
      ((YamlBool False) (JsonArray ("bool" false)))
      ((YamlInt $n) (JsonArray ("int" (str:number->string $n))))
      ((YamlFloat $f) (JsonArray ("float" (str:number->string $f))))
      ((YamlFloatSpecial PosInf) (JsonArray ("float_special" "inf")))
      ((YamlFloatSpecial NegInf) (JsonArray ("float_special" "-inf")))
      ((YamlFloatSpecial NaN) (JsonArray ("float_special" "nan")))
      ((YamlStr $s) (JsonArray ("str" $s)))
      ((YamlSeq $items) (JsonArray ("seq" (JsonArray (yaml:seq-to-json $items ())))))
      ((YamlMap $pairs) (JsonArray ("map" (JsonArray (yaml:pairs-to-json $pairs ()))))))))

(= (yaml:seq-to-json $items $acc)
   (if (== $items ())
     (list:reverse $acc)
     (let ($head $rest) (decons-atom $items)
       (yaml:seq-to-json $rest (cons-atom (yaml:to-tagged-json $head) $acc)))))

(= (yaml:pairs-to-json $pairs $acc)
   (if (== $pairs ())
     (list:reverse $acc)
     (let ($head $rest) (decons-atom $pairs)
       (case $head
         (((YamlPair $k $v)
           (let $entry (JsonArray ((yaml:to-tagged-json $k) (yaml:to-tagged-json $v)))
             (yaml:pairs-to-json $rest (cons-atom $entry $acc)))))))))

(= (yaml:to-tagged-json-string $value)
   (json:stringify (yaml:to-tagged-json $value)))

; ---------------------------------------------------------------------------
; Python-exact YAML key equality & insertion-order map updates
; ---------------------------------------------------------------------------

(= (yaml:hashable? $value)
   (case $value
     (((YamlSeq $_) false)
      ((YamlMap $_) false)
      ($_ true))))

(= (yaml:numeric-key-value $value)
   (case $value
     (((YamlBool True) (YamlNumKey 1))
      ((YamlBool False) (YamlNumKey 0))
      ((YamlInt $n) (YamlNumKey $n))
      ((YamlFloat $f) (YamlNumKey $f))
      ($_ YamlNotNumKey))))

(= (yaml:key-eq? $a $b)
   (case (yaml:numeric-key-value $a)
     (((YamlNumKey $na)
       (case (yaml:numeric-key-value $b)
         (((YamlNumKey $nb) (== $na $nb))
          ($_ false))))
      ($_
       (case ($a $b)
         (((YamlNull YamlNull) true)
          (((YamlStr $sa) (YamlStr $sb)) (== $sa $sb))
          (((YamlFloatSpecial $fa) (YamlFloatSpecial $fb)) (== $fa $fb))
          ($_ false)))))))

(= (yaml:map-put $pairs $key $val)
   (yaml:map-put-walk $pairs $key $val ()))

(= (yaml:map-put-walk $pairs $key $val $prefix-rev)
   (if (== $pairs ())
     (list:reverse (cons-atom (YamlPair $key $val) $prefix-rev))
     (let ($head $rest) (decons-atom $pairs)
       (case $head
         (((YamlPair $k $_)
           (if (yaml:key-eq? $k $key)
             (yaml:rev-append $prefix-rev (cons-atom (YamlPair $k $val) $rest))
             (yaml:map-put-walk $rest $key $val (cons-atom $head $prefix-rev)))))))))

(= (yaml:rev-append $rev $tail)
   (if (== $rev ())
     $tail
     (let ($head $rest) (decons-atom $rev)
       (yaml:rev-append $rest (cons-atom $head $tail)))))

(= (yaml:append $left $right)
   (yaml:rev-append (list:reverse $left) $right))

; ---------------------------------------------------------------------------
; Graph navigation & cycle checks
; ---------------------------------------------------------------------------

(= (yaml:valid-node-id? $nodes $id)
   (if (== (get-type $id) Number)
     (and (>= $id 1) (<= $id (size-atom $nodes)))
     false))

(= (yaml:node-at $nodes $id)
   (index-atom $nodes (- $id 1)))

(= (yaml:member-int? $target $items)
   (if (== $items ())
     false
     (let ($head $rest) (decons-atom $items)
       (if (== $head $target) true (yaml:member-int? $target $rest)))))

(= (yaml:member-str? $target $items)
   (if (== $items ())
     false
     (let ($head $rest) (decons-atom $items)
       (if (== $head $target) true (yaml:member-str? $target $rest)))))

; ---------------------------------------------------------------------------
; Node evaluation
; ---------------------------------------------------------------------------

(= (yaml:eval-node $nodes $id $visiting)
   (if (not (yaml:valid-node-id? $nodes $id))
     (YamlRefusedV1 invalid-graph $id)
     (if (yaml:member-int? $id $visiting)
       (YamlRefusedV1 cyclic-alias $id)
       (let $next-visiting (cons-atom $id $visiting)
         (case (yaml:node-at $nodes $id)
           (((JsonArray ("scalar" $_ $raw-tag $plain-implicit $text))
             (let $tag (yaml:effective-scalar-tag $raw-tag $plain-implicit $text)
               (yaml:construct-scalar $tag $text)))
            ((JsonArray ("sequence" $raw-tag (JsonArray $items)))
             (let $tag (yaml:effective-collection-tag $raw-tag "tag:yaml.org,2002:seq")
               (if (== $tag "tag:yaml.org,2002:seq")
                 (yaml:eval-seq $nodes $items $next-visiting ())
                 (yaml:refuse-collection-tag $tag sequence))))
            ((JsonArray ("mapping" $raw-tag (JsonArray $pairs)))
             (let $tag (yaml:effective-collection-tag $raw-tag "tag:yaml.org,2002:map")
               (if (== $tag "tag:yaml.org,2002:map")
                 (case (yaml:flatten-pairs $nodes $pairs $next-visiting () ())
                   (((YamlFlatOk $flat-pairs)
                     (yaml:eval-map $nodes $flat-pairs $next-visiting ()))
                    ($refusal $refusal)))
                 (yaml:refuse-collection-tag $tag mapping))))
            ($other (YamlRefusedV1 invalid-graph $other))))))))

(= (yaml:effective-scalar-tag $raw-tag $plain-implicit $text)
   (if (or (== $raw-tag JsonNull) (== $raw-tag "!"))
     (if (== $plain-implicit true)
       (yaml:resolve-implicit-scalar-tag $text)
       "tag:yaml.org,2002:str")
     $raw-tag))

(= (yaml:effective-collection-tag $raw-tag $default-tag)
   (if (or (== $raw-tag JsonNull) (== $raw-tag "!"))
     $default-tag
     $raw-tag))

(= (yaml:known-tag? $tag)
   (yaml:member-str? $tag
     ("tag:yaml.org,2002:null" "tag:yaml.org,2002:bool" "tag:yaml.org,2002:int"
      "tag:yaml.org,2002:float" "tag:yaml.org,2002:str" "tag:yaml.org,2002:seq"
      "tag:yaml.org,2002:map")))

(= (yaml:refuse-collection-tag $tag $kind)
   (if (yaml:known-tag? $tag)
     (YamlRefusedV1 tag-node-mismatch ($tag $kind))
     (YamlRefusedV1 unsupported-tag $tag)))

(= (yaml:eval-seq $nodes $items $visiting $acc)
   (if (== $items ())
     (YamlValueV1 (YamlSeq (list:reverse $acc)))
     (let ($item-id $rest) (decons-atom $items)
       (case (yaml:eval-node $nodes $item-id $visiting)
         (((YamlValueV1 $val)
           (yaml:eval-seq $nodes $rest $visiting (cons-atom $val $acc)))
          ($refusal $refusal))))))

; ---------------------------------------------------------------------------
; Merge-key flattening (PyYAML SafeConstructor.flatten_mapping semantics)
; ---------------------------------------------------------------------------

(= (yaml:flatten-pairs $nodes $pairs $visiting $merge-acc $explicit-rev)
   (if (== $pairs ())
     (YamlFlatOk (yaml:append $merge-acc (list:reverse $explicit-rev)))
     (let ($pair $rest) (decons-atom $pairs)
       (case $pair
         (((JsonArray ($k-id $v-id))
           (if (or (not (yaml:valid-node-id? $nodes $k-id))
                   (not (yaml:valid-node-id? $nodes $v-id)))
             (YamlRefusedV1 invalid-graph $pair)
             (case (yaml:node-at $nodes $k-id)
               (((JsonArray ("scalar" $_ $k-raw-tag $k-plain $k-text))
                 (let $k-tag (yaml:effective-scalar-tag $k-raw-tag $k-plain $k-text)
                   (if (== $k-tag "tag:yaml.org,2002:merge")
                     (case (yaml:expand-merge-target $nodes $v-id $visiting)
                       (((YamlFlatOk $merged)
                         (yaml:flatten-pairs $nodes $rest $visiting
                           (yaml:append $merge-acc $merged) $explicit-rev))
                        ($refusal $refusal)))
                     (if (== $k-tag "tag:yaml.org,2002:value")
                       (yaml:flatten-pairs $nodes $rest $visiting $merge-acc
                         (cons-atom (YamlFlatPair ValueKey $k-text $v-id) $explicit-rev))
                       (yaml:flatten-pairs $nodes $rest $visiting $merge-acc
                         (cons-atom (YamlFlatPair NormalKey $k-id $v-id) $explicit-rev))))))
                ($_
                 (yaml:flatten-pairs $nodes $rest $visiting $merge-acc
                   (cons-atom (YamlFlatPair NormalKey $k-id $v-id) $explicit-rev)))))))
          ($bad (YamlRefusedV1 invalid-graph $bad)))))))

(= (yaml:expand-merge-target $nodes $v-id $visiting)
   (if (yaml:member-int? $v-id $visiting)
     (YamlRefusedV1 cyclic-alias $v-id)
     (let $next-visiting (cons-atom $v-id $visiting)
       (case (yaml:node-at $nodes $v-id)
         (((JsonArray ("mapping" $raw-tag (JsonArray $pairs)))
           (let $tag (yaml:effective-collection-tag $raw-tag "tag:yaml.org,2002:map")
             (if (== $tag "tag:yaml.org,2002:map")
               (yaml:flatten-pairs $nodes $pairs $next-visiting () ())
               (yaml:refuse-collection-tag $tag mapping))))
          ((JsonArray ("sequence" $raw-tag (JsonArray $items)))
           (let $tag (yaml:effective-collection-tag $raw-tag "tag:yaml.org,2002:seq")
             (if (== $tag "tag:yaml.org,2002:seq")
               (yaml:expand-merge-seq $nodes $items $next-visiting ())
               (yaml:refuse-collection-tag $tag sequence))))
          ($_ (YamlRefusedV1 invalid-merge $v-id)))))))

(= (yaml:expand-merge-seq $nodes $items $visiting $submerges-rev)
   (if (== $items ())
     (YamlFlatOk (yaml:concat-lists $submerges-rev ()))
     (let ($sub-id $rest) (decons-atom $items)
       (if (not (yaml:valid-node-id? $nodes $sub-id))
         (YamlRefusedV1 invalid-graph $sub-id)
         (if (yaml:member-int? $sub-id $visiting)
           (YamlRefusedV1 cyclic-alias $sub-id)
           (case (yaml:node-at $nodes $sub-id)
             (((JsonArray ("mapping" $raw-tag (JsonArray $pairs)))
               (let $tag (yaml:effective-collection-tag $raw-tag "tag:yaml.org,2002:map")
                 (if (== $tag "tag:yaml.org,2002:map")
                   (case (yaml:flatten-pairs $nodes $pairs (cons-atom $sub-id $visiting) () ())
                     (((YamlFlatOk $flat)
                       (yaml:expand-merge-seq $nodes $rest $visiting (cons-atom $flat $submerges-rev)))
                      ($refusal $refusal)))
                   (yaml:refuse-collection-tag $tag mapping))))
              ($_ (YamlRefusedV1 invalid-merge $sub-id)))))))))

; $submerges-rev is already in reversed sequence order (matching PyYAML's
; submerge.reverse()), so concatenating it left-to-right puts later mappings
; first and earlier mappings later (so earlier mappings win on key collisions).
(= (yaml:concat-lists $lists $acc)
   (if (== $lists ())
     $acc
     (let ($head $rest) (decons-atom $lists)
       (yaml:concat-lists $rest (yaml:append $acc $head)))))

(= (yaml:eval-map $nodes $flat-pairs $visiting $acc-map)
   (if (== $flat-pairs ())
     (YamlValueV1 (YamlMap $acc-map))
     (let ($entry $rest) (decons-atom $flat-pairs)
       (case $entry
         (((YamlFlatPair ValueKey $key-text $v-id)
           (case (yaml:eval-node $nodes $v-id $visiting)
             (((YamlValueV1 $val)
               (yaml:eval-map $nodes $rest $visiting
                 (yaml:map-put $acc-map (YamlStr $key-text) $val)))
              ($refusal $refusal))))
          ((YamlFlatPair NormalKey $k-id $v-id)
           (case (yaml:eval-node $nodes $k-id $visiting)
             (((YamlValueV1 $key)
               (if (yaml:hashable? $key)
                 (case (yaml:eval-node $nodes $v-id $visiting)
                   (((YamlValueV1 $val)
                     (yaml:eval-map $nodes $rest $visiting
                       (yaml:map-put $acc-map $key $val)))
                    ($refusal $refusal)))
                 (YamlRefusedV1 unhashable-key $key)))
              ($refusal $refusal)))))))))

; ---------------------------------------------------------------------------
; Stage 1: YAML 1.1 implicit scalar tag resolution (PyYAML Resolver parity)
; ---------------------------------------------------------------------------

(= (yaml:resolve-implicit-scalar-tag $text)
   (if (yaml:implicit-null? $text)
     "tag:yaml.org,2002:null"
     (if (yaml:implicit-bool? $text)
       "tag:yaml.org,2002:bool"
       (if (== $text "<<")
         "tag:yaml.org,2002:merge"
         (if (== $text "=")
           "tag:yaml.org,2002:value"
           (let $cps (str:python-codepoints $text)
             (if (yaml:implicit-float? $text $cps)
               "tag:yaml.org,2002:float"
               (if (yaml:implicit-int? $cps)
                 "tag:yaml.org,2002:int"
                 (if (yaml:implicit-timestamp? $cps)
                   "tag:yaml.org,2002:timestamp"
                   "tag:yaml.org,2002:str")))))))))

(= (yaml:implicit-null? $text)
   (yaml:member-str? $text ("" "~" "null" "Null" "NULL")))

(= (yaml:implicit-bool? $text)
   (yaml:member-str? $text
     ("yes" "Yes" "YES" "no" "No" "NO"
      "true" "True" "TRUE" "false" "False" "FALSE"
      "on" "On" "ON" "off" "Off" "OFF")))

(= (yaml:implicit-special-float? $text)
   (yaml:member-str? $text
     (".inf" ".Inf" ".INF" "+.inf" "+.Inf" "+.INF" "-.inf" "-.Inf" "-.INF"
      ".nan" ".NaN" ".NAN")))

; Codepoint predicates
(= (yaml:cp-digit? $c) (and (>= $c 48) (<= $c 57)))
(= (yaml:cp-digit19? $c) (and (>= $c 49) (<= $c 57)))
(= (yaml:cp-digit05? $c) (and (>= $c 48) (<= $c 53)))
(= (yaml:cp-oct? $c) (and (>= $c 48) (<= $c 55)))
(= (yaml:cp-bin? $c) (or (== $c 48) (== $c 49)))
(= (yaml:cp-hex? $c)
   (or (yaml:cp-digit? $c)
       (or (and (>= $c 65) (<= $c 70))
           (and (>= $c 97) (<= $c 102)))))
(= (yaml:cp-sign? $c) (or (== $c 43) (== $c 45)))
(= (yaml:cp-exp? $c) (or (== $c 69) (== $c 101)))
(= (yaml:cp-ws? $c) (or (== $c 32) (== $c 9)))

(= (yaml:strip-opt-sign $cps)
   (if (== $cps ())
     ()
     (let ($head $rest) (decons-atom $cps)
       (if (yaml:cp-sign? $head) $rest $cps))))

(= (yaml:skip-digits-us $cps)
   (if (== $cps ())
     ()
     (let ($head $rest) (decons-atom $cps)
       (if (or (yaml:cp-digit? $head) (== $head 95))
         (yaml:skip-digits-us $rest)
         $cps))))

(= (yaml:all-digits? $cps)
   (if (== $cps ())
     true
     (let ($head $rest) (decons-atom $cps)
       (if (yaml:cp-digit? $head) (yaml:all-digits? $rest) false))))

(= (yaml:all-bin-us? $cps)
   (if (== $cps ())
     true
     (let ($head $rest) (decons-atom $cps)
       (if (or (yaml:cp-bin? $head) (== $head 95)) (yaml:all-bin-us? $rest) false))))

(= (yaml:all-oct-us? $cps)
   (if (== $cps ())
     true
     (let ($head $rest) (decons-atom $cps)
       (if (or (yaml:cp-oct? $head) (== $head 95)) (yaml:all-oct-us? $rest) false))))

(= (yaml:all-hex-us? $cps)
   (if (== $cps ())
     true
     (let ($head $rest) (decons-atom $cps)
       (if (or (yaml:cp-hex? $head) (== $head 95)) (yaml:all-hex-us? $rest) false))))

(= (yaml:all-dec-us? $cps)
   (if (== $cps ())
     true
     (let ($head $rest) (decons-atom $cps)
       (if (or (yaml:cp-digit? $head) (== $head 95)) (yaml:all-dec-us? $rest) false))))

(= (yaml:opt-signed-exp-end? $cps)
   (if (== $cps ())
     true
     (let ($head $rest) (decons-atom $cps)
       (if (yaml:cp-exp? $head)
         (if (== $rest ())
           false
           (let ($sign $after-sign) (decons-atom $rest)
             (if (and (yaml:cp-sign? $sign) (not (== $after-sign ())))
               (yaml:all-digits? $after-sign)
               false)))
         false))))

; Match one :[0-5]?[0-9] group; returns (Some $remaining) or None.
(= (yaml:take-sexa-part $cps)
   (if (== $cps ())
     None
     (let ($colon $after) (decons-atom $cps)
       (if (or (not (== $colon 58)) (== $after ()))
         None
         (let ($d1 $r1) (decons-atom $after)
           (if (not (yaml:cp-digit? $d1))
             None
             (if (and (yaml:cp-digit05? $d1) (not (== $r1 ())))
               (let ($d2 $r2) (decons-atom $r1)
                 (if (yaml:cp-digit? $d2)
                   (Some $r2)
                   (Some $r1)))
               (Some $r1))))))))

; Match 1+ :[0-5]?[0-9] groups followed by end (for int) or .[0-9_]* (for float).
(= (yaml:sexa-int-tail? $cps $seen)
   (if (== $cps ())
     $seen
     (case (yaml:take-sexa-part $cps)
       (((Some $rest) (yaml:sexa-int-tail? $rest true))
        (None false)))))

(= (yaml:sexa-float-tail? $cps $seen)
   (if (== $cps ())
     false
     (let ($head $rest) (decons-atom $cps)
       (if (== $head 46)
         (if $seen (yaml:all-dec-us? $rest) false)
         (case (yaml:take-sexa-part $cps)
           (((Some $after) (yaml:sexa-float-tail? $after true))
            (None false)))))))

; Implicit float matcher
(= (yaml:implicit-float? $text $cps)
   (if (yaml:implicit-special-float? $text)
     true
     (if (yaml:leading-dot-float? $cps)
       true
       (let $body (yaml:strip-opt-sign $cps)
         (if (== $body ())
           false
           (let ($d0 $r0) (decons-atom $body)
             (if (not (yaml:cp-digit? $d0))
               false
               (let $after-int (yaml:skip-digits-us $r0)
                 (if (== $after-int ())
                   false
                   (let ($sep $r1) (decons-atom $after-int)
                     (if (== $sep 46)
                       (yaml:opt-signed-exp-end? (yaml:skip-digits-us $r1))
                       (if (== $sep 58)
                         (yaml:sexa-float-tail? $after-int false)
                         false))))))))))))

(= (yaml:leading-dot-float? $cps)
   (if (== $cps ())
     false
     (let ($dot $r0) (decons-atom $cps)
       (if (or (not (== $dot 46)) (== $r0 ()))
         false
         (let ($d0 $r1) (decons-atom $r0)
           (if (yaml:cp-digit? $d0)
             (yaml:opt-signed-exp-end? (yaml:skip-digits-us $r1))
             false))))))

; Implicit int matcher
(= (yaml:implicit-int? $cps)
   (let $body (yaml:strip-opt-sign $cps)
     (if (== $body ())
       false
       (let ($d0 $r0) (decons-atom $body)
         (if (== $d0 48)
           (if (== $r0 ())
             true
             (let ($d1 $r1) (decons-atom $r0)
               (if (== $d1 98)
                 (and (not (== $r1 ())) (yaml:all-bin-us? $r1))
                 (if (== $d1 120)
                   (and (not (== $r1 ())) (yaml:all-hex-us? $r1))
                   (yaml:all-oct-us? $r0)))))
           (if (yaml:cp-digit19? $d0)
             (let $after (yaml:skip-digits-us $r0)
               (if (== $after ())
                 true
                 (yaml:sexa-int-tail? $after false)))
             false))))))

; Implicit timestamp matcher (exact PyYAML Resolver regex)
(= (yaml:take-exact-digits $cps $n)
   (if (== $n 0)
     (Some $cps)
     (if (== $cps ())
       None
       (let ($c $rest) (decons-atom $cps)
         (if (yaml:cp-digit? $c)
           (yaml:take-exact-digits $rest (- $n 1))
           None)))))

(= (yaml:take-1-or-2-digits $cps)
   (if (== $cps ())
     None
     (let ($c1 $r1) (decons-atom $cps)
       (if (not (yaml:cp-digit? $c1))
         None
         (if (== $r1 ())
           (Some $r1)
           (let ($c2 $r2) (decons-atom $r1)
             (if (yaml:cp-digit? $c2)
               (Some $r2)
               (Some $r1))))))))

(= (yaml:take-char $cps $expected)
   (if (== $cps ())
     None
     (let ($c $rest) (decons-atom $cps)
       (if (== $c $expected) (Some $rest) None))))

(= (yaml:skip-ws $cps)
   (if (== $cps ())
     ()
     (let ($c $rest) (decons-atom $cps)
       (if (yaml:cp-ws? $c) (yaml:skip-ws $rest) $cps))))

(= (yaml:skip-digits $cps)
   (if (== $cps ())
     ()
     (let ($c $rest) (decons-atom $cps)
       (if (yaml:cp-digit? $c) (yaml:skip-digits $rest) $cps))))

(= (yaml:implicit-timestamp? $cps)
   (if (yaml:ts-date-only? $cps)
     true
     (yaml:ts-datetime? $cps)))

(= (yaml:ts-date-only? $cps)
   (case (yaml:take-exact-digits $cps 4)
     (((Some $r1)
       (case (yaml:take-char $r1 45)
         (((Some $r2)
           (case (yaml:take-exact-digits $r2 2)
             (((Some $r3)
               (case (yaml:take-char $r3 45)
                 (((Some $r4)
                   (case (yaml:take-exact-digits $r4 2)
                     (((Some ()) true)
                      ($_ false))))
                  ($_ false))))
              ($_ false))))
          ($_ false))))
      ($_ false))))

(= (yaml:ts-datetime? $cps)
   (case (yaml:take-exact-digits $cps 4)
     (((Some $r1)
       (case (yaml:take-char $r1 45)
         (((Some $r2)
           (case (yaml:take-1-or-2-digits $r2)
             (((Some $r3)
               (case (yaml:take-char $r3 45)
                 (((Some $r4)
                   (case (yaml:take-1-or-2-digits $r4)
                     (((Some $r5) (yaml:ts-after-date $r5))
                      ($_ false))))
                  ($_ false))))
              ($_ false))))
          ($_ false))))
      ($_ false))))

(= (yaml:ts-after-date $cps)
   (if (== $cps ())
     false
     (let ($c $rest) (decons-atom $cps)
       (if (or (== $c 84) (== $c 116))
         (yaml:ts-time $rest)
         (if (yaml:cp-ws? $c)
           (yaml:ts-time (yaml:skip-ws $rest))
           false)))))

(= (yaml:ts-time $cps)
   (case (yaml:take-1-or-2-digits $cps)
     (((Some $r1)
       (case (yaml:take-char $r1 58)
         (((Some $r2)
           (case (yaml:take-exact-digits $r2 2)
             (((Some $r3)
               (case (yaml:take-char $r3 58)
                 (((Some $r4)
                   (case (yaml:take-exact-digits $r4 2)
                     (((Some $r5) (yaml:ts-after-sec $r5))
                      ($_ false))))
                  ($_ false))))
              ($_ false))))
          ($_ false))))
      ($_ false))))

(= (yaml:ts-after-sec $cps)
   (if (== $cps ())
     true
     (let ($c $rest) (decons-atom $cps)
       (if (== $c 46)
         (yaml:ts-tz (yaml:skip-digits $rest))
         (yaml:ts-tz $cps)))))

(= (yaml:ts-tz $cps)
   (if (== $cps ())
     true
     (let $after-ws (yaml:skip-ws $cps)
       (if (== $after-ws ())
         false
         (let ($c $rest) (decons-atom $after-ws)
           (if (== $c 90)
             (== $rest ())
             (if (yaml:cp-sign? $c)
               (case (yaml:take-1-or-2-digits $rest)
                 (((Some ()) true)
                  ((Some $r1)
                   (case (yaml:take-char $r1 58)
                     (((Some $r2)
                       (case (yaml:take-exact-digits $r2 2)
                         (((Some ()) true)
                          ($_ false))))
                      ($_ false))))
                  ($_ false)))
               false)))))))

; ---------------------------------------------------------------------------
; Stage 2: Scalar construction (PyYAML SafeConstructor parity)
; ---------------------------------------------------------------------------

(= (yaml:construct-scalar $tag $text)
   (case $tag
     (("tag:yaml.org,2002:null" (YamlValueV1 YamlNull))
      ("tag:yaml.org,2002:str" (YamlValueV1 (YamlStr $text)))
      ("tag:yaml.org,2002:bool" (yaml:construct-bool $text))
      ("tag:yaml.org,2002:int" (yaml:construct-int $text))
      ("tag:yaml.org,2002:float" (yaml:construct-float $text))
      ("tag:yaml.org,2002:seq" (YamlRefusedV1 tag-node-mismatch ($tag scalar)))
      ("tag:yaml.org,2002:map" (YamlRefusedV1 tag-node-mismatch ($tag scalar)))
      ($other (YamlRefusedV1 unsupported-tag $other)))))

(= (yaml:construct-bool $text)
   (let $low (str:python-lower $text)
     (if (yaml:member-str? $low ("yes" "true" "on"))
       (YamlValueV1 (YamlBool True))
       (if (yaml:member-str? $low ("no" "false" "off"))
         (YamlValueV1 (YamlBool False))
         (YamlRefusedV1 invalid-scalar ("tag:yaml.org,2002:bool" $text))))))

(= (yaml:split-sign-str $text)
   (if (str:starts-with $text "-")
     (-1 (str:byte-slice $text 1 (str:byte-length $text)))
     (if (str:starts-with $text "+")
       (1 (str:byte-slice $text 1 (str:byte-length $text)))
       (1 $text))))

(= (yaml:construct-int $text)
   (let $clean (str:join "" (str:split "_" $text))
     (if (== $clean "")
       (YamlRefusedV1 invalid-scalar ("tag:yaml.org,2002:int" $text))
       (let ($sign $body) (yaml:split-sign-str $clean)
         (if (== $body "")
           (YamlRefusedV1 invalid-scalar ("tag:yaml.org,2002:int" $text))
           (if (== $body "0")
             (YamlValueV1 (YamlInt 0))
             (if (str:starts-with $body "0b")
               (yaml:finish-int $sign $text
                 (yaml:parse-radix (str:python-codepoints (str:byte-slice $body 2 (str:byte-length $body))) 2))
               (if (str:starts-with $body "0x")
                 (yaml:finish-int $sign $text
                   (yaml:parse-radix (str:python-codepoints (str:byte-slice $body 2 (str:byte-length $body))) 16))
                 (if (str:starts-with $body "0")
                   (yaml:finish-int $sign $text
                     (yaml:parse-radix (str:python-codepoints $body) 8))
                   (let $parts (str:split ":" $body)
                     (if (> (size-atom $parts) 1)
                       (yaml:finish-int $sign $text (yaml:parse-sexa-int-parts $parts 0))
                       (yaml:finish-int $sign $text (yaml:parse-dec-uint $body)))))))))))))

(= (yaml:finish-int $sign $raw $parsed)
   (case $parsed
     (((Some $mag)
       (YamlValueV1 (YamlInt (if (== $sign -1) (- 0 $mag) $mag))))
      (None (YamlRefusedV1 invalid-scalar ("tag:yaml.org,2002:int" $raw))))))

(= (yaml:digit-val $cp)
   (if (and (>= $cp 48) (<= $cp 57))
     (- $cp 48)
     (if (and (>= $cp 65) (<= $cp 70))
       (+ 10 (- $cp 65))
       (if (and (>= $cp 97) (<= $cp 102))
         (+ 10 (- $cp 97))
         -1))))

(= (yaml:parse-radix $cps $base)
   (if (== $cps ())
     None
     (yaml:parse-radix-loop $cps $base 0)))

(= (yaml:parse-radix-loop $cps $base $acc)
   (if (== $cps ())
     (Some $acc)
     (let ($c $rest) (decons-atom $cps)
       (let $d (yaml:digit-val $c)
         (if (and (>= $d 0) (< $d $base))
           (yaml:parse-radix-loop $rest $base (+ (* $acc $base) $d))
           None)))))

(= (yaml:parse-dec-uint $text)
   (let $cps (str:python-codepoints $text)
     (if (and (not (== $cps ())) (yaml:all-digits? $cps))
       (case (str:string->number $text)
         (((Error $_ $_) None)
          ($n (Some $n))))
       None)))

(= (yaml:parse-dec-sint $text)
   (if (== $text "")
     None
     (let ($sign $body) (yaml:split-sign-str $text)
       (case (yaml:parse-dec-uint $body)
         (((Some $mag) (Some (if (== $sign -1) (- 0 $mag) $mag)))
          (None None))))))

(= (yaml:parse-sexa-int-parts $parts $acc)
   (if (== $parts ())
     (Some $acc)
     (let ($head $rest) (decons-atom $parts)
       (case (yaml:parse-dec-sint $head)
         (((Some $part) (yaml:parse-sexa-int-parts $rest (+ (* $acc 60) $part)))
          (None None))))))

(= (yaml:construct-float $text)
   (let $clean (str:python-lower (str:join "" (str:split "_" $text)))
     (if (== $clean "")
       (YamlRefusedV1 invalid-scalar ("tag:yaml.org,2002:float" $text))
       (let ($sign $body) (yaml:split-sign-str $clean)
         (if (== $body "")
           (YamlRefusedV1 invalid-scalar ("tag:yaml.org,2002:float" $text))
           (if (yaml:member-str? $body (".inf" "inf" "infinity"))
             (YamlValueV1 (YamlFloatSpecial (if (== $sign -1) NegInf PosInf)))
             (if (yaml:member-str? $body (".nan" "nan"))
               (YamlValueV1 (YamlFloatSpecial NaN))
               (let $parts (str:split ":" $body)
                 (if (> (size-atom $parts) 1)
                   (yaml:parse-sexa-float-parts $parts $sign $text 0.0)
                   (yaml:parse-plain-float $body $sign $text))))))))))

(= (yaml:parse-plain-float $body $sign $raw)
   (if (or (str:starts-with $body "+") (str:starts-with $body "-"))
     (YamlRefusedV1 invalid-scalar ("tag:yaml.org,2002:float" $raw))
     (case (str:string->number $body)
       (((Error $_ (StrNumberOutOfRangeV1 $_))
         (YamlValueV1 (YamlFloatSpecial (if (== $sign -1) NegInf PosInf))))
        ((Error $_ $_)
         (YamlRefusedV1 invalid-scalar ("tag:yaml.org,2002:float" $raw)))
        ($num
         (case (catch (+ 0.0 $num))
           (((Error $_ $_)
             (YamlValueV1 (YamlFloatSpecial (if (== $sign -1) NegInf PosInf))))
            ($f
             (YamlValueV1 (YamlFloat (if (== $sign -1) (* -1.0 $f) $f)))))))))))

(= (yaml:parse-sexa-float-parts $parts $sign $raw $acc)
   (if (== $parts ())
     (YamlValueV1 (YamlFloat (if (== $sign -1) (* -1.0 $acc) $acc)))
     (let ($head $rest) (decons-atom $parts)
       (if (== $head "")
         (YamlRefusedV1 invalid-scalar ("tag:yaml.org,2002:float" $raw))
         (case (str:string->number $head)
           (((Error $_ (StrNumberOutOfRangeV1 $_))
             (YamlValueV1 (YamlFloatSpecial (if (== $sign -1) NegInf PosInf))))
            ((Error $_ $_)
             (YamlRefusedV1 invalid-scalar ("tag:yaml.org,2002:float" $raw)))
            ($num
             (case (catch (+ (* $acc 60.0) (+ 0.0 $num)))
               (((Error $_ $_)
                 (YamlValueV1 (YamlFloatSpecial (if (== $sign -1) NegInf PosInf))))
                ($next (yaml:parse-sexa-float-parts $rest $sign $raw $next)))))))))))
