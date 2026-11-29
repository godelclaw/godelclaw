; Shared by the provider index-store, order and constraint units and their
; contract checkers. Each claim gets an indexed store, written through the
; index store and read through its probe
; (tests/support/provider_index_probe.metta). These helpers build primary keys
; from signed ordinals, make raw store writes for forged entries, and compute
; the physical layout a set of rows must have. That layout uses the store
; library's own encoder and SHA-256, independent of the index kernel.
!(import! &self ./support/provider_index_probe.metta)
!(import! &self ./provider_world.metta)
!(import! &self (library store))

; (PixWorldV1 directory store epoch); the revision moves with each write.
!(bind! &pix-revision (new-state 0))
(= (pix:revision) (get-state &pix-revision))
(= (pix:world $name)
   (let* (($directory (path:join (pkw:home) $name))
          ($made (fs:make-directories $directory 448))
          ($path (path:join $directory "native"))
          ($store (fs:make-directories $path 448)))
     (case (provider-index-store:call (Create $path))
       (((ProviderIndexedReadyV1 $epoch $revision)
         (let $_ (change-state! &pix-revision $revision) (PixWorldV1 $directory $path $epoch)))
        ($refused (pkw:stop create $refused))))))
(= (pix:directory (PixWorldV1 $directory $path $epoch)) $directory)
(= (pix:path (PixWorldV1 $directory $path $epoch)) $path)
(= (pix:epoch (PixWorldV1 $directory $path $epoch)) $epoch)
(= (pix:apply-at $w $revision $mutations)
   (let* (($path (pix:path $w)) ($epoch (pix:epoch $w))) (provider-index-store:call (Apply $path $epoch $revision $mutations))))
; MUTATIONS applied at the current revision, which must advance by one.
(= (pix:apply $w $mutations)
   (let* (($epoch (pix:epoch $w)) ($revision (pix:revision))
          ($result (pix:apply-at $w $revision $mutations))
          ($next (+ $revision 1)))
     (if (== $result (ProviderIndexAppliedV1 $epoch $next))
       (change-state! &pix-revision $next)
       (pkw:stop (PixApplyV1 $mutations) $result))))
; The store reopened, with the revision it reports.
(= (pix:reopen $w)
   (let $path (pix:path $w)
     (case (provider-index-store:call (Create $path))
       (((ProviderIndexedReadyV1 $epoch $revision) (let $_ (change-state! &pix-revision $revision) (ProviderIndexedReadyV1 $epoch $revision)))
        ($refused (pkw:stop reopen $refused))))))

;; ------------------------------------------------------------ keys

