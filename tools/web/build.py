# Browser build (love.js 11.4.1 "compat"):
#   python3 tools/web/build.py . build/web
# Writes game.love.N parts + game.json + index.html into <outdir>.
# love.js, love.wasm and its license come from the npm package love.js
# (node_modules/love.js/src/compat/); copy them into <outdir> beside index.html.
# Only files tracked by git ship, so `git add` new Lua files before building.
import sys, os, zipfile, io, json, subprocess, shutil, hashlib
repo, out = sys.argv[1], sys.argv[2]
INCLUDE = ["main.lua", "conf.lua", "data", "states", "systems", "utils", "libs",
           "sprites", "sounds", "assets", "fonts", "maps"]
files = subprocess.run(["git", "-C", repo, "ls-files", "-z"] + INCLUDE, capture_output=True).stdout.decode().split("\0")
files = [f for f in files if f]
# Submodules (libs/*) are directories in the index: take their Lua files from disk
expanded = []
for f in files:
    full = os.path.join(repo, f)
    if os.path.isdir(full):
        for root, dirs, names in os.walk(full):
            dirs[:] = [d for d in dirs if d not in (".git", "spec", "specs", "docs", "doc", "tests", "examples", "demo", "tutorials", "img", "rockspecs")]
            for n in names:
                if n.endswith(".lua") and n != "main.lua":
                    expanded.append(os.path.relpath(os.path.join(root, n), repo))
    else:
        expanded.append(f)
files = expanded
buf = io.BytesIO()
with zipfile.ZipFile(buf, "w") as z:
    for f in sorted(files):
        data = open(os.path.join(repo, f), "rb").read()
        if f == "conf.lua":
            # love.js is LOVE 11.4; avoid the version mismatch notice
            data = data.replace(b't.version = "11.5"', b't.version = "11.4"')
        if f == "main.lua" and os.environ.get("TD_DEBUG"):
            for k in [b"    Prefs.load()", b"    initSounds()", b"    Sfx.init()", b"    love.filesystem.createDirectory", b"    local lastProfile", b"    Gamestate.switch(SplashState"]:
                data = data.replace(k, b'    print("STEP ' + k.strip()[:30] + b'", os.clock())\n' + k, 1)
            data = (b'io.stdout:setvbuf("no")\nlocal __f=0\nlocal __ld=love.draw\n' + data +
                    b'\nlocal __d=love.draw\nfunction love.draw() __f=__f+1 if __f%60==1 then print("FRAME",__f,require("libs.hump.gamestate").current() and "state" or "nostate") end __d() end\n')
        comp = zipfile.ZIP_STORED if f.lower().endswith((".png", ".jpg", ".mp3", ".ogg")) else zipfile.ZIP_DEFLATED
        z.writestr(zipfile.ZipInfo(f, (2026, 12, 11, 0, 0, 0)), data, compress_type=comp)
blob = buf.getvalue()
os.makedirs(out, exist_ok=True)
for name in os.listdir(out):
    if name.startswith("game.love"): os.remove(os.path.join(out, name))
PART = 6 * 1024 * 1024
parts = []
for i in range(0, len(blob), PART):
    name = "game.love.%d" % (i // PART)
    open(os.path.join(out, name), "wb").write(blob[i:i + PART])
    parts.append([name, len(blob[i:i + PART])])
rev = subprocess.run(["git", "-C", repo, "rev-parse", "--short", "HEAD"], capture_output=True, text=True).stdout.strip()
json.dump({"parts": parts, "size": len(blob), "files": len(files), "commit": rev,
           "sha": hashlib.sha256(blob).hexdigest()[:16]}, open(os.path.join(out, "game.json"), "w"))
print(f"{len(files)} files, {len(blob)/1e6:.1f} MB in {len(parts)} parts, commit {rev}")

shutil.copy(os.path.join(os.path.dirname(os.path.abspath(__file__)), "index.html"), os.path.join(out, "index.html"))
