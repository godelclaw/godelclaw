; Writes src/room_rules.metta from src/Room.module.
;
;   cetta --import-mode ancestor-walk --lang petta --profile extended scripts/generate_room_rules.metta [--check]
;
; --check writes nothing; it exits 1 when the file is not what the module gives.
; A module that does not compile, or another argument, exits 2.
!(import! &self ./scripts/room_rules_compiler.metta)
!(import! &self (library path))
!(import! &self (library system))

(= (grr:at $relative) (path:join (path:dirname (system:entry-directory)) $relative))
(= (grr:refuse $why)
   (progn (system:write stderr (str:join "" ("REFUSE: " (repr $why) "\n"))) (system:exit 2)))
(= (grr:main $args)
   (let ($text $path) ((rr:rules-text (grr:at "src/Room.module")) (grr:at "src/room_rules.metta"))
     (if (not (== (get-type $text) String)) (grr:refuse $text)
       (case $args
         ((() (let $wrote (fs:write $path $text)
                (if (== $wrote ()) (println! "wrote src/room_rules.metta") (grr:refuse $wrote))))
          (("--check")
            (if (and (fs:exists $path) (== (fs:read-text $path) $text))
                (println! "src/room_rules.metta is up to date")
                (progn (system:write stderr "src/room_rules.metta is stale\n") (system:exit 1))))
          ($other (grr:refuse (usage "generate_room_rules.metta [--check]"))))))))
!(grr:main (map-atom (system:args) $arg (str:symbol->string $arg)))
