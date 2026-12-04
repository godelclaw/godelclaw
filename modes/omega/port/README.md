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
- Where the port differs from upstream on purpose, the point says `Deviation` and why.

## Running it

As one of godelclaw's modes it starts with `OMEGA_CORE=upstream` (`modes/README.md`). By itself
it runs from a staged copy of an upstream checkout:

```sh
metta="cetta --lang petta --profile extended --import-mode ancestor-walk --quiet"
$metta modes/omega/port/stage.metta path/to/Omega run/repos/Omega
cd run && OMEGA_DIR=$PWD/repos/Omega $metta repos/Omega/boot.metta provider=OpenAI commchannel=irc
```

It reads upstream's `config/config.yaml` and settings on the command line as upstream does, and
keeps its memories in the store that `METTACLAW_MEMORY_BACKEND_CONFIG` names. A channel runs in a
process of its own (`src/background.metta`), as does background indexing of the knowledge.
`proxy/nginx.sh` starts `port/proxy.metta` where it started `auth_state.py`.
