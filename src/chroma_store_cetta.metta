; Narrow native SQLite-backed persistent vector collection contract.
;
; Provides synchronous, in-process persistence and exact cosine, squared-L2,
; and inner-product search over CeTTa's supported SQLite and tensor libraries.
; Domain logic (chunking, hashing, knowledge indexing, recall formatting,
; embeddings, and environment resolution) stays in the caller.
!(import! &self (library sqlite))
!(import! &self (library lib_tensor))
!(import! &self (library json))
!(import! &self (library fs))
!(import! &self (library path))
!(import! &self (library math))
!(import! &self (library str))
!(import! &self (library list))
!(import! &self (library re))

; ---------------------------------------------------------------------------
; Validation & scalar helpers
; ---------------------------------------------------------------------------

(= (chroma:busy-ms) 5000)

(= (chroma:valid-name? $name)
   (if (not (== (get-type $name) String))
     False
     (let $rx (re:compile "^[a-zA-Z0-9][a-zA-Z0-9._-]{1,510}[a-zA-Z0-9]$")
       (re:is-match $rx $name))))

(= (chroma:valid-space? $space)
   (or (== $space "l2") (or (== $space "cosine") (== $space "ip"))))

(= (chroma:finite-number? $v)
   (if (not (== (get-type $v) Number))
     False
     (not (or (isnan-math $v) (isinf-math $v)))))

(= (chroma:int-number? $v)
   (if (not (chroma:finite-number? $v))
     False
     (== (math:floor $v) $v)))

(= (chroma:positive-int? $v)
   (if (chroma:int-number? $v) (> $v 0) False))

(= (chroma:nonneg-int? $v)
   (if (chroma:int-number? $v) (>= $v 0) False))

(= (chroma:list-member? $x $xs)
   (if (== $xs ())
     False
     (if (== (car-atom $xs) $x)
       True
       (chroma:list-member? $x (cdr-atom $xs)))))

(= (chroma:all-distinct-strings? $xs $seen)
   (if (== $xs ())
     (ChromaOk True)
     (let $h (car-atom $xs)
       (if (not (== (get-type $h) String))
         (ChromaError invalid-argument "IDs must be strings")
         (if (chroma:list-member? $h $seen)
           (ChromaError duplicate-id (str:concat "Duplicate ID in batch: " $h))
           (chroma:all-distinct-strings? (cdr-atom $xs) (cons-atom $h $seen)))))))

(= (chroma:sqlite-error->chroma (sqlite:error $kind $code $msg $outcome))
   (let $primary (% $code 256)
     (if (or (== $primary 8) (or (== $primary 14) (== $kind io)))
       (ChromaError readonly-database $msg)
       (ChromaError storage-error $msg))))

; ---------------------------------------------------------------------------
; Typed metadata validation, JSON encoding/decoding, and patching
; ---------------------------------------------------------------------------

(= (chroma:scalar-kind $v)
   (case $v
     (((ChromaStr $s) (if (== (get-type $s) String) (ChromaOk "s") (ChromaError invalid-argument "ChromaStr expects String")))
      ((ChromaInt $n) (if (chroma:int-number? $n) (ChromaOk "i") (ChromaError invalid-argument "ChromaInt expects finite integer")))
      ((ChromaFloat $f) (if (chroma:finite-number? $f) (ChromaOk "f") (ChromaError invalid-argument "ChromaFloat expects finite number")))
      ((ChromaBool $b) (if (== (get-type $b) Bool) (ChromaOk "b") (ChromaError invalid-argument "ChromaBool expects Bool")))
      ($other (ChromaError invalid-argument "Unsupported metadata scalar value")))))

(= (chroma:check-list-items $items $expected-kind)
   (if (== $items ())
     (ChromaOk $expected-kind)
     (case (chroma:scalar-kind (car-atom $items))
       (((ChromaOk $k)
         (if (or (== $expected-kind "") (== $expected-kind $k))
           (chroma:check-list-items (cdr-atom $items) $k)
           (ChromaError invalid-argument "Metadata list values must have homogeneous scalar types")))
        ($err $err)))))

(= (chroma:validate-meta-val $val $allow-none)
   (case $val
     ((ChromaNone
       (if $allow-none
         (ChromaOk True)
         (ChromaError invalid-argument "Metadata value cannot be None in this operation")))
      ((ChromaList $items)
       (if (== $items ())
         (ChromaError invalid-argument "Metadata list value must be non-empty")
         (case (chroma:check-list-items $items "")
           (((ChromaOk $list-kind) (ChromaOk True))
            ($err $err)))))
      ($scalar
       (case (chroma:scalar-kind $scalar)
         (((ChromaOk $scalar-kind) (ChromaOk True))
          ($err $err)))))))

(= (chroma:validate-meta-pairs $pairs $allow-none)
   (if (== $pairs ())
     (ChromaOk True)
     (case (car-atom $pairs)
       ((($k $v)
         (if (not (== (get-type $k) String))
           (ChromaError invalid-argument "Metadata keys must be strings")
           (case (chroma:validate-meta-val $v $allow-none)
             (((ChromaOk True) (chroma:validate-meta-pairs (cdr-atom $pairs) $allow-none))
              ($err $err)))))
        ($bad (ChromaError invalid-argument "Malformed metadata entry"))))))

(= (chroma:validate-meta $meta $allow-none $allow-empty-dict)
   (case $meta
     ((ChromaNone (ChromaOk ChromaNone))
      ((ChromaMeta $pairs)
       (if (and (== $pairs ()) (not $allow-empty-dict))
         (ChromaError invalid-argument "Expected metadata to be a non-empty dict")
         (case (chroma:validate-meta-pairs $pairs $allow-none)
           (((ChromaOk True) (ChromaOk (ChromaMeta $pairs)))
            ($err $err)))))
      ($bad (ChromaError invalid-argument "Expected ChromaNone or ChromaMeta")))))

(= (chroma:scalar->json-raw $v)
   (case $v
     (((ChromaStr $s) (JsonString $s))
      ((ChromaInt $n) (JsonNumber (repr $n)))
      ((ChromaFloat $f) (JsonNumber (repr $f)))
      ((ChromaBool $b) (JsonBool $b)))))

(= (chroma:list-items->json $items)
   (if (== $items ())
     ()
     (cons-atom (chroma:scalar->json-raw (car-atom $items))
                (chroma:list-items->json (cdr-atom $items)))))

