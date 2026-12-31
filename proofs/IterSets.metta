; Set-level facts proved with the rules of Relay's HOTG theory.
; Each proof has a separate expected formula. No .mg input is needed.
!(import! &self theory)

; Membership in the two chunks combined is disjunction. This loses
; multiplicity and order, which are irrelevant after the call cap.
(= (retained-claim)
   (quote (proves
     (Generalize (fn name (Generalize (fn a (Generalize (fn b
       (Conjoin
         (Assume (In name (Union (PairSet a b))) (fn h
           (Open (UnionElim h) (fn s
             (Assume (Both (In s (PairSet a b)) (In name s)) (fn parts
               (Cases (PairElim (First parts))
                 (fn ea (Left (Transport (fn z (In name z)) ea (Second parts)) (In name b)))
                 (fn eb (Right (In name a) (Transport (fn z (In name z)) eb (Second parts)))))))))))
         (Assume (Either (In name a) (In name b)) (fn choice
           (Cases choice
             (fn l (UnionIntro (PairIntro a a b (Left (Reflexive a) (Same a b))) l))
             (fn r (UnionIntro (PairIntro b a b (Right (Same b a) (Reflexive b))) r))))))))))))
     (All (fn name (All (fn a (All (fn b
       (Both
         (Implies (In name (Union (PairSet a b))) (Either (In name a) (In name b)))
         (Implies (Either (In name a) (In name b)) (In name (Union (PairSet a b))))))))))))))

; On a user turn, the clock has just been reset. For a positive limit
; the remaining wait set is N union (L minus Users), where L denotes
; turns that would hit the old limit. On Users, membership is exactly N.
(= (input-claim (proves $membership $_))
   (quote (proves
     (Generalize (fn n (Generalize (fn l (Generalize (fn users (Generalize (fn x
       (Assume (In x users) (fn direct
         (Conjoin
           (Assume (In x (Union (PairSet n
             (Separate l (fn y (Implies (In y users) Falsehood)))))) (fn paused
             (Cases
               (Apply (First (Specialize (Specialize (Specialize $membership x) n)
                 (Separate l (fn y (Implies (In y users) Falsehood))))) paused)
               (fn nop nop)
               (fn limit (Absurd (Apply (Second (Unpack limit)) direct) (In x n))))))
           (Assume (In x n) (fn nop
             (UnionIntro
               (PairIntro n n (Separate l (fn y (Implies (In y users) Falsehood)))
                 (Left (Reflexive n) (Same n (Separate l (fn y (Implies (In y users) Falsehood))))))
               nop))))))))))))))
     (All (fn n (All (fn l (All (fn users (All (fn x
       (Implies (In x users)
         (Both
           (Implies (In x (Union (PairSet n
             (Separate l (fn y (Implies (In y users) Falsehood)))))) (In x n))
           (Implies (In x n) (In x (Union (PairSet n
             (Separate l (fn y (Implies (In y users) Falsehood))))))))))))))))))))

; N records turns with a retained nop, L those whose clock is due.
; If N is contained in L then the pause set N union L is just L.
(= (masking-claim (proves $membership $_))
   (quote (proves
     (Generalize (fn n (Generalize (fn l
       (Assume (All (fn y (Implies (In y n) (In y l)))) (fn sub
         (Ext (Union (PairSet n l)) l
           (fn x (Assume (In x (Union (PairSet n l))) (fn h
             (Cases (Apply (First (Specialize (Specialize (Specialize $membership x) n) l)) h)
               (fn fromN (Apply (Specialize sub x) fromN))
               (fn fromL fromL)))))
           (fn x (Assume (In x l) (fn h
             (UnionIntro (PairIntro l n l (Right (Same l n) (Reflexive l))) h)))))))))))
     (All (fn n (All (fn l
       (Implies (All (fn y (Implies (In y n) (In y l))))
                (Same (Union (PairSet n l)) l)))))))))

