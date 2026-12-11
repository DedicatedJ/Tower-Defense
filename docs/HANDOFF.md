# Developer handoff: what is broken or missing

Branch: `dedicatedc/beautiful-thompson-j7pad7`. This branch restyled every screen (fantasy UI in `systems/theme.lua`) and fixed the crashes found along the way. Game logic behind the screens was mostly left alone; this document lists what still needs a developer.

Line numbers are approximate (files moved during the restyle). Function names are the reliable anchor. Sizes: **S** under a day, **M** a few days, **L** a week or more.

## Screen flow today

```
first launch (no profile) -> load_game -> faction_select -> hub
menu -> Continue -> hub            menu -> New/Load -> load_game
hub -> level_select -> game -> (pause) -> results scroll -> hub / retry / menu
hub -> tower_upgrade | shop        menu/pause -> settings (overlay)
menu -> tutorial | credits (overlays)
unreachable: splash, achievement, hero_select (superseded by faction_select)
```

## Suggested order of work

1. **Save foundation** (section 1): one save API, settings that persist, slot handling. Everything else writes into it.
2. **Campaign progression** (section 2): record wins, real per-level maps, unlocks from progress.
3. **Economy** (section 3): one persistent currency; make shop and upgrades spend and keep it; wave rewards.
4. **Heroes in battle** (section 4), **tower upgrade data** (section 3), **audio** (section 5).
5. **Window scaling, tests, cleanup** (sections 6 to 8).

---

## 1. Save system (crashes and data loss)

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 1.1 | Settings never load and save as the text `null`. `Save:loadSettings()` / `Save:saveSettings()` are called on the module, but `settings` only exists on `Save.new()` instances, which nobody creates. The tracked `save/settings.json` literally contains `null`. Uses `io.open` with a CWD-relative path (writes into the game folder, fails in a fused build). Volume and fullscreen reset every launch. | `systems/save.lua` saveSettings/loadSettings (~188-234); called from `main.lua` love.load (~77) and `states/settings.lua` save | Module-level settings via `love.filesystem`; merge into `gameState.settings` at boot, then apply `setVolume` and `love.window.setFullscreen`. Delete the tracked `save/settings.json`. | S-M |
| 1.2 | Two Save APIs collide. Dot functions overwrite colon methods with the same name (`saveGame` ~55 vs ~329, `setCurrentSlot` ~278 vs ~287). `Save:saveGame(1)` crashes (concatenates the module table). `Save:getCurrentSlot()` reads `self.currentSlot`, nil on the module. `Save:loadGame` uses undefined globals `Hero`, `Map`, `Tower`, `Enemy`, `Projectile`. | `systems/save.lua` | Pick one style (module functions), delete the dead instance API (`Save.new`, `update`, colon methods, `AUTO_SAVE_*`). | S |
| 1.3 | Mid-battle save does not exist. `Save.saveGame` is a stub that only prints; there are no serializers. Pause > Save Game now saves the campaign profile only (honest label on screen). | `systems/save.lua` saveGame/loadGame; `states/pause.lua` saveGame | Decide if mid-battle saves are wanted. If yes: serialize towers/enemies/wave/gold and restore in `GameState`. | L |
| 1.4 | Last-played slot is not remembered. `currentSlot` is always 1 at boot, so players on slots 2-5 never get Continue. | `systems/save.lua` (~21); `main.lua` love.load | Persist the last slot (in settings) and restore it before `getCurrentProfile`. | S |
| 1.5 | `loadProfile` also makes the slot active (sets the cached profile). Any code that previews slots through it silently switches profiles; `setCurrentSlot` does not reload the cache, so the next save writes the old profile into the new slot. `load_game.lua` now reads slot files directly to avoid this. | `systems/save.lua` loadProfile, setCurrentSlot, getAllProfiles | Split into pure `readProfile(slot)` and `setActiveProfile(slot)`. | M |
| 1.6 | Battle end writes battle-only fields into the profile (`lives`, `currentWave`, `resources` overwritten with leftover battle gold) and `victory` is sticky (`data.victory or gameState.victory`). Faction/hero are now saved as ids (fixed in this branch). | `systems/save.lua` saveGameState (~340-374); `states/game.lua` gameOver | Replace with `Save.recordLevelResult(levelId, victory, stats)` (see 2.1). | S |
| 1.7 | No way to delete a profile (`Save:deleteSave` only deletes battle saves that are never written). No player name entry: names are always `Player<N>`. `timestamp` is not updated on faction/hero changes or pause saves, so "Last saved" can be stale. | `systems/save.lua`; `states/load_game.lua` | Add `Save.deleteProfile` with a confirm step in load_game; name entry on new chronicle; update timestamp in `saveProfile`. | M |
| 1.8 | Autosave runs once and does nothing (stub). | `states/game.lua` enter; `systems/save.lua` autoSave (~175) | Remove, or autosave the profile after each battle once 2.1 exists. | S |