(= (chroma:meta-val->json $v)
   (case $v
     (((ChromaStr $s)
       (JsonObject ((JsonPair "t" (JsonString "s")) (JsonPair "v" (JsonString $s)))))
      ((ChromaInt $n)
       (JsonObject ((JsonPair "t" (JsonString "i")) (JsonPair "v" (JsonNumber (repr $n))))))
      ((ChromaFloat $f)
       (JsonObject ((JsonPair "t" (JsonString "f")) (JsonPair "v" (JsonNumber (repr $f))))))
      ((ChromaBool $b)
       (JsonObject ((JsonPair "t" (JsonString "b")) (JsonPair "v" (JsonBool $b)))))
      ((ChromaList $items)
       (let (ChromaOk $kind) (chroma:scalar-kind (car-atom $items))
         (JsonObject ((JsonPair "t" (JsonString "l"))
                      (JsonPair "k" (JsonString $kind))
                      (JsonPair "v" (JsonArray (chroma:list-items->json $items))))))))))

(= (chroma:meta-pairs->json-pairs $pairs)
   (if (== $pairs ())
     ()
     (let ($k $v) (car-atom $pairs)
       (cons-atom (JsonPair $k (chroma:meta-val->json $v))
                  (chroma:meta-pairs->json-pairs (cdr-atom $pairs))))))

(= (chroma:meta->sql $meta)
   (case $meta
     ((ChromaNone sqlite:null)
      ((ChromaMeta ()) sqlite:null)
      ((ChromaMeta $pairs)
       (json-stringify (JsonObject (chroma:meta-pairs->json-pairs $pairs)))))))

(= (chroma:json-raw->scalar $kind $jval)
   (case ($kind $jval)
     ((("s" (JsonString $s)) (ChromaStr $s))
      (("i" (JsonNumber $s)) (ChromaInt (str:string->number $s)))
      (("f" (JsonNumber $s)) (ChromaFloat (str:string->number $s)))
      (("b" (JsonBool $b)) (ChromaBool $b)))))

(= (chroma:json-array->list $kind $items)
   (if (== $items ())
     ()
     (cons-atom (chroma:json-raw->scalar $kind (car-atom $items))
                (chroma:json-array->list $kind (cdr-atom $items)))))

(= (chroma:json->meta-val $obj)
   (case (json-object-get $obj "t")
     (((JsonString "s")
       (let (JsonString $s) (json-object-get $obj "v") (ChromaStr $s)))
      ((JsonString "i")
       (let (JsonNumber $s) (json-object-get $obj "v") (ChromaInt (str:string->number $s))))
      ((JsonString "f")
       (let (JsonNumber $s) (json-object-get $obj "v") (ChromaFloat (str:string->number $s))))
      ((JsonString "b")
       (let (JsonBool $b) (json-object-get $obj "v") (ChromaBool $b)))
      ((JsonString "l")
       (let* (((JsonString $k) (json-object-get $obj "k"))
              ((JsonArray $items) (json-object-get $obj "v")))
         (ChromaList (chroma:json-array->list $k $items)))))))

(= (chroma:json-pairs->meta-pairs $jpairs)
   (if (== $jpairs ())
     ()
     (let (JsonPair $k $v) (car-atom $jpairs)
       (cons-atom ($k (chroma:json->meta-val $v))
                  (chroma:json-pairs->meta-pairs (cdr-atom $jpairs))))))

(= (chroma:sql->meta $sqlval)
   (case $sqlval
     ((sqlite:null ChromaNone)
      ($text
       (case (json-parse $text)
         (((JsonObject $jpairs)
           (if (== $jpairs ())
             ChromaNone
             (ChromaMeta (chroma:json-pairs->meta-pairs $jpairs))))
          ($other ChromaNone)))))))

(= (chroma:meta-remove-key $pairs $key)
   (if (== $pairs ())
     ()
     (let ($k $v) (car-atom $pairs)
       (if (== $k $key)
         (chroma:meta-remove-key (cdr-atom $pairs) $key)
         (cons-atom ($k $v) (chroma:meta-remove-key (cdr-atom $pairs) $key))))))

(= (chroma:meta-apply-pairs $base $patch)
   (if (== $patch ())
     $base
     (let* ((($k $v) (car-atom $patch))
            ($without (chroma:meta-remove-key $base $k))
            ($next (if (== $v ChromaNone)
                     $without
                     (list:append $without (($k $v))))))
       (chroma:meta-apply-pairs $next (cdr-atom $patch)))))

(= (chroma:meta-merge $old $patch)
   (case $patch
     ((ChromaNone $old)
      ((ChromaMeta $ppairs)
       (let* (($base (case $old (((ChromaMeta $bp) $bp) ($other ()))))
              ($merged (chroma:meta-apply-pairs $base $ppairs)))
         (if (== $merged ()) ChromaNone (ChromaMeta $merged)))))))

(= (chroma:meta-get $meta $key)
   (case $meta
     ((ChromaNone ChromaNone)
      ((ChromaMeta $pairs) (chroma:pairs-get $pairs $key)))))

(= (chroma:pairs-get $pairs $key)
   (if (== $pairs ())
     ChromaNone
     (let ($k $v) (car-atom $pairs)
       (if (== $k $key) $v (chroma:pairs-get (cdr-atom $pairs) $key)))))

(= (chroma:meta-has-key? $meta $key)
   (not (== (chroma:meta-get $meta $key) ChromaNone)))

; ---------------------------------------------------------------------------
; Vector normalization & exact distance calculation (supports zero vectors)
; ---------------------------------------------------------------------------

(= (chroma:check-numbers $xs)
   (if (== $xs ())
     (ChromaOk True)
     (if (chroma:finite-number? (car-atom $xs))
       (chroma:check-numbers (cdr-atom $xs))
       (ChromaError invalid-argument "Embeddings must contain only finite numbers"))))

