; with open(path, "r") as f: yaml.safe_load(f): the value as Python data, or
; the exception raised.  The text is read with universal newlines; one that is
; not UTF-8 is refused here by the YAML reader, in Python by the file's
; decoder.  Dates, binary data, sets and ordered maps stay the library's atoms.
!(import! &self (library fs))
!(import! &self (library yaml))
!(import! &self py.metta)

(= (yaml.safe_load-file $path)
   (let $read (fs:read-text-result $path 0 "raw")
     (if (== (car-atom $read) "ok") (yaml.safe_load (py.universal-newlines (car-atom (cdr-atom $read))))
         (py.open-error $read $path))))
(= (yaml.safe_load $text)
   (case (yaml:safe-load $text)
     (((yaml:failed $kind $detail) (py.raise "YAMLError" $detail))
      ($value (yaml.as-python $value)))))
(= (yaml.as-python $value)
   (if (== $value YamlNullV1) None
     (if (!= (get-metatype $value) Expression) $value
       (case $value
         (((YamlSeqV1 $items) (map-atom $items $item (yaml.as-python $item)))
          ((YamlMapV1 $pairs)
           (Dict (map-atom $pairs $pair
                   (let (YamlPairV1 $k $v) $pair ((yaml.as-python $k) (yaml.as-python $v))))))
          ($object $object))))))
