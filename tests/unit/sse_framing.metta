;; An SSE stream is framed the same however it arrives: fed in two parts,
;; split at every character of a wire with a byte-order mark, a comment, CRLF
;; line ends, a data field over two lines with non-ASCII text, and a final
;; [DONE], the framer always yields the same frames, and those frames hold the
;; joined data and the [DONE].
!(import! &self ../native_test_support.metta)
!(import! &self ../../src/stream_sse.metta)
!(import! &self (library list))

(= (sse-test:wire) "﻿:ping\r\nevent: x\r\ndata: {\"a\":\r\ndata: \"ž🐈\"}\r\n\r\ndata: [DONE]\n\n")
(= (sse-test:frames $left $right)
   (let* (((SSEBatch $one $a) (sse:feed (sse:new) $left 65536))
          ((SSEBatch $two $b) (sse:feed $one $right 65536)))
     (sse:reverse (sse:reverse $a ()) $b)))
(= (sse-test:split $wire $i)
   (sse-test:frames (str:char-slice $wire 0 $i) (str:char-slice $wire $i (str:char-length $wire))))
!(let* (($wire (sse-test:wire))
        ($length (str:char-length $wire))
        ($whole (sse-test:split $wire 0))
        ; A split that gives no frames, or other frames, is a split that differs.
        ($differs (filter-atom (list:range 0 (+ $length 1)) $i (not (== (collapse (sse-test:split $wire $i)) ($whole)))))
        ($shown (repr $whole)))
   (nt:require the-framer-yields-the-same-frames-at-every-split
     (and (and (== $differs ()) (> $length 40))
          (and (nt:contains $shown "ž🐈") (nt:contains $shown "[DONE]")))))

!(println! UNIT_SSE_FRAMING_OK)