(= (chroma:coerce-vector $vec)
   (case (tensor:shape $vec)
     ((($dim)
       (if (and (> $dim 0) (== (tensor:dtype $vec) f64))
         (case (chroma:check-numbers (tensor:to-expr $vec))
           (((ChromaOk True) (ChromaOk ($dim $vec)))
            ($err (ChromaError invalid-argument "Embeddings must not contain NaN or Infinity values"))))
         (ChromaError invalid-argument "Embedding tensor must be non-empty 1D f64")))
      ($not-tensor
       (if (not (== (get-metatype $vec) Expression))
         (ChromaError invalid-argument "Embedding must be a 1D tensor or numeric tuple")
         (let $dim (size-atom $vec)
           (if (== $dim 0)
             (ChromaError invalid-argument "Embedding must be non-empty")
             (case (chroma:check-numbers $vec)
               (((ChromaOk True)
                 (case (tensor:from f64 ($dim) $vec)
                   (((TensorFailure $why) (ChromaError invalid-argument (str:concat "Invalid embedding vector: " (repr $why))))
                    ($t (ChromaOk ($dim $t))))))
                ($err $err))))))))))

(= (chroma:coerce-vectors $vecs $expected-dim)
   (if (== $vecs ())
     (ChromaOk ($expected-dim ()))
     (case (chroma:coerce-vector (car-atom $vecs))
       (((ChromaOk ($dim $t))
         (if (and (not (== $expected-dim ChromaNone)) (not (== $expected-dim $dim)))
           (ChromaError dimension-mismatch
             (str:join "" ("Collection expecting embedding with dimension of " (repr $expected-dim) ", got " (repr $dim))))
           (case (chroma:coerce-vectors (cdr-atom $vecs) $dim)
             (((ChromaOk ($final-dim $rest)) (ChromaOk ($final-dim (cons-atom $t $rest))))
              ($err $err)))))
        ($err $err)))))

(= (chroma:distance $space $q $qnorm $v)
   (case $space
     (("l2"
       (let $diff (tensor:add $q (tensor:scale $v -1.0))
         (tensor:dot $diff $diff)))
      ("ip"
       (- 1.0 (tensor:dot $q $v)))
      ("cosine"
       (let $vnorm (tensor:norm $v)
         (if (or (<= $qnorm 0.0) (<= $vnorm 0.0))
           1.0
           (- 1.0 (/ (tensor:dot $q $v) (* $qnorm $vnorm)))))))))

; ---------------------------------------------------------------------------
; Where filter validation & evaluation
; ---------------------------------------------------------------------------

(= (chroma:validate-where-list $fs)
   (if (== $fs ())
     (ChromaOk True)
     (case (chroma:validate-where (car-atom $fs))
       (((ChromaOk True) (chroma:validate-where-list (cdr-atom $fs)))
        ($err $err)))))

(= (chroma:validate-where $where)
   (case $where
     ((ChromaWhereNone (ChromaOk True))
      ((ChromaEq $key $val)
       (if (not (== (get-type $key) String))
         (ChromaError invalid-where "Filter key must be a string")
         (case (chroma:scalar-kind $val)
           (((ChromaOk $sk) (ChromaOk True))
            ($err (ChromaError invalid-where "Filter equality operand must be a scalar"))))))
      ((ChromaAnd $fs)
       (if (== $fs ())
         (ChromaError invalid-where "$and requires a non-empty filter list")
         (chroma:validate-where-list $fs)))
      ((ChromaOr $fs)
       (if (== $fs ())
         (ChromaError invalid-where "$or requires a non-empty filter list")
         (chroma:validate-where-list $fs)))
      ($other (ChromaError invalid-where "Unsupported where filter operator")))))

(= (chroma:eval-where $meta $where)
   (case $where
     ((ChromaWhereNone True)
      ((ChromaEq $key $val) (== (chroma:meta-get $meta $key) $val))
      ((ChromaAnd $fs) (chroma:eval-and $meta $fs))
      ((ChromaOr $fs) (chroma:eval-or $meta $fs)))))

(= (chroma:eval-and $meta $fs)
   (if (== $fs ())
     True
     (if (chroma:eval-where $meta (car-atom $fs))
       (chroma:eval-and $meta (cdr-atom $fs))
       False)))

(= (chroma:eval-or $meta $fs)
   (if (== $fs ())
     False
     (if (chroma:eval-where $meta (car-atom $fs))
       True
       (chroma:eval-or $meta (cdr-atom $fs)))))

; ---------------------------------------------------------------------------
; Schema initialization & read-only bootstrap from empty upstream chroma.sqlite3
; ---------------------------------------------------------------------------

(= (chroma:schema-statements)
   ((sqlite:statement
      "CREATE TABLE IF NOT EXISTS cetta_chroma_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)"
      ())
    (sqlite:statement
      "CREATE TABLE IF NOT EXISTS cetta_chroma_collections (name TEXT PRIMARY KEY, space TEXT NOT NULL, sync_threshold INTEGER NOT NULL, dimension INTEGER, metadata_json TEXT)"
      ())
    (sqlite:statement
      "CREATE TABLE IF NOT EXISTS cetta_chroma_items (seq_id INTEGER PRIMARY KEY AUTOINCREMENT, collection_name TEXT NOT NULL, item_id TEXT NOT NULL, document TEXT, metadata_json TEXT, embedding BLOB NOT NULL, UNIQUE(collection_name, item_id))"
      ())
    (sqlite:statement
      "CREATE INDEX IF NOT EXISTS idx_cetta_chroma_items_col_seq ON cetta_chroma_items(collection_name, seq_id)"
      ())
    (sqlite:statement
      "INSERT OR IGNORE INTO cetta_chroma_meta (key, value) VALUES ('schema_version', '1')"
      ())))

(= (chroma:upstream-meta-row->pair ($key $sval $ival $fval $bval))
   (if (not (== $sval sqlite:null))
     ($key (ChromaStr $sval))
     (if (not (== $ival sqlite:null))
       ($key (ChromaInt $ival))
       (if (not (== $fval sqlite:null))
         ($key (ChromaFloat $fval))
         (if (not (== $bval sqlite:null))
           ($key (ChromaBool (if (== $bval 0) False True)))
           ($key ChromaNone))))))

(= (chroma:upstream-meta-rows->pairs $rows)
   (if (== $rows ())
     ()
     (let ($k $v) (chroma:upstream-meta-row->pair (car-atom $rows))
       (if (== $v ChromaNone)
         (chroma:upstream-meta-rows->pairs (cdr-atom $rows))
         (cons-atom ($k $v) (chroma:upstream-meta-rows->pairs (cdr-atom $rows)))))))

