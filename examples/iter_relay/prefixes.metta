; Check the open stream against the actual rules and continuation.
!(include "Handoff.metta")
!(include "Stream.metta")
!(bind! &base (compare-port &collect))
!(let $r &base $r)
!(stream-study (document:text &page) &base)
