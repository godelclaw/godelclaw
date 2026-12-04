; Unit tests of the Omega port's boundary (modes/omega/port/src/bridge.metta).
; omega_port_bridge_oracle.metta holds what PeTTa's py-call gave a Python
; function for an argument ("type:repr"), what MeTTa wrote for a value it
; returned, and what that value was when it was passed back.
!(import! &self ../omega_port_support.metta)
!(import! &self ../../modes/omega/port/src/bridge.metta)
!(import! &self ../../modes/omega/port/src/prolog.metta)
!(import! &self omega_port_bridge_oracle.metta)

(= (opb:kind $x) (str:join "" ((py.type-name $x) ":" (py.repr $x))))
(= (opb:same $n $got $want) (if (== $got $want) ok ($n $got)))
!(let* (($given (collapse (match &self (OracleGiven $n $x $want) (opb:same $n (opb:kind (py.given $x)) $want))))
        ($_ (nt:require arguments-match-petta (ops:all-ok $given 18)))
        ($returned (collapse (match &self (OracleReturned $n $x $want) (opb:same $n (omega.swrite (py.returned $x)) $want))))
        ($_ (nt:require results-match-petta (ops:all-ok $returned 17)))
        ($round (collapse (match &self (OracleRoundTrip $n $x $want)
                            (opb:same $n (opb:kind (py.given (py.returned $x))) $want))))
        ($_ (nt:require returned-values-come-back (ops:all-ok $round 17)))
        ($_ (nt:require a-function-name-is-text
              (if (== (py.given opb:same) "opb:same") (== (py.str opb:same) "opb:same") False)))
        ($record (Dict (("a" True) (b None))))
        ($_ (nt:require records-cross-unchanged
              (if (== (py.returned $record) $record) (== (py.given $record) $record) False)))
        ($caught (catch (py.returned (py.raise "ValueError" "bad"))))
        ($_ (nt:require exceptions-are-raised (== $caught (Error (PyExc "ValueError" "bad") raise)))))
   (println! "UNIT_OMEGA_PORT_BRIDGE_OK"))
