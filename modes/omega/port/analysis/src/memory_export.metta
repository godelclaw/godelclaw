; Port status of src/memory_export.py (modes/omega/port/src/memory_export.metta).

(OmegaPoint "src/memory_export.py" "handle_export_command" export-command
  "A message whose text after the last ': ' is /memory-export or /memory-export@bot, in any case, is a command: nothing when exports are off, refused without an authenticated user, refused with the usage for a component other than history, ltm and both."
  (Test "tests/unit/omega_port_channels.metta" channels-match-upstream))
(OmegaPoint "src/memory_export.py" "_export" an-archive-appears-whole
  "History, memories and manifest are written beside the archive's place, packed, read back against their checksums, and only then given the archive's name. Memories are read in pages (memory_portability's exporter, modes/omega/port/src/memory_portability.metta)."
  (Test "tests/unit/omega_port_memory.metta" the-export-is-whole))
(OmegaPoint "src/memory_export.py" "_embedding_options" the-profile-is-the-vectors-own
  "The memory embeds by itself, so the archive names the profile its vectors have and not the provider Omega is set to: an Omega that embeds otherwise then embeds the texts anew."
  (Test "tests/unit/omega_port_memory.metta" the-export-is-whole))

(PortStatus "src/memory_export.py" "is_export_enabled" (Ported "memory_export.is_export_enabled"))
(PortStatus "src/memory_export.py" "is_export_command" (Ported "memory_export.is_export_command"))
(PortStatus "src/memory_export.py" "_command_arguments" (Ported "memory_export._command_arguments"))
(PortStatus "src/memory_export.py" "handle_export_command" (Ported "memory_export.handle_export_command"))
(PortStatus "src/memory_export.py" "_format_export" (Ported "memory_export._format_export"))
(PortStatus "src/memory_export.py" "_resolve_memory_dir" (Ported "memory_export._resolve_memory_dir"))
(PortStatus "src/memory_export.py" "_resolve_chroma_path" (Bound "where the memory lives is the host's configuration"))
(PortStatus "src/memory_export.py" "_cloud_embedder" (Bound "the memory embeds the texts"))
(PortStatus "src/memory_export.py" "_embedding_options" (Bound "the memory embeds the texts"))
(PortStatus "src/memory_export.py" "create_memory_store" (Ported "memory_export.create_memory_store"))
(PortStatus "src/memory_export.py" "_get_transfer" (Ported "memory_export._get_transfer"))
(PortStatus "src/memory_export.py" "_export" (Ported "memory_export._export"))
