#!/usr/bin/env bash
#
# ci-heavy.sh — run one heavy CI step under the Mac-wide heavy slot, at nice 10.
#
#   ci-heavy.sh <step> -- <command...>
#
# The slot script is PTB_HEAVY_SLOT_SCRIPT (default $HOME/.claude/scripts/heavy-slot.sh). It exists
# only on the maintainer's Mac; on a runner without it the command runs directly. The row label is
# "ptb ci <step>". The slot is tied to this process, so it is freed when the step exits or is
# cancelled. Commands nested inside the step (test-gate.sh runs several swift calls) share its slot.
# The run timer starts after the slot is taken; HEAVY_SLOT_TIMEOUT overrides the 2700 s default.
set -euo pipefail

if [ "$#" -lt 3 ] || [ "$2" != -- ]; then
  echo "usage: ci-heavy.sh <step> -- <command...>" >&2
  exit 2
fi

step=$1
shift 2

slot=${PTB_HEAVY_SLOT_SCRIPT:-$HOME/.claude/scripts/heavy-slot.sh}
if [ ! -f "$slot" ]; then
  echo "[ci-heavy] no heavy-slot script, running '$step' directly"
  exec "$@"
fi

echo "[ci-heavy] waiting for a heavy slot: ptb ci $step"
export HEAVY_SLOT_TIMEOUT=${HEAVY_SLOT_TIMEOUT:-2700}
exec bash "$slot" "ptb ci $step" -- nice -n 10 "$@"