## 2. Campaign progression

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 2.1 | Wins are never recorded. `completedLevels`, `currentLevel` and unlocks are never written, so the hub always shows Level 1 / 0 victories and the menu always says Level 1. | `states/game.lua` gameOver; `systems/save.lua` saveGameState | `recordLevelResult`: add to `completedLevels`, advance `currentLevel`, save. | M |
| 2.2 | Every level plays the same map. `GameState:setup(faction, hero, levelId)` ignores `levelId`; `loadMap` builds one hardcoded 24x18 path with one plate (`sprites/maps/level1.png`). `systems/map.lua` MAP_PRESETS has entries for all 9 faction levels but nothing reads it; `initMap` is dead; `systems/level.lua` uses an undefined `sti` and points at `maps/<area>/<map>.lua` files that do not exist. | `states/game.lua` setup/loadMap; `systems/map.lua`; `systems/level.lua` | One level source of truth (id -> grid, path, start/end, plate image). Make `loadMap(levelId)` use it. Needs map plates per level (art). | M-L |
| 2.3 | Level unlocks are hardcoded per faction (third level always locked). | `states/level_select.lua` loadLevels | Derive `unlocked` from `completedLevels`. Move the level list into data (it duplicates map.lua/level.lua). | S |
| 2.4 | Prestige can never be earned. `Prestige.prestige` has no callers; `calculatePrestigePoints` reads fields no profile has (`waveNumber`, `hero.level`) and would crash; the reset uses lives 3 / gold 100 instead of the battle's 20 / 200. | `systems/prestige.lua` | Define the trigger (for example all levels cleared), store `prestigeLevel` on the profile, apply the bonuses (`Prestige.getBonus`) in battle setup. | M |
| 2.5 | Achievements are never unlocked. `Achievement.new()` is never called and `update`/`checkAchievements` never run. The only caller is dead hero code calling a nonexistent `Achievement.unlock` (the method is `:unlockAchievement`). Conditions read the global `gameState.towers/resources/currentWave/lives`, but battles keep their own `self.*`; `faction_master` reads `gameState.saveData.completedFactions` (nil, would crash); `perfect_wave` needs fields never set. Save/load use an undefined global `json` (should be `require 'utils.json'`) and `io.open`. Rewards go to the global table, not battle gold. No progress/target data, so the screen's progress bars never show. | `systems/achievement.lua`; `states/game.lua` gameOver (commented out) | Create one tracker, feed it battle data from game.lua, persist unlocks in the profile via love.filesystem, pass it to `AchievementState.new(tracker)`. | M |
| 2.6 | Splash and achievements screens are restyled but unreachable. | `main.lua` love.load; `states/menu.lua` layout | Splash: `Gamestate.switch(SplashState.new(initialState))` in love.load (keeps the no-profile -> load_game logic). Achievements: add a link to the menu's Settings · Tutorial · Credits row that pushes `require('states.achievement').new(tracker)`. | S |

