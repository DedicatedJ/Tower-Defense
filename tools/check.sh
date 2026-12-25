#!/usr/bin/env bash
# Local check: the only CI this project has. Tests one commit in a
# throwaway clean worktree, so uncommitted files never count.
#
#   tools/check.sh                 HEAD
#   tools/check.sh <commit>        that commit
#   tools/check.sh --balance       also the bot playthrough (about half a minute)
#
# Stages: worktree, env, lint, luacheck, dash, tests, build, balance (only with
# --balance). Ends with "CHECK PASSED <sha>" or "CHECK FAILED at <stage>".
# .githooks/pre-push runs it on the tip of every pushed branch
# (git config core.hooksPath .githooks).
#
# Needs (Fedora): sudo dnf install love xorg-x11-server-Xvfb lua python3 luarocks
# and luacheck: luarocks install --local luacheck (~/.luarocks/bin on PATH)
# LOVE must be 11.5, the version the tests are written against.
set -uo pipefail

# A hook may run with these set; they would point git at the wrong tree.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_PREFIX

REV=HEAD
BALANCE=0
for arg in "$@"; do
    case "$arg" in
        --balance) BALANCE=1 ;;
        -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
        -*) echo "unknown option: $arg" >&2; exit 2 ;;
        *) REV="$arg" ;;
    esac
done

REPO="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)" || exit 2
SHA="$(git -C "$REPO" rev-parse --verify --quiet "$REV^{commit}")" || {
    echo "CHECK FAILED at worktree: no commit $REV"; exit 1; }
SHORT="${SHA:0:7}"
WT="$(mktemp -d "${TMPDIR:-/tmp}/td-check-$SHORT-XXXXXX")"
START=$SECONDS
STAGE=""
STAGE_START=0

cleanup() {
    git -C "$REPO" worktree remove --force "$WT" >/dev/null 2>&1 || rm -rf "$WT"
    git -C "$REPO" worktree prune >/dev/null 2>&1
}
trap cleanup EXIT
trap 'echo; echo "CHECK FAILED at ${STAGE:-start} (interrupted)"; exit 130' INT TERM

stage() {
    [ -n "$STAGE" ] && printf '   ok  %s (%ds)\n' "$STAGE" $((SECONDS - STAGE_START))
    STAGE="$1"
    STAGE_START=$SECONDS
    printf '\n== %s: %s\n' "$1" "$2"
}
fail() {
    [ $# -gt 0 ] && echo "   $*"
    echo
    echo "CHECK FAILED at $STAGE"
    exit 1
}

echo "Checking $SHORT $(git -C "$REPO" log -1 --format=%s "$SHA")"

# ---------------------------------------------------------------- worktree
stage worktree "clean checkout of $SHORT in $WT"
git -C "$REPO" worktree add --detach --force "$WT" "$SHA" >/dev/null 2>&1 \
    || fail "git worktree add failed"
# Submodules (libs/hump) come from this clone's copy when it has one, so
# the check needs no network; otherwise from their own remote.
while read -r path; do
    [ -z "$path" ] && continue
    local_copy="$REPO/.git/modules/$path"
    if [ -d "$local_copy" ]; then
        git -C "$WT" config "submodule.$path.url" "$local_copy"
    fi
done < <(git -C "$WT" config -f .gitmodules --get-regexp '\.path$' 2>/dev/null | awk '{print $2}')
git -C "$WT" -c protocol.file.allow=always submodule update --init --quiet \
    || fail "submodule update failed"
cd "$WT" || fail

# --------------------------------------------------------------------- env
stage env "tools on this machine"
need() { command -v "$1" >/dev/null || fail "missing $1 ($2)"; }
need love "sudo dnf install love"
need luac "sudo dnf install lua"
need python3 "sudo dnf install python3"
need luacheck "sudo dnf install luarocks && luarocks install --local luacheck"
LOVE_VERSION="$(love --version 2>&1 | head -1)"
echo "   $LOVE_VERSION"
case "$LOVE_VERSION" in *" 11.5"*) ;; *) fail "the tests need LOVE 11.5" ;; esac
if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
    need xvfb-run "sudo dnf install xorg-x11-server-Xvfb"
    echo "   no display: tests run under xvfb-run"
fi

# -------------------------------------------------------------------- lint
stage lint "luac -p on every tracked Lua file"
count=0
bad=0
while IFS= read -r -d '' f; do
    count=$((count + 1))
    if ! out="$(luac -p "$f" 2>&1)"; then
        echo "   $out"
        bad=$((bad + 1))
    fi
