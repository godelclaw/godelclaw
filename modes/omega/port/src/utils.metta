; Port of upstream Omega's src/utils.py (88c84bee21).
!(import! &self (library list))
!(import! &self py.metta)

; listNew: a new, empty list.
(= (utils.listNew) ())

; listAppend: the list with the item appended.  Python appends in place and
; returns the same list; across PeTTa's Python bridge that list was a fresh
; copy of the MeTTa value, so returning a new list behaves the same.
(= (utils.listAppend $list $item) (list:append $list ($item)))

; listSlice: list[start:stop], with Python's slice bounds.
(= (utils.listSlice $list $start) (utils.listSlice $list $start None))
(= (utils.listSlice $list $start $stop)
   (let (Bounds $a $b) (py.slice-bounds (size-atom $list) $start $stop)
     (list:take (- $b $a) (list:drop $a $list))))
