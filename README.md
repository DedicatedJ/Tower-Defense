# Tower Defense Game

A Tower Defense game built with Lua and the LÖVE framework, featuring a faction system, hero powers, and prestige mechanics.

## Features

- **Faction System**: Choose from three unique factions with distinct playstyles
  - Radiant Order: Holy warriors with defensive and healing abilities
  - Shadow Covenant: Dark magic users with crowd control and damage over time
  - Twilight Balance: Hybrid faction with versatile abilities

- **Hero System**: Each faction has two unique heroes with special abilities
  - Your champion fights in battle: move it with H or a click, cast abilities with Q / W / E
  - Unlock and upgrade abilities
  - Passive bonuses for towers

- **Tower Types**:
  - Base towers (Arrow, Cannon, Magic)
  - Faction-specific towers
  - Upgrade paths and synergies

- **Enemy System**:
  - Multiple enemy types (Ground/Air, Melee/Ranged/Magic)
  - Wave-based progression
  - Boss encounters
  - Dynamic scaling

- **Game Progression**:
  - Multiple areas with unique maps
  - Prestige system for increased challenge
  - Unlockable content and upgrades

## Dependencies

- LÖVE 11.5
- HUMP (git submodule: state management and timers)

## Installation

1. Install LÖVE framework from [love2d.org](https://love2d.org/)
2. Clone this repository
3. Fetch HUMP (a git submodule):
   ```bash
   git submodule update --init
   ```
   Or clone with `git clone --recursive`.

## Project Structure

```
Tower Defense/
├── fonts/            (Cinzel, EB Garamond, main.ttf; licenses/)
├── sounds/
│   ├── Music/        (.ogg)
│   ├── sfx/          (.wav)
│   └── vintage/      (the original audio, for Settings > Audio > Vintage sounds)
├── sprites/
│   ├── enemies/
│   │   ├── air/
│   │   └── ground/
│   └── ranged/
│       ├── magic/
│       └── melee/
├── states/
│   ├── splash.lua
│   ├── menu.lua
│   ├── faction_select.lua
│   ├── game.lua
│   └── pause.lua
├── libs/
│   └── hump/
├── tests/            (love . --test; see Tests)
├── main.lua
└── README.md
```

## Running the Game

1. Navigate to the project directory
2. Run with LÖVE:
   ```bash
   love .
   ```

## Tests

The checks drive the real game in-process (`tests/run.lua`, one file per suite) and print `ok` / `FAIL` lines with a summary table. They save under their own identity, so your campaigns are never touched.

```bash
tools/test.sh
```

- `tools/test.sh guide foes` runs only those suites; `tools/test.sh balance` has a bot play every field (not in the default set).
- Without a display the script uses `xvfb-run` (Fedora: `sudo dnf install xorg-x11-server-Xvfb`).
- Same thing by hand: `love . --test [suite ...]`. Exit code 0 means every check passed.

## Development

### Code Standards

- Use camelCase for variable and function names
- Use PascalCase for class-like tables
- Avoid global variables; use local variables or modules
- Follow LÖVE's coding style guidelines

### Adding New Features

1. Create new state files in the `states/` directory
2. Add new assets to appropriate directories
3. Update `main.lua` to include new states
4. Follow the existing code structure and naming conventions

## Building a release

- `python3 tools/build/build.py` writes `dist/TowerDefense.love` (git-tracked game files only; run it with `love dist/TowerDefense.love`).
- `--verify` runs every test suite on the unpacked package, so a file the game needs but the package lacks fails the build.
- `--windows --fetch-love` also writes `dist/TowerDefense-win64.zip`: LÖVE 11.5's `love.exe` with the game fused on, its DLLs and license. `--love-dir <folder>` uses a LÖVE folder you already have instead of downloading.
- Browser build: `python3 tools/web/build.py . <outdir>` (see the header of that script).

## Local check (no hosted CI)

This project has no hosted CI. Every check runs on your machine with `tools/check.sh`:

```bash
sudo dnf install love xorg-x11-server-Xvfb lua python3
```

```bash
git config core.hooksPath .githooks
```

- The second command, once per clone, turns on `.githooks/pre-push`: every `git push` runs the check on the tip commit of each pushed branch and stops the push if it fails.
- `tools/check.sh [commit]` checks HEAD or the given commit in a throwaway clean worktree (uncommitted files never count). Stages: worktree, env (LÖVE must be 11.5), lint (`luac -p` on every Lua file), luacheck (`.luacheckrc`: undefined or stray globals, Lua 5.1 standard; install with `luarocks install --local luacheck`), dash (no em or en dash in owned text files; `Tower Defense assets/`, `libs/`, `fonts/licenses/` and license files are skipped), tests (`tools/test.sh`), build (`tools/build/build.py --verify` and the browser build).
- `tools/check.sh --balance` adds the bot playthrough of every battlefield (about half a minute).
- The last line is `CHECK PASSED <sha>` or `CHECK FAILED at <stage>`.
- Pull requests from others are not tested automatically: run the check on their branch before merging.

## License

No license has been chosen yet. Until one is, the code and assets are not licensed for reuse.

## Design and roadmap

What the game is meant to be: [docs/DESIGN.md](docs/DESIGN.md). Order of work and status: [docs/ROADMAP.md](docs/ROADMAP.md).

## Developer handoff

What is broken or missing, with file references and suggested order of work: [docs/HANDOFF.md](docs/HANDOFF.md).

## Credits

- Game assets created by [Your Name/Team]
- Music made with ElevenLabs Music v2.5 and sound effects made with Mirelo, both through Higgsfield (list in `art/manifest.md`)
- The original audio (`sounds/vintage/`, `sounds/Music/victory.ogg`, and the files in `sounds/sfx/` that the manifest does not list): source and license not recorded
- Built with LÖVE framework 