; How Omega's Python is written in MeTTa: one form per construct, so every
; function is ported the same way.  Each rule is (PortRule topic python metta
; note).  A function whose port departs from a rule records why in its
; analysis entry.  Rules marked Open wait for a native or a measurement.

; ---------------------------------------------------------------- boundary
(PortRule boundary "(py-call (m.f a b)) in Omega's MeTTa"
  "(py.returned (call.m.f a b)), (= (call.m.f $a $b) (m.f (py.given $a) (py.given $b)))"
  "stage.metta rewrites the calls and generates the wrappers; upstream's MeTTa is otherwise used as authored. bridge.metta converts as PeTTa v1.0.4's py-call does, measured against it: symbols and strings are str, True and False the strs 'true' and 'false', numbers and lists themselves; a returned str is a symbol, None (@ none), and a truth value MeTTa's own unless inside a list.")
(PortRule boundary "a Python exception in Omega's MeTTa"
  "(raise (PyExc class message))"
  "Omega's catch sees (Error (PyExc class message) raise), where PeTTa shows (Error (python_error class <object>) (context ...)) with object addresses; ALERT_FAILED carries the text to the model, so there it is readable.  raise is a function, so a pair that starts with the error's second part is quoted (stage.metta).")
(PortRule boundary "(import! &space $path) in Omega's MeTTa while it runs"
  "workflow.load"
  "PeTTa loads the file again each time, and its functions are global until their atoms are removed. Here a file is imported into a space once and a function belongs to its space, so each load goes through a fresh space and lends the functions to &self until unloading.")
(PortRule boundary "(py-str (x ...)) in Omega's MeTTa" "py-str of lib_llm.metta"
  "PeTTa's lib_llm: the str() of each item joined; the result comes back from Python, so it is a symbol.")
(PortRule boundary "(translatePredicate (p ...)), import_prolog_function"
  "(prolog.goal (p ...)), the predicates of prolog.metta"
  "The SWI-Prolog predicates Omega's MeTTa uses, as functions; the text ones are tested against SWI-Prolog.")
(PortRule naming "def f in module m (the name Omega's MeTTa imports)"
  "(= (m.f $a $b) ...)"
  "Module names are the import names Omega uses (helper, fileio, providers, lib_llm_ext, policy, openclaw, ...). Methods are m.Class.method; nested functions m.f.inner.")
(PortRule boundary "values crossing from MeTTa into Python and back"
  "the MeTTa value itself"
  "Ported functions take and return MeTTa values; where Python saw a converted object, the port behaves as Python did on that object, and what it returns is the Python value as MeTTa data (a str as a String), converted for Omega's MeTTa only at the call site. Values only passed between helpers (request and message objects) may use any representation, but every rendering of them must match.")

; ---------------------------------------------------------------- values
(PortRule value "int, float" "Number"
  "int64 and double. A Python int outside int64 is an explicit error, never a silent wrap.")
(PortRule value "bool" "True, False" "")
(PortRule value "None" "None" "A symbol; never ().")
(PortRule value "str" "String"
  "Lengths, indices and slices count characters as Python does, not bytes.")
(PortRule value "bytes" "a String holding the raw bytes"
  "As fs:read-chunk answers them and fs:write-all writes them; binary:from-raw-bytes makes one from a byte vector.  Decoded only where Python decodes, by str:utf8-feed with Python's errors policy; hashed by crypto:sha256-new, -update and -hexdigest; measured by str:byte-length.")
(PortRule value "tuple" "(a b c)" "Immutable; plain expression.")
(PortRule value "list built and read locally" "an expression built by a fold"
  "The common case: no identity is observable.")
(PortRule value "list mutated through a second reference" "a state cell holding an expression"
  "Aliasing is observable, so identity is kept. Which case applies is recorded per function.")
(PortRule value "dict" "a dict handle (dict:new, dict:get, dict:set!)"
  "Insertion order as Python: an updated key keeps its place. Open: dict:set! requested; dict:put! moves updated keys to the end.")
(PortRule value "set" "Open" "Iteration order of a Python set of strings varies per process, so no rule may depend on it.")

; ---------------------------------------------------------------- functions
(PortRule call "f(a, b=2) with defaults" "(m.f $a $b) plus (= (m.f $a) (m.f $a 2))"
  "Keyword arguments are placed by the callee's signature at port time.")
(PortRule call "*args, **kwargs" "an expression of positionals, a dict of keywords" "")
(PortRule call "lambda x: e" "(|-> ($x) e)" "")
(PortRule call "closure over a variable" "the captured value"
  "Omega never rebinds a captured variable (no nonlocal); a late-binding loop capture is a point.")

(PortRule call "threading.Thread(target=f).start(), and locks"
  "(background.thread! f) in a module with a process of its own"
  "The process runs f as it is written; wherever f waits (background.until), it answers the main program's calls, so module variables need no locks. The main program's object forwards its methods.")

; ---------------------------------------------------------------- control
(PortRule control "if / elif / else" "(if c a b), or case" "Python truthiness is explicit: (py.truthy x).")
(PortRule control "for x in xs, while" "a tail-recursive helper or a fold"
  "break, continue and an early return are explicit results of the helper, never exceptions.")
(PortRule control "comprehensions" "list:map, list:filter, folds"
  "Eager, as Python's list, dict and set comprehensions are.")
(PortRule control "any(...), all(...) over a generator" "a fold that stops early"
  "Short-circuit is kept when the generator has effects or cost.")
(PortRule control "yield" "a list when the consumer reads it whole, otherwise Open"
  "Four yields, all in fileio; each is a point.")

; ---------------------------------------------------------------- errors
(PortRule error "raise E(msg)" "(raise (PyExc \"E\" msg))"
  "Open: needs the native raise (requested). The exception's class is a string; the hierarchy is a table.")
(PortRule error "try: B except E as e: H" "(case (catch B) (((Error (PyExc $class $msg) $_) H-if-class-matches-else-raise-again) ($v $v)))"
  "catch already abandons the protected computation on a raised error, as Python does.")
(PortRule error "finally: F" "run F after catch, then return or raise again" "")
(PortRule error "a native failure" "(PyExc class msg) with Python's class"
  "A file, network or parse failure the Python code catches becomes the exception Python would raise (FileNotFoundError, JSONDecodeError, ...).")
(PortRule error "with open(p) as f / with lock" "the native's scoped form, else try/finally"
  "Exit runs on every path.")

; ---------------------------------------------------------------- objects
(PortRule object "class C(B) with methods" "(m.C.method $self ...) and a class table"
  "An instance is (PyObj C $fields) with a dict handle; a call on an instance dispatches through the class table, so an override in a subclass wins.")
(PortRule object "super().f()" "the base class's method, named directly" "")
(PortRule object "getattr(o, name, default), isinstance" "explicit field and class-table lookups" "")
(PortRule state "a module global" "a state cell per global, created at module initialization"
  "global statements become change-state!; module initialization runs once, in Python's import order.")

; ---------------------------------------------------------------- text
(PortRule text "f-strings and % formatting" "str:concat of parts with (py.format value spec)"
  "Python's renderings of numbers, None and booleans are kept.")

; ---------------------------------------------------------------- effects
(PortRule effect "a library call (os, json, re, time, hashlib, requests, ...)" "a CeTTa native or library"
  "The table of library calls to natives is separate; a missing native is requested with a failing test.")
(PortRule effect "threading" "decided per module"
  "CeTTa has processes, mailboxes and timers, not threads. A module either keeps its concurrency on those, or is bound to Gödelclaw's own channel services with the points it must keep.")
