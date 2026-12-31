; Run after iter_plain.metta in the same process. A competing equation
; makes a retained nop permit two different decisions. Undo just that edit.
!(let $r (plain:finish ("On") ("On")) (Before $r))
!(add-atom &self (= (plain:finish ("On") ("On")) ("Boundary" ("Fast") ("Off") ("Off"))))
!(let $r (plain:finish ("On") ("On")) (WithRival $r))
!(remove-atom &self (= (plain:finish ("On") ("On")) ("Boundary" ("Fast") ("Off") ("Off"))))
!(let $r (plain:finish ("On") ("On")) (Restored $r))
