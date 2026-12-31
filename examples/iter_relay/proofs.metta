!(include "Batches.metta")
!(include "Law.metta")
!(map-atom (stays-on resume nop-anywhere sufficient necessary readback after-cut) $law (verify $law))
!(check-batch)