; A primary key: the table prefix and the ordinal biased by 2^63, as eight
; big-endian bytes.
(= (pix:bytes) ("\x00" "\x01" "\x02" "\x03" "\x04" "\x05" "\x06" "\x07" "\x08" "\x09" "\x0a" "\x0b" "\x0c" "\x0d" "\x0e" "\x0f" "\x10" "\x11" "\x12" "\x13" "\x14" "\x15" "\x16" "\x17" "\x18" "\x19" "\x1a" "\x1b" "\x1c" "\x1d" "\x1e" "\x1f" "\x20" "\x21" "\x22" "\x23" "\x24" "\x25" "\x26" "\x27" "\x28" "\x29" "\x2a" "\x2b" "\x2c" "\x2d" "\x2e" "\x2f" "\x30" "\x31" "\x32" "\x33" "\x34" "\x35" "\x36" "\x37" "\x38" "\x39" "\x3a" "\x3b" "\x3c" "\x3d" "\x3e" "\x3f" "\x40" "\x41" "\x42" "\x43" "\x44" "\x45" "\x46" "\x47" "\x48" "\x49" "\x4a" "\x4b" "\x4c" "\x4d" "\x4e" "\x4f" "\x50" "\x51" "\x52" "\x53" "\x54" "\x55" "\x56" "\x57" "\x58" "\x59" "\x5a" "\x5b" "\x5c" "\x5d" "\x5e" "\x5f" "\x60" "\x61" "\x62" "\x63" "\x64" "\x65" "\x66" "\x67" "\x68" "\x69" "\x6a" "\x6b" "\x6c" "\x6d" "\x6e" "\x6f" "\x70" "\x71" "\x72" "\x73" "\x74" "\x75" "\x76" "\x77" "\x78" "\x79" "\x7a" "\x7b" "\x7c" "\x7d" "\x7e" "\x7f" "\x80" "\x81" "\x82" "\x83" "\x84" "\x85" "\x86" "\x87" "\x88" "\x89" "\x8a" "\x8b" "\x8c" "\x8d" "\x8e" "\x8f" "\x90" "\x91" "\x92" "\x93" "\x94" "\x95" "\x96" "\x97" "\x98" "\x99" "\x9a" "\x9b" "\x9c" "\x9d" "\x9e" "\x9f" "\xa0" "\xa1" "\xa2" "\xa3" "\xa4" "\xa5" "\xa6" "\xa7" "\xa8" "\xa9" "\xaa" "\xab" "\xac" "\xad" "\xae" "\xaf" "\xb0" "\xb1" "\xb2" "\xb3" "\xb4" "\xb5" "\xb6" "\xb7" "\xb8" "\xb9" "\xba" "\xbb" "\xbc" "\xbd" "\xbe" "\xbf" "\xc0" "\xc1" "\xc2" "\xc3" "\xc4" "\xc5" "\xc6" "\xc7" "\xc8" "\xc9" "\xca" "\xcb" "\xcc" "\xcd" "\xce" "\xcf" "\xd0" "\xd1" "\xd2" "\xd3" "\xd4" "\xd5" "\xd6" "\xd7" "\xd8" "\xd9" "\xda" "\xdb" "\xdc" "\xdd" "\xde" "\xdf" "\xe0" "\xe1" "\xe2" "\xe3" "\xe4" "\xe5" "\xe6" "\xe7" "\xe8" "\xe9" "\xea" "\xeb" "\xec" "\xed" "\xee" "\xef" "\xf0" "\xf1" "\xf2" "\xf3" "\xf4" "\xf5" "\xf6" "\xf7" "\xf8" "\xf9" "\xfa" "\xfb" "\xfc" "\xfd" "\xfe" "\xff"))
(= (pix:big-endian $n $count)
   (if (== $count 0) ""
     (case (math:integer-divmod $n 256)
       (((IntegerDivmodV1 $high $low)
         (let* (($front (pix:big-endian $high (- $count 1))) ($byte (index-atom (pix:bytes) $low))) (str:concat $front $byte)))))))
(= (pix:suffix $ordinal) (pix:big-endian (+ $ordinal 9223372036854775808) 8))
(= (pix:key $prefix $ordinal) (let $suffix (pix:suffix $ordinal) (str:concat $prefix $suffix)))

;; ------------------------------------------------------------ the physical store

(= (pix:encoded $value) (case (store:encode $value) (((StoreEncoded $bytes) $bytes) ($failed (pkw:stop encode $failed)))))
(= (pix:digest $value) (let $bytes (pix:encoded $value) (str:sha256 $bytes)))
; A raw store write, as a store client below the index kernel would make it:
; (Applied revision).
(= (pix:raw-apply $w $reads $writes $ops)
   (let $path (pix:path $w)
     (case (store:open $path "existing")
       (((StoreOpened $owner)
         (let $answer
           (case (store:snapshot $owner)
             (((StoreSnapshot $view $epoch $before)
               (let* (($committed (case (store:commit-scoped $owner $view $reads $writes $ops)
                                     (((StoreSnapshot $updated $same-epoch $after) (let $updated-closed (store:close $updated) (Applied $after)))
                                      ($refused $refused))))
                      ($view-closed (store:close $view)))
                 $committed))
              ($unsnapshotted $unsnapshotted)))
           (let $owner-closed (store:close $owner) $answer)))
        ($unopened $unopened)))))
