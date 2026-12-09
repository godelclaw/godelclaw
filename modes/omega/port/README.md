# Omega port

Upstream [Omega](https://github.com/BGI-Foundry/Omega) at `88c84bee21` runs here on CeTTa,
without Python. Its MeTTa core runs from its own files, which `stage.metta` stages for CeTTa.
Its Python helpers are ported to MeTTa here, module by module.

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

## Where it differs from upstream

- A setting that comes from a variable the launcher protects is logged by name, not by
  value; upstream logs every resolved value (`src/config.py`).
- An IRC character whose bytes arrive in two reads is kept whole; upstream decodes each
  read alone and drops it (`channels/irc.py`).
- The authentication proxy answers an error with its status and no HTML page, and drops a
  request that has not arrived within 30 seconds (`proxy/auth_state.py`).
- A YAML date, time, binary value, set or ordered map keeps the YAML library's value
  rather than a Python object; Omega's configuration holds none (`src/config.py`).
- A plugin list that fails to parse is reported in libyaml's words, with line and column,
  rather than in PyYAML's exception text (`src/plugin.py`).
- A logged exception keeps its traceback's last line, which names the exception; the
  Python frames before it have no counterpart (`src/logger.py`).

## How it is checked against upstream

- Upstream's own agent tests, unchanged: 78 of 83 pass, 65 of 70 in `Autotests/mock` and all 13
  in `Autotests/mock_websocket`. Four of the others test upstream's Python `policy.py` directly,
  which the port replaces; one needs a GitHub token. The Slack and Telegram suites talk to the real services
  through bot accounts and are not run.
- Upstream's own MeTTa tests (`tests/*.metta`), staged as the core is: 107 of 109 pass. The
  re-load test in `src_plugin` needs PeTTa 1.0.4's re-import, where current PeTTa, like CeTTa,
  imports a file once; its failure ends the file before the error-plugin test, which passes on
  its own. `tests_mettta_py_metta.metta` tests PeTTa's Python bridge, which the port does not have.
- Upstream's Python unit tests (`Autotests/unit`, `tests/*.py`) test its Python directly.
- Ten scripted scenarios give the log upstream wrote for them, line for line
  (`tests/unit/omega_port_turn.metta`).

## Running it

Build godelclaw as [its README](../../../README.md) describes, natively or with the Dockerfile;
both are tested from a clean Ubuntu 24.04. Then

```sh
OMEGA_CORE=upstream ./run.sh --mode omega
```

runs this port, with the provider settings in [the mode guide](../../README.md). Without
`OMEGA_CORE=upstream`, the `omega` mode runs godelclaw's lighter Omega profile instead.

By itself the port runs from a staged copy of an upstream checkout:

```sh
metta="cetta --lang petta --profile extended --import-mode ancestor-walk --quiet"
$metta modes/omega/port/stage.metta path/to/Omega run/repos/Omega
cd run && OMEGA_DIR=$PWD/repos/Omega $metta repos/Omega/boot.metta provider=OpenAI commchannel=irc
```

It reads upstream's `config/config.yaml` and settings on the command line as upstream does, and
keeps its memories in the store that `METTACLAW_MEMORY_BACKEND_CONFIG` names. A channel runs in a
process of its own (`src/background.metta`), as does background indexing of the knowledge.
`proxy/nginx.sh` starts `port/proxy.metta` where it started `auth_state.py`.

A plug-in written in MeTTa loads as it does upstream. CeTTa runs no Python, so a plug-in that
brings Python of its own runs once that Python is ported, as Omega's own was.