; For any nonempty L, the choices N = empty and N = L give the same
; pauses and distinct fresh bursts. Use the masking lemma twice.
(= (pause-claim (proves $proof $lemma))
   (quote (proves
     (Apply (Assume $lemma (fn mask
       (Generalize (fn l (Generalize (fn x
         (Assume (In x l) (fn present
           (Conjoin
             (Transport (fn z (Same (Union (PairSet EmptySet l)) z))
               (Transport (fn z (Same z (Union (PairSet l l))))
                 (Apply (Specialize (Specialize mask l) l)
                   (Generalize (fn y (Assume (In y l) (fn h h)))))
                 (Reflexive (Union (PairSet l l))))
               (Apply (Specialize (Specialize mask EmptySet) l)
                 (Generalize (fn y (Assume (In y EmptySet) (fn h
                   (Absurd (Apply (EmptyElim y) h) (In y l))))))))
             (Assume (Same l EmptySet) (fn eq
               (Apply (EmptyElim x) (Transport (fn z (In x z)) eq present)))))))))))))
       $proof)
     (All (fn l (All (fn x
       (Implies (In x l)
         (Both
           (Same (Union (PairSet EmptySet l)) (Union (PairSet l l)))
           (Implies (Same l EmptySet) Falsehood))))))))))

; Occurrences carry positions, so equal payloads need not coincide.
; Filtering the union by the saved prefix recovers the saved set
; if all saved rows are inside and all staged rows outside.
; The ordered version in Rows.metta proves the cut by length.
(= (checkpoint-claim (proves $membership $_))
   (quote (proves
     (Generalize (fn saved (Generalize (fn staged (Generalize (fn prefix
       (Assume (All (fn y (Implies (In y saved) (In y prefix)))) (fn before
         (Assume (All (fn y (Implies (In y staged) (Implies (In y prefix) Falsehood)))) (fn after
           (Ext (Separate (Union (PairSet saved staged)) (fn y (In y prefix))) saved
             (fn x (Assume (In x (Separate (Union (PairSet saved staged)) (fn y (In y prefix)))) (fn h
               (Cases
                 (Apply (First (Specialize (Specialize (Specialize $membership x) saved) staged))
                        (First (Unpack h)))
                 (fn old old)
                 (fn new (Absurd (Apply (Apply (Specialize after x) new) (Second (Unpack h)))
                                 (In x saved)))))))
             (fn x (Assume (In x saved) (fn h
               (Restrict (fn y (In y prefix))
                 (UnionIntro (PairIntro saved saved staged (Left (Reflexive saved) (Same saved staged))) h)
                 (Apply (Specialize before x) h))))))))))))))))
     (All (fn saved (All (fn staged (All (fn prefix
       (Implies (All (fn y (Implies (In y saved) (In y prefix))))
         (Implies (All (fn y (Implies (In y staged) (Implies (In y prefix) Falsehood))))
           (Same (Separate (Union (PairSet saved staged)) (fn y (In y prefix))) saved))))))))))))

; Replay the actual article. The same article must fail if its
; conclusion is replaced by Falsehood, even with the proof unchanged.
(= (set-law $name $claim)
   (case (theory:derive HOTG $claim 60000)
     (((Derived HOTG (proves $p $goal) $article)
       (if (== $claim (quote (proves $p $goal)))
         (SetLaw $name (theory:replay HOTG $claim $article 60000)
            (theory:replay HOTG (quote (proves $p Falsehood)) $article 60000))
         (Failure $name WrongGoal)))
      ($else (Failure $name $else)))))

!(set-law Retained (retained-claim))
!(set-law InputAndNop (input-claim (retained-claim)))
!(set-law Masked (masking-claim (retained-claim)))
!(set-law Pause (pause-claim (masking-claim (retained-claim))))
!(set-law Rollback (checkpoint-claim (retained-claim)))