## 3. Economy, shop and tower upgrades

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 3.1 | No persistent currency. Shop and upgrades spend a fake purse (`self.resources = 1000`) that is never read from or saved to the profile. Battle always starts with 200 gold and never reads the profile. | `states/shop.lua` (~32); `states/tower_upgrade.lua` (~34); `states/game.lua` setup | Pick a model (for example `profile.gold += battle reward`), read it on screen setup, save on spend. | M |
| 3.2 | Shop purchases do nothing and are not kept. `owned` resets on every load; `purchaseItem` never applies the item effect (TODO). The screen shows a "Purchases are not kept" note until this is done. `systems/store.lua` / `systems/economy.lua` look like an intended backend but only tests use them. | `states/shop.lua` purchaseItem | Pick one backend, persist owned items, apply effects in battle/hero setup. Remove the footer note. | M |
| 3.3 | No tower has upgrade tiers. The towers the game uses (HUMAN/ELF/DWARF sets in `systems/tower.lua`) define no `upgrades`; `data/factions.lua` has `upgradePaths` for towers the game never builds, in a different format. `profile.towerUpgrades` is never read or written; battle never applies upgrades. | `systems/tower.lua` (~20-107, `TowerInstance:upgrade`); `states/tower_upgrade.lua` | Write tiers as `{level, name, damage, range, attackSpeed, cost}` for archer, cannon, magic, frost, crossbow, bombard. Persist ranks in `profile.towerUpgrades`; apply in `GameState:loadTowerData`. | M |
| 3.4 | No wave rewards or difficulty scaling. Gold comes only from kills; enemy stats are fixed (waves only grow in count). Reward/elite/boss logic in `systems/wave.lua` is unused. | `states/game.lua` update/generateWaveEnemies; `systems/wave.lua` | Wave-clear bonus and HP scaling per wave. | S-M |
| 3.5 | In-battle tower select / upgrade / sell does not exist. | `states/game.lua` | Click a built tower to show its card with Upgrade/Sell (the info card in the HUD is ready for it). | M |

## 4. Heroes and factions

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 4.1 | Heroes never appear in battle. `initHero` is never called; it would also fail: `Hero.init()` is never run, `Hero.create` needs ids from a third roster (knight, mage, ranger...), and abilities in `data/factions.lua` have no `id` while `useAbility` dispatches on `ability.id`. | `states/game.lua` initHero; `systems/hero.lua` | Choose one hero roster, implement the ability handlers, spawn the hero in battle, add ability buttons to the HUD hero plate. | L |
| 4.2 | Three incompatible hero rosters. `data/factions.lua` (paladin, necromancer, balance_mage, dream_walker) is what the screens use; `systems/faction.lua` has named heroes (Sir Galahad, Lady Celestia, Malachi, Morgana, Zephyr, Lyra) matching the portrait art; `systems/hero.lua` has a third set. Portraits are mapped by shared ability names in `data/faction_art.lua`; Celestia and Morgana are unused (Radiant and Shadow have only one hero). | `data/factions.lua`, `systems/faction.lua`, `systems/hero.lua`, `data/faction_art.lua` | Consolidate into one roster with two heroes per faction (matches the art and README). | M |
| 4.3 | Faction towers are placeholders. `FACTION_TOWER_SETS` maps radiant/shadow/twilight to the generic HUMAN/ELF/DWARF sets; the faction towers in `data/factions.lua` (Holy Guardian, Light Bringer, Soul Harvester, Void Walker, Balance Keeper, Harmony Weaver) are unused and have no sprites. | `states/game.lua` FACTION_TOWER_SETS / `GameState.towersFor` | Build the real faction tower sets (likely from `sprites/towers/{magic,melee,ranged}/`). | M-L |
| 4.4 | `Tower.getTowersByFaction` gives Twilight the Radiant towers (`("twilight"):find("light")` matches first) and duplicates `FACTION_TOWER_SETS` with different ids. | `systems/tower.lua` (~229-308) | Delete it; use `GameState.towersFor` everywhere. | S |

## 5. Battle bugs and audio

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 5.1 | Bombard splash hits its target twice at full damage (direct hit plus radius pass). `aoeDamageMultiplier` (0.5) and the distance falloff are ignored. Measured: base 25 dealt 50 to the target. | `systems/tower.lua` (~639-735) | Exclude the primary target from the splash; apply multiplier and falloff. | S |
| 5.2 | Tower buffs never change damage (projectile uses `self.damage`, not `totalDamage`). Harmless until support towers exist. | `systems/tower.lua` (~452-587) | Use the buffed value. | S |
| 5.3 | Enemy data is placeholder: animation data unused, no special abilities (necromancer does not summon, dragon walks the ground path), `attacking` state never plays. `wave.lua` armor/magicResist unused; reward field named `reward` vs `value`. | `systems/enemy.lua`; `systems/wave.lua` | Implement or trim. | M |
| 5.4 | Audio is mostly silent. Code loads `sounds/music/...` but the folder is `sounds/Music` (fails on Linux and in .love builds). Five sfx files it loads do not exist (`enemy_death`, `player_damage`, `hero_ability`, `purchase`, `level_up`); existing ones (`shot_*`, `enemy_hit`, `enemy_die`, `game_over`, `victory`, `tower_upgrade`) are never loaded. Towers play names that are not loaded (`bowShot`, `cannonFire`, `magicCast`). No battle/victory/defeat music; music never loops. Missing sounds fail silently. | `main.lua` initSounds/playSound; `systems/tower.lua` (~810-823) | Fix the folder case, map existing files to the names the code plays, add battle and result music, loop music. | S-M |
| 5.5 | No game speed control. | `states/game.lua` update | Multiply `dt` by a speed factor; add a 1x/2x toggle to the top bar. | S |
| 5.6 | The "Show Tutorial" setting is stored but nothing reads it. | `states/settings.lua`; startup flow | Show the tutorial on first battle when on, or remove the toggle. | S |

