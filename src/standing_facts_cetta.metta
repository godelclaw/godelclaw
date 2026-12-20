; How things stand, said once. What the agent is told about the moment stays in
; the conversation where it was said, and a later telling names only what is
; new. So the conversation only ever grows at its end: what stands before it can
; be reused, and a model's earlier thoughts stay valid.
;
; A matter that lasts stands under a heading ("Your goals:"). Its source says it
; in full every time, also that there is none now or that it could not be read;
; it is told when that is not the last word on it, and again after a while, so
; that it is never far back. A paragraph without a heading is of the moment and
; is always told.
!(import! &self (library str))
!(import! &self (library list))
!(import! &self ./appraisal_cetta.metta)

(= (stands:none) "(none now)")
(= (stands:matter $heading $text)
   (stands:paragraph (str:join "" ($heading ":\n" (if (== (str:trim $text) "") (stands:none) $text)))))
; TEXT as one paragraph that looks the same: its empty lines hold a space.
(= (stands:paragraph $text) (str:join "\n" (map-atom (str:split "\n" (str:trim $text)) $line (if (== $line "") " " $line))))
(= (stands:paragraphs $text) (filter-atom (str:split "\n\n" $text) $one (!= (str:trim $one) "")))
; The heading a paragraph stands under, or "".
(= (stands:heading $paragraph)
   (let $lines (str:split "\n" $paragraph)
     (if (and (> (size-atom $lines) 1) (str:ends-with (car-atom $lines) ":")) (car-atom $lines) "")))

; What TELLINGS, oldest first, said of each matter: ((HEADING PARAGRAPH) ...),
; the last word first.
(= (stands:told $tellings $known)
   (if (== $tellings ()) $known
     (stands:told (cdr-atom $tellings) (stands:tell (stands:paragraphs (car-atom $tellings)) $known))))
(= (stands:tell $paragraphs $known)
   (if (== $paragraphs ()) $known
     (let* (($one (car-atom $paragraphs)) ($heading (stands:heading $one)))
       (stands:tell (cdr-atom $paragraphs) (if (== $heading "") $known (cons-atom ($heading $one) $known))))))
(= (stands:last-word $heading $known)
   (if (== $known ()) ""
     (let ($about $said) (car-atom $known) (if (== $about $heading) $said (stands:last-word $heading (cdr-atom $known))))))

; What of TEXT has to be told after the TELLINGS before it, oldest first. A last
; word holds for fifty tellings, or ten when a person has just spoken: who is
; asked something has the whole before them.
(= (stands:holds-for) 50)
(= (stands:holds-when-asked) 10)
(= (stands:recent $tellings $holds)
   (let $older (- (size-atom $tellings) $holds) (if (> $older 0) (list:drop $older $tellings) $tellings)))
(= (stands:new $text $tellings) (stands:new $text $tellings (stands:holds-for)))
(= (stands:new $text $tellings $holds)
   (let* (($known (stands:told $tellings ())) ($late (stands:recent $tellings $holds)) ($recent (stands:told $late ())))
     (str:join "\n\n" (filter-atom
       (map-atom (stands:paragraphs $text) $one
         (if (and (== (stands:heading $one) "Appraisals:") (appraisal:on?))
           (appraisal:delta $one $known)
           (if (stands:news? $one $known $recent) $one ""))) $output (!= $output "")))))
(= (stands:news? $one $known $recent)
   (let $heading (stands:heading $one)
     (if (== $heading "") True
       (if (!= $one (stands:matter (str:byte-slice $heading 0 (- (str:byte-length $heading) 1)) "")) (!= (stands:last-word $heading $recent) $one)
         ; That there is none is news only after another word.
         (let $said (stands:last-word $heading $known) (and (!= $said "") (!= $said $one)))))))
