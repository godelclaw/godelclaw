; Port status of src/memory_export.py (modes/omega/port/src/memory_export.metta).

(OmegaPoint "src/memory_export.py" "handle_export_command" export-command
  "A message whose text after the last ': ' is /memory-export or /memory-export@bot, in any case, is a command: nothing when exports are off, refused without an authenticated user, refused with the usage for a component other than history, ltm and both."
  (Test "tests/unit/omega_port_channels.metta" channels-match-upstream))

(PortStatus "src/memory_export.py" "is_export_enabled" (Ported "memory_export.is_export_enabled"))
(PortStatus "src/memory_export.py" "is_export_command" (Ported "memory_export.is_export_command"))
(PortStatus "src/memory_export.py" "_command_arguments" (Ported "memory_export._command_arguments"))
(PortStatus "src/memory_export.py" "handle_export_command" (Ported "memory_export.handle_export_command"))
(PortStatus "src/memory_export.py" "_format_export" (Ported "memory_export._format_export"))
