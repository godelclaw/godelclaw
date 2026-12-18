# Attaching a terminal to an agent

The console attaches to an existing agent through authenticated mail backed
by the Space service. It uses the shared MeTTa control and worklog interfaces.

```sh
agent-console --agent NAME
agent-console --agent NAME --status --json
agent-console --agent NAME --command /models --json
agent-console --agent NAME --submit-file INPUT_FILE --json
```

A configured instance supplies its root, state and transport. The `--root`,
`--state` and `--mail-script` options support other local installations.
`--submit -` reads a message from standard input.

## Versioned console installation

Build and inspect a console from the application checkout with the Python-disabled
CeTTa executable matching `CETTA_REF`. Set `CETTA_BIN` to that executable.

```sh
console_metta() {
  "$CETTA_BIN" --no-results --lang petta --profile extended --import-mode ancestor-walk "$@"
}

console_metta scripts/build_console_release.metta --output "$BUILD/console-release"
console_metta scripts/install_console.metta --release "$BUILD/console-release" \
  --prefix "$PREFIX" --engine "$CETTA_BIN" --dry-run
console_metta scripts/install_console.metta --release "$BUILD/console-release" \
  --prefix "$PREFIX" --engine "$CETTA_BIN" --apply --backup-dir "$BACKUPS/console-before"
```

The default prefix is `~/.local`. Build outside the installation prefix and
use a fresh backup directory outside both the prefix and release input.
Inspection checks isolated imports and reports each prior launcher as exact
bytes, mode or link target. Keep that output private if a custom launcher
contains sensitive settings. A different existing launcher or selector
requires explicit `--replace-existing` and a durable backup on apply.

Use `--attach-only` to replace the editor launchers while keeping the worklog
selector. Pass any existing `--mail-script "$MAIL_SCRIPT"` binding to both
inspection and apply. Client state, history, drafts, pending inputs and reply
archives use the same paths after a launcher change.

The shared `console-current` selector supports the command names in
`config/console-entrypoints.json`. The `godel-cli` wrapper supplies
`--agent godel`. Arguments supplied when invoking the wrapper come last and
can override its defaults. Spaces, quotes and multiline values retain their
original argument boundaries.

The release uses the reviewed files in `config/console-native-files.json`.
Its manifest records file hashes, modes, entrypoints and the required CeTTa
revision. Installation checks the engine inventory and the complete snapshot.
A separate binding identity covers the engine hash and exact launcher text.
The installer refuses to alter an existing immutable snapshot with different
content.

The receipt preserves original files, including binary bytes, executable
modes, dangling links and absent launchers.

```sh
console_metta scripts/install_console.metta --rollback "$BACKUPS/console-before"
console_metta scripts/install_console.metta --rollback "$BACKUPS/console-before" --apply
```

The installer records a durable backup before switching the selector.
Cooperating installs and rollbacks take a prefix-local lock. Rollback
preflights every destination, accepts an interrupted apply and refuses later
manual edits. Older backup receipts can restore their recorded launchers.
Use trusted local receipts and paths. Published snapshots are retained, and
running frontend processes keep their existing sessions.

To exercise the packaging and recovery fixtures against the selected engine,
run the native console release policy driver from the checkout.

```sh
NATIVE_TEST_CORE="$(dirname "$CETTA_BIN")" NATIVE_TEST_ARTIFACTS="$BUILD/console-test" \
  console_metta scripts/test_console_release_policy.metta
```

## Session behavior

`/detach` or Ctrl-D leaves cognition running. `/stop` explicitly pauses it.
`/retry` resubmits retained input with its original identity; it does not repeat
model-selected external actions. `/replies` reads retained local replies.

The structured status is a versioned set of timestamped runtime observations.
Unavailable facts stay unknown. A completed provider call is not evidence that
a task or goal is complete.

The interactive console combines live work output with an input composer. Work
output scrolls above four rows that stay on the last lines of the terminal:

