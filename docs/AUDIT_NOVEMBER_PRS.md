# Audit: the November pull requests (#2, #3, #4)

Audited 2026-12-16 on branch `dedicatedc/beautiful-thompson-j7pad7`. Read-only: no merges or cherry-picks.

The three PRs are stacked and all branch from `bd83e8a`:

| PR | Branch | Commits |
|---|---|---|
| #2 | `feature/faction-model-c` | 3: adopt faction Model C, remove retired modules, Model C unit tests |
| #3 | `feature/levels-waves` | 5 more: 9-level data-driven campaign, painted maps, sound system, settings, art prompt fixes |
| #4 | `feature/game-polish` | 32 more: polish steps 1-14, 16:9 respec, speed and toughness respec, range cut, tank-only blocking, prompts, BLOCKED.md |

This branch grew from `master` (`db98f7e`) alongside them. `git cherry` marks all 40 commits `+`: none of them is here as a
patch. Both lines rewrote `states/game.lua`, `systems/enemy.lua`, `systems/tower.lua`, `systems/save.lua` and the tests, so
no cherry-pick applies cleanly; every port is rewritten for this tree.

Commits were judged by behavior: a commit counts as done only if the same rule or feature exists in the code here.

## 1. Per-commit status

| # | sha | Subject | Status | Evidence on this branch |
|---|---|---|---|---|
| 1 | a968607 | Adopt faction Model C | Conflicts | `data/heroes.lua` (6 champions with `hold`), `data/tower_tiers.lua` (ranks II/III), `systems/tower.lua` HUMAN/ELF/DWARF sets plus 2 faction towers each. Model C's `systems/unit.lua`, `systems/effects.lua`, `data/shop_items.lua` are absent |
| 2 | 0cca966 | Remove retired faction/hero modules | Superseded | `systems/faction.lua` removed in 44d1d8d; `systems/hero.lua` is the live champion system here |
| 3 | 37b680c | Model C unit tests | Superseded | `tests/run.lua` and its suites (`love . --test`, c636b48) |
| 4 | f2dc688 | 9-level data-driven campaign | Superseded | `data/levels.lua`: the same 9 level ids plus 3 default; `data/waves.lua`: hand-written scripts (9ca0022), not generated waves |
| 5 | b538160 | Game path out of portrait prompts | Superseded | `tools/artkit` has no portrait section; portraits replaced in b422219 |
| 6 | 9a16bf7 | Art batch 2 prompts, map rock detection | Ported (abe7a92) | artcut rock fix ported; turn counts were already in map prompts; Model C hero-sheet prompts do not apply |
| 7 | da9b0b1 | Painted Crystal Spires, Obsidian Caves | Done here; flags ported (abe7a92) | `sprites/maps/crystal_spires.jpg`, `obsidian_caves.jpg` (`painted = true`); artcut `--stretch`, `--road=auto` ported |
| 8 | 3ac1009 | Sound system, settings save/load | Done here | `systems/sfx.lua`, `systems/music.lua`, `systems/prefs.lua` |
| 9 | db3d88c | Add BLOCKED.md | Not ported | Open owner items are tracked in `docs/ROADMAP.md` instead (section 4 below) |
| 10 | ba16687 | Pause menu, game speed | Done here | `states/pause.lua`, `GameState.SPEEDS` |
| 11 | 8ff7cd6 | Dropped-in art picked up | Done here | file-exists fallbacks: `enemy.lua`, `tower.lua`, `plate.lua`, `sfx.lua` |
| 12 | b75aa69 | Every menu screen opens/draws/closes | Test ported (3709737) | screen fixes superseded by the restyles; `tests/screens.lua` added |
| 13 | 9df0628 | Profiles, New Game, Continue | Done here | `states/load_game.lua`, `states/menu.lua` |
| 14 | 495cd29 | Battle feedback | Done here | `systems/battle_fx.lua` |
| 15 | e1a462d | Hotkeys, early wave call | Superseded (different rule) | hotkeys in `systems/input.lua`; early call here is between waves for +20 (`GameState:canCallWave`); overlapping waves not adopted |
| 16 | 5701005 | Hero select: abilities, passive, role | Done here | `states/hero_select.lua` (no passives in this design) |
| 17 | 112e494 | End screen stats | Done here | `systems/battle_results.lua` |
| 18 | 2b921a2 | Real achievements | Done here | `systems/achievement.lua` (Deeds) |
| 19 | d8525e4 | First-time hints | Superseded | `systems/battle_guide.lua` guided first battle, `states/onboarding.lua` |
| 20 | 0d61846 | Restore CRLF in game.lua | Superseded | `states/game.lua` is LF here |
| 21 | 8ef068e | README matches the game | Ported (75b134d) | MIT claim removed (no license chosen); credits placeholders left as the owner asked |
| 22 | 9ad9f16 | Tests on GitHub Actions | Ported (af55278) | `.github/workflows/tests.yml`; balance bot as a manual job. Removed 2026-12-16 (no hosted CI): replaced by `tools/check.sh` and `.githooks/pre-push` |
| 23 | 7ef2bfa | Release build script | Ported (75b134d) | `tools/build/build.py` (.love, Windows zip, `--verify`) |
| 24 | 77365c3 | .gitattributes LF for scripts | Ported (af55278) | `.gitattributes` |
| 25 | 2ea5911 | save.lua shadows gameState | Superseded | `systems/save.lua` rewritten (44d1d8d) |
| 26 | 16ef56f | Audio cap test | Ported (3709737) | `tests/sound.lua` |
| 27 | 50a1262 | Scale to any window, fullscreen | Done here | Theme design-space scaling, `love.resize`, F11 |
| 28 | 91f7cbb | Delete unused code, submodules | Done here | 44d1d8d removed the same modules and libraries |
| 29 | bfaaf7a | Main menu buttons | Done here | `states/menu.lua` |
| 30 | 6e8fa3a | Browser build | Done here | `tools/web/build.py`, `tools/web/index.html` |
| 31 | 31479fe | 16:9 screen 1280x720 | Conflicts; reference for the 16:9 step | `conf.lua` and the design space are 1024x768 |
| 32 | 805aa91 | Wide roads, build zones, HUD over map | Conflicts; reference for the 16:9 step | 24x18 grid of 32 px tiles; no `systems/path.lua` |
| 33 | 751fde0 | Painted maps at 16:9 | Conflicts; reference for the 16:9 step | our 8 painted 4:3 plates follow our layouts; #4's paintings follow #4's 16:9 layouts |
| 34 | 8140ad2 | Enemy speed x1.32, level toughness | Conflicts | tied to #4's longer roads; waves here are hand-written |
| 35 | db2acc2 | Hold map regeneration for 16:9 | Conflicts; reference for the 16:9 step | |
| 36 | bc3990b | Bigger enemies, hero, towers | Conflicts; reference for the 16:9 step | sized for #4's 80 px roads |
| 37 | 41b5022 | Blocking is tank-only | Adopted as a rule, rewrite later | lands with the third champions step, rewritten against `systems/hero.lua` |
| 38 | 832b76c | Range -25%, enemy health x0.75 | Not adopted | numbers are for Model C towers |
| 39 | babc9cc | 16:9 map prompts, layouts | Conflicts; reference for the 16:9 step | |
| 40 | 681d630 | Next free version; Michael's hair | Ported (abe7a92) | `tools/artkit` names the next free `_vN`; no Michael on this roster |