(= (chroma:extract-schema-config $schema-str)
   (if (or (== $schema-str sqlite:null) (not (== (get-type $schema-str) String)))
     ("l2" 1000)
     (case (catch (json-parse $schema-str))
       (((JsonObject $root)
         (let* (($keys (json-object-get (JsonObject $root) "keys"))
                ($emb (case $keys (((JsonObject $kp) (json-object-get $keys "#embedding")) ($kother JsonNull))))
                ($fl (case $emb (((JsonObject $ep) (json-object-get $emb "float_list")) ($eother JsonNull))))
                ($vi (case $fl (((JsonObject $fp) (json-object-get $fl "vector_index")) ($fother JsonNull))))
                ($cfg (case $vi (((JsonObject $vp) (json-object-get $vi "config")) ($vother JsonNull))))
                ($sp (case $cfg (((JsonObject $cp) (case (json-object-get $cfg "space") (((JsonString $s) $s) ($sother "l2")))) ($cother "l2"))))
                ($hnsw (case $cfg (((JsonObject $cp2) (json-object-get $cfg "hnsw")) ($cother2 JsonNull))))
                ($st (case $hnsw (((JsonObject $hp) (case (json-object-get $hnsw "sync_threshold") (((JsonNumber $n) (str:string->number $n)) ($nother 1000)))) ($hother 1000)))))
           ($sp $st)))
        ($other ("l2" 1000))))))

(= (chroma:upstream-collection-stmts $upstream-path $col-rows)
   (if (== $col-rows ())
     (ChromaOk ())
     (let* ((($cid $cname $cdim $cschema) (car-atom $col-rows))
            ($mres (sqlite:observe $upstream-path
                     "SELECT key, str_value, int_value, float_value, bool_value FROM collection_metadata WHERE collection_id = ? ORDER BY key"
                     ($cid) (chroma:busy-ms))))
       (case $mres
         (((sqlite:result $mcols $mrows $mchg $mlast)
           (let* (($pairs (chroma:upstream-meta-rows->pairs $mrows))
                  ($meta (if (== $pairs ()) ChromaNone (ChromaMeta $pairs)))
                  (($schema-space $schema-st) (chroma:extract-schema-config $cschema))
                  ($space (case (chroma:meta-get $meta "hnsw:space")
                            (((ChromaStr $s) (if (chroma:valid-space? $s) $s $schema-space))
                             ($sp-other $schema-space))))
                  ($sync-th (case (chroma:meta-get $meta "hnsw:sync_threshold")
                              (((ChromaInt $n) (if (> $n 0) $n $schema-st))
                               ($st-other $schema-st))))
                  ($dim-sql (if (== $cdim sqlite:null) sqlite:null $cdim))
                  ($stmt (sqlite:statement
                           "INSERT OR IGNORE INTO cetta_chroma_collections (name, space, sync_threshold, dimension, metadata_json) VALUES (?, ?, ?, ?, ?)"
                           ($cname $space $sync-th $dim-sql (chroma:meta->sql $meta)))))
             (case (chroma:upstream-collection-stmts $upstream-path (cdr-atom $col-rows))
               (((ChromaOk $rest) (ChromaOk (cons-atom $stmt $rest)))
                ($err $err)))))
          ($err (chroma:sqlite-error->chroma $err)))))))

(= (chroma:bootstrap-from-upstream $upstream-path $native-path)
   (case (sqlite:observe $upstream-path "SELECT count(*) FROM embeddings" () (chroma:busy-ms))
     (((sqlite:result $ccols (($count)) $cchg $clast)
       (if (> $count 0)
         (ChromaError incompatible-upstream-populated-state
           (str:join "" ("Upstream chroma.sqlite3 contains " (repr $count) " embeddings; populated upstream stores keep flushed vectors in HNSWlib binary/pickle segments and require record-level export/import")))
         (case (sqlite:observe $upstream-path
                 "SELECT id, name, dimension, schema_str FROM collections ORDER BY name"
                 () (chroma:busy-ms))
           (((sqlite:result $qcols $col-rows $qchg $qlast)
             (case (chroma:upstream-collection-stmts $upstream-path $col-rows)
               (((ChromaOk $cstmts)
                 (let $all-stmts (list:append (chroma:schema-statements) $cstmts)
                   (case (sqlite:transaction $native-path "immediate" $all-stmts (chroma:busy-ms))
                     (((sqlite:committed $cres) (ChromaOk (ChromaClient $native-path)))
                      ($err (chroma:sqlite-error->chroma $err))))))
                ($err $err))))
            ($err (chroma:sqlite-error->chroma $err))))))
      ($err (chroma:sqlite-error->chroma $err)))))

(= (chroma:open $dir)
   (if (or (not (== (get-type $dir) String)) (== $dir ""))
     (ChromaError invalid-argument "Store directory path must be a non-empty string")
     (let* (($mk (if (fs:exists $dir) () (fs:make-directories $dir 493)))
            ($mk-ok (== $mk ())))
       (if (not $mk-ok)
         (ChromaError readonly-database (str:concat "Cannot create store directory: " $dir))
         (let* (($native-path (path:join $dir "cetta_chroma.sqlite3"))
                ($upstream-path (path:join $dir "chroma.sqlite3")))
           (if (and (not (fs:exists $native-path)) (fs:exists $upstream-path))
             (chroma:bootstrap-from-upstream $upstream-path $native-path)
             (case (sqlite:transaction $native-path "immediate" (chroma:schema-statements) (chroma:busy-ms))
               (((sqlite:committed $cres) (ChromaOk (ChromaClient $native-path)))
                ($err (chroma:sqlite-error->chroma $err))))))))))

; ---------------------------------------------------------------------------
; Collection lifecycle & metadata/configuration management
; ---------------------------------------------------------------------------

(= (chroma:load-collection-row $db $name)
   (case (sqlite:query $db
           "SELECT name, space, sync_threshold, dimension, metadata_json FROM cetta_chroma_collections WHERE name = ?"
           ($name) (chroma:busy-ms))
     (((sqlite:result $ecols () $echg $elast) (ChromaError collection-not-found (str:concat "Collection does not exist: " $name)))
      ((sqlite:result $rcols (($n $sp $st $dim $mjson)) $rchg $rlast)
       (let $dim-val (if (== $dim sqlite:null) ChromaNone $dim)
         (ChromaOk ($n $sp $st $dim-val (chroma:sql->meta $mjson)))))
      ($err (chroma:sqlite-error->chroma $err)))))

