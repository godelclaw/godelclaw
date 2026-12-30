; Generated from src/Room.module by scripts/generate_room_rules.metta. Do not edit.
(= (room:module-digest) "285227ed3cd01bb4ad165b3ecf77478d07b723957ec48434e3ac4061d86ec296")
(= (room:rule-names) (Begin Stands Moved Enter Finish))
(= (room:rule Begin $V0) (transform $V0 (, (take (Free)) (take (Want $V1 $V2 $V3))) (, (Look $V1 $V2 $V3)) $V0))
(= (room:rule Stands $V0) (transform $V0 (, (take (Look $V1 (On $V2 $V3 $V4) $V5)) (take (Now $V2 $V3))) (, (Look $V1 $V4 $V5) (Now $V2 $V3)) $V0))
(= (room:rule Moved $V0) (transform $V0 (, (take (Look $V1 (On $V2 $V3 $V4) $V5)) (absent (Now $V2 $V3))) (, (Free) (Again $V1 $V2)) $V0))
(= (room:rule Enter $V0) (transform $V0 (, (take (Look $V1 (Bare) (Write $V2 $V3 $V4))) (take (Now $V2 $V5)) (let $N5 (+ $V5 1))) (, (Look $V1 (Bare) $V4) (Now $V2 $N5) (Said $V2 $N5 $V3)) $V0))
(= (room:rule Finish $V0) (transform $V0 (, (take (Look $V1 (Bare) (Mute)))) (, (Free) (Did $V1)) $V0))
