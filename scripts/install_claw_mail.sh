#!/bin/sh
# Install the claw-mail client and a Claude or Codex skill for this account from this
# checkout. The client runs on the CeTTa engine named by --engine (or CETTA_BIN):
# its files and a launcher naming that engine go into a content-addressed
# release directory beside the bin directory, and bin/claw-mail links to the
# launcher.
#
# usage: install_claw_mail.sh [--engine CETTA] [--bin-dir DIR] [--skill-dir DIR]
#          [--codex | --codex-only] [--no-skill] [--config PATH] [--socket SOCKET]
#          [--agent NAME] [--force-links]
# --codex also installs the native one-shot listener and selects the Codex skill.
# --codex-only leaves an existing mail client alone. Neither starts a listener.
#
# --socket and --agent write a new private mail.toml (mode 0600); an existing
# one is never changed. --force-links replaces existing symbolic links, never
# regular files.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd -P)
engine=${CETTA_BIN:-}
bin_dir=$HOME/.local/bin
skill_dir=
codex=no
skill=yes
config=${XDG_CONFIG_HOME:-$HOME/.config}/godelclaw/mail.toml
socket=
agent=
force=no

fail() { echo "install_claw_mail: error: $*" >&2; exit 2; }
needs() { [ $# -ge 2 ] || fail "argument $1: expected one argument"; }
while [ $# -gt 0 ]; do
  case $1 in
    --engine|--cetta) needs "$@"; engine=$2; shift 2 ;;
    --bin-dir) needs "$@"; bin_dir=$2; shift 2 ;;
    --skill-dir) needs "$@"; skill_dir=$2; shift 2 ;;
    --codex|--codex-only)
      [ "$codex" = no ] || fail "choose one Codex installation mode"
      codex=$1; shift ;;
    --no-skill) skill=no; shift ;;
    --config) needs "$@"; config=$2; shift 2 ;;
    --socket) needs "$@"; socket=$2; shift 2 ;;
    --agent) needs "$@"; agent=$2; shift 2 ;;
    --force-links) force=yes; shift ;;
    -h|--help) sed -n '2,17s/^# \{0,1\}//p' "$0"; exit 0 ;;
    *) fail "unrecognized arguments: $1" ;;
  esac
done
if [ "$codex" = no ]; then
  skill_dir=${skill_dir:-$HOME/.claude/skills}
else
  skill_dir=${skill_dir:-${CODEX_HOME:-$HOME/.codex}/skills}
  if [ "$skill" = yes ] && [ -e "$skill_dir/claw-mail" ] && [ ! -L "$skill_dir/claw-mail" ]; then
    fail "$skill_dir/claw-mail already exists. Use --no-skill to keep it or choose --skill-dir."
  fi
  if [ "$codex" = --codex-only ] && [ -n "$socket$agent" ]; then
    fail "--codex-only leaves the mail client configuration alone"
  fi
