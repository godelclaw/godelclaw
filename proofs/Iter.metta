; Each Add appends one retained call. On means its name is nop.
; The seed remembers a nop in an earlier part of the same batch.
!(import! &self identity (cong sym trans))

(: Bit (Inductive 0 (Sort 0) (Constructors (Off Bit) (On Bit))))
(: Batch (Inductive 0 (Sort 0)
  (Constructors (Empty Batch) (Add (Pi earlier Batch (Pi named Bit Batch))))))
(: Speed (Inductive 0 (Sort 0) (Constructors (Fast Speed) (Rest Speed))))
(: Decision (Inductive 0 (Sort 0)
  (Constructors (Boundary (Pi pace Speed (Pi fresh Bit (Pi reset Bit Decision)))))))

(: tally (Definition (Pi prior Bit (Pi named Bit Bit))
  (fn prior (fn named
    (IndG Bit (Params) (fn b Bit)
      (Cases (Case Off prior) (Case On On)) (Indices) named)))))

(: scan (Definition (Pi xs Batch (Pi seed Bit Bit))
  (fn xs
    (IndG Batch (Params) (fn ys (Pi seed Bit Bit))
      (Cases (Case Empty (fn seed seed))
             (Case Add (fn earlier (fn named (fn rec (fn seed
               (Ref tally (App rec seed) named)))))))
      (Indices) xs))))

(: finish (Definition (Pi seen Bit (Pi full Bit Decision))
  (fn seen (fn full
    (IndG Bit (Params) (fn b Decision)
      (Cases (Case Off (IndG Bit (Params) (fn b Decision)
               (Cases (Case Off (Boundary Fast Off Off))
                      (Case On (Boundary Rest Off On))) (Indices) full))
             (Case On (Boundary Rest On On)))
      (Indices) seen)))))

(: decide (Definition (Pi xs Batch (Pi full Bit Decision))
  (fn xs (fn full (Ref finish (Ref scan xs Off) full)))))

; A later call cannot erase a retained nop.
(: stays-on (Definition (Pi xs Batch (Id Bit (Ref scan xs On) On))
  (fn xs (IndG Batch (Params) (fn ys (Id Bit (Ref scan ys On) On))
    (Cases (Case Empty (Refl On))
      (Case Add (fn earlier (fn named (fn ih
        (IndG Bit (Params)
          (fn b (Id Bit (Ref tally (Ref scan earlier On) b) On))
          (Cases (Case Off ih) (Case On (Refl On))) (Indices) named))))))
    (Indices) xs))))

(: append (Definition (Pi xs Batch (Pi ys Batch Batch))
  (fn xs (fn ys
    (IndG Batch (Params) (fn rest Batch)
      (Cases (Case Empty xs) (Case Add (fn tail (fn named (fn rec (Add rec named))))))
      (Indices) ys)))))

; Resuming from the one-bit summary agrees with reading both pieces at once.
(: resume (Definition
  (Pi xs Batch (Pi ys Batch (Pi seed Bit
    (Id Bit (Ref scan (Ref append xs ys) seed) (Ref scan ys (Ref scan xs seed))))))
  (fn xs (fn ys (fn seed
    (IndG Batch (Params)
      (fn rest (Id Bit (Ref scan (Ref append xs rest) seed) (Ref scan rest (Ref scan xs seed))))
      (Cases (Case Empty (Refl (Ref scan xs seed)))
        (Case Add (fn tail (fn named (fn ih
          (Ref cong Bit Bit (fn p (Ref tally p named))
            (Ref scan (Ref append xs tail) seed) (Ref scan tail (Ref scan xs seed)) ih))))))
      (Indices) ys))))))

; A nop anywhere in the retained batch requests a fresh burst at either pace.
(: nop-anywhere (Definition
  (Pi before Batch (Pi after Batch (Pi full Bit
    (Id Decision (Ref decide (Ref append (Add before On) after) full)
                 (Boundary Rest On On)))))
  (fn before (fn after (fn full
    (Ref cong Bit Decision (fn seen (Ref finish seen full))
      (Ref scan (Ref append (Add before On) after) Off) On
      (Ref trans Bit (Ref scan (Ref append (Add before On) after) Off)
        (Ref scan after On) On
        (Ref resume (Add before On) after Off) (Ref stays-on after))))))))

; Two prefixes are interchangeable if every common tail gives the same
; pacing decision at either clock limit. Only retained calls are compared.
(: SameFuture (Definition (Pi xs Batch (Pi ys Batch (Sort 0)))
  (fn xs (fn ys (Pi tail Batch (Pi full Bit
    (Id Decision (Ref decide (Ref append xs tail) full)
                 (Ref decide (Ref append ys tail) full))))))))

(: sufficient (Definition (Pi xs Batch (Pi ys Batch
  (Pi same (Id Bit (Ref scan xs Off) (Ref scan ys Off)) (Ref SameFuture xs ys))))
  (fn xs (fn ys (fn same (fn tail (fn full
    (Ref cong Bit Decision (fn b (Ref finish b full))
      (Ref scan (Ref append xs tail) Off) (Ref scan (Ref append ys tail) Off)
      (Ref trans Bit (Ref scan (Ref append xs tail) Off) (Ref scan tail (Ref scan xs Off))
        (Ref scan (Ref append ys tail) Off) (Ref resume xs tail Off)
        (Ref trans Bit (Ref scan tail (Ref scan xs Off)) (Ref scan tail (Ref scan ys Off))
          (Ref scan (Ref append ys tail) Off)
          (Ref cong Bit Bit (Ref scan tail) (Ref scan xs Off) (Ref scan ys Off) same)
          (Ref sym Bit (Ref scan (Ref append ys tail) Off) (Ref scan tail (Ref scan ys Off))
            (Ref resume ys tail Off))))))))))))

; Closing the batch now already distinguishes the two flags.
(: fresh (Definition (Pi d Decision Bit) (fn d
  (IndG Decision (Params) (fn x Bit)
    (Cases (Case Boundary (fn pace (fn next (fn reset next))))) (Indices) d))))
(: observe (Definition (Pi b Bit (Id Bit b (Ref fresh (Ref finish b Off))))
  (fn b (IndG Bit (Params) (fn x (Id Bit x (Ref fresh (Ref finish x Off))))
    (Cases (Case Off (Refl Off)) (Case On (Refl On))) (Indices) b))))

(: necessary (Definition (Pi xs Batch (Pi ys Batch
  (Pi same (Ref SameFuture xs ys) (Id Bit (Ref scan xs Off) (Ref scan ys Off)))))
  (fn xs (fn ys (fn same
    (Ref trans Bit (Ref scan xs Off) (Ref fresh (Ref decide xs Off)) (Ref scan ys Off)
      (Ref observe (Ref scan xs Off))
      (Ref trans Bit (Ref fresh (Ref decide xs Off)) (Ref fresh (Ref decide ys Off))
        (Ref scan ys Off)
        (Ref cong Decision Bit (Ref fresh) (Ref decide xs Off) (Ref decide ys Off)
          (App (App same Empty) Off))
        (Ref sym Bit (Ref scan ys Off) (Ref fresh (Ref decide ys Off))
          (Ref observe (Ref scan ys Off))))))))))

!(type:normal (Ref decide (Add Empty Off) On))
!(type:normal (Ref decide (Add (Add Empty On) Off) Off))
(= (verify $name)
   (case (type:infer (Ref $name)) (((Typed $_) (Checked $name)) ($error $error))))
!(map-atom (stays-on resume nop-anywhere sufficient necessary) $law (verify $law))
