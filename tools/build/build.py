#!/usr/bin/env python3
"""Desktop release build.

    python3 tools/build/build.py                  dist/TowerDefense.love
    python3 tools/build/build.py --verify         then run `love --test` on
                                                  the packaged files
    python3 tools/build/build.py --windows --fetch-love
                                                  also dist/TowerDefense-win64.zip,
                                                  downloading LOVE 11.5 win64
    python3 tools/build/build.py --windows --love-dir <folder>
                                                  the same with a LOVE folder you
                                                  already have (love.exe + DLLs)

The .love holds only git-tracked files the game loads (code, data, art,
sounds, fonts) plus the HUMP submodule's Lua files. Tools, tests, docs, the
art pipeline and "Tower Defense assets/" stay out. Commit or `git add` new
files first: untracked files do not ship.

The Windows zip is LOVE's own love.exe with the .love appended (a "fused"
game, the standard way to ship LOVE), LOVE's DLLs and LOVE's license.

--verify unpacks the .love into a temp folder, copies tests/ beside it and
runs every default suite there (xvfb-run when there is no display), so a
file the game needs but the package lacks fails the build.
"""

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DIST = os.path.join(ROOT, "dist")
NAME = "TowerDefense"
LOVE_VERSION = "11.5"
LOVE_WIN_URL = ("https://github.com/love2d/love/releases/download/%s/love-%s-win64.zip"
                % (LOVE_VERSION, LOVE_VERSION))

# What the game loads at run time (git-tracked files under these paths)
INCLUDE = ["main.lua", "conf.lua", "data", "states", "systems", "utils", "libs",
           "sprites", "sounds", "assets", "fonts"]
# Folders inside submodules that the game never loads
SUBMODULE_SKIP = {".git", "spec", "specs", "docs", "doc", "tests", "examples",
                  "demo", "tutorials", "img", "rockspecs"}


def step(msg):
    print("==> " + msg, flush=True)


def collect():
    out = subprocess.run(["git", "-C", ROOT, "ls-files", "-z"] + INCLUDE,
                         capture_output=True, check=True).stdout.decode()
    files = []
    for f in (x for x in out.split("\0") if x):
        full = os.path.join(ROOT, f)
        if os.path.isdir(full):
            # A submodule (libs/hump): its Lua files and license from disk
            found = 0
            for base, dirs, names in os.walk(full):
                dirs[:] = sorted(d for d in dirs if d not in SUBMODULE_SKIP)
                for n in sorted(names):
                    if (n.endswith(".lua") and n != "main.lua") or n.upper().startswith("LICENSE"):
                        files.append(os.path.relpath(os.path.join(base, n), ROOT).replace(os.sep, "/"))
                        found += 1
            if found == 0:
                sys.exit("submodule %s is empty: run git submodule update --init" % f)
        elif os.path.isfile(full):
            files.append(f)
        else:
            sys.exit("tracked but missing on disk: " + f)
    return files


def build_love():
    step("packing %s.love" % NAME)
    os.makedirs(DIST, exist_ok=True)
    out = os.path.join(DIST, NAME + ".love")
    files = collect()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for f in files:
            z.write(os.path.join(ROOT, f), f)
    print("    wrote %s (%d files, %.1f MB)" % (os.path.relpath(out, ROOT), len(files),
                                                os.path.getsize(out) / 1e6))
    return out


def fetch_love():
    cache = os.path.join(DIST, "cache")
    os.makedirs(cache, exist_ok=True)
    zpath = os.path.join(cache, os.path.basename(LOVE_WIN_URL))
    if not os.path.isfile(zpath):
        step("downloading LOVE %s win64" % LOVE_VERSION)
        with urllib.request.urlopen(LOVE_WIN_URL, timeout=120) as r, open(zpath + ".part", "wb") as f:
            shutil.copyfileobj(r, f)
        os.replace(zpath + ".part", zpath)
    else:
        step("using cached " + os.path.relpath(zpath, ROOT))
    folder = os.path.join(cache, "love-%s-win64" % LOVE_VERSION)
    if not os.path.isdir(folder):
        with zipfile.ZipFile(zpath) as z:
            z.extractall(cache)
    return folder


def build_windows(love_file, love_dir):
    exe = os.path.join(love_dir, "love.exe")
    if not os.path.isfile(exe):
        sys.exit("love.exe not found in %s (use --love-dir or --fetch-love)" % love_dir)
    step("fusing %s.exe" % NAME)
    stage = os.path.join(DIST, NAME + "-win64")
    shutil.rmtree(stage, ignore_errors=True)
    os.makedirs(stage)
    with open(os.path.join(stage, NAME + ".exe"), "wb") as out:
        for part in (exe, love_file):
            with open(part, "rb") as f:
                shutil.copyfileobj(f, out)
    dlls = [n for n in sorted(os.listdir(love_dir)) if n.lower().endswith(".dll")]
    for n in dlls:
        shutil.copy2(os.path.join(love_dir, n), stage)
    if os.path.isfile(os.path.join(love_dir, "license.txt")):
        shutil.copy2(os.path.join(love_dir, "license.txt"), os.path.join(stage, "LOVE-license.txt"))
    zip_path = shutil.make_archive(stage, "zip", DIST, NAME + "-win64")
    print("    wrote %s (%d DLLs, %.1f MB)" % (os.path.relpath(zip_path, ROOT), len(dlls),
                                               os.path.getsize(zip_path) / 1e6))
    return zip_path


def verify(love_file):
    love = shutil.which("love")
    if not love:
        sys.exit("--verify needs `love` on PATH (sudo dnf install love)")
    tmp = tempfile.mkdtemp(prefix="td-release-")
    try:
        step("verifying: love --test on the unpacked .love")
        with zipfile.ZipFile(love_file) as z:
            z.extractall(tmp)
        shutil.copytree(os.path.join(ROOT, "tests"), os.path.join(tmp, "tests"))
        cmd = [love, tmp, "--test"]
        env = dict(os.environ)
        if not env.get("DISPLAY") and not env.get("WAYLAND_DISPLAY"):
            if not shutil.which("xvfb-run"):
                sys.exit("no display and no xvfb-run (sudo dnf install xorg-x11-server-Xvfb)")
            cmd = ["xvfb-run", "-a"] + cmd
            env.setdefault("ALSOFT_DRIVERS", "null")
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=900, env=env)
        lines = proc.stdout.splitlines()
        for l in lines:
            if "FAIL" in l:
                print("    " + l)
        tail = [l for l in lines if l.startswith("TOTAL") or l.startswith("RESULT")]
        for l in tail or lines[-5:]:
            print("    " + l)
        if proc.returncode != 0:
            print(proc.stderr[-2000:])
            sys.exit("the packaged game failed its checks (exit %d)" % proc.returncode)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser(description="Desktop release build")
    ap.add_argument("--windows", action="store_true", help="also build the Windows zip")
    ap.add_argument("--fetch-love", action="store_true",
                    help="download LOVE %s win64 into dist/cache for --windows" % LOVE_VERSION)
    ap.add_argument("--love-dir", help="folder with love.exe and its DLLs")
    ap.add_argument("--verify", action="store_true", help="run love --test on the packaged files")
    args = ap.parse_args()

    love_file = build_love()
    if args.verify:
        verify(love_file)
    if args.windows:
        love_dir = args.love_dir or (fetch_love() if args.fetch_love else None)
        if not love_dir:
            sys.exit("--windows needs --love-dir <folder> or --fetch-love")
        build_windows(love_file, love_dir)
    step("done: " + ", ".join(sorted(os.listdir(DIST))))


if __name__ == "__main__":
    main()
