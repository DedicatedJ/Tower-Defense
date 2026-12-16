#!/usr/bin/env bash
# Runs the game's checks (tests/run.lua): tools/test.sh [suite ...]
#   tools/test.sh               every suite
#   tools/test.sh guide foes    only those
#   tools/test.sh balance       bot playthrough of every field
# Without a display (SSH, a headless box) it uses xvfb-run and silences audio.
# Exit code 0 when every check passes.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
    if ! command -v xvfb-run >/dev/null; then
        echo "No display and no xvfb-run (sudo dnf install xorg-x11-server-Xvfb)" >&2
        exit 2
    fi
    exec env ALSOFT_DRIVERS="${ALSOFT_DRIVERS:-null}" xvfb-run -a love . --test "$@"
fi
exec love . --test "$@"