(= (chroma:get-collection (ChromaClient $db) $name $embedding-function)
   (if (not (== $embedding-function ChromaNone))
     (ChromaError unsupported-embedding-function "Custom embedding_function is not supported; pass ChromaNone")
     (if (not (chroma:valid-name? $name))
       (ChromaError invalid-argument (str:concat "Invalid collection name: " (repr $name)))
       (case (chroma:load-collection-row $db $name)
         (((ChromaOk $loaded) (ChromaOk (ChromaCollection $db $name)))
          ($err $err))))))

(= (chroma:get-or-create-collection (ChromaClient $db) $name $metadata $embedding-function)
   (if (not (== $embedding-function ChromaNone))
     (ChromaError unsupported-embedding-function "Custom embedding_function is not supported; pass ChromaNone")
     (if (not (chroma:valid-name? $name))
       (ChromaError invalid-argument (str:concat "Invalid collection name: " (repr $name)))
       (case (chroma:validate-meta $metadata False False)
         (((ChromaOk $valid-meta)
           (case (chroma:load-collection-row $db $name)
             (((ChromaOk $loaded) (ChromaOk (ChromaCollection $db $name)))
              ((ChromaError collection-not-found $not-found-msg)
               (let* (($space-val (chroma:meta-get $valid-meta "hnsw:space"))
                      ($space-res (case $space-val
                                    ((ChromaNone (ChromaOk "l2"))
                                     ((ChromaStr $s)
                                      (if (chroma:valid-space? $s)
                                        (ChromaOk $s)
                                        (ChromaError invalid-space (str:concat "Unsupported hnsw:space: " $s))))
                                     ($bad (ChromaError invalid-space "hnsw:space must be a string")))))
                      ($st-val (chroma:meta-get $valid-meta "hnsw:sync_threshold"))
                      ($st-res (case $st-val
                                 ((ChromaNone (ChromaOk 1000))
                                  ((ChromaInt $n)
                                   (if (> $n 0)
                                     (ChromaOk $n)
                                     (ChromaError invalid-argument "hnsw:sync_threshold must be > 0")))
                                  ($bad (ChromaError invalid-argument "hnsw:sync_threshold must be a positive integer"))))))
                 (case $space-res
                   (((ChromaError $sc $sm) (ChromaError $sc $sm))
                    ((ChromaOk $space)
                     (case $st-res
                       (((ChromaError $tc $tm) (ChromaError $tc $tm))
                        ((ChromaOk $st)
                         (let $stmt (sqlite:statement
                                      "INSERT OR IGNORE INTO cetta_chroma_collections (name, space, sync_threshold, dimension, metadata_json) VALUES (?, ?, ?, NULL, ?)"
                                      ($name $space $st (chroma:meta->sql $valid-meta)))
                           (case (sqlite:transaction $db "immediate" ($stmt) (chroma:busy-ms))
                             (((sqlite:committed $cres) (ChromaOk (ChromaCollection $db $name)))
                              ($err (chroma:sqlite-error->chroma $err)))))))))))))
              ($err $err))))
          ($err $err))))))

(= (chroma:collection-metadata (ChromaCollection $db $name))
   (case (chroma:load-collection-row $db $name)
     (((ChromaOk ($cn $csp $cst $cdim $meta)) (ChromaOk $meta))
      ($err $err))))

(= (chroma:collection-config (ChromaCollection $db $name))
   (case (chroma:load-collection-row $db $name)
     (((ChromaOk ($cn $space $st $dim $cmeta)) (ChromaOk (ChromaConfig $space $st $dim)))
      ($err $err))))

(= (chroma:modify (ChromaCollection $db $name) $new-config $new-metadata)
   (case (chroma:load-collection-row $db $name)
     (((ChromaOk ($cn $cur-space $cur-st $cur-dim $cur-meta))
       (let* (($st-res (case $new-config
                         ((ChromaNone (ChromaOk $cur-st))
                          ((ChromaModifyConfig $st)
                           (if (chroma:positive-int? $st)
                             (ChromaOk $st)
                             (ChromaError invalid-argument "sync_threshold must be a positive integer")))
                          ($bad (ChromaError invalid-argument "Invalid modify configuration")))))
              ($meta-res (case $new-metadata
                           ((ChromaNone (ChromaOk $cur-meta))
                            ($m (case (chroma:validate-meta $m False False)
                                  (((ChromaOk $vm)
                                    (if (chroma:meta-has-key? $vm "hnsw:space")
                                      (ChromaError immutable-space "Changing the distance function of a collection once it is created is not supported")
                                      (ChromaOk $vm)))
                                   ($err $err))))))))
         (case $st-res
           (((ChromaError $sc $sm) (ChromaError $sc $sm))
            ((ChromaOk $next-st)
             (case $meta-res
               (((ChromaError $mc $mm) (ChromaError $mc $mm))
                ((ChromaOk $next-meta)
                 (let $stmt (sqlite:statement
                              "UPDATE cetta_chroma_collections SET sync_threshold = ?, metadata_json = ? WHERE name = ?"
                              ($next-st (chroma:meta->sql $next-meta) $name))
                   (case (sqlite:transaction $db "immediate" ($stmt) (chroma:busy-ms))
                     (((sqlite:committed $cres) (ChromaOk True))
                      ($err (chroma:sqlite-error->chroma $err)))))))))))))
      ($err $err))))

(= (chroma:count (ChromaCollection $db $name))
   (case (chroma:load-collection-row $db $name)
     (((ChromaOk $loaded)
       (case (sqlite:query $db
               "SELECT count(*) FROM cetta_chroma_items WHERE collection_name = ?"
               ($name) (chroma:busy-ms))
         (((sqlite:result $ccols (($n)) $cchg $clast) (ChromaOk $n))
          ($err (chroma:sqlite-error->chroma $err)))))
      ($err $err))))

; ---------------------------------------------------------------------------
; Batch field normalization for add / upsert / update
; ---------------------------------------------------------------------------

(= (chroma:repeat-none $n)
   (if (<= $n 0) () (cons-atom ChromaNone (chroma:repeat-none (- $n 1)))))

(= (chroma:normalize-docs $docs $count)
   (if (== $docs ChromaNone)
     (ChromaOk (chroma:repeat-none $count))
     (if (not (== (size-atom $docs) $count))
       (ChromaError invalid-argument "documents length must match ids length")
       (chroma:check-docs $docs))))