## 2. Decisions (owner, 2026-12-16)

| Topic | Decision |
|---|---|
| Faction model | Keep the current setup (4 towers per faction, Workshop ranks, champions). Model C stays on its branch as a design reference only |
| 9-level campaign | Nothing to port; the 9 levels here are campaign group 1. The generated-wave model is dropped |
| Range cut and health x0.75 | Not adopted |
| Tank-only blocking | Adopted. Rewritten against `systems/hero.lua` in the third champions step, together with Zephyr's hold boost, followed by a balance pass. Not with batch C |
| Screen | **16:9**, switched before any group 2 map is made. #4's respec commits (31479fe, 805aa91, 751fde0, db2acc2, bc3990b, babc9cc) are the reference for that step |
| Early wave call | Current rule kept |
| License | None chosen; README no longer claims MIT |
| Credits | Left as they are for now |
| Hero walk sheets | Not now; a credit estimate for 6 (later 9) comes with the third champions step |

## 3. Pull requests

| PR | Outcome |
|---|---|
| #2 | Closed as superseded; branch kept |
| #3 | Closed as superseded; branch kept |
| #4 | Closed once its ports landed (af55278, 75b134d, abe7a92, 3709737); branch kept as the 16:9 reference |

## 4. BLOCKED.md and art/prompts.md on #4: what still applies

| Item | Status here |
|---|---|
| License | Decided: none for now (README updated) |
| Credit names | Still open; placeholders kept |
| Playtest (feel, sound mix) | Still applies. The balance bot here does cast abilities |
| Hero walk sheets | Need still applies (champions are drawn as portrait tokens); deferred to the third champions step |
| Map order (one master map approved first, the rest attach it) | Applies to every new map |
| Hold map regeneration until the 16:9 pass | Applies now that 16:9 is chosen: no map paintings before the 16:9 step |
| Merge the PRs | Replaced by this audit |

Prompt rules carried forward (in `art/README.md`, "Prompt rules"): next free version; do not copy the reference person;
same-faction champions visibly distinct; per-level rock material; no open ground in road colors.
