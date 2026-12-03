# Omega port

Upstream Omega's MeTTa core runs as authored. Its Python helpers are ported to
MeTTa here, module by module.

- `records/` is generated from an upstream pin and never edited by hand: one
  record per Python function, class and module initialization (signature,
  source hash, calls, raised and caught exceptions, effects, constructs,
  callers, reachability), the call sites from Omega's MeTTa into Python, and a
  summary.
- `analysis/` is written by hand, per module: each function's algorithmic
  points, its port status (ported, bound to a native service, or dropped with
  a reason) and the tests that cover each point.
- A module is done when every function in it is ported, bound or dropped,
  every point has a passing test, and its recorded behaviour matches CPython's.
- On a new upstream pin, the functions whose source hash changed are the ones
  to port again; their points say what to recheck.
