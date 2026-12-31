; The route is Spare exactly when a distinct backup is configured.
; Classify a provider result before routing. Refusals are replies,
; whereas Unavailable denotes an exception.
!(include "Iter.metta")

(: Route (Inductive 0 (Sort 0) (Constructors (Spare Route) (Last Route))))
(: ResponseKind (Inductive 0 (Sort 0)
  (Constructors (AnsweredRequest ResponseKind) (Declined ResponseKind) (Unavailable ResponseKind))))
(: Action (Inductive 0 (Sort 0)
  (Constructors (Deliver Action) (Raise Action) (Backup (Pi to Route Action)))))
(: receive (Definition (Pi path Route (Pi status ResponseKind Action))
  (fn path (fn status
    (IndG ResponseKind (Params) (fn s Action)
      (Cases (Case AnsweredRequest Deliver)
        (Case Declined (IndG Route (Params) (fn r Action)
          (Cases (Case Spare (Backup Last)) (Case Last Deliver)) (Indices) path))
        (Case Unavailable (IndG Route (Params) (fn r Action)
          (Cases (Case Spare (Backup Last)) (Case Last Raise)) (Indices) path)))
      (Indices) status)))))

; Outcomes record which provider supplied the payload and whether both
; were tried. A failed second call can leave the first error in force.
(: Outcome (Inductive 1 (Pi A (Sort 0) (Sort 0))
  (Constructors
    (Primary (Pi A (Sort 0) (Pi s ResponseKind (Pi x A (Outcome A)))))
    (Secondary (Pi A (Sort 0) (Pi s ResponseKind (Pi x A (Outcome A)))))
    (FirstError (Pi A (Sort 0) (Pi x A (Outcome A)))))))

(: dispatch (Definition
  (Pi A (Sort 0) (Pi r Route (Pi p ResponseKind (Pi x A
    (Pi b ResponseKind (Pi y A (Outcome A)))))))
  (fn A (fn r (fn p (fn x (fn b (fn y
    (IndG Action (Params) (fn a (Outcome A))
      (Cases (Case Deliver (Primary A p x)) (Case Raise (Primary A p x))
        (Case Backup (fn path
          (IndG ResponseKind (Params) (fn s (Outcome A))
            (Cases (Case AnsweredRequest (Secondary A b y))
                   (Case Declined (Secondary A b y))
                   (Case Unavailable
                     (IndG ResponseKind (Params) (fn t (Outcome A))
                       (Cases (Case AnsweredRequest (Secondary A b y)) (Case Declined (Secondary A b y))
                              (Case Unavailable (FirstError A x)))
                       (Indices) b)))
            (Indices) p))))
      (Indices) (Ref receive r p))))))))))

(: one-provider (Definition
  (Pi A (Sort 0) (Pi p ResponseKind (Pi x A (Pi b ResponseKind (Pi y A
    (Id (Outcome A) (Ref dispatch A Last p x b y) (Primary A p x)))))))
  (fn A (fn p (fn x (fn b (fn y
    (IndG ResponseKind (Params)
      (fn s (Id (Outcome A) (Ref dispatch A Last s x b y) (Primary A s x)))
      (Cases
        (Case AnsweredRequest (Refl (Primary A AnsweredRequest x)))
        (Case Declined (Refl (Primary A Declined x)))
        (Case Unavailable (Refl (Primary A Unavailable x))))
      (Indices) p))))))))

(: valid-primary (Definition
  (Pi A (Sort 0) (Pi r Route (Pi x A (Pi b ResponseKind (Pi y A
    (Id (Outcome A) (Ref dispatch A r AnsweredRequest x b y) (Primary A AnsweredRequest x)))))))
  (fn A (fn r (fn x (fn b (fn y (Refl (Primary A AnsweredRequest x)))))))))

(: refusal-switches (Definition
  (Pi A (Sort 0) (Pi x A (Pi b ResponseKind (Pi y A
    (Id (Outcome A) (Ref dispatch A Spare Declined x b y) (Secondary A b y))))))
  (fn A (fn x (fn b (fn y (Refl (Secondary A b y))))))))

(: backup-recovers (Definition
  (Pi A (Sort 0) (Pi x A (Pi y A
    (Id (Outcome A) (Ref dispatch A Spare Unavailable x AnsweredRequest y)
                    (Secondary A AnsweredRequest y)))))
  (fn A (fn x (fn y (Refl (Secondary A AnsweredRequest y)))))))

(: double-error (Definition
  (Pi A (Sort 0) (Pi x A (Pi y A
    (Id (Outcome A) (Ref dispatch A Spare Unavailable x Unavailable y) (FirstError A x)))))
  (fn A (fn x (fn y (Refl (FirstError A x)))))))

; Count transitions of receive itself. The second provider's reply
; is arbitrary, so an accidental loop back to Spare breaks the proof.
(: Terminal (Inductive 0 (Pi a Action (Sort 0))
  (Constructors (Delivered (Terminal Deliver)) (Raised (Terminal Raise)))))
(: Attempts (Inductive 0 (Pi a Action (Sort 0))
  (Constructors
    (Once (Pi a Action (Pi stop (Terminal a) (Attempts a))))
    (Twice (Pi r Route
      (Pi stop (Pi s ResponseKind (Terminal (Ref receive r s)))
        (Attempts (Backup r))))))))
(: final-attempt (Definition
  (Pi s ResponseKind (Terminal (Ref receive Last s)))
  (fn s
    (IndG ResponseKind (Params) (fn t (Terminal (Ref receive Last t)))
      (Cases (Case AnsweredRequest Delivered) (Case Declined Delivered) (Case Unavailable Raised))
      (Indices) s))))

(: one-or-two-calls (Definition
  (Pi r Route (Pi p ResponseKind (Attempts (Ref receive r p))))
  (fn r
    (IndG Route (Params)
      (fn path (Pi s ResponseKind (Attempts (Ref receive path s))))
      (Cases
        (Case Spare (fn s
          (IndG ResponseKind (Params) (fn t (Attempts (Ref receive Spare t)))
            (Cases (Case AnsweredRequest (Once Deliver Delivered))
              (Case Declined (Twice Last (Ref final-attempt)))
              (Case Unavailable (Twice Last (Ref final-attempt))))
            (Indices) s)))
        (Case Last (fn s (Once (Ref receive Last s) (Ref final-attempt s)))))
      (Indices) r))))

!(map-atom (one-provider valid-primary refusal-switches backup-recovers double-error one-or-two-calls)
    $law (verify $law))
