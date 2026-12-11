# Developer handoff: what is broken or missing

Branch: `dedicatedc/beautiful-thompson-j7pad7`. This branch restyled every screen (fantasy UI in `systems/theme.lua`) and fixed the crashes found along the way. Game logic behind the screens was mostly left alone; this document lists what still needs a developer. A later UX pass (section 10) added settings, keyboard and gamepad navigation, confirm dialogs, onboarding, battle feedback and star results; rows it fixed are marked **Fixed** or **Partly fixed**.

Line numbers are approximate (files moved during the restyle). Function names are the reliable anchor. Sizes: **S** under a day, **M** a few days, **L** a week or more.

## Screen flow today

```
first launch (no profile) -> load_game -> onboarding (name, optional tutorial) -> faction_select -> hero_select -> hub
menu -> Continue -> hub (or straight into a saved battle)            menu -> New/Load -> load_game (delete / overwrite ask first)
hub -> level_select -> game -> (pause) -> results scroll -> next battlefield / replay / hub
hub -> tower_upgrade | shop        menu/pause -> settings (overlay)
menu Quit / Esc and pause Main Menu -> confirm dialog (overlay)
window loses focus in battle -> pause (focus card)
menu -> tutorial | credits (overlays)
launch -> splash -> menu (or load_game on first launch)
menu -> achievements (overlay; shows definitions, nothing unlocks yet, see 2.5)
hub champion card (or C) -> hero_select (change mode) -> hub
hub P or Prestige stat -> prestige -> confirm dialog
pause -> Save and Quit -> menu; level select on the saved field -> Resume Battle (another field asks first)
battle: H or click the champion, click the field to move it; Q / W / E cast abilities
```

## Suggested order of work

1. **Save foundation** (section 1): one save API, settings that persist, slot handling. Everything else writes into it.
2. **Campaign progression** (section 2): record wins, real per-level maps, unlocks from progress.
3. **Economy** (section 3): done (crowns, wares, wave rewards, tower ranks).
4. **Audio** (section 5). Heroes in battle (section 4) and tower upgrade data (3.3) are done.
5. **Window scaling, tests, cleanup** (sections 6 to 8; window scaling is done).
6. **UX follow-ups** (section 10.4).

---

## 1. Save system (crashes and data loss)

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 1.1 | **Fixed.** `systems/prefs.lua` keeps all settings in `settings.json` in the save directory and applies them at boot; the tracked `save/settings.json` is deleted. Left over: `Save:loadSettings/saveSettings/getSettings/setSetting` and `systems/settings.lua` have no callers. | `systems/save.lua` (~188-234), `systems/settings.lua` | Delete the dead settings code. | S |
| 1.2 | Two Save APIs collide. Dot functions overwrite colon methods with the same name (`saveGame` ~55 vs ~329, `setCurrentSlot` ~278 vs ~287). `Save:saveGame(1)` crashes (concatenates the module table). `Save:getCurrentSlot()` reads `self.currentSlot`, nil on the module. `Save:loadGame` uses undefined globals `Hero`, `Map`, `Tower`, `Enemy`, `Projectile`. | `systems/save.lua` | Pick one style (module functions), delete the dead instance API (`Save.new`, `update`, colon methods, `AUTO_SAVE_*`). | S |
| 1.3 | **Fixed.** `systems/battle_save.lua` keeps one battle per slot in `save/battle_<slot>.json`: level, gold, lives, wave and queue, towers (rank, invested gold, kills, scorch), foes (position on the path, health, raised flag, power timers), champion position and cooldowns, battle stats. Shots in flight and short timed effects (slows, burns, auras) end on load. Pause has Save Game and Save and Quit; menu Continue, hub and level select offer Resume; starting another field asks before discarding. A new battle, defeat, victory, Abandon and deleting the profile clear it. Left over: the old `Save.saveGame/loadGame` stubs (1.2). | `systems/battle_save.lua`, `states/pause.lua`, `states/game.lua` setup/waveCleared | | |
| 1.4 | **Fixed.** The last slot is stored in Prefs (`lastSlot`) and restored in `love.load` when its profile file exists. | | | |
| 1.5 | **Partly fixed:** `loadProfile` now caches only the active slot, so previewing slots no longer switches profiles. `loadProfile` also makes the slot active (sets the cached profile). Any code that previews slots through it silently switches profiles; `setCurrentSlot` does not reload the cache, so the next save writes the old profile into the new slot. `load_game.lua` now reads slot files directly to avoid this. | `systems/save.lua` loadProfile, setCurrentSlot, getAllProfiles | Split into pure `readProfile(slot)` and `setActiveProfile(slot)`. | M |
| 1.6 | **Fixed.** Battle end records the level result and pays crowns; the old `saveGameState` call (which overwrote profile fields with battle leftovers) is gone. `Save.saveGameState` has no callers now; delete it with 1.2. | | | |
| 1.7 | **Fixed.** `Save.deleteProfile` with a confirm in load_game; onboarding asks for a commander name (`Save.setPlayerName`). Left over: Back on the name step leaves the new `PlayerN` profile in the slot because load_game writes it first. | `states/load_game.lua`, `states/onboarding.lua` | Write the profile only when the name step is confirmed. | S |
| 1.8 | **Fixed.** The battle autosaves at each wave break (not after the last wave); the stub call in `GameState:enter` is gone. `Save.autoSave` is dead code now; delete it with 1.2. | | | |