(= (chroma:check-docs $docs)
   (if (== $docs ())
     (ChromaOk ())
     (let $h (car-atom $docs)
       (if (or (== $h ChromaNone) (== (get-type $h) String))
         (case (chroma:check-docs (cdr-atom $docs))
           (((ChromaOk $rest) (ChromaOk (cons-atom $h $rest)))
            ($err $err)))
         (ChromaError invalid-argument "Each document must be a String or ChromaNone")))))

(= (chroma:normalize-metas $metas $count $allow-none-val)
   (if (== $metas ChromaNone)
     (ChromaOk (chroma:repeat-none $count))
     (if (not (== (size-atom $metas) $count))
       (ChromaError invalid-argument "metadatas length must match ids length")
       (chroma:check-metas $metas $allow-none-val))))

(= (chroma:check-metas $metas $allow-none-val)
   (if (== $metas ())
     (ChromaOk ())
     (case (chroma:validate-meta (car-atom $metas) $allow-none-val False)
       (((ChromaOk $m)
         (case (chroma:check-metas (cdr-atom $metas) $allow-none-val)
           (((ChromaOk $rest) (ChromaOk (cons-atom $m $rest)))
            ($err $err))))
        ($err $err)))))

(= (chroma:load-existing-item $db $col $id)
   (case (sqlite:query $db
           "SELECT document, metadata_json, embedding FROM cetta_chroma_items WHERE collection_name = ? AND item_id = ?"
           ($col $id) (chroma:busy-ms))
     (((sqlite:result $ecols () $echg $elast) (ChromaOk ChromaMissing))
      ((sqlite:result $rcols (($doc $mjson $emb)) $rchg $rlast)
       (let $doc-val (if (== $doc sqlite:null) ChromaNone $doc)
         (ChromaOk (ChromaExisting $doc-val (chroma:sql->meta $mjson) $emb))))
      ($err (chroma:sqlite-error->chroma $err)))))

(= (chroma:doc->sql $d) (if (== $d ChromaNone) sqlite:null $d))

(= (chroma:build-write-stmts $db $col $mode $ids $vecs $docs $metas)
   (if (== $ids ())
     (ChromaOk ())
     (let* (($id (car-atom $ids))
            ($vec (car-atom $vecs))
            ($doc (car-atom $docs))
            ($meta (car-atom $metas)))
       (case (chroma:load-existing-item $db $col $id)
         (((ChromaOk ChromaMissing)
           (if (== $mode update)
             (chroma:build-write-stmts $db $col $mode (cdr-atom $ids) (cdr-atom $vecs) (cdr-atom $docs) (cdr-atom $metas))
             (let* (($clean-meta (chroma:meta-merge ChromaNone $meta))
                    ($stmt (sqlite:statement
                             "INSERT INTO cetta_chroma_items (collection_name, item_id, document, metadata_json, embedding) VALUES (?, ?, ?, ?, ?)"
                             ($col $id (chroma:doc->sql $doc) (chroma:meta->sql $clean-meta) (sqlite:blob (tensor:encode $vec))))))
               (case (chroma:build-write-stmts $db $col $mode (cdr-atom $ids) (cdr-atom $vecs) (cdr-atom $docs) (cdr-atom $metas))
                 (((ChromaOk $rest) (ChromaOk (cons-atom $stmt $rest)))
                  ($err $err))))))
          ((ChromaOk (ChromaExisting $old-doc $old-meta $old-emb))
           (if (== $mode add)
             ; Match Chroma 1.5.9: add on existing ID preserves existing row unchanged.
             (chroma:build-write-stmts $db $col $mode (cdr-atom $ids) (cdr-atom $vecs) (cdr-atom $docs) (cdr-atom $metas))
             (let* (($next-doc (if (== $doc ChromaNone) $old-doc $doc))
                    ($next-meta (chroma:meta-merge $old-meta $meta))
                    ($next-emb (if (== $vec ChromaNone) $old-emb (sqlite:blob (tensor:encode $vec))))
                    ($stmt (sqlite:statement
                             "UPDATE cetta_chroma_items SET document = ?, metadata_json = ?, embedding = ? WHERE collection_name = ? AND item_id = ?"
                             ((chroma:doc->sql $next-doc) (chroma:meta->sql $next-meta) $next-emb $col $id))))
               (case (chroma:build-write-stmts $db $col $mode (cdr-atom $ids) (cdr-atom $vecs) (cdr-atom $docs) (cdr-atom $metas))
                 (((ChromaOk $rest) (ChromaOk (cons-atom $stmt $rest)))
                  ($err $err))))))
          ($err $err))))))

(= (chroma:write-batch (ChromaCollection $db $name) $mode $ids $embeddings $documents $metadatas)
   (if (or (not (== (get-metatype $ids) Expression)) (== $ids ()))
     (ChromaError invalid-argument "Expected IDs to be a non-empty list")
     (case (chroma:all-distinct-strings? $ids ())
       (((ChromaOk True)
         (let $count (size-atom $ids)
           (case (chroma:load-collection-row $db $name)
             (((ChromaOk ($cn $csp $cst $cur-dim $cmeta))
               (let* (($emb-res (if (and (== $mode update) (== $embeddings ChromaNone))
                                  (ChromaOk ($cur-dim (chroma:repeat-none $count)))
                                  (if (== $embeddings ChromaNone)
                                    (ChromaError invalid-argument "embeddings must be provided")
                                    (if (not (== (get-metatype $embeddings) Expression))
                                      (ChromaError invalid-argument "embeddings must be a list")
                                      (if (not (== (size-atom $embeddings) $count))
                                        (ChromaError invalid-argument "embeddings length must match ids length")
                                        (chroma:coerce-vectors $embeddings $cur-dim))))))
                      ($doc-res (chroma:normalize-docs $documents $count))
                      ($allow-del (not (== $mode add)))
                      ($meta-res (chroma:normalize-metas $metadatas $count $allow-del)))
                 (case $emb-res
                   (((ChromaError $ec $em) (ChromaError $ec $em))
                    ((ChromaOk ($next-dim $vecs))
                     (case $doc-res
                       (((ChromaError $dc $dm) (ChromaError $dc $dm))
                        ((ChromaOk $docs)
                         (case $meta-res
                           (((ChromaError $mc $mm) (ChromaError $mc $mm))
                            ((ChromaOk $metas)
                             (case (chroma:build-write-stmts $db $name $mode $ids $vecs $docs $metas)
                               (((ChromaOk $row-stmts)
                                 (let $dim-stmts (if (and (== $cur-dim ChromaNone) (not (== $next-dim ChromaNone)))
                                                   ((sqlite:statement
                                                      "UPDATE cetta_chroma_collections SET dimension = ? WHERE name = ? AND dimension IS NULL"
                                                      ($next-dim $name)))
                                                   ())
                                   (let $all-stmts (list:append $dim-stmts $row-stmts)
                                     (if (== $all-stmts ())
                                       (ChromaOk True)
                                       (case (sqlite:transaction $db "immediate" $all-stmts (chroma:busy-ms))
                                         (((sqlite:committed $cres) (ChromaOk True))
                                          ($err (chroma:sqlite-error->chroma $err))))))))
                                ($err $err))))))))))))))
              ($err $err)))))
        ($err $err)))))

