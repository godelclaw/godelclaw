; Where the staged upstream Omega tree is.  Python's helpers find it from
; their own file's location; the port reads it from OMEGA_DIR, which staging
; sets, and refuses to guess when it is missing.
!(import! &self (library system))
!(import! &self py.metta)
(= (omega.root)
   (let $dir (system:getenv-or-default "OMEGA_DIR" "")
     (if (== $dir "") (py.raise "RuntimeError" "OMEGA_DIR is not set") $dir)))