## 2. Campaign progression

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 2.1 | **Fixed.** `Save.recordLevelResult(levelId, result)` stores stars, best lives/time/kills, wins, attempts, `completedLevels`, `currentLevel`. Hub, menu, level select and load game read it. | | | |
| 2.2 | **Fixed.** `data/levels.lua` is the one level source: road waypoints, waves, start gold, foe toughness (`hpScale`), color grade, per level (12 levels, 3 per territory). `GameState:setup` and `loadMap(level)` read it; the pathfinder route matches the road cell for cell. Levels without a painted plate get one built at load by `systems/plate.lua` from the Sunlit Meadows painting (about 30 ms). 9 of 12 levels now have painted plates (`sprites/maps/*.png|jpg`); their roads were refitted to the paintings (`painted = true`), which adds second entrances (`branches`, waves alternate between entrances), dead-end painted road (`spurs`) and painted obstacles (`blocked`, grid value 3, no building). Left over: `systems/map.lua` MAP_PRESETS and `systems/level.lua` are superseded (see 8.1); no fog, real portals (teleport) or destructibles. | `data/levels.lua`, `systems/plate.lua` | Optional: painted plates for celestial_citadel, training_grounds, wilderness (art pipeline section 8). A teleport link would make the rejected two-road necropolis painting usable (see `art/manifest.md`). | - |
| 2.3 | **Fixed.** Unlocks come from `Save.isLevelCompleted`; the level list is `data/levels.lua` (`Levels.list(faction)`, `Levels.nextAfter(id)`). | | | |
| 2.4 | **Fixed.** Prestige rewritten: win every battlefield of the faction, then prestige in camp (`states/prestige.lua`, hub stat or P). Up to V; each level adds one boon (start gold, tower cost, champion cooldowns, crown pay, lives), foes +15% health per level, and a crown grant of 250 x level. Results and stars reset; crowns, relics, ranks and deeds are kept. Applied in `GameState:setup`, `loadTowerData`, `Treasury.reward` and the level select tiles. | `systems/prestige.lua` | Done. | M |
| 2.5 | **Fixed.** `systems/achievement.lua` rewritten: eight deeds with conditions the battle can check, earned once per player and kept in `save/achievements.json` (with progress counters: most towers at once, most gold, champion casts, factions won). The battle reports events (`GameState:noteDeed`: tower placed or upgraded, gold, wave cleared, victory, cast); a new deed shows a toast and pays its crowns into the active campaign (`Treasury.grant`), and the results scroll lists them. Hero Legend is now "cast 50 champion abilities" and Tower Synergy "every tower type at rank II or higher in one battle" (hero levels and synergies do not exist). The Hall of Deeds shows rewards and progress bars. | | | |