fi
[ -n "$engine" ] || fail "choose the engine with --engine or CETTA_BIN"
case $engine in /*) ;; *) engine=$(pwd -P)/$engine ;; esac
[ -x "$engine" ] || fail "$engine is not an executable engine"
if [ -n "$socket$agent" ] && { [ -e "$config" ] || [ -L "$config" ]; }; then
  fail "$config already exists; edit it to update its settings"
fi

quote() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

mkdir -p "$bin_dir"
store=$(cd "$bin_dir/.." && pwd -P)/share/claw-mail
install_client() {
# The release is named by the digest of what it holds: the two client files
# and the launcher's engine.
digest=$( { sha256sum "$root/scripts/claw_mail_cetta.metta" "$root/scripts/shared_mail.metta" | cut -d' ' -f1
            printf '%s\n' "$engine"; } | sha256sum | cut -d' ' -f1)
release=$store/$digest
mkdir -p "$release"
for name in claw_mail_cetta.metta shared_mail.metta; do
  if [ -e "$release/$name" ]; then
    cmp -s "$root/scripts/$name" "$release/$name" || fail "installed mail snapshot has changed: $release/$name"
  else
    cp "$root/scripts/$name" "$release/$name.$$" && mv "$release/$name.$$" "$release/$name"
  fi
done
launcher="#!/bin/sh
exec $(quote "$engine") --no-results --lang petta $(quote "$release/claw_mail_cetta.metta") \"\$@\""
if [ -e "$release/claw-mail" ]; then
  [ "$(cat "$release/claw-mail")" = "$launcher" ] || fail "installed mail snapshot has changed: $release/claw-mail"
else
  printf '%s\n' "$launcher" > "$release/claw-mail.$$" && chmod 0755 "$release/claw-mail.$$" \
    && mv "$release/claw-mail.$$" "$release/claw-mail"
fi
printf '{\n  "identity": "%s",\n  "engine": "%s",\n  "files": ["claw-mail", "claw_mail_cetta.metta", "shared_mail.metta"]\n}\n' \
  "$digest" "$engine" > "$release/manifest.json"
}

# The companion and skill have their own content identity. A documentation
# update must not replace the native mail client used by other sessions.
install_codex() {
  for name in claw_mail_codex.metta claw_mail_codex.skill; do
    [ -r "$root/scripts/$name" ] || fail "missing $name"
  done
  codex_id=$( { sha256sum "$root/scripts/claw_mail_codex.metta" "$root/scripts/claw_mail_codex.skill" | cut -d' ' -f1
                printf '%s\n' "$engine"; } | sha256sum | cut -d' ' -f1)
  companion=$store/codex/$codex_id
  skill_source=$companion/claw-mail
  mkdir -p "$skill_source"
  snapshot "$root/scripts/claw_mail_codex.metta" "$companion/claw_mail_codex.metta"
  snapshot "$root/scripts/claw_mail_codex.skill" "$skill_source/SKILL.md"
  entry="#!/bin/sh
exec $(quote "$engine") --no-results --lang petta $(quote "$companion/claw_mail_codex.metta") \"\$@\""
  if [ -e "$companion/claw-mail-codex" ]; then
    [ "$(cat "$companion/claw-mail-codex")" = "$entry" ] || fail "installed listener launcher has changed"
  else
    printf '%s\n' "$entry" > "$companion/claw-mail-codex.$$"
    chmod 0755 "$companion/claw-mail-codex.$$"
    mv "$companion/claw-mail-codex.$$" "$companion/claw-mail-codex"
  fi
}

snapshot() {
  if [ -e "$2" ]; then
    cmp -s "$1" "$2" || fail "installed Codex snapshot has changed: $2"
  else
    install -m 0644 "$1" "$2.$$" && mv "$2.$$" "$2"
  fi
}

# Prepare every destination first. Even --force-links replaces only symlinks.
# Keep a copy of each previous link, including its original relative spelling,
# until all requested links and the optional configuration have been published.
prepare_link() {
  pending=
  target=$(readlink -f -- "$1") || fail "cannot resolve $1"
  [ -e "$target" ] || fail "missing target: $1"
  if [ -L "$2" ] && [ "$(readlink -f -- "$2")" = "$target" ]; then return 0; fi
  if [ -e "$2" ] || [ -L "$2" ]; then
    { [ "$force" = yes ] && [ -L "$2" ]; } || fail "$2 exists; keep it or choose another destination"
  fi
  pending=$(mktemp -d -- "$(dirname -- "$2")/.claw-mail.XXXXXXXX")
  if [ -L "$2" ]; then cp -P -- "$2" "$pending/old"; fi
  ln -s -- "$target" "$pending/new"
}

publish_link() {
  [ -n "$1" ] || return 0
  if [ -L "$1/old" ]; then
    [ -L "$2" ] && [ "$(readlink -- "$2")" = "$(readlink -- "$1/old")" ] || fail "$2 changed during installation"
    mv -T -- "$1/new" "$2"
  else
    mv -nT -- "$1/new" "$2"
    [ ! -L "$1/new" ] || fail "$2 appeared during installation"
  fi
}

discard_stage() {
  rm -f -- "$1/new" "$1/old"
  rmdir -- "$1"
}
finish_link() {
  [ -n "$1" ] || return 0
  if [ "$committed" = no ] && [ ! -L "$1/new" ]; then
    # Never roll back over a destination changed by somebody else.
    [ -L "$2" ] && [ "$(readlink -- "$2")" = "$(readlink -f -- "$3")" ] || return 1
    if [ -L "$1/old" ]; then
      mv -T -- "$1/old" "$2" || return 1
    else
      rm -- "$2" || return 1
    fi
  fi
  discard_stage "$1"
}
finish_install() {
  rc=$?
  trap - EXIT
  trap '' HUP INT TERM
  set +e
  # Undo only our own unchanged publication, never another writer's file.
  if [ "$committed" = no ] && [ -n "$config_digest" ] &&
     [ ! -L "$config_tmp" ] && [ -f "$config_tmp" ] &&
     [ ! -L "$config" ] && [ "$config_tmp" -ef "$config" ]; then
    if [ "$(sha256sum < "$config_tmp")" = "$config_digest" ]; then
      rm -- "$config" || echo "Check $config for recovery" >&2
    else
      echo "Leaving changed configuration in place: $config" >&2
    fi
  fi
  finish_link "$skill_job" "$skill_link" "$skill_source" || echo "Check $skill_link and $skill_job for recovery" >&2
  finish_link "$listener_job" "$listener_link" "$listener_source" || echo "Check $listener_link and $listener_job for recovery" >&2
  finish_link "$client_job" "$client_link" "$client_source" || echo "Check $client_link and $client_job for recovery" >&2
  if [ -n "$pending" ] && [ -d "$pending" ]; then discard_stage "$pending"; fi
  if [ -n "$config_tmp" ]; then rm -f -- "$config_tmp"; fi
  exit "$rc"
}

client_source= listener_source= skill_source=$root/.claude/skills/claw-mail
client_link=$bin_dir/claw-mail
listener_link=$bin_dir/claw-mail-codex
skill_link=$skill_dir/claw-mail
if [ "$codex" != no ]; then
  install_codex
  listener_source=$companion/claw-mail-codex
fi
if [ "$codex" != --codex-only ]; then
  install_client
  client_source=$release/claw-mail
fi
if [ "$skill" = yes ]; then
  mkdir -p -- "$skill_dir"
  [ ! "$skill_dir" -ef "$bin_dir" ] || fail "the skill and command cannot share a destination"
fi

committed=no pending= client_job= listener_job= skill_job= config_tmp= config_digest=
trap finish_install EXIT
trap 'exit 1' HUP INT TERM
if [ -n "$client_source" ]; then
  prepare_link "$client_source" "$client_link"; client_job=$pending; pending=
fi
if [ -n "$listener_source" ]; then
  prepare_link "$listener_source" "$listener_link"; listener_job=$pending; pending=
fi
if [ "$skill" = yes ]; then
  prepare_link "$skill_source" "$skill_link"; skill_job=$pending; pending=
fi

if [ -n "$socket$agent" ]; then
  config_dir=$(dirname -- "$config")
  mkdir -p -- "$config_dir"
  config_tmp=$(mktemp -- "$config_dir/.mail.toml.XXXXXXXX")
  chmod 0600 "$config_tmp"
  toml() { printf '%s = "%s"\n' "$1" "$(printf '%s' "$2" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }
  { [ -z "$socket" ] || toml socket "$socket"; [ -z "$agent" ] || toml agent "$agent"; } > "$config_tmp"
fi

publish_link "$client_job" "$client_link"
publish_link "$listener_job" "$listener_link"
publish_link "$skill_job" "$skill_link"
if [ -n "$config_tmp" ]; then
  # Keep the temporary hard link until commit. A failed ln may already
  # have published its destination, including when interrupted by a signal.
  config_digest=$(sha256sum < "$config_tmp")
  ln -T -- "$config_tmp" "$config" || fail "cannot create $config; existing configuration was not replaced"
fi
committed=yes
if [ -n "$client_job" ]; then echo "$client_link"; fi
if [ -n "$listener_job" ]; then echo "$listener_link"; fi
if [ -n "$skill_job" ]; then echo "$skill_link"; fi
if [ -n "$config_tmp" ]; then echo "$config"; fi