(= (chroma:add $col $ids $embeddings $documents $metadatas)
   (chroma:write-batch $col add $ids $embeddings $documents $metadatas))

(= (chroma:upsert $col $ids $embeddings $documents $metadatas)
   (chroma:write-batch $col upsert $ids $embeddings $documents $metadatas))

(= (chroma:update $col $ids $embeddings $documents $metadatas)
   (chroma:write-batch $col update $ids $embeddings $documents $metadatas))

; ---------------------------------------------------------------------------
; Row loading, filtering, slicing, get, delete, and exact vector query
; ---------------------------------------------------------------------------

(= (chroma:decode-row ($seq $id $doc $mjson (sqlite:blob $eblob)))
   (let $doc-val (if (== $doc sqlite:null) ChromaNone $doc)
     (ChromaRow $seq $id $doc-val (chroma:sql->meta $mjson) (tensor:decode $eblob))))

(= (chroma:decode-rows $rows)
   (if (== $rows ())
     ()
     (cons-atom (chroma:decode-row (car-atom $rows))
                (chroma:decode-rows (cdr-atom $rows)))))

(= (chroma:load-all-rows $db $name)
   (case (sqlite:query $db
           "SELECT seq_id, item_id, document, metadata_json, embedding FROM cetta_chroma_items WHERE collection_name = ? ORDER BY seq_id ASC"
           ($name) (chroma:busy-ms))
     (((sqlite:result $rcols $rows $rchg $rlast) (ChromaOk (chroma:decode-rows $rows)))
      ($err (chroma:sqlite-error->chroma $err)))))

(= (chroma:filter-rows $rows $ids $where)
   (if (== $rows ())
     ()
     (let* (($row (car-atom $rows))
            ((ChromaRow $seq $id $doc $meta $vec) $row)
            ($id-ok (if (== $ids ChromaNone) True (chroma:list-member? $id $ids)))
            ($where-ok (if $id-ok (chroma:eval-where $meta $where) False))
            ($rest (chroma:filter-rows (cdr-atom $rows) $ids $where)))
       (if (and $id-ok $where-ok) (cons-atom $row $rest) $rest))))

(= (chroma:drop-n $xs $n)
   (if (or (<= $n 0) (== $xs ())) $xs (chroma:drop-n (cdr-atom $xs) (- $n 1))))

(= (chroma:take-n $xs $n)
   (if (or (<= $n 0) (== $xs ())) () (cons-atom (car-atom $xs) (chroma:take-n (cdr-atom $xs) (- $n 1)))))

(= (chroma:slice-rows $rows $offset $limit)
   (let $after-off (if (== $offset ChromaNone) $rows (chroma:drop-n $rows $offset))
     (if (== $limit ChromaNone) $after-off (chroma:take-n $after-off $limit))))

(= (chroma:project-ids $rows)
   (if (== $rows ()) ()
     (let (ChromaRow $pseq $id $pdoc $pmeta $pvec) (car-atom $rows)
       (cons-atom $id (chroma:project-ids (cdr-atom $rows))))))

(= (chroma:project-docs $rows)
   (if (== $rows ()) ()
     (let (ChromaRow $pseq $pid $doc $pmeta $pvec) (car-atom $rows)
       (cons-atom $doc (chroma:project-docs (cdr-atom $rows))))))

(= (chroma:project-metas $rows)
   (if (== $rows ()) ()
     (let (ChromaRow $pseq $pid $pdoc $meta $pvec) (car-atom $rows)
       (cons-atom $meta (chroma:project-metas (cdr-atom $rows))))))

(= (chroma:project-embeds $rows)
   (if (== $rows ()) ()
     (let (ChromaRow $pseq $pid $pdoc $pmeta $vec) (car-atom $rows)
       (cons-atom (tensor:to-expr $vec) (chroma:project-embeds (cdr-atom $rows))))))

(= (chroma:all-strings? $xs)
   (if (== $xs ())
     (ChromaOk True)
     (if (== (get-type (car-atom $xs)) String)
       (chroma:all-strings? (cdr-atom $xs))
       (ChromaError invalid-argument "IDs must be strings"))))

(= (chroma:validate-optional-ids $ids $op)
   (if (== $ids ChromaNone)
     (ChromaOk True)
     (if (not (== (get-metatype $ids) Expression))
       (ChromaError invalid-argument (str:concat "Expected IDs to be a non-empty list in " $op))
       (if (== $ids ())
         (ChromaError invalid-argument (str:concat "Expected IDs to be a non-empty list in " $op))
         (chroma:all-strings? $ids)))))

(= (chroma:get (ChromaCollection $db $name) $ids $where $limit $offset $include)
   (case (chroma:validate-optional-ids $ids "get")
     (((ChromaOk True)
       (if (if (== $limit ChromaNone) False (not (chroma:nonneg-int? $limit)))
         (ChromaError invalid-argument "limit must be a non-negative integer")
         (if (if (== $offset ChromaNone) False (not (chroma:nonneg-int? $offset)))
           (ChromaError invalid-argument "offset must be a non-negative integer")
           (case (chroma:validate-where $where)
             (((ChromaOk True)
               (case (chroma:load-collection-row $db $name)
                 (((ChromaOk $loaded)
                   (case (chroma:load-all-rows $db $name)
                     (((ChromaOk $all-rows)
                       (let* (($matched (chroma:filter-rows $all-rows $ids $where))
                              ($sliced (chroma:slice-rows $matched $offset $limit))
                              ($out-ids (chroma:project-ids $sliced))
                              ($out-docs (if (chroma:list-member? documents $include) (chroma:project-docs $sliced) ChromaNone))
                              ($out-metas (if (chroma:list-member? metadatas $include) (chroma:project-metas $sliced) ChromaNone))
                              ($out-embeds (if (chroma:list-member? embeddings $include) (chroma:project-embeds $sliced) ChromaNone)))
                         (ChromaOk (ChromaGetResult $out-ids $out-docs $out-metas $out-embeds))))
                      ($err $err))))
                  ($err $err))))
              ($err $err))))))
      ($err $err))))

