; Algorithmic points and port status of src/utils.py.

(OmegaPoint "src/utils.py" "listAppend" bridge-copy
  "Python appends in place and returns the list. Omega's MeTTa stores the returned list, and PeTTa's bridge converts the MeTTa list into a fresh Python list on every call, so no alias of the old list can observe the append; a functional append is the same behaviour."
  (Test "tests/unit/omega_port_utils.metta" append-returns-extended-list))
(OmegaPoint "src/utils.py" "listSlice" python-slice-bounds
  "Bounds as Python's: None defaults, negative indices count from the end, both clamp to the length, and stop before start is empty."
  (Test "tests/unit/omega_port_utils.metta" slices-match-cpython))

(PortStatus "src/utils.py" "listNew" (Ported "utils.listNew"))
(PortStatus "src/utils.py" "listAppend" (Ported "utils.listAppend"))
(PortStatus "src/utils.py" "listSlice" (Ported "utils.listSlice"))