## 3. Economy, shop and tower upgrades

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 3.1 | **Fixed.** Crowns are the campaign currency, kept in the profile (`systems/treasury.lua`: `crowns`, `crownsEarned`, `relics`, `supplies`). Battles pay them at the end: 60 a victory, 20 a star, 100 for a first clear, 8 per wave held in a defeat; the results scroll lists the payout. Profiles from before the treasury get back pay for past victories by the same rules, once. Battle gold stays per battle. The shop and hub show the crowns purse. Left over: tower upgrades (3.3) do not spend crowns yet. | | | |
| 3.2 | **Fixed.** Wares live in `data/wares.lua`. Relics (bought once) add tower damage, range, fire rate and hero damage, ability recharge and walk speed in every battle (`GameState:applyTowerBonuses`, `GameState:initHero`). Supplies stack: Gold Potion is used when a battle begins; Repair Kit and Freeze Potion are used from the battle's Satchel (R / T or click). `systems/store.lua` and `systems/economy.lua` remain unused; delete them. | | | |
| 3.3 | **Fixed.** `data/tower_tiers.lua` gives the six built towers ranks II and III (damage, range, attack interval; frost slow and bombard splash grow too). A rank is unlocked once in the Workshop (`states/tower_upgrade.lua`) for crowns and saved in `profile.towerUpgrades = { towerId = rank }` (`Treasury.unlockRank`). Towers are built at rank I; in battle, Upgrade raises one to an unlocked rank for gold (`GameState:nextRank`, `tryUpgrade`); relic bonuses stack on top. The old `upgrades`/`appliedUpgrades` path in `systems/tower.lua` and `upgradePaths` in `data/factions.lua` are unused; delete them. | | | |
| 3.4 | **Fixed.** A cleared wave pays 15 + 3 x wave battle gold (shown on the cleared banner and in the results gold); foes gain 5% health per wave after the first, on top of the level's `hpScale` (`GameState.WAVE_*`). Reward/elite/boss logic in `systems/wave.lua` stays unused. | | | |
| 3.5 | **Fixed.** Click or Tab selects a built tower; its card shows rank, stats, Upgrade (gold, or the reason it is refused: locked in the Workshop, short of gold, highest rank) and hold-to-sell. The refund is 70% of everything paid for the tower, upgrades included. Built towers show gold chevrons for ranks II and III. | | | |

## 4. Heroes and factions

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 4.1 | **Fixed.** The champion fights in every battle (`systems/hero.lua`). It starts on the road in front of the keep, strikes the nearest foe in range while standing, and walks where it is sent (H or click it, then click the field). Q / W / E cast its three abilities; each ability is a list of effects (nova, smite, strike, slow, stun, burn, hex, rally, empower, mend) read from `data/heroes.lua`, refuses with a reason when nothing is in reach, and goes on cooldown in game time. The HUD plate shows cooldown sweeps and an ability card on hover; the hub lists abilities with keys and cooldowns. Health and levels: each hero has `health` and `hold` in `data/heroes.lua`. Ground foes that walk into a standing champion are held (up to `hold`: Galahad 3, Zephyr 2, the rest 1) and strike it (`strike` per foe type in `systems/enemy.lua`; dragons fly over). At 0 health it falls, lets them go, and returns to its starting point after 15 game seconds with full health; out of combat it heals 3% a second after 4 s. Levels 1-10 (`systems/hero_level.lua`): experience per champion in `profile.heroXp`, from its kills (zombie and skeleton 3, orc 6, necromancer 8, dragon 25, raised 1), 1 per tower kill in its reach, 10 per wave, 40 per victory; banked at the end of every battle, win or lose, and kept through prestige. Each level past 1: +8% health, +6% damage. Shown on the battle plate and token, hero select, the hub card and the results scroll; the battle save keeps health, a fall and experience so far. Hero Gear in the shop is live (relics, 3.2). | `systems/hero.lua`, `systems/hero_level.lua`, `data/heroes.lua`, `states/game.lua` | | - |
| 4.2 | **Fixed.** One roster: `data/heroes.lua`, two heroes per faction, one per portrait (Sir Galahad, Lady Celestia, Malachi, Morgana, Zephyr, Lyra). `data/factions.lua` lists them per faction. Saved ids from older profiles (paladin, necromancer, balance_mage, dream_walker) map to the hero with the same portrait (`Heroes.legacy`). `systems/faction.lua` (old roster) is now used only by the broken tests (7.1); delete it with them. | | | |
| 4.3 | **Fixed.** Each faction now builds 4 towers: its 2 generic towers plus 2 faction towers with their own mechanic, painted sprite and ranks II/III (`data/tower_tiers.lua`). Radiant: Holy Guardian (blesses towers in reach, +15% damage), Light Bringer (every 4th shot smites x2.5). Shadow: Soul Harvester (kills in its reach pay +2 gold), Void Walker (blight plus slow). Twilight: Balance Keeper (x2 damage to foes above 70% health), Harmony Weaver (shots chain to 2 more foes). The entries in `data/factions.lua` are still unused flavor. | | | |
| 4.4 | `Tower.getTowersByFaction` gives Twilight the Radiant towers (`("twilight"):find("light")` matches first) and duplicates `FACTION_TOWER_SETS` with different ids. | `systems/tower.lua` (~229-308) | Delete it; use `GameState.towersFor` everywhere. | S |

