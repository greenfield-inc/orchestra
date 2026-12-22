#!/usr/bin/env bash
# User-level Go settings for the operator account. Needs no sudo.
# Prints one "<setting> <status>" line per item; apply.sh adds them to its summary.
set -euo pipefail

DRY_RUN=0
case ${1:-} in
  '') ;;
  --dry-run) DRY_RUN=1 ;;
  *) printf 'Usage: apply-user.sh [--dry-run]\n' >&2; exit 2 ;;
esac

fail() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
GO=/opt/homebrew/bin/go
LABEL=local.go-cache-trim
DOMAIN=gui/$(id -u)
script_source=$SCRIPT_DIR/bin/go-cache-trim
script_dest=$HOME/.local/bin/go-cache-trim
plist_source=$SCRIPT_DIR/launchd/$LABEL.plist
plist_dest=$HOME/Library/LaunchAgents/$LABEL.plist

[[ $(id -u) != 0 ]] || fail "run apply-user.sh as the operator, not root"
[[ $(/usr/bin/plutil -extract ProgramArguments.0 raw "$plist_source") == "$script_dest" ]] ||
  fail "$plist_source does not point at $script_dest; its paths are for another account"

if [[ ! -x $GO ]]; then
  echo "go-trimpath skipped-no-go"
elif [[ $("$GO" env GOFLAGS) == -trimpath ]]; then
  echo "go-trimpath already-correct"
elif (( DRY_RUN )); then
  echo "go-trimpath would-apply"
else
  "$GO" env -w GOFLAGS=-trimpath
  [[ $("$GO" env GOFLAGS) == -trimpath ]] || fail "GOFLAGS did not verify as -trimpath"
  echo "go-trimpath applied"
fi

matches() {
  [[ -f $2 ]] && cmp -s "$1" "$2" && [[ $(stat -f %Lp "$2") == "$3" ]]
}
loaded() {
  launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1
}

script_ok=0; plist_ok=0
if matches "$script_source" "$script_dest" 755; then script_ok=1; fi
if matches "$plist_source" "$plist_dest" 644; then plist_ok=1; fi

if (( script_ok && plist_ok )) && loaded; then
  echo "go-cache-trim already-correct"
  exit 0
fi
if (( DRY_RUN )); then
  echo "go-cache-trim would-apply"
  exit 0
fi

mkdir -p "$HOME/.local/bin" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
if (( ! script_ok )); then install -m 0755 "$script_source" "$script_dest"; fi
if (( ! plist_ok )); then
  install -m 0644 "$plist_source" "$plist_dest"
  if loaded; then launchctl bootout "$DOMAIN/$LABEL"; fi
fi
if ! launchctl print "$DOMAIN" >/dev/null 2>&1; then
  # No GUI session: launchd loads the agent at the operator's next login.
  echo "go-cache-trim loads-at-login"
  exit 0
fi
if ! loaded; then launchctl bootstrap "$DOMAIN" "$plist_dest"; fi
loaded || fail "$LABEL LaunchAgent did not verify"
echo "go-cache-trim applied"