(= (chroma:delete-stmts $col $ids)
   (if (== $ids ())
     ()
     (cons-atom (sqlite:statement
                  "DELETE FROM cetta_chroma_items WHERE collection_name = ? AND item_id = ?"
                  ($col (car-atom $ids)))
                (chroma:delete-stmts $col (cdr-atom $ids)))))

(= (chroma:delete (ChromaCollection $db $name) $ids $where)
   (if (and (== $ids ChromaNone) (== $where ChromaWhereNone))
     (ChromaError invalid-argument "At least one of ids or where must be provided in delete")
     (case (chroma:validate-optional-ids $ids "delete")
       (((ChromaOk True)
         (case (chroma:validate-where $where)
           (((ChromaOk True)
             (case (chroma:load-collection-row $db $name)
               (((ChromaOk $loaded)
                 (case (chroma:load-all-rows $db $name)
                   (((ChromaOk $all-rows)
                     (let* (($matched (chroma:filter-rows $all-rows $ids $where))
                            ($del-ids (chroma:project-ids $matched))
                            ($stmts (chroma:delete-stmts $name $del-ids)))
                       (if (== $stmts ())
                         (ChromaOk 0)
                         (case (sqlite:transaction $db "immediate" $stmts (chroma:busy-ms))
                           (((sqlite:committed $cres) (ChromaOk (size-atom $del-ids)))
                            ($err (chroma:sqlite-error->chroma $err)))))))
                    ($err $err))))
                ($err $err))))
            ($err $err))))
        ($err $err)))))

(= (chroma:score-rows $space $q $qnorm $rows)
   (if (== $rows ())
     ()
     (let* (($row (car-atom $rows))
            ((ChromaRow $seq $id $doc $meta $vec) $row)
            ($d (chroma:distance $space $q $qnorm $vec)))
       (cons-atom (ChromaScored $d $seq $row)
                  (chroma:score-rows $space $q $qnorm (cdr-atom $rows))))))

(= (chroma:scored-precedes (ChromaScored $da $sa $ra) (ChromaScored $db $sb $rb))
   (if (< $da $db)
     True
     (if (> $da $db)
       False
       (< $sa $sb))))

(= (chroma:scored-rows $scored)
   (if (== $scored ()) ()
     (let (ChromaScored $sd $ss $row) (car-atom $scored)
       (cons-atom $row (chroma:scored-rows (cdr-atom $scored))))))

(= (chroma:scored-dists $scored)
   (if (== $scored ()) ()
     (let (ChromaScored $d $ss $sr) (car-atom $scored)
       (cons-atom $d (chroma:scored-dists (cdr-atom $scored))))))

(= (chroma:run-queries $space $rows $qvecs $n-results $include)
   (if (== $qvecs ())
     (() () () () ())
     (let* (($q (car-atom $qvecs))
            ($qnorm (tensor:norm $q))
            ($scored (chroma:score-rows $space $q $qnorm $rows))
            ($sorted (list:sort-by chroma:scored-precedes $scored))
            ($top (chroma:take-n $sorted $n-results))
            ($top-rows (chroma:scored-rows $top))
            ($ids (chroma:project-ids $top-rows))
            ($docs (if (chroma:list-member? documents $include) (chroma:project-docs $top-rows) ChromaNone))
            ($metas (if (chroma:list-member? metadatas $include) (chroma:project-metas $top-rows) ChromaNone))
            ($dists (if (chroma:list-member? distances $include) (chroma:scored-dists $top) ChromaNone))
            ($embeds (if (chroma:list-member? embeddings $include) (chroma:project-embeds $top-rows) ChromaNone))
            (($r-ids $r-docs $r-metas $r-dists $r-embeds)
              (chroma:run-queries $space $rows (cdr-atom $qvecs) $n-results $include)))
       ((cons-atom $ids $r-ids)
        (if (== $docs ChromaNone) ChromaNone (cons-atom $docs $r-docs))
        (if (== $metas ChromaNone) ChromaNone (cons-atom $metas $r-metas))
        (if (== $dists ChromaNone) ChromaNone (cons-atom $dists $r-dists))
        (if (== $embeds ChromaNone) ChromaNone (cons-atom $embeds $r-embeds))))))

(= (chroma:query (ChromaCollection $db $name) $query-embeddings $n-results $where $include)
   (if (not (chroma:positive-int? $n-results))
     (ChromaError invalid-n-results "Number of requested results must be a positive integer")
     (if (if (not (== (get-metatype $query-embeddings) Expression)) True (== $query-embeddings ()))
       (ChromaError invalid-argument "Expected query_embeddings to be a non-empty list")
       (case (chroma:validate-where $where)
       (((ChromaOk True)
         (case (chroma:load-collection-row $db $name)
           (((ChromaOk ($cn $space $cst $cur-dim $cmeta))
             (case (chroma:coerce-vectors $query-embeddings $cur-dim)
               (((ChromaOk ($qdim $qvecs))
                 (case (chroma:load-all-rows $db $name)
                   (((ChromaOk $all-rows)
                     (let* (($matched (chroma:filter-rows $all-rows ChromaNone $where))
                            (($ids $docs $metas $dists $embeds)
                              (chroma:run-queries $space $matched $qvecs $n-results $include)))
                       (ChromaOk (ChromaQueryResult
                                   $ids
                                   (if (chroma:list-member? documents $include)
                                     (if (== $qvecs ()) () $docs)
                                     ChromaNone)
                                   (if (chroma:list-member? metadatas $include)
                                     (if (== $qvecs ()) () $metas)
                                     ChromaNone)
                                   (if (chroma:list-member? distances $include)
                                     (if (== $qvecs ()) () $dists)
                                     ChromaNone)
                                   (if (chroma:list-member? embeddings $include)
                                     (if (== $qvecs ()) () $embeds)
                                     ChromaNone)))))
                    ($err $err))))
                ($err $err))))
            ($err $err))))
        ($err $err))))))
