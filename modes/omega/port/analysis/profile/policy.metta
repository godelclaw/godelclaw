; Algorithmic points and port status of profile/policy.py, and of py_landlock
; 0.1.1 as it uses it (modes/omega/port/src/policy.metta).

(OmegaPoint "profile/policy.py" "apply_security_policy" apply-order
  "A path that is empty or None is warned about and nothing is enforced.  Otherwise the file is loaded, validated and applied; any exception is logged and raised, and the resolved paths are kept under the path's text stripped of whitespace and then of quotes."
  (Test "tests/unit/omega_port_policy.metta" policies-match-upstream))
(OmegaPoint "profile/policy.py" "get_allowed_policy_paths" allowed-paths
  "The paths applied under that key, else those the file gives without validation; as JSON with non-ASCII escaped.  Any exception answers 'Could not retrieve a policy: unexpected exception'."
  (Test "tests/unit/omega_port_policy.metta" policies-match-upstream))
(OmegaPoint "profile/policy.py" "FileSystemPolicy.load_dict" policy-shape
  "version must equal 1 (1.0 and true do); compatibility is compared in upper case and an unknown one is a KeyError; include_workdir is read at the top level, though upstream's own files set it inside filesystem_policy, where it does nothing; a null read_write empties read_only and then fails; a text or mapping is iterated as Python iterates it."
  (Test "tests/unit/omega_port_policy.metta" policies-match-upstream))
(OmegaPoint "profile/policy.py" "FileSystemPolicy._resolve_paths" glob-order
  "Each pattern's matches, each path once, in pathlib's order: by path component, in code-point order."
  (Test "tests/unit/omega_port_policy.metta" policies-match-upstream))
(OmegaPoint "profile/policy.py" "FileSystemPolicy.validate" required-paths
  "A pattern that matches nothing is refused unless it names one of the seven GPU-related prefixes."
  (Test "tests/unit/omega_port_policy.metta" policies-match-upstream))
(OmegaPoint "profile/policy.py" "FileSystemPolicy.apply" landlock-plan
  "Every file-system right the kernel's Landlock ABI knows is handled, and denied where no rule allows it: execute below /, read and write below the read_write directories, read and list below the read_only ones, and fewer rights for a file.  Rights newer than the ABI are dropped, or refused when the policy is a hard requirement.  A dangling link is refused."
  (Test "tests/unit/omega_port_policy.metta" policies-match-upstream))
(OmegaPoint "profile/policy.py" "FileSystemPolicy.apply" enforcement
  "Under an enforced policy, reading, listing, creating, writing, removing and making directories answer as under py_landlock, for this process and the programs it runs."
  (Test "tests/unit/omega_port_policy.metta" enforced-as-upstream))

(PortStatus "profile/policy.py" "_policy_key" (Ported "policy._policy_key"))
(PortStatus "profile/policy.py" "apply_security_policy" (Ported "policy.apply_security_policy"))
(PortStatus "profile/policy.py" "get_allowed_policy_paths" (Ported "policy.get_allowed_policy_paths"))
(PortStatus "profile/policy.py" "FileSystemPolicy.__init__" (Ported "policy.load_dict"))
(PortStatus "profile/policy.py" "FileSystemPolicy.load_file" (Ported "policy.load_file"))
(PortStatus "profile/policy.py" "FileSystemPolicy.load_str" (Ported "policy.load_str"))
(PortStatus "profile/policy.py" "FileSystemPolicy.load_dict" (Ported "policy.load_dict"))
(PortStatus "profile/policy.py" "FileSystemPolicy._resolve_paths" (Ported "policy._resolve_paths"))
(PortStatus "profile/policy.py" "FileSystemPolicy._is_optional" (Ported "policy._is_optional"))
(PortStatus "profile/policy.py" "FileSystemPolicy.validate" (Ported "policy.validate"))
(PortStatus "profile/policy.py" "FileSystemPolicy.apply" (Ported "policy.apply"))
