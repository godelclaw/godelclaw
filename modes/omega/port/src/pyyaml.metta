; with open(path, "r") as f: yaml.safe_load(f): the value as Python data, or
; the exception raised.  Dates, binary data, sets and ordered maps stay the
; library's atoms.  An error names the place PyYAML names, in libyaml's words.
!(import! &self (library fs))
!(import! &self (library yaml))
!(import! &self (library re))
!(import! &self py.metta)

(= (yaml.safe_load-file $path)
   (let $text (py.read-text $path) (if (py.raised? $text) $text (yaml.load-from $text $path))))
(= (yaml.safe_load $text) (yaml.load-from $text "<unicode string>"))
(= (yaml.load-from $text $name)
   (case (yaml:safe-load $text)
     (((yaml:failed $kind $detail) (py.raise "YAMLError" (yaml.marked $detail $name)))
      ($value (yaml.as-python $value)))))
; "LINE:COLUMN: problem" as PyYAML prints a problem and its mark.
(= (yaml.marked $detail $name)
   (case (re:captures (re:pattern "^([0-9]+):([0-9]+): (.*)$") $detail)
     ((re:no-match $detail)
      ($match (str:join "" ((re:group-text $match $detail 3) "\n  in \"" $name "\", line " (re:group-text $match $detail 1)
                            ", column " (re:group-text $match $detail 2)))))))
(= (yaml.as-python $value)
   (if (== $value YamlNullV1) None
     (if (!= (get-metatype $value) Expression) $value
       (case $value
         (((YamlSeqV1 $items) (map-atom $items $item (yaml.as-python $item)))
          ((YamlMapV1 $pairs)
           (Dict (map-atom $pairs $pair
                   (let (YamlPairV1 $k $v) $pair ((yaml.as-python $k) (yaml.as-python $v))))))
          ($object $object))))))