## 5. Battle bugs and audio

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 5.1 | **Fixed.** Bombard splash: the struck foe takes one full hit; others in the radius take `aoeDamageMultiplier` (0.5) falling to half that at the edge. Base damage raised 25 to 35 (ranks 55 and 85) to make up for the lost double hit. | | | |
| 5.2 | **Fixed.** Shots carry buff damage (hero rallies); upgrades still apply on impact. | | | |
| 5.3 | **Mostly fixed.** Foe powers live in `systems/enemy.lua` (`Enemy.powers` builds the text from the numbers): orc armor 35% vs physical (arrow, bolt, cannonball, bomb) and enrage below half health; skeleton immune to damage over time; necromancer raises 2 zombies every 6s (max 6, 60% health, 2 gold); dragon flies a straight line (warned on the map), resists 25% magic, scorches the nearest tower for 2.5s. Champion damage ignores resistances. Wave mix: 1 dragon at wave 8, +1 every second wave. Still open: no attack animation at the keep; `wave.lua` is dead code. | `systems/enemy.lua`, `states/game.lua` `handleFoeEvents` | Attack animation if wanted. | S |
| 5.4 | **Fixed.** Music: `systems/music.lua` crossfades one looping track chosen by the screen (`state.music`, default "menu"; battle "game"; results "victory"/"defeat"), started from the `Gamestate.switch` hook in `main.lua`; volume follows the music slider every frame. Files converted to OGG (clean loops). Effects: `systems/sfx.lua` plays the recorded files for build, sell, upgrade, wave horn, victory, defeat, kills and tower shots (by projectile type), with per-cue gain, minimum gap and voice caps; synthesized cues remain for interface sounds and as fallback. Files normalized to 16-bit mono. Missing files are no longer referenced. In the browser, audio resumes on the first click, tap or key. | | | |
| 5.5 | **Fixed.** 1x / 2x / 3x speed (F, RB, or the top-bar control) with simulation sub-stepping. | | | |
| 5.6 | **Fixed.** Show tutorial controls the build tip in the battle field notes card. | | | |
| 5.7 | Projectiles are culled with `love.graphics.getWidth/Height` against world coordinates, so on a scaled field they vanish early or late. | `systems/tower.lua` (~627) | Cull against the map size. | S |
| 5.8 | `Enemy:draw` draws its own plain health bar and markers, so `battle_fx.drawEnemy` re-draws the sprite to get the new bars. | `systems/enemy.lua` (~566-626) | Add an option to skip the bar and markers; call it from `Fx.drawEnemy`. | S |

## 6. Window size

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 6.1 | **Fixed.** The battle draws in design space, the map scales to the space left by the HUD, `love.resize` is dispatched to states, and a window the player drags keeps its size. Checked at 800x600, 1024x768 and 1920x1080. | | | |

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
| 8.5 | **Fixed.** `states/hero_select.lua` rewritten as the champion screen (faction select -> champions in full -> camp; also opened from the camp to switch heroes). | `states/hero_select.lua` | Done. | S |
| 8.6 | Error utility: `Error.pcall` always toasts "Invalid operation" and callers then toast again (two toasts per failure); the type/code args passed to it are forwarded to the wrapped function instead; `Error.show` is always SYSTEM. No INFO/SUCCESS type (screens show success on their own). | `utils/error.lua` | `Error.pcall(f, type, code)`, `Error.show(msg, type)`, add INFO. | S |
| 8.7 | `systems/tutorial.lua` (in-battle tutorial steps, including an "upgrade_tower" step and `map:getFirstTowerSpot`) is unused and describes features that do not exist. | `systems/tutorial.lua` | Delete, or rebuild once 3.5 and 4.1 exist. | S |
| 8.8 | **`conf.lua` version fixed.** Minor: `hero.lua` typo `abilitReady`; `conf.lua` `t.version = "11.4"` (target 11.5); `level_select` creates an `assets/levels` folder in the save dir; `scripts/generate_placeholders.lua` writes paths nothing uses. | various | Clean up. | S |