## 6. Window size

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 6.1 | The battle HUD uses fixed 1024x768 coordinates while the window is resizable (min 800x600) and F11 toggles fullscreen. Menus scale (`Theme.designTransform`); the battle does not, so at 800x600 the Armory and Call Wave button are off-screen. There is no `love.resize` handler. | `conf.lua`; `states/game.lua` draw/input; `main.lua` | Wrap game draw in `Theme.pushDesign()` and map input with `Theme.toDesign`, or lock the window size. | M |

## 7. Tests

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 7.1 | The suite cannot run: runners read `test.name` on functions, `test_faction` exports `run` instead of `run_tests`, tests call APIs that no longer exist (`Tower.new`, `Enemy.new`; real names are `create`). | `tests/*.lua` | Rewrite against current APIs; add a headless runner (`love . --test` or plain LuaJIT with stubs). | M |

## 8. Dead code and cleanup

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 8.1 | Modules nothing live requires: `systems/economy, store, settings, tutorial, level, faction, wave, visual_effects, weather, ui_enhancements`. Required only from dead code: `systems/ui` (unused local in main.lua, but it pulls `ui_assets` which builds ~20 canvases at boot), `map`, `hero`, `achievement`, `animations`. Several reference undefined globals (`json`, `loveframes`, `sti`, `Gamestate`, `sprites`). `systems/ui.lua` pushes the pause module instead of an instance. | `systems/*` | Delete or wire up per sections 2-4. Drop the unused `require 'systems.ui'` from main.lua first (boot cost). | M |
| 8.2 | Libraries used only by dead modules: `libs/loveframes` (2.4 MB), jumper, sti; `bump` required but unused in tower.lua. | `libs/` | Remove once 8.1 is settled. | S |
| 8.3 | Dead code in `states/game.lua`: `initMap`, `createDefaultMap`, `drawDefaultMap`, unused fields (`heroes`, `currentHero`, `buttons`, `tooltip`, `waveTimer`, `waveDelay`, `timer`), `self.fonts` built from undefined `gFonts` (3 fonts per battle, unused). In tower.lua: `drawPreview`, flame/nature/cone code for towers that do not exist. | `states/game.lua`; `systems/tower.lua` | Delete. | S |
| 8.4 | `main.lua` requires state modules into unused locals; its global `gameState` holds battle fields (lives 3, resources 100) that conflict with the battle (20 / 200) and are misread as a profile by `faction_select` preselect and the menu fallback. | `main.lua` (~5-40) | Keep only settings in a dedicated table; screens use `Save.getCurrentProfile()`. | S |
| 8.5 | `states/hero_select.lua` is superseded and unreachable, and uses `continue` as an identifier (fails `luac5.1 -p`; LuaJIT tolerates it). | `states/hero_select.lua` | Delete it and its require in main.lua. | S |
| 8.6 | Error utility: `Error.pcall` always toasts "Invalid operation" and callers then toast again (two toasts per failure); the type/code args passed to it are forwarded to the wrapped function instead; `Error.show` is always SYSTEM. No INFO/SUCCESS type (screens show success on their own). | `utils/error.lua` | `Error.pcall(f, type, code)`, `Error.show(msg, type)`, add INFO. | S |
| 8.7 | `systems/tutorial.lua` (in-battle tutorial steps, including an "upgrade_tower" step and `map:getFirstTowerSpot`) is unused and describes features that do not exist. | `systems/tutorial.lua` | Delete, or rebuild once 3.5 and 4.1 exist. | S |
| 8.8 | Minor: `prestige.lua` drawPrestigeMenu concatenates a nil global; `hero.lua` typo `abilitReady`; `conf.lua` `t.version = "11.4"` (target 11.5); `level_select` creates an `assets/levels` folder in the save dir; `scripts/generate_placeholders.lua` writes paths nothing uses. | various | Clean up. | S |

