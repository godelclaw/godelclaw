; Port of upstream Omega's src/websearch.py (88c84bee21).  Upstream searches with
; the ddgs package; the host's search service does here (search:searxng), and a
; search that fails is logged and answers nothing, as there.
!(import! &self (library str))
!(import! &self py.metta)
!(import! &self logging.metta)
!(import! &self host.metta)

(= (websearch.search $query) (websearch.answer $query (search:searxng (py.str $query) 10 "duckduckgo")))
(= (websearch.answer $query $rows)
   (if (search:failed? $rows)
       (let (SearchFailureV1 $provider $reason $attempts) $rows
         (let $_ (logging.emit "websearch" 40 (str:join "" ("Web search failed for query " (py.repr $query) ": " $reason))) ""))
       (str:join "" ("(" (str:join "" (map-atom $rows $row (websearch.row $row))) ")"))))
(= (websearch.row $row)
   (str:join "" ("(TITLE: " (sf:get $row "title" "") " SNIPPET: " (sf:get $row "snippet" "") ") ")))