## 9. Assets

**Referenced but missing**

- Level thumbnails: none needed; level select and the menu draw each level's plate in small, so cards show the real road. The thumbnail prompts in `art/prompts.md` section 5 are now optional.
- Faction tower sprites (`holy_guardian`, `light_bringer`, `soul_harvester`, `void_walker`, `balance_keeper`, `harmony_weaver`) and faction hero sprites in `data/factions.lua`.
- `sprites/heroes/`, `sprites/abilities/` (hero.lua), tower icons in `systems/ui.lua`.
- Painted map plates for celestial_citadel, training_grounds and wilderness (optional: generated plates are used until then; prompt and blockout for celestial_citadel are in `art/prompts.md` section 8 and `art/guides/`). The other levels are painted (`art/manifest.md`, Higgsfield project section).
- Unused Higgsfield art waiting on features: archangel portrait (no archangel hero), holy shrine tower (no holy tower type), angel walk sheet (no angel unit). See `art/manifest.md`.
- Shop item icons `assets/items/*.png` (the shop draws glyphs instead and will use the files automatically if added).
- Tutorial images `sprites/ui/tutorial/tutorial_N.png` (optional overrides; pages draw their own illustrations).
- Audio files listed in 5.4.

**On disk but unused**

- `Tower Defense assets/` (235 PNG), `sprites/towers/{magic,melee,ranged}/` (93 PNG, likely the faction towers), `sprites/enemies/{air,ground}/` (90 sheets), `sprites/details` (24), `sprites/landscape` (40), `sprites/tiles/terrain.png`.
- Lady Celestia and Morgana portraits; `assets/backgrounds/pause.png`; `sprites/ui/backgrounds/pause.jpg`; `splash.jpg` and `sprites/ui/achievements/*` (not used).

**Must replace before publishing**

- Hero portraits and some backdrops carry a "Grok" watermark (visible bottom-right of `sprites/ui/backgrounds/menu.jpg`, used by the menu, splash, credits and achievements). See `art/README.md`.
- `sprites/ui/backgrounds/splash.jpg` has a different game title ("Fantasy Towers") baked in and is not used.
- Credits have role headings but no real names (made-up placeholder names were removed); README "Credits" still says "[Your Name/Team]". `libs/loveframes` ships but is not credited (remove it per 8.2 or credit it).

---

## 10. UI/UX layer

The UX pass built the mockups from the design canvas ("Tower Defense screen redesign": BattleFeedback, BattleEffects, ConfirmDialog, ResultsV2, LevelSelectV2, Onboarding, SettingsV2, Accessibility, ComingSoon, WideMenu, WideHUD) into the game. This section is the map for anyone extending it.

### 10.1 Shared modules