## 9. Assets

**Referenced but missing**

- Level thumbnails: 10 of 12 (level_select falls back to crops of the campaign map, which looks fine).
- Faction tower sprites (`holy_guardian`, `light_bringer`, `soul_harvester`, `void_walker`, `balance_keeper`, `harmony_weaver`) and faction hero sprites in `data/factions.lua`.
- `sprites/heroes/`, `sprites/abilities/` (hero.lua), tower icons in `systems/ui.lua`.
- Map plates for every level except `sprites/maps/level1.png`.
- Shop item icons `assets/items/*.png` (the shop draws glyphs instead and will use the files automatically if added).
- Tutorial images `sprites/ui/tutorial/tutorial_N.png` (optional overrides; pages draw their own illustrations).
- Audio files listed in 5.4.

**On disk but unused**

- `Tower Defense assets/` (235 PNG), `sprites/towers/{magic,melee,ranged}/` (93 PNG, likely the faction towers), `sprites/enemies/{air,ground}/` (90 sheets), `sprites/details` (24), `sprites/landscape` (40), `sprites/tiles/terrain.png`.
- Lady Celestia and Morgana portraits; `assets/backgrounds/pause.png`; `sprites/ui/backgrounds/pause.jpg`; `splash.jpg` and `sprites/ui/achievements/*` (only used by unreachable screens).

**Must replace before publishing**

- Hero portraits and some backdrops carry a "Grok" watermark (visible bottom-right of `sprites/ui/backgrounds/menu.jpg`, used by the menu, splash, credits and achievements). See `art/README.md`.
- `sprites/ui/backgrounds/splash.jpg` has a different game title ("Fantasy Towers") baked in and is not used.
- Credits have role headings but no real names (made-up placeholder names were removed); README "Credits" still says "[Your Name/Team]". `libs/loveframes` ships but is not credited (remove it per 8.2 or credit it).

---

## Already fixed in this branch (do not redo)

- Menu had no buttons (empty `self.buttons`); profile was re-read every frame.
- Tower upgrades screen crashed on open (`getTowersByFaction` got an id string; nil upgrade fields).
- Load game listed battle saves that are never written (always empty), crashed on click, crashed on Back/Esc (popped an empty stack), and a new game in an empty slot wrote the previous profile into it.
- Settings Cancel did not restore volume.
- Tutorial crashed on open (nonexistent `initTutorial`); its copy promised in-battle upgrades and hero abilities that do not exist.
- Achievements screen showed hardcoded fake entries with fake dates; its scroll wheel crashed.
- Credits replaced the list with made-up names on enter.
- Pause kept the battle running at 10% speed; Pause > Main Menu left the battle on the state stack; Save Game crashed.
- Battle end saved whole faction/hero tables into the profile (now ids); lives could go negative.
- `Error.handle` crashed on unknown types/codes; raw codes like `PROFILE_MISSING` were shown to players; a missing profile on first launch showed two error toasts.
- Per-screen duplicate `Error.update`/`Error.draw` (notices faded twice as fast).
- Scroll wheel on the upgrades screen only worked after moving the mouse.

## UI notes for whoever builds the missing features

- All drawing goes through `systems/theme.lua` (buttons, panels, fonts, colors, scaling). New screens should copy `states/hub.lua` (full screen) or `states/pause.lua` (overlay).
- Screens are laid out at 1024x768 and scaled with `Theme.pushDesign()` / `Theme.toDesign()`.
- Honest placeholders are in the UI where features are missing (for example "No upgrade tiers are defined for this tower yet", "Purchases are not kept after you leave the shop yet"). Remove them when the feature lands.
- Fonts are SIL OFL 1.1 (`fonts/licenses/`). Cinzel Decorative is shipped unmodified because its license reserves the font name.
