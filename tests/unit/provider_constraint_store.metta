; The provider constraint store's checks on already-bound rows, called
; in-process through the constraint probe, against SQLite on the frozen
; pre-retirement schema. SQLite's verdicts and resulting rows were recorded
; once in tests/fixtures/provider_constraint_reference.json. Every replayed
; batch must reach SQLite's verdict. A rejected batch changes no byte. After
; every batch the physical layout (primary rows and index entries) equals the
; one computed from SQLite's rows with the store library's encoder and
; SHA-256. Nullable, unique and not-null constraints follow the primary schema.
; Prior mutations shadow the snapshot. Typed text and blob keys, embedded NUL
; and normalization variants stay distinct. Filtered candidates, unique
; absence and caller transition reads are read dependencies; dropping
; negative reads really admits a duplicate. Bad shapes are explicit. The
; production import policy reaches the checked boundary.
!(import! &self ../provider_constraint_world.metta)

;; ------------------------------------------------------------ the claims

(= (pcs:nullable-unique-not-null) (pcs:replayed "nullable" 42))
(= (pcs:shadowing) (pcs:replayed "shadow" 5))
(= (pcs:typed-keys) (pcs:replayed "typed-keys" 28))
(= (pcs:generated) (pcs:replayed "generated" 100))

(= (pcs:empty-page)
   (let* (($w (pix:world "empty-page"))
          ($rows (pcs:replay-step $w (pcs:step "empty-page" 0) ()))
          ($_ (pcs:inject $w "wanted" 1))
          ($before (pix:audit $w))
          ($duplicate (pcs:request 3 "wanted" "pending"))
          ($result (pcs:apply-native $w ((add $duplicate)) 1))
          ($after (pix:audit $w))
          ($sqlite (pcs:step "empty-page" 1)))
     (and (and (pkw:headed? $result ProviderConstraintViolationV1) (== $after $before)) (not (pcs:accepted? $sqlite)))))

(= (pcs:candidate-body)
   (let* (($w (pix:world "candidate-body"))
          ($rows (pcs:replay-step $w (pcs:step "candidate-body" 0) ()))
          ($_ (pcs:inject $w "wanted" 1))
          ($wanted (pcs:request 1 "wanted" "pending")) ($next (pcs:request 2 "wanted" "pending"))
          ($raced (pcs:race $w Race ((put $wanted)) ((add $next))))
          ($put-wanted (pcs:step "candidate-body" 1))
          ($after-put (pcs:rows-after $put-wanted $rows))
          ($first-layout (pcs:holds? $w $after-put))
          ($other-rows (pcs:replay-step $w (pcs:step "candidate-body" 2) $after-put))
          ($_ (pcs:inject $w "wanted" 1))
          ($bucket (pcs:race $w BucketRace ((put $wanted)) ((add $next))))
          ($again (pcs:step "candidate-body" 3)) ($duplicate (pcs:step "candidate-body" 4))
          ($identities (pcs:request-identities $w)))
     (and (and (and (pkw:headed? (index-atom $raced 1) ConstraintAcceptedV1) (== (index-atom $raced 2) (StoreRefused conflict)))
               (and (pcs:accepted? $put-wanted) $first-layout))
          (and (and (pkw:headed? (index-atom $bucket 1) ConstraintAcceptedV1) (pkw:headed? (index-atom $bucket 2) ConstraintAcceptedV1))
               (and (and (pcs:accepted? $again) (not (pcs:accepted? $duplicate))) (== $identities ("wanted" "wanted")))))))

(= (pcs:same-snapshot)
   (let* (($w (pix:world "same-snapshot"))
          ($a (pcs:request 1 "a" "pending")) ($b (pcs:request 2 "b" "pending"))
          ($disjoint (pcs:race $w Race ((add $a)) ((add $b))))
          ($both (pcs:step "same-snapshot" 0))
          ($c3 (pcs:request 3 "c" "pending")) ($c4 (pcs:request 4 "c" "pending"))
          ($same (pcs:race $w Race ((add $c3)) ((add $c4))))
          ($one (pcs:step "same-snapshot" 1))
          ($rows (pcs:rows-after $one ())))
     (and (and (and (pkw:headed? (index-atom $disjoint 1) ConstraintAcceptedV1) (pkw:headed? (index-atom $disjoint 2) ConstraintAcceptedV1))
               (pcs:accepted? $both))
          (and (and (pkw:headed? (index-atom $same 1) ConstraintAcceptedV1) (== (index-atom $same 2) (StoreRefused conflict)))
               (and (pcs:accepted? $one) (pcs:holds? $w $rows))))))