| Module | What it does | Use it like this |
|---|---|---|
| `systems/prefs.lua` | All player settings in `settings.json` (save dir). Groups: display, audio, controls, accessibility, gameplay. Mirrors the old `gameState.settings` fields for legacy readers. | `Prefs.get(k)`, `Prefs.set(k, v)`, `Prefs.save()`, `Prefs.apply()`, `Prefs.volume("music" / "effects" / "interface")`, `Prefs.snapshot()` / `restore()` |
| `systems/input.lua` | Action list with default keys and pad labels, rebinding (swaps on conflict, refuses Enter/F11/arrows), last-used device, pad-to-key mapping. | `Input.is(key, "callWave")`, `Input.label("speed")`, `Input.bind(id, key)`, `Input.navigating()` |
| `systems/focus.lua` | Keyboard/gamepad focus for any screen: spatial arrows, Tab order, Enter activates, hover sync, ring drawn only while navigating by keys or pad. | `focus:setItems({{id, x, y, width, height, activate}})`, `focus:keypressed(key)`, `focus:draw()` |
| `systems/sfx.lua` | Synthesized cues; no audio files needed. Hover is throttled. | `Sfx.play("click")`, `Sfx.hoverTracker()` |
| `states/confirm.lua` | The one confirm dialog. Safe choice is focused and taken by Esc; facts list what is lost or kept. | `Gamestate.push(Confirm.new({eyebrow, title, body, facts = {{text, kind = "loss" / "keep" / "info"}}, safe, risky, onConfirm}))` |
| `states/onboarding.lua` | New campaign: name, optional field manual, then faction. | Reached from load_game on an empty or overwritten slot. |
| `systems/battle_fx.lua` | Health bars, status badges, merged damage numbers, sparks, bounty coins, placement shapes, spawn/keep markers. | Called from `GameState:draw`. |
| `data/levels.lua` | Every level: road waypoints, waves, start gold, foe health, grade, plate. Painted levels add `branches` (extra entrances), `spurs` and `blocked`. `Levels.validate` checks the road rules (generated: west edge start, east-facing keep, no touching lanes; painted: straight runs, branches end on the main road, no obstacle on road). | `Levels.get(id)`, `Levels.list(faction)`, `Levels.nextAfter(id)`, `Levels.cells(level)`, `Levels.spawns(level)`, `Levels.grid(level)` |
| `systems/plate.lua` | Ground plates: painted file (`sprites/maps/<id>.png` or `.jpg`) if present, else built from the Sunlit Meadows painting (grass patches, road pieces matched by connections and aligned, gate, grade shader). Also thumbnails. | `Plate.get(id)`, `Plate.thumbnail(id)`, `Plate.paintedPath(id)` |
| `systems/battle_results.lua` | Results scroll: stars with reasons, stats, real spoils only, Next Battlefield / Replay / Hub with focus. | `Results.prepare(game)` at game over. |
| `systems/theme.lua` additions | `designBounds()` (window edges in design units, for wide layouts), `uiScale()`, `focusRing`, `keycap` / `keycapWidth`, `soonSeal`, `hatch`, `dashedCircle`, `cv(name)` (color-vision safe colors), `reduceMotion()`. Fonts are rasterized at the current scale, so text stays sharp at 1080p. | |
| `main.lua` | Crossfade between screens (short with Reduce motion), frame cap, F11, focus-loss mute and pause, gamepad buttons translated to keys, `love.resize` dispatch. | |

### 10.2 Rules the UI promises (keep them true)

| Rule | Value | Where |
|---|---|---|
| Game speed | 1x, 2x, 3x | `states/game.lua` |
| Early wave call | +20 gold when called before the auto timer ends | `GameState.EARLY_CALL_BONUS` |
| Auto-call | Next wave 12 s after a clear, when the pref is on | `states/game.lua`, Prefs `autoCallWaves` |
| Stars | Victory; 15+ lives left; no tower sold | `Save.STAR_RULES` |
| Sell | Hold S (or the button) about 0.6 s for a 70% refund; hold can be turned off in Accessibility | Prefs `holdToSell` |
| Pause on focus loss | On by default | Prefs `pauseOnFocusLoss` |

Default keys: Space call wave, F speed, Q/W/E hero abilities, U upgrade, S sell, 1-6 armory slots, Tab next tower, F1 key card, Esc cancel then pause. All but Esc are rebindable in Settings > Controls. Gamepad: A confirm, B back, X sell, Y call wave, Start pause, Back key card, LB ability 1, RB speed, RS next tower, D-pad navigates.

### 10.3 Conventions for new screens

- Lay out at 1024x768 with `Theme.pushDesign()` / `Theme.toDesign()`; anchor wide-only extras with `Theme.designBounds()` (see `states/menu.lua` wide layout).
- Give every interactive thing a Focus item, play `Sfx` on hover and activate, and support Esc as back.
- Anything destructive (quit, abandon, delete, overwrite) goes through `states/confirm.lua` with facts from real data.
- Never show invented numbers. Unbuilt features use the Coming soon treatment (`Theme.hatch` + `Theme.soonSeal` + a one-line reason). Remove each when its feature lands:

| Coming soon marker | Where | Remove when |
|---|---|---|
| (none right now) | | |

### 10.4 Still missing

| # | Gap | Where | What to do | Size |
|---|---|---|---|---|
| 10.4.1 | **Fixed.** A gamepad plays the whole battle (`GameState:gamepadpressed`, `updatePad`): the left stick moves a cursor on the field (gold cell brackets; the build ghost and range follow it), A acts at the cursor (build, select a tower, select or send the champion), B cancels then pauses, Start pauses, X upgrades, Y calls the wave or sells the selected tower (hold), LB / RB cycle the armory, LT / RT / RS cast abilities 1-3, LS selects the champion, D-pad up / down use Repair Kit / Freeze Potion, D-pad left / right change speed, the right stick flicks between towers, Back opens the key card. Hints switch to pad buttons while a pad is in use; moving the mouse switches back. Pad buttons are fixed (keys rebind). Not done: rumble, and no real controller has been tried (tested with a simulated pad). | | | |
| 10.4.2 | No text size option (Interface scale only grows everything up to the window). | `systems/theme.lua` `Theme.font` | Add a text-size multiplier in Prefs applied in `Theme.font`; recheck wrapping on every screen. | M |
| 10.4.3 | **Fixed.** Menu, level select and battle read `data/levels.lua`. | | | |
| 10.4.4 | The tutorial is a 9-page manual, not a guided first battle; its back pill says "Menu" even when opened from onboarding. | `states/tutorial.lua` | Optional guided battle using Prefs `showTutorial`; label the pill from the caller. | M |
| 10.4.5 | **Fixed.** Hero names come from `data/heroes.lua` everywhere. | | | |
| 10.4.6 | **Fixed** with 4.3: armories have 4 towers (keys 1-4). | | | |
| 10.4.7 | Helpers are duplicated across screens: text ellipsis, parchment card, Coming soon panel, purse chip, "Last saved" text, star, gilt tag, check seal, keycap hint row, outlined text, checkbox, segmented control, ribbon banner. | menu, hub, shop, tower_upgrade, achievement, level_select, load_game, onboarding, pause, battle_fx | Promote to `systems/theme.lua` and replace the copies. | M |
| 10.4.8 | The focus ring is a rounded rectangle even on the arched hero portraits in faction select. | `states/faction_select.lua` | Add an arch variant of `Theme.focusRing`. | S |
| 10.4.9 | Color-vision palettes cover battle health, placement and boss colors only. | `Theme.cv` callers | Audit faction colors and the level-select difficulty pips. | S |
| 10.4.10 | No localization: strings are inline. | all states | Move copy to a strings table if translation is planned. | L |
| 10.4.11 | **Fixed** with 1.3: Save Game keeps the battle; the pause sheet shows when it last saved. | | | |

---

## Touch

- **Fixed.** Tower placement on touch screens: the first tap on the field aims (ghost tower, range ring, cost or the reason it cannot be built), a second tap on the same cell builds, a tap elsewhere moves the aim. Mouse play is unchanged. `Input.touch` (systems/input.lua) records that the last press came from a finger; the info card and placement label switch to tap wording.
- Not done: pinch zoom, and hover-only details elsewhere (menu tooltips) have no touch equivalent.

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
- Honest placeholders go in the UI where features are missing. Remove them when the feature lands (Prestige SOON seals are gone).
- Fonts are SIL OFL 1.1 (`fonts/licenses/`). Cinzel Decorative is shipped unmodified because its license reserves the font name.

## Browser build (love.js)

- `python3 tools/web/build.py . build/web`, then copy `love.js`, `love.wasm` and the license from the npm package `love.js` (`src/compat/`) into `build/web/`. Serve the folder over HTTP.
- love.js is LOVE 11.4 on PUC Lua 5.1 with WebGL1. Keep game code Lua 5.1 clean: no `goto`, no LuaJIT-only libraries.
- `systems/web.lua` loads first in `main.lua` and only acts in the browser:
  - strips mipmaps (WebGL1 rejects them on non-power-of-two textures);
  - turns a missing file into a Lua `error()` (in love.js an engine exception inside `pcall` corrupts the stack instead of returning false);
  - validates shaders before compiling them.
- Only git-tracked files ship, so `git add` new files before building.
