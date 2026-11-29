!(import! &self ../src/observe_shown_history_cetta.metta)
!(let $answers (collapse (catch (osh:main (system:args))))
   (case $answers ((($code) (if (== (get-type $code) Number) (system:exit $code) (system:exit 1))) ($bad (system:exit 1)))))