(= (pcs:transition-reads)
   (let* (($w (pix:world "transition-reads"))
          ($rows (pcs:replay-step $w (pcs:step "transition-reads" 0) ()))
          ($original (pcs:request 1 "a" "pending")) ($changed (pcs:request 1 "a" "completed")) ($b (pcs:request 2 "b" "pending"))
          ($key (pix:key "requests/" 1))
          ($path (pix:path $w))
          ($guarded (provider-constraint-probe:call (GuardRace $path ((put $changed)) ((add $b)) (reads (point $key)))))
          ($put-changed (pcs:step "transition-reads" 1))
          ($after-change (pcs:rows-after $put-changed $rows))
          ($first-layout (pcs:holds? $w $after-change))
          ; Without the caller's observation the two operations are allowed:
          ; the gateway must supply its complete reads.
          ($unguarded (provider-constraint-probe:call (GuardRace $path ((put $original)) ((add $b)) (reads))))
          ($both (pcs:step "transition-reads" 2))
          ($after-both (pcs:rows-after $both $after-change)))
     (and (and (and (pkw:headed? (index-atom $guarded 1) ConstraintAcceptedV1) (== (index-atom $guarded 2) (StoreRefused conflict)))
               (and (pcs:accepted? $put-changed) $first-layout))
          (and (and (pkw:headed? (index-atom $unguarded 1) ConstraintAcceptedV1) (pkw:headed? (index-atom $unguarded 2) ProviderConstraintCommittedV1))
               (and (pcs:accepted? $both) (pcs:holds? $w $after-both))))))

; The separating control: without negative reads, the duplicate commits.
(= (pcs:negative-reads)
   (let* (($w (pix:world "negative-reads"))
          ($first (pcs:request 1 "same" "pending")) ($second (pcs:request 2 "same" "pending"))
          ($weak (pcs:race $w WeakRace ((add $first)) ((add $second))))
          ($identities (pcs:request-identities $w))
          ($sqlite (pcs:step "negative-reads" 0)))
     (and (and (pkw:headed? (index-atom $weak 1) ConstraintAcceptedV1) (pkw:headed? (index-atom $weak 2) ConstraintAcceptedV1))
          (and (== $identities ("same" "same")) (not (pcs:accepted? $sqlite))))))

(= (pcs:bad-shapes)
   (let* (($w (pix:world "bad-shapes"))
          ($before (pix:audit $w))
          ($row (pcs:request 1 "id" "pending"))
          ($mutations ((add $row)))
          ($pages (map-atom (0 -1 1.5) $page (pcs:apply-native $w $mutations $page)))
          ($path (pix:path $w))
          ($missing (provider-constraint-probe:call (Apply $path $mutations 2 missing)))
          ($after (pix:audit $w)))
     (and (== $pages ((ProviderConstraintRefusedV1 page-size) (ProviderConstraintRefusedV1 page-size) (ProviderConstraintRefusedV1 page-size)))
          (and (== $missing (ProviderConstraintRefusedV1 transition-reads)) (== $after $before)))))

; A fresh engine process with the production import policy commits through
; the checked boundary.
(= (pcs:production-import)
   (let* (($w (pix:world "production-import"))
          ($step (pcs:step "production-import" 0))
          ($path (repr (pix:path $w)))
          ($mutations (pkw:field $step "mutations"))
          ($expression (str:join "" ("(provider-constraint-probe:call (Apply " $path " " $mutations " 1 (reads)))")))
          ($directory (pix:directory $w))
          ($world (PkwWorldV1 $directory (pix:path $w) (pix:epoch $w)))
          ($child (pkw:child $world "production-import" "tests/support/provider_constraint_probe.metta" ($expression) ()))
          ($rows (pcs:rows-after $step ())))
     (case $child
       (((PkwChildV1 0 ($line))
         (and (and (str:starts-with $line "(ProviderConstraintCommittedV1") (pcs:accepted? $step)) (pcs:holds? $w $rows)))
        ($unexpected (pkw:stop production-import $unexpected))))))

!(nt:require nullable-unique-and-not-null-constraints-match-the-primary-schema (pcs:nullable-unique-not-null))
!(nt:require prior-mutations-shadow-the-snapshot-and-only-latest-versions-count (pcs:shadowing))
!(nt:require typed-text-and-blob-keys-and-embedded-nul-are-distinct (pcs:typed-keys))
!(nt:require an-empty-filtered-page-does-not-hide-a-later-duplicate (pcs:empty-page))
!(nt:require a-filtered-candidate-body-is-a-required-read-dependency (pcs:candidate-body))
!(nt:require same-snapshot-unique-absence-conflicts-and-disjoint-values-do-not (pcs:same-snapshot))
!(nt:require generated-ordered-batches-match-the-full-reference-state (pcs:generated))
!(nt:require caller-transition-reads-are-kept-through-publication (pcs:transition-reads))
!(nt:require dropping-negative-reads-admits-a-duplicate-in-the-control (pcs:negative-reads))
!(nt:require bad-page-and-transition-read-shapes-are-explicit-and-change-nothing (pcs:bad-shapes))
!(nt:require the-production-import-policy-reaches-the-checked-boundary (pcs:production-import))

!(let $_ (nt:all-ran 11) (println! UNIT_PROVIDER_CONSTRAINT_STORE_OK))
