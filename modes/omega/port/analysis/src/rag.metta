; Algorithmic points and port status of src/rag.py (modes/omega/port/src/rag.metta).

(OmegaPoint "src/rag.py" "_sections_from_headings" heading-sections
  "A heading is one to four # at a line's start, white space and text.  The text before the first heading is a section of its own when it is not empty; a section's breadcrumb is the file and the headings over it, and sections named after a table of contents are left out."
  (Test "tests/unit/omega_port_rag.metta" chunks-match-upstream))
(OmegaPoint "src/rag.py" "_chunk_markdown" small-sections-join
  "A section under 100 characters joins the next one, and its breadcrumb stays for it; the last section is never carried.  A section over 6000 is split at paragraphs, and a paragraph over 6000 is cut at its last space or newline, or at the limit itself."
  (Test "tests/unit/omega_port_rag.metta" chunks-match-upstream))
(OmegaPoint "src/rag.py" "_index_knowledge" atomic-refresh
  "A file whose text is unchanged is skipped.  Otherwise its chunks and its hash are replaced together, after every embedding has succeeded; upstream deletes the old chunks first and leaves the file without any when an embedding fails."
  (Test "tests/unit/omega_port_memory.metta" a-failed-embedding-keeps-the-old-chunks))
(OmegaPoint "src/rag.py" "init_knowledge" background-indexing
  "With knowledgeIndexingBackground set, a process of its own indexes and ends with this one; a second request while it runs answers that it runs.  Upstream uses a daemon thread."
  (Test "tests/unit/omega_port_memory.metta" background-indexing))

(PortStatus "src/rag.py" "_chunk_markdown" (Ported "rag._chunk_markdown"))
(PortStatus "src/rag.py" "_cut_to_limit" (Ported "rag._cut_to_limit"))
(PortStatus "src/rag.py" "_sections_from_headings" (Ported "rag._sections_from_headings"))
(PortStatus "src/rag.py" "_index_knowledge" (Ported "rag._index_knowledge"))
(PortStatus "src/rag.py" "init_knowledge" (Ported "rag.init_knowledge"))
(PortStatus "src/rag.py" "cloud_embed" (Ported "rag.cloud_embed"))
(PortStatus "src/rag.py" "_resolve_knowledge_dir" (Ported "rag._index_knowledge"))
(PortStatus "src/rag.py" "_file_hash" (Bound "memory:group-refresh keeps each file's SHA-256 with its chunks"))
(PortStatus "src/rag.py" "_hash_id" (Bound "memory:group-refresh: the group is named hash_ and the file"))
(PortStatus "src/rag.py" "_get_stored_hash" (Bound "memory:group-refresh reads it"))
(PortStatus "src/rag.py" "_store_hash" (Bound "memory:group-refresh stores it with the chunks, in one transaction"))
(PortStatus "src/rag.py" "_get_collection" (Bound "the agent's memory (sm:open)"))
(PortStatus "src/rag.py" "_configure_chroma_from_env" (Bound "where the memory lives is the host's configuration"))
(PortStatus "src/rag.py" "cloud_embed_batch" (Bound "the memory embeds the texts"))
(PortStatus "src/rag.py" "local_embed_batch" (Bound "the memory embeds the texts"))
(PortStatus "src/rag.py" "check_embedding_profile" (Bound "the memory refuses vectors of another profile"))
(PortStatus "src/rag.py" "ensure_embedding_profile" (Bound "the memory refuses vectors of another profile"))
(PortStatus "src/rag.py" "get_current_embedding_profile" (Bound "the memory refuses vectors of another profile"))
(PortStatus "src/rag.py" "get_existing_LTM_embedding_profile" (Bound "the memory refuses vectors of another profile"))
