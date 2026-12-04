; Port of upstream Omega's src/embedding_models.py (88c84bee21).
!(import! &self (library str))
!(import! &self py.metta)

(= (embedding_models.DEFAULT_MODELS) (Dict (("openai" "text-embedding-3-large") ("asicloud" "WhereIsAI/UAE-Large-V1"))))
(= (embedding_models.DIMENSIONS) (Dict (("text-embedding-3-large" 3072) ("WhereIsAI/UAE-Large-V1" 1024))))
; The configured model, or the provider's default, or OpenAI's.
(= (embedding_models.embedding_model $provider $configured)
   (let $name (py.strip (if (py.truthy $configured) (py.str $configured) ""))
     (if (!= $name "") $name
       (let $models (embedding_models.DEFAULT_MODELS)
         (py.dict-get $models (str:python-casefold (py.str $provider)) (py.dict-get $models "openai" None))))))

; An embedding, as embed answers it: the text it stands for.  The host's memory
; embeds the texts itself, with its own model, and as they are: embed is given the
; text escaped (omega.string-safe), so the escaping is undone here.
(= (embedding_models.embed $text) (Embedding (embedding_models._decode_metta (py.str $text))))
(= (embedding_models._decode_metta $text)
   (str:join "'" (str:split "_apostrophe_" (str:join "\n" (str:split "_newline_" (str:join "\"" (str:split "_quote_" $text)))))))
!(py.record! Embedding embedding_models.embedding-repr)
(= (embedding_models.embedding-repr (Embedding $text)) (str:join "" ("<embedding of " (py.repr $text) ">")))