; A forged index entry KEY naming the primary key PRIMARY.
(= (pix:forge $w $key $primary)
   (let* (($entry (ProviderIndexV1 $primary)) ($bytes (pix:encoded $entry))
          ($applied (pix:raw-apply $w (reads) (writes (point $key)) (ops (put $key $bytes))))
          ($next (+ (pix:revision) 1)))
     (if (== $applied (Applied $next)) (change-state! &pix-revision $next) (pkw:stop forge $applied))))
(= (pix:audit $w)
   (let $path (pix:path $w)
     (case (provider-index-probe:call (Audit $path))
       (((ProviderIndexAuditV1 $rows) $rows) ($unaudited (pkw:stop audit $unaudited))))))
; The layout ROWS of requests must have: the layout marker, each row under
; its primary key, and an index entry per indexed column.
(= (pix:index-entry $column $value $suffix $primary $entry)
   (let* (($digest (pix:digest $value)) ($key (str:join "" ("index/v1/requests/" $column "/" $digest "/" $suffix))))
     ($key $entry)))
(= (pix:request-entries $row)
   (let* (($ordinal (index-atom $row 2)) ($suffix (pix:suffix $ordinal))
          ($primary (str:concat "requests/" $suffix))
          ($encoded (pix:encoded $row))
          ($index (ProviderIndexV1 $primary)) ($entry (pix:encoded $index))
          ($id (pix:index-entry "id" (index-atom $row 1) $suffix $primary $entry))
          ($status (pix:index-entry "status" (index-atom $row 5) $suffix $primary $entry))
          ($provider (pix:index-entry "provider" (index-atom $row 7) $suffix $primary $entry))
          ($mode (pix:index-entry "mode" (index-atom $row 8) $suffix $primary $entry))
          ($owner (pix:index-entry "owner" (index-atom $row 10) $suffix $primary $entry)))
     (($primary $encoded) $id $status $provider $mode $owner)))
(= (pix:request-layout $rows)
   (let* (($layout (ProviderIndexLayoutV1 1)) ($marker (pix:encoded $layout))
          ($entries (map-atom $rows $row (pix:request-entries $row))))
     (cons-atom ("layout/provider-index/v1" $marker) (pix:flatten $entries))))
(= (pix:flatten $lists) (if (== $lists ()) () (list:append (car-atom $lists) (pix:flatten (cdr-atom $lists)))))
; The store holds exactly the expected entries, in any order.
(= (pix:holds? $actual $expected)
   (and (== (size-atom $actual) (size-atom $expected))
        (== (unique-atom (map-atom $expected $entry (pkw:member? $entry $actual))) (True))))
(= (pix:holds-requests? $w $rows) (let* (($actual (pix:audit $w)) ($expected (pix:request-layout $rows))) (pix:holds? $actual $expected)))

;; ------------------------------------------------------------ requests

(= (pix:request $ordinal $identity $state)
   (let $id (if (== $identity none) (str:concat "id-" (repr $ordinal)) $identity)
     (ProviderRequestV1 $id $ordinal 1.25 20 $state JsonNull "fixture" "coding" JsonNull "owner" "fingerprint")))
; The bucket scenario. A forged status entry for "unknown" names row 1, whose
; bucket entry itself never changes; replacing row 1 into that bucket is
; witnessed: (PixBucketV1 witness revision-before rows-after).
(= (pix:bucket-witness $w)
   (let* (($first (pix:request 1 none "pending")) ($second (pix:request 2 none "unknown"))
          ($_ (pix:apply $w ((add $first) (add $second))))
          ($digest (pix:digest "unknown")) ($suffix (pix:suffix 1))
          ($forged (str:join "" ("index/v1/requests/status/" $digest "/" $suffix)))
          ($primary (str:concat "requests/" $suffix))
          ($_ (pix:forge $w $forged $primary))
          ($revision (pix:revision))
          ($path (pix:path $w))
          ($replacement (pix:request 1 none "unknown"))
          ($witness (provider-index-probe:call (Witness $path $replacement)))
          ($_ (change-state! &pix-revision (+ $revision 2))))
     (PixBucketV1 $witness $revision ($replacement $second))))