```text
◆ work-20261104-225522-a6fe · started by godel · 22:55:24
◇ thinking
  I'm going to begin by checking what's in the workspace.

✓ shell · exit 0 · 0.1s · 22:55:25
  cd /srv/work/ledger && rg -n "db:transaction" docs src | head -20
    docs/native_store/PROTOCOL.txt:90:db:transaction opens a write scope
    output: /srv/agent/memory/coding/work-20261104-225522-a6fe/executions/x1.log

› Continue the existing task, preserving its earlier constraints.
accepted · b52c0e8f3d6a4a0f9b1e2d7c5a8f6e31
───────────────────────────────────────────────────────────────────────────
⠹ work-20261104-225522-a6fe running cd /srv/work/ledger && make test · 4.1s
› Message godel
godel · model-name high · resting 2m10s · work-…-a6fe running 4.1s · queue 2 · last call 9.6s
```

A `◆` line says whose output follows when the session changes. A shell command
is printed verbatim on its own lines and a log path in full; long ones are left
for the terminal to soft-wrap, so tmux copy mode joins them back exactly. Prose
is folded to the width; no line carries a border or trailing spaces. Thinking
and ready transitions are shown only in the status row, not in scrollback.

Below the rule, the activity row shows what is running now (or the keys, when
idle, or how to answer an open menu); the status row shows the agent, its
model, its state (thinking, ready, resting, compacting), the newest active work
session and its state, the agent's input queue and the last model-call latency.
Model, queue and provider backoff come from the same read-only runtime status as
`/status`, sampled every few seconds while no control request is in progress.
Enter sends; Alt-Enter or Ctrl-J starts a new line; pasted text keeps its lines.
Colour follows the terminal palette and is omitted when `NO_COLOR` is set.

Controls reuse the same handlers and menu data as Telegram: models, modes,
engines, fuel, activity, health, start, stop and wake. Menu selection is explicit;
opening a menu never changes a setting. Provider failures do not prevent typing,
submitting input or using controls. Display errors do not consume input.

Normal output belongs in terminal scrollback. Multiline paste, Unicode, keyboard
selection and tmux copy mode should work without mouse capture or an alternate
screen. Rich rendering can remain an optional display mode. Raw tool output
cannot emit terminal control sequences; complete output remains retrievable.

Interactive and scripted clients share these contracts:

- Attach to a named existing session; detaching leaves the agent running.
- Submit with a stable occurrence ID; report acceptance only after durable storage.
- Poll versioned events by cursor; distinguish accepted, running, waiting for
  external input, provider backoff, failed, cancelled and completed outcomes.
- Resume using session, input, action and receipt identities. A lost reply does
  not justify repeating an external action.
- Keep input cancellation, cancellation of a running tool and stopping cognition
  distinct. Preserve the resulting receipts and any uncertain effects.
- Authenticate the local principal at the service boundary. Display text,
  mailbox names and model-generated summaries cannot give anybody the owner's authority.
- Offer plain text and structured output over the same operations, so a test
  program needs no special model prompt to determine runtime state.

The work display remains a replaceable projection. Authoritative inputs,
permissions, snapshots and receipts belong to the shared runtime and ordinary
persistent MeTTa Space interfaces. A terminal adapter must not create a second
knowledge store or depend on fabricated Telegram updates.

Qualification covers native shared menus without inference, controls during a
blocked input publication, multiline bracketed paste in a real terminal, lost
acceptance replies, and reply persistence before acknowledgement.

The backend may refuse input beyond its advertised storage/transport capabilities.
The client reports the actual refusal, retains the original for retry and does
not announce acceptance or truncate the text. Removing remaining backend bounds
and providing a common session service remain native Space work.

Further qualification must cover actual agent replies after live attachment,
detach/reconnect, lost acceptance replies, restart, duplicate submissions,
interleaved output during a multiline paste, large catalogues, and copying text
from tmux scrollback. The same logical session must remain usable through each
frontend independently.
