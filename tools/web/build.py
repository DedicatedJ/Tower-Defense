# Browser build (love.js 11.4.1 "compat"):
#   python3 tools/web/build.py . build/web
# Writes game/<assets>, code.json, game.json and index.html into <outdir>.
# love.js, love.wasm and its license come from the npm package love.js
# (node_modules/love.js/src/compat/); copy them into <outdir> beside index.html.
# Only files tracked by git ship, so `git add` new Lua files before building.
import sys, os, re, json, subprocess, shutil, hashlib, base64
repo, out = sys.argv[1], sys.argv[2]
INCLUDE = ["main.lua", "conf.lua", "data", "states", "systems", "utils", "libs",
           "sprites", "sounds", "assets", "fonts"]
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
# Artifact hosts serve only web types, so assets ship one file each at their own
# type under game/, and Lua and text files go into code.json. The page mounts
# them all as a directory and starts LOVE on it. One artifact version holds at
# most 512 files, so assets under SMALL bytes travel together, as base64, in
# small.json, and the player's own champion (78 larger files per class) in two
# packs of the same form per faction and class: portraits and sheets.
CODE = (".lua", ".txt")
SMALL = 16384
CUSTOM = re.compile(r"^((?:radiant|shadow|twilight)_(?:tank|healer|melee|ranged|bard))_[mf]\d")
MOST = 512 - 4      # love.js, love.wasm, its license and index.html
code, small, packs, assets, h = {}, {}, {}, [], hashlib.sha256()
gamedir = os.path.join(out, "game")
packdir = os.path.join(out, "packs")
shutil.rmtree(gamedir, ignore_errors=True)
shutil.rmtree(packdir, ignore_errors=True)
for f in sorted(files):
    data = open(os.path.join(repo, f), "rb").read()
    if f == "conf.lua":
        # love.js is LOVE 11.4; avoid the version mismatch notice
        data = data.replace(b't.version = "11.5"', b't.version = "11.4"')
    h.update(f.encode() + b"\0" + data)
    if f.lower().endswith(CODE):
        code[f] = data.decode("utf-8")
    elif len(data) < SMALL:
        small[f] = base64.b64encode(data).decode()
    elif CUSTOM.match(os.path.basename(f)):
        kind = "portraits" if f.startswith("assets/") else "sheets"
        name = CUSTOM.match(os.path.basename(f)).group(1) + "_" + kind
        packs.setdefault(name, {})[f] = base64.b64encode(data).decode()
    else:
        dst = os.path.join(gamedir, f)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        open(dst, "wb").write(data)
        assets.append([f, len(data)])
os.makedirs(out, exist_ok=True)
codejson = json.dumps(code, ensure_ascii=False, separators=(",", ":")).encode()
open(os.path.join(out, "code.json"), "wb").write(codejson)
smalljson = json.dumps(small, separators=(",", ":")).encode()
open(os.path.join(out, "small.json"), "wb").write(smalljson)
packlist = []
for name in sorted(packs):
    data = json.dumps(packs[name], separators=(",", ":")).encode()
    os.makedirs(packdir, exist_ok=True)
    open(os.path.join(packdir, name + ".json"), "wb").write(data)
    packlist.append([f"packs/{name}.json", len(data)])
rev = subprocess.run(["git", "-C", repo, "rev-parse", "--short", "HEAD"], capture_output=True, text=True).stdout.strip()
size = len(codejson) + len(smalljson) + sum(n for _, n in packlist) + sum(n for _, n in assets)
json.dump({"code": ["code.json", len(codejson)], "small": ["small.json", len(smalljson)], "packs": packlist, "assets": assets, "size": size, "files": len(files),
           "commit": rev, "sha": h.hexdigest()[:16]}, open(os.path.join(out, "game.json"), "w"))
print(f"{len(files)} files ({len(code)} in code.json, {len(small)} in small.json, {sum(map(len, packs.values()))} in {len(packs)} packs, {len(assets)} assets), {size/1e6:.1f} MB, commit {rev}")

shutil.copy(os.path.join(os.path.dirname(os.path.abspath(__file__)), "index.html"), os.path.join(out, "index.html"))
served = len(assets) + len(packlist) + 3
if served > MOST:
    sys.exit(f"{served} files to serve, the most is {MOST}: raise SMALL in tools/web/build.py")
