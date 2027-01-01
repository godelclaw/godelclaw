; A held reason is evidence about a named prerequisite. Check that the
; current goal and route still need it and that its version still agrees.
; A failed, missing or unsettled version check never excludes a route.
!(import! &self ../../src/handoff_evidence_cetta.metta)
!(import! &self (library list))
!(import! &self (library path))

(= (rec:needs Build Cached) (Native Cache))
(= (rec:needs Build Direct) (Native))
(= (rec:needs Build Portable) ())
(= (rec:needs Inspect Cached) (Cache))
(= (rec:needs Inspect Direct) ())
(= (rec:needs Inspect Portable) ())

(= (rec:path Native) "native.h")
(= (rec:path Cache) "cache.h")
(= (rec:path Note) "note.txt")
(= (rec:version $where $key)
   (case (catch (hevidence:file-version (path:join $where (rec:path $key))))
     (((HandoffVersionObservedV1 $digest) (Seen $digest))
      ($_ Unknown))))

(= (rec:observations $where $keys)
   (map-atom (unique-atom $keys) $k ($k (rec:version $where $k))))

(= (rec:holds $evidence $now $key)
   (case (collapse (let ($k (Seen $version)) (superpose $evidence)
                     (if (== $k $key) ($k (Seen $version)) (empty))))
     (((($k (Seen $version))) (is-alpha-member ($k (Seen $version)) $now))
      ($_ False))))

(= (rec:ruled-out $evidence $now $goal $route)
   (!= (filter-atom (rec:needs $goal $route) $key (rec:holds $evidence $now $key)) ()))

(= (rec:retain $old $fresh)
   (foldl-atom $fresh $old $rows $pair
     (let ($key $value) $pair
       (cons-atom $pair (filter-atom $rows $row (!= (car-atom $row) $key))))))
