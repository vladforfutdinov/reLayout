#!/bin/bash
# macOS e2e in a test VM over SSH, so this Mac's keyboard and screen stay free.
# Ships this checkout's HEAD (a git bundle, nothing pushed) and runs
# scripts/e2e/vm-run.sh there. Host: $RELAYOUT_MAC_VM, default the ssh alias
# `mac-vm`. VM setup: docs/ARCHITECTURE.md (macOS test VM).
# A stopped UTM VM (named $RELAYOUT_MAC_VM_NAME, default `macOS`) is started first and
# closed after the run with its session saved; one that was already open stays open.
set -euo pipefail
cd "$(dirname "$0")/.."
HOST="${RELAYOUT_MAC_VM:-mac-vm}"
VM="${RELAYOUT_MAC_VM_NAME:-macOS}"
UTMCTL="${UTMCTL:-/Applications/UTM.app/Contents/MacOS/utmctl}"

close_vm() {
    "$UTMCTL" suspend "$VM" --save-state && "$UTMCTL" stop "$VM" --force \
        && osascript -e "tell application \"UTM\" to close window \"$VM\"" \
        || echo "could not close the VM: left as it is" >&2
}

if [ -x "$UTMCTL" ] && [ "$("$UTMCTL" status "$VM" 2>/dev/null)" = stopped ]; then
    # UTM cannot restore a saved session then, and the VM boots anew: the session is lost.
    if ioreg -r -k IOConsoleLocked -d 1 | grep '"IOConsoleLocked" = Yes' >/dev/null; then
        echo "this Mac is locked: unlock it to start the VM" >&2; exit 1
    fi
    "$UTMCTL" start "$VM"
    for _ in $(seq 45); do
        ssh -o ConnectTimeout=5 "$HOST" 'pgrep -x Finder' >/dev/null 2>&1 && ready=1 && break
        sleep 2
    done
    [ -n "${ready:-}" ] || { echo "the VM is started, but nobody is logged in to it: log in and run this again" >&2; exit 1; }
    trap close_vm EXIT
fi

bundle=$(mktemp -t relayout-e2e)
git bundle create "$bundle" HEAD 2>/dev/null
scp -q "$bundle" "$HOST:/tmp/relayout.bundle"
rm -f "$bundle"
# A VM closed in the middle of a run ends it within a minute instead of hanging it.
ssh -o ServerAliveInterval=15 -o ServerAliveCountMax=3 "$HOST" "RELAYOUT_E2E_PERF=${RELAYOUT_E2E_PERF:-} RELAYOUT_E2E_THAI=${RELAYOUT_E2E_THAI:-} RELAYOUT_E2E_SPANISH=${RELAYOUT_E2E_SPANISH:-} RELAYOUT_E2E_FRENCH=${RELAYOUT_E2E_FRENCH:-} RELAYOUT_E2E_HEBREW=${RELAYOUT_E2E_HEBREW:-} RELAYOUT_E2E_GREEK=${RELAYOUT_E2E_GREEK:-} bash -s" < scripts/e2e/vm-run.sh