done < <(git ls-files -z -- '*.lua')
echo "   $count files, $bad with syntax errors"
[ "$bad" -eq 0 ] || fail

# luac -p only checks syntax. luacheck (rules in .luacheckrc) catches what
# runs and then crashes, such as a call to a local defined further down
# (it reads as a nil global).
stage luacheck "luacheck with .luacheckrc (globals)"
luacheck --version 2>/dev/null | head -1 | sed 's/^/   /'
luacheck . --formatter plain 2>&1 | sed 's/^/   /'
[ "${PIPESTATUS[0]}" -eq 0 ] || fail "luacheck found problems (rules in .luacheckrc)"

# -------------------------------------------------------------------- dash
# Em dash (U+2014) and en dash (U+2013) are banned in every tracked text
# file we own. Third-party content keeps its own text.
stage dash "no em or en dashes in owned text files"
EM=$'\xe2\x80\x94'
EN=$'\xe2\x80\x93'
third_party() {
    case "$1" in
        "Tower Defense assets/"*|libs/*|fonts/licenses/*) return 0 ;;
    esac
    case "${1##*/}" in
        LICENSE*|LICENCE*|License*|license*|COPYING*|NOTICE*|*-OFL.txt|OFL.txt) return 0 ;;
    esac
    return 1
}
scanned=0
hits=0
while IFS= read -r -d '' f; do
    third_party "$f" && continue
    [ -f "$f" ] || continue
    scanned=$((scanned + 1))
    if lines="$(grep -In -e "$EM" -e "$EN" -- "$f")"; then
        while IFS= read -r line; do
            echo "   $f:${line:0:160}"
            hits=$((hits + 1))
        done <<< "$lines"
    fi
done < <(git ls-files -z)
echo "   $scanned files scanned, $hits lines with a dash"
[ "$hits" -eq 0 ] || fail

# ------------------------------------------------------------------- tests
stage tests "tools/test.sh (every default suite)"
SDL_AUDIODRIVER=dummy bash tools/test.sh 2>&1 | sed 's/^/   /'
[ "${PIPESTATUS[0]}" -eq 0 ] || fail "test suites failed"

# ------------------------------------------------------------------- build
stage build "desktop .love (verified) and browser build"
SDL_AUDIODRIVER=dummy python3 tools/build/build.py --verify 2>&1 | sed 's/^/   /'
[ "${PIPESTATUS[0]}" -eq 0 ] || fail "desktop build failed"
[ -s dist/TowerDefense.love ] || fail "dist/TowerDefense.love missing"
python3 tools/web/build.py . "$WT/build/web" 2>&1 | sed 's/^/   /'
[ "${PIPESTATUS[0]}" -eq 0 ] || fail "browser build failed"
for f in game.json code.json small.json index.html; do
    [ -s "$WT/build/web/$f" ] || fail "browser build is missing $f"
done
python3 - "$WT/build/web" <<'PY' || fail "browser build does not match its file list"
import base64, json, os, sys
web = sys.argv[1]
m = json.load(open(f"{web}/game.json"))
bundles = [m["code"], m["small"]] + m["packs"]
for path, size in bundles + [["game/" + p, n] for p, n in m["assets"]]:
    assert os.path.getsize(f"{web}/{path}") == size, path
names = [p for p, _ in m["assets"]] + [f for path, _ in bundles for f in json.load(open(f"{web}/{path}"))]
assert len(names) == len(set(names)) == m["files"], "files missing or listed twice"
for path, _ in bundles[1:]:
    for f, data in json.load(open(f"{web}/{path}")).items():
        assert base64.b64decode(data) == open(f, "rb").read(), f
PY
echo "   browser build: game.json, code.json, small.json, packs, index.html"

# ----------------------------------------------------------------- balance
if [ "$BALANCE" -eq 1 ]; then
    stage balance "bot playthrough of every battlefield"
    SDL_AUDIODRIVER=dummy bash tools/test.sh balance 2>&1 | sed 's/^/   /'
    [ "${PIPESTATUS[0]}" -eq 0 ] || fail "the bot lost a battlefield"
fi

printf '   ok  %s (%ds)\n' "$STAGE" $((SECONDS - STAGE_START))
STAGE=""
echo
echo "Total $((SECONDS - START))s"
echo "CHECK PASSED $SHA"
