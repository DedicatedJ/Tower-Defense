# Developer handoff: what is broken or missing

Branch: `dedicatedc/beautiful-thompson-j7pad7`. This branch restyled every screen (fantasy UI in `systems/theme.lua`) and fixed the crashes found along the way. Game logic behind the screens was mostly left alone; this document lists what still needs a developer. A later UX pass (section 10) added settings, keyboard and gamepad navigation, confirm dialogs, onboarding, battle feedback and star results; rows it fixed are marked **Fixed** or **Partly fixed**.

Line numbers are approximate (files moved during the restyle). Function names are the reliable anchor. Sizes: **S** under a day, **M** a few days, **L** a week or more.

## Screen flow today

```
first launch (no profile) -> load_game -> onboarding (name, optional manual + guided first battle) -> faction_select -> hero_select -> hub
menu -> Continue -> hub (or straight into a saved battle)            menu -> New/Load -> load_game (delete / overwrite ask first)
hub -> level_select -> game -> (pause) -> results scroll -> Victory: next battlefield / replay / hub; Defeat: try again / choose a battlefield / hub
hub (once map 6 is won) -> world_map -> story_card -> game; its homeland -> level_select; map 6 Victory, and Victory, Defeat and Abandon on maps 7+ -> world_map
hub -> tower_upgrade | shop        menu/pause/hub gear -> settings (overlay)
menu Quit / Esc and pause Abandon Battle -> confirm dialog (overlay); Abandon -> level_select
every route above is walked by tests/flow.lua
window loses focus in battle -> pause (focus card)
menu -> tutorial | credits (overlays)
launch -> splash -> menu (or load_game on first launch)
menu -> achievements (overlay; deeds earned in battle, see 2.5)
hub champion card (or C) -> hero_select (change mode) -> hub
hero_select (change mode, once the faction's map 3 is won) -> fifth card or Remake -> hero_creator -> hero_select
Victory scroll, once, with map 3 won -> hero_creator -> Later: where the button led; Create: hero_select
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
| 1.1 | **Fixed.** `systems/prefs.lua` keeps all settings in `settings.json` in the save directory and applies them at boot; the tracked `save/settings.json` is deleted. The old settings code (`Save:loadSettings` and friends, `systems/settings.lua`) is deleted. | | | |
| 1.2 | **Fixed.** `systems/save.lua` is module functions only: `slots`, `setCurrentSlot`, `activeSlot`, `readProfile`, `setActiveProfile`, `getCurrentProfile`, `getAllProfiles`, `saveProfile`, `startProfile`, `deleteProfile`, selections, level results and stars. The instance API (`Save.new`, `update`, colon methods, `AUTO_SAVE_*`, `saveGame`/`loadGame` stubs, `saveGameState`) is gone. `saveProfile` reports a failed write once (it used to report success). | | | |
| 1.3 | **Fixed.** `systems/battle_save.lua` keeps one battle per slot in `save/battle_<slot>.json`: level, gold, lives, wave and queue, towers (rank, invested gold, kills, scorch), foes (position on the path, health, raised flag, power timers), champion position and cooldowns, battle stats. Shots in flight and short timed effects (slows, burns, auras) end on load. Pause has Save Game and Save and Quit; menu Continue, hub and level select offer Resume; starting another field asks before discarding. A new battle, defeat, victory, Abandon and deleting the profile clear it. | `systems/battle_save.lua`, `states/pause.lua`, `states/game.lua` setup/waveCleared | | |
| 1.4 | **Fixed.** The last slot is stored in Prefs (`lastSlot`) and restored in `love.load` when its profile file exists. | | | |
| 1.5 | **Fixed.** `Save.readProfile(slot)` is a pure read (slot lists, previews; `quiet` skips the toast for a damaged file); `Save.setActiveProfile(slot)` makes a slot active and loads it. Writes always go to the active slot's cached profile. | | | |
| 1.6 | **Fixed.** Battle end records the level result and pays crowns; `Save.saveGameState` is deleted. | | | |
| 1.7 | **Fixed.** `Save.deleteProfile` with a confirm in load_game; onboarding asks for a commander name. New Game and Overwrite hand onboarding an unsaved profile: confirming the name writes it (`Save.startProfile`: clears the old profile and saved battle, writes, makes it active); Back before that leaves the slot as it was. | | | |
| 1.8 | **Fixed.** The battle autosaves at each wave break (not after the last wave); the stub call in `GameState:enter` is gone. `Save.autoSave` is dead code now; delete it with 1.2. | | | |

## 2. Campaign progression

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 2.1 | **Fixed.** `Save.recordLevelResult(levelId, result)` stores stars, best lives/time/kills, wins, attempts, `completedLevels`, `currentLevel`. Hub, menu, level select and load game read it. | | | |
| 2.2 | **Fixed.** `data/levels.lua` is the one level source: road waypoints, waves, start gold, foe toughness (`hpScale`), color grade, per level (12 levels, 3 per territory). `GameState:setup` and `loadMap(level)` read it; the pathfinder route matches the road cell for cell. Levels without a painted plate get one built at load by `systems/plate.lua` from the old Sunlit Meadows painting, `sprites/maps/level1.png` (about 30 ms). 9 of 12 levels now have painted plates (`sprites/maps/*.png|jpg`); their roads were refitted to the paintings (`painted = true`), which adds second entrances (`branches`, waves alternate between entrances), dead-end painted road (`spurs`) and painted obstacles (`blocked`, grid value 3, no building). Still open: no fog, real portals (teleport) or destructibles. | `data/levels.lua`, `systems/plate.lua` | Optional: painted plates for celestial_citadel, training_grounds, wilderness (art pipeline section 8). A teleport link would make the rejected two-road necropolis painting usable (see `art/manifest.md`). | - |
| 2.3 | **Fixed.** Unlocks come from `Save.isLevelCompleted`; the level list is `data/levels.lua` (`Levels.list(faction)`, `Levels.nextAfter(id)`). | | | |
| 2.4 | **Fixed.** Prestige rewritten: win every battlefield of the faction, then prestige in camp (`states/prestige.lua`, hub stat or P). Up to V; each level adds one boon (start gold, tower cost, champion cooldowns, crown pay, lives), foes +15% health per level, and a crown grant of 250 x level. Results and stars reset; crowns, relics, ranks and deeds are kept. Applied in `GameState:setup`, `loadTowerData`, `Treasury.reward` and the level select tiles. | `systems/prestige.lua` | Done. | M |
| 2.5 | **Fixed.** `systems/achievement.lua` rewritten: eight deeds with conditions the battle can check, earned once per player and kept in `save/achievements.json` (with progress counters: most towers at once, most gold, champion casts, factions won). The battle reports events (`GameState:noteDeed`: tower placed or upgraded, gold, wave cleared, victory, cast); a new deed shows a toast and pays its crowns into the active campaign (`Treasury.grant`), and the results scroll lists them. Hero Legend is now "cast 50 champion abilities" and Tower Synergy "every tower type at rank II or higher in one battle" (hero levels and synergies do not exist). The Hall of Deeds shows rewards and progress bars. | | | |

## 3. Economy, shop and tower upgrades

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 3.1 | **Fixed.** Crowns are the campaign currency, kept in the profile (`systems/treasury.lua`: `crowns`, `crownsEarned`, `relics`, `supplies`). Battles pay them at the end: 60 a victory, 20 a star, 100 for a first clear, 8 per wave held in a defeat; the results scroll lists the payout. Profiles from before the treasury get back pay for past victories by the same rules, once. Battle gold stays per battle. The shop and hub show the crowns purse. The Workshop spends crowns on tower ranks (3.3). | | | |
| 3.2 | **Fixed.** Wares live in `data/wares.lua`. Relics (bought once) add tower damage, range, fire rate and hero damage, ability recharge and walk speed in every battle (`GameState:applyTowerBonuses`, `GameState:initHero`). Supplies stack: Gold Potion is used when a battle begins; Repair Kit and Freeze Potion are used from the battle's Satchel (R / T or click). `systems/store.lua` and `systems/economy.lua` remain unused; delete them. | | | |
| 3.3 | **Fixed.** `data/tower_tiers.lua` gives the six built towers ranks II and III (damage, range, attack interval; frost slow and bombard splash grow too). A rank is unlocked once in the Workshop (`states/tower_upgrade.lua`) for crowns and saved in `profile.towerUpgrades = { towerId = rank }` (`Treasury.unlockRank`). Towers are built at rank I; in battle, Upgrade raises one to an unlocked rank for gold (`GameState:nextRank`, `tryUpgrade`); relic bonuses stack on top. Rank III is one of two paths per tower since 2026-12-25 (`Tiers.PATHS`, `GameState:openPaths`, `tests/paths.lua`). The old `upgrades`/`appliedUpgrades` path in `systems/tower.lua` and `upgradePaths` in `data/factions.lua` are unused; delete them. | | | |
| 3.4 | **Fixed.** A cleared wave pays 15 + 3 x wave battle gold (shown on the cleared banner and in the results gold); foes gain 5% health per wave after the first, on top of the level's `hpScale` (`GameState.WAVE_*`). Reward/elite/boss logic in `systems/wave.lua` stays unused. | | | |
| 3.5 | **Fixed.** Click or Tab selects a built tower; its card shows rank, stats, Upgrade (gold, or the reason it is refused: locked in the Workshop, short of gold, highest rank) and hold-to-sell. The refund is 70% of everything paid for the tower, upgrades included. Built towers show gold chevrons for ranks II and III. | | | |

## 4. Heroes and factions

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 4.1 | **Fixed.** The champion fights in every battle (`systems/hero.lua`). It starts on the road in front of the keep, strikes the nearest foe in range while standing, and walks where it is sent (H or click it, then click the field). Q / W / E cast its three abilities; each ability is a list of effects (nova, smite, strike, slow, stun, burn, hex, rally, empower, mend) read from `data/heroes.lua`, refuses with a reason when nothing is in reach, and goes on cooldown in game time. The HUD plate shows cooldown sweeps and an ability card on hover; the hub lists abilities with keys and cooldowns. Health and levels: each hero has `health` and `hold` in `data/heroes.lua`. Ground foes that walk into a standing champion are held (up to `hold`: Galahad 3, Zephyr 2, the rest 1) and strike it (`strike` per foe type in `systems/enemy.lua`; dragons fly over). At 0 health it falls, lets them go, and returns to its starting point after 15 game seconds with full health; out of combat it heals 3% a second after 4 s. Levels 1-10 (`systems/hero_level.lua`): experience per champion in `profile.heroXp`, from its kills (zombie and skeleton 3, orc 6, necromancer 8, dragon 25, raised 1), 1 per tower kill in its reach, 10 per wave, 40 per victory; banked at the end of every battle, win or lose, and kept through prestige. Each level past 1: +8% health, +6% damage. Shown on the battle plate and token, hero select, the hub card and the results scroll; the battle save keeps health, a fall and experience so far. Hero Gear in the shop is live (relics, 3.2). | `systems/hero.lua`, `systems/hero_level.lua`, `data/heroes.lua`, `states/game.lua` | | - |
| 4.2 | **Fixed.** One roster: `data/heroes.lua`, two heroes per faction, one per portrait (Sir Galahad, Lady Celestia, Malachi, Morgana, Zephyr, Lyra). `data/factions.lua` lists them per faction. Saved ids from older profiles (paladin, necromancer, balance_mage, dream_walker) map to the hero with the same portrait (`Heroes.legacy`). `systems/faction.lua` (old roster) is now used only by the broken tests (7.1); delete it with them. | | | |
| 4.3 | **Fixed.** Each faction now builds 4 towers: its 2 generic towers plus 2 faction towers with their own mechanic, painted sprite and ranks II/III (`data/tower_tiers.lua`). Radiant: Holy Guardian (blesses towers in reach, +15% damage), Light Bringer (every 4th shot smites x2.5). Shadow: Soul Harvester (kills in its reach pay +2 gold), Void Walker (blight plus slow). Twilight: Balance Keeper (x2 damage to foes above 70% health), Harmony Weaver (shots chain to 2 more foes). The entries in `data/factions.lua` are still unused flavor. | | | |
| 4.4 | **Fixed.** `Tower.getTowersByFaction` is deleted; `GameState.towersFor` is the one tower list per faction. | | | |

## 5. Battle bugs and audio

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 5.1 | **Fixed.** Bombard splash: the struck foe takes one full hit; others in the radius take `aoeDamageMultiplier` (0.5) falling to half that at the edge. Base damage raised 25 to 35 (ranks 55 and 85) to make up for the lost double hit. | | | |
| 5.2 | **Fixed.** Shots carry buff damage (hero rallies); upgrades still apply on impact. | | | |
| 5.3 | **Fixed.** Foe powers live in `systems/enemy.lua` (`Enemy.powers` builds the text from the numbers): orc armor 35% vs physical (arrow, bolt, cannonball, bomb) and enrage below half health; skeleton immune to damage over time; necromancer raises 2 zombies every 6s (max 6, 60% health, 2 gold); dragon flies a straight line (warned on the map), resists 25% magic, scorches the nearest tower for 2.5s. Champion damage ignores resistances. Batch A of the roadmap rosters: Banshee (flyer, warded: magic hits lose 40%), Goblin Skirmisher (runner, 55 health, speed 72), Orc Shaman (mends foes within 80 px by 12% of their health every 3.5s, `heal` event), Troll Bulwark (shield wall: the first 8 tower hits do nothing; champion hits and burns go past it; a steel strip over its health bar shows what is left). Batch B, the Feral Wilds: Wisp (swarm: 28 health, 4 gold, sent in tight groups of 6 to 24), Stone Golem (warded 35%, splits into 2 Stone Shards on death; `GameState:spawnBeside`, shared with the necromancer's raised dead), Stone Shard (the golem's sheet drawn at 32 px), Harpy (flyer, speed 36; faster harpies leaked past road-side towers in the balance runs). Towers pick a target every frame by their aim (`TowerInstance:pickTarget`): First (least road left, `enemy:remaining()`), Last, Strongest, Closest; the selected-tower card has a chip to change it (key A, LB/RB on a tower), saved with the battle. Batch C, the first Unbound (no map uses them until roadmap step 6): Wraith (stealth: `hidden` until within reach of a detecting tower, seen 1.5 s after; hidden foes cannot be aimed at, hit by shots, chains or splash, or held and struck by the champion; drawn faint with no bar; `GameState:updateStealth`) and Rift Sapper (stops at the nearest tower within 2.5 units, works 2.5 s, then the tower cannot fire for 8 s, half in a Holy Guardian's blessing; cooldown 6 s; a champion hold ends the work, a stun pauses it; `GameState:updateSappers`, `tower.sapped`). Light Bringer, Soul Harvester and Balance Keeper have `detects`. Both kept by mid-battle saves. Tests: `tests/unbound.lua`. Waves are hand-written per level in `data/waves.lua` (see the files table); the old formula (1 dragon at wave 8, +1 every second wave) is the fallback for a level without a script. Keep assault (`Fx:keepAssault`, `Fx:drawAssaults`): a foe that reaches the keep winds up, charges the gate and fades in dust; the gate shakes and the red rays fire on the strike. The life is lost on arrival. Reduce motion: a plain fade, no shake. | `systems/enemy.lua`, `systems/battle_fx.lua`, `states/game.lua` `handleFoeEvents`, `enemyLeaked` | None. | - |
| 5.4 | **Fixed.** Music: `systems/music.lua` crossfades one looping track chosen by the screen (`state.music`, default "menu"; battle "game"; results "victory"/"defeat"), started from the `Gamestate.switch` hook in `main.lua`; volume follows the music slider every frame. Files converted to OGG (clean loops). Effects: `systems/sfx.lua` plays the recorded files for build, sell, upgrade, wave horn, victory, defeat, kills and tower shots (by projectile type), with per-cue gain, minimum gap and voice caps; synthesized cues remain for interface sounds and as fallback. Files normalized to 16-bit mono. Missing files are no longer referenced. In the browser, audio resumes on the first click, tap or key. | | | |
| 5.5 | **Fixed.** 1x / 2x / 3x speed (F, RB, or the top-bar control) with simulation sub-stepping. | | | |
| 5.6 | **Fixed.** Show tutorial controls the build tip in the battle field notes card. | | | |
| 5.7 | **Fixed.** Shots are culled against the map (grid size times tile size, one tile of margin), in world coordinates. | | | |
| 5.8 | **Fixed.** `Fx.drawEnemy` is the one foe drawer (sprite or sheet, health bar, badges); the unused `enemy.draw` with its plain bar is deleted. | | | |

## 6. Window size

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 6.1 | **Fixed.** The battle draws in design space, the map scales to the space left by the HUD, `love.resize` is dispatched to states, and a window the player drags keeps its size. Checked at 800x600, 1024x768 and 1920x1080. | | | |

## 7. Tests

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 7.1 | **Fixed.** `love . --test [suite ...]` (or `tools/test.sh`, which uses xvfb without a display) runs `tests/run.lua`: 15 runs, about 530 checks in under 10 s, covering profiles, battle saves, champions, every hero, foe powers, economy, tower ranks, deeds, prestige, faction towers, gamepad and the guided battle. `--test balance` has a bot play all nine fields and fails on any loss. Saves use their own identity and are wiped per suite; exit code 1 on any failure or unknown suite. | | | |

## 8. Dead code and cleanup

| # | Issue | Where | What to do | Size |
|---|---|---|---|---|
| 8.1 | **Fixed.** Deleted: `systems/economy, store, settings, tutorial, level, faction, wave, visual_effects, weather, ui_enhancements, ui, ui_assets, map, animations`, `art/assets.lua`, `maps/map1.lua`, `sprites/enemies/*.lua` (the PNG sheets stay), `scripts/`. | | | |
| 8.2 | **Fixed.** `libs/loveframes`, jumper, sti and bump are removed (submodules and `.gitmodules` entries); HUMP is the only library. | | | |
| 8.3 | **Fixed.** `states/game.lua`: `initMap`, `createDefaultMap`, `drawDefaultMap`, the unused fields and `self.fonts` are deleted. `systems/tower.lua`: `drawPreview`, `drawRange`, `upgrade`, `getAvailableUpgrades`, `getInfo` and the flame/nature/cone code are deleted. Unused requires dropped across states and systems. | | | |
| 8.4 | **Fixed.** `main.lua` requires only what it uses; the global `gameState`, `fonts` and the `playSound`/`stopSound`/`setVolume` helpers are gone (`Prefs.syncLegacy` with them). The menu and faction select read `Save.getCurrentProfile()`. | | | |
| 8.5 | **Fixed.** `states/hero_select.lua` rewritten as the champion screen (faction select -> champions in full -> camp; also opened from the camp to switch heroes). | `states/hero_select.lua` | Done. | S |
| 8.6 | **Fixed.** `Error.pcall(f [, type, code])` logs failures and toasts once only when given a type and code; `Error.show(message [, type])` shows the raw message; new `INFO` type. | | | |
| 8.7 | **Fixed.** `systems/tutorial.lua` is deleted. The guided first battle is 10.4.4. | | | |
| 8.8 | **Fixed.** `conf.lua` targets 11.5; the `abilitReady` typo and the `assets/levels` folder are gone; `scripts/` is deleted. | | | |

## 9. Assets

**Referenced but missing**

- Level thumbnails: none needed; level select and the menu draw each level's plate in small, so cards show the real road. The thumbnail prompts in `art/prompts.md` section 5 are now optional.
- Faction tower sprites (`holy_guardian`, `light_bringer`, `soul_harvester`, `void_walker`, `balance_keeper`, `harmony_weaver`) and faction hero sprites in `data/factions.lua`.
- `sprites/heroes/`, `sprites/abilities/` (hero.lua).
- Painted map plates for training_grounds and wilderness (optional: generated plates are used until then). The other levels are painted (`art/manifest.md`, Higgsfield project section).
- Unused Higgsfield art waiting on features: archangel portrait (no archangel hero), holy shrine tower (no holy tower type), angel walk sheet (no angel unit). See `art/manifest.md`.
- Shop item icons `assets/items/*.png` (the shop draws glyphs instead and will use the files automatically if added).
- Tutorial images `sprites/ui/tutorial/tutorial_N.png` (optional overrides; pages draw their own illustrations).

**On disk but unused**

- `Tower Defense assets/` (235 PNG), `sprites/towers/{magic,melee,ranged}/` (93 PNG, likely the faction towers), `sprites/enemies/{air,ground}/` (90 sheets), `sprites/details` (24), `sprites/landscape` (40), `sprites/tiles/terrain.png`.
- `assets/backgrounds/pause.png`.

**Must replace before publishing**

- Credits have role headings but no real names (made-up placeholder names were removed); README "Credits" still says "[Your Name/Team]".

---

## 10. UI/UX layer

The UX pass built the mockups from the design canvas ("Tower Defense screen redesign": BattleFeedback, BattleEffects, ConfirmDialog, ResultsV2, LevelSelectV2, Onboarding, SettingsV2, Accessibility, ComingSoon, WideMenu, WideHUD) into the game. This section is the map for anyone extending it.

### 10.1 Shared modules

| Module | What it does | Use it like this |
|---|---|---|
| `systems/prefs.lua` | All player settings in `settings.json` (save dir). Groups: display, audio, controls, accessibility, gameplay. | `Prefs.get(k)`, `Prefs.set(k, v)`, `Prefs.save()`, `Prefs.apply()`, `Prefs.volume("music" / "effects" / "interface")`, `Prefs.snapshot()` / `restore()` |
| `systems/input.lua` | Action list with default keys and pad labels, rebinding (swaps on conflict, refuses Enter/F11/arrows), last-used device, pad-to-key mapping. | `Input.is(key, "callWave")`, `Input.label("speed")`, `Input.bind(id, key)`, `Input.navigating()` |
| `systems/focus.lua` | Keyboard/gamepad focus for any screen: spatial arrows, Tab order, Enter activates, hover sync, ring drawn only while navigating by keys or pad. | `focus:setItems({{id, x, y, width, height, activate}})`, `focus:keypressed(key)`, `focus:draw()` |
| `systems/sfx.lua` | Synthesized cues; no audio files needed. Hover is throttled. | `Sfx.play("click")`, `Sfx.hoverTracker()` |
| `states/confirm.lua` | The one confirm dialog. Safe choice is focused and taken by Esc; facts list what is lost or kept. | `Gamestate.push(Confirm.new({eyebrow, title, body, facts = {{text, kind = "loss" / "keep" / "info"}}, safe, risky, onConfirm}))` |
| `states/story_card.lua` | The card before a map's first attempt: map painting, area, name, the `data/story.lua` text, Skip and March. Marks the map seen (`Save.markStorySeen`). | `StoryCard.due(levelId)`, `Gamestate.switch(StoryCard.new(level, info, start))` (Choose a Battlefield does this) |
| `states/ending.lua` | The painted ending after a faction's first win of map 15: five shots with a slow camera move, text in `Story.ending`. Once per faction (`Save.storySeen("ending:<faction>")`). | `Ending.due(levelId)`, `Gamestate.switch(Ending.new(faction, onDone))` (`BossFightState:claimWin` does this) |
| `data/story.lua` | Approved story text only, keyed by game ids; its header lists which screen shows each line. Checked by the story suite. | `Story.levels`, `.factions`, `.heroes`, `.prestige`, `.quartermaster`, `.bestiary` |
| `systems/bestiary.lua`, `states/bestiary.lua` | Which foes the campaign has met (`profile.foesMet`, noted by `GameState:noteFoe`) and the screen that shows them, opened from the camp. Its powers text is `Enemy.powers`. | `Bestiary.note(type)`, `Bestiary.met(type)`, `Bestiary.count()` |
| `data/objectives.lua`, `systems/objective.lua` | Role bonus objectives: which map has which task, and its rules, drawing and save data. The fourth star is `best.bonus`; count stars with `Save.starsOf(result)` and `Save.starsMax(levelId)`. | `game.objective` (nil on maps without one), `Objectives.text(levelId)` |
| `systems/boss_fight.lua` | The boss fight rules, no drawing: menu options, targets, satchel, champion and boss turns, phases, telegraph, Shield Wall, burns, healer and swarm adds, speed meter, volley, seeded rolls, snapshot and restore. | `BossFight.new(opts)`, `fight:options()`, `fight:act(action)`, `fight.result`, `fight:snapshot()`, `BossFight.restore(s)` |
| `data/bosses.lua` | Which map ends in a boss and the boss's numbers (health, hit share, phases, moves, adds, reward): the Bone Colossus, Warlord Grimtusk and the Elder Dragon. | `Bosses.forLevel(levelId)`, `Bosses.byId[id]` |
| `states/boss_fight.lua` | The fight screen after a boss map's last wave. Saves after every turn; a win switches back and calls `game:gameOver(true, boss)`. | `GameState:startBoss(boss)` does `Gamestate.switch(BossFightState.new(game, carry))`; `BattleSave.resume()` returns it when a fight is pending |
| `states/onboarding.lua` | New campaign: name, optional field manual, then faction. | Reached from load_game on an empty or overwritten slot. |
| `systems/battle_fx.lua` | Health bars, status badges, merged damage numbers, sparks, bounty coins, placement shapes, spawn/keep markers. | Called from `GameState:draw`. |
| `data/levels.lua` | Every level: roads (`paths`, waypoints in units on a 32 x 18 field; `paths[1]` is the main road and ends at the keep, more paths are more entrances), `spurs`, `blocked`, optional `zones`, waves, start gold, foe health, grade, plate. `Levels.validate` checks points on or near the map, the keep on the map and no obstacle on a road. | `Levels.get(id)`, `Levels.list(faction)`, `Levels.pieces(waypoints)`, `Levels.entrances(level)`, `Levels.keep(level)` |
| `systems/path.lua` | Pixel roads from PR #4: a center line with rounded corners, walked by distance; portals; `nearest`. | `Path.new(pieces, width)`, `path:pointAt(s)`, `path:nearest(x, y)` |
| `systems/level.lua` | The built battlefield: roads, spurs, keep, obstacles, HUD boxes, and where a tower may stand. | `Level.build(level)`, `Level.canBuild(map, x, y, towers)`, `Level.nearestRoad`, `Level.straight(map, i)` (flyers), `Level.openSpots(map, step)` |
| `data/waves.lua` | Hand-written waves per level: one string per wave, groups like `"6 zombie @0.8 +3 >2"` (count and foe, gap between foes, quiet before the group, entrance). `Waves.queue` builds the spawn queue `{ t, d, l }` the battle reads; `Waves.validate` checks foes, entrances and wave counts (run by the foes suite). Rosters and the campaign mix rules: `data/campaign.lua` (checked by the campaign suite). | `Waves.queue(levelId, n)`, `Waves.types`, `Waves.roster(levelId)` (foes and first wave, read by the level card), `Waves.parse`, `Waves.generated(n)`, `Waves.validate(Levels, Enemy.types)` |
| `systems/plate.lua` | Ground plates: painted file (`sprites/maps/<id>.png` or `.jpg`) if present, else built from the old Sunlit Meadows painting `level1.png`, read through its old road kept in the file (grass patches, a painted road strip laid along each road, gate, grade shader). Also thumbnails and the flat fallback roads. | `Plate.get(id)`, `Plate.thumbnail(id)`, `Plate.paintedPath(id)`, `Plate.drawRoads(map, road, edge)` |
| `systems/battle_results.lua` | Results scroll: stars with reasons, stats, real spoils only, Next Battlefield / Replay / Hub with focus. | `Results.prepare(game)` at game over. |
| `systems/theme.lua` additions | `designBounds()` (window edges in design units, for wide layouts), `uiScale()`, `focusRing`, `keycap` / `keycapWidth` (light and paper variants), `keyHints` / `keyHintsWidth` (key hint rows), `ellipsize`, `savedText`, `star` / `starPoints`, `checkMark`, `checkSeal`, `giltTag`, `parchment` hairline options, `soonSeal`, `hatch`, `dashedCircle`, `cv(name)` (color-vision safe colors), `reduceMotion()`. Fonts are rasterized at the current scale, so text stays sharp at 1080p. | |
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

- Lay out at 1280x720 (`Theme.DESIGN_W/H`) with `Theme.pushDesign()` / `Theme.toDesign()`; anchor wide-only extras with `Theme.designBounds()` (see `states/menu.lua` wide layout). The battle HUD uses the same frame (`Theme.BATTLE`) in the `Levels.HUD` boxes pinned to the window edges. The window opens at 1280x720 and can shrink to 960x540; 1024x768 stays in the Settings list.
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
| 10.4.2 | **Fixed.** Settings, Accessibility, Text size: Standard, Large (x1.15), Largest (x1.3), saved as Prefs `textSize`. `Theme.font` grows only the reading kinds (`body`, `italic`, `medium`); Cinzel caps labels are sized to their pills and stay put. Small text grows the full step, 30 px and up not at all (`Theme.textSize`). Hand-set line pitches go through `Theme.pitch(base, size)`; fixed boxes use `Theme.printLines` (tightens the pitch toward the font height, then cuts with "..."). `opts.fixed` keeps marks such as key caps at their size. Closing Settings relayouts the screen below it (menu, or the battle through pause). Checked at Largest on every screen in the screenshot sweep; tests in `tests/theme.lua`. | | | |
| 10.4.3 | **Fixed.** Menu, level select and battle read `data/levels.lua`. | | | |
| 10.4.4 | **Fixed.** Guided first battle (`systems/battle_guide.lua`): a coach card with a pointer and pulsing highlight on the real HUD element walks seven steps (pick a tower, raise it on a suggested spot, call the wave, move the champion, cast an ability, hold the line, spend the spoils), each moving on when the player does it; wording follows the device (mouse, touch, gamepad). Runs when Show tutorial is on and the profile wants it (`guidedBattle`: set by the onboarding choice; unset profiles get it only before their first recorded battle). Backspace or the card skips, Enter is Got it, the pause menu has Skip Training; finishing, skipping or the battle ending clears the flag. The manual's back pill reads Continue when opened from onboarding. | | | |
| 10.4.5 | **Fixed.** Hero names come from `data/heroes.lua` everywhere. | | | |
| 10.4.6 | **Fixed** with 4.3: armories have 4 towers (keys 1-4). | | | |
| 10.4.7 | **Fixed.** Shared helpers now in `systems/theme.lua`: key hint rows (`keyHints`, was copied in 6 screens), stars (`star`, 3 copies), check marks and the wax check seal (`checkMark`, `checkSeal`, 3 copies), gilt tags (`giltTag`, 2), paper keycaps (`keycap{paper=true}`, settings and the manual), parchment with an inset hairline (`parchment{hairlineInset}`, menu and settings), `ellipsize`, `savedText`; the shop's purse wrapper is gone. Checked: the checkbox (battle auto-call), segmented control (settings), wave ribbon, menu banner, Coming soon panel (shop) and outlined numbers (`Fx.outlined`) each exist once, so they stay where they are. `--test theme` covers the helpers. | `systems/theme.lua` | Use these for new screens. | - |
| 10.4.8 | **Fixed.** A focus item with `arch = <bottom radius>` gets an arched ring (`Theme.focusRing` offsets `Theme.archPoints` by the ring gap, same arch center). Faction select hero portraits use it (`PORTRAIT_ARCH`). Other arched portraits (camp, champion screen, manual) are not focus targets themselves. | `systems/theme.lua`, `states/faction_select.lua` | None. | - |
| 10.4.9 | **Fixed.** Audit of every color that carries meaning, simulated under protan, deutan and tritan (Machado 2009, CIELAB distance). Fixed where color stood alone: confirm-dialog facts (loss / keep / info were one diamond in red, green, brown: distance 4 to 10 for protan and deutan) now use `Theme.factMark` (cross, check, diamond) in new `Theme.cv` colors `loss`, `keep`, `info`; workshop stat changes get an up or down chevron (the sign alone misleads: lower speed is better) in `better` / `worse`; battle notices show a circled i for information against a circled ! for problems; global toasts show ! for problems and a dot for notices. Already fine and left as is: difficulty pips (filled or outlined, plus the word), faction colors (always beside the faction name and its sigil), affordability (dimmed card or a Can't afford button), result and prestige checks (check against an empty ring), foe dots (named). `--test theme` checks every mode has every color and that the pairs differ. | `systems/theme.lua`, `states/confirm.lua`, `states/tower_upgrade.lua`, `states/game.lua`, `utils/error.lua` | None. | - |
| 10.4.10 | No localization: strings are inline. | all states | Move copy to a strings table if translation is planned. | L |
| 10.4.11 | **Fixed** with 1.3: Save Game keeps the battle; the pause sheet shows when it last saved. | | | |

---

## Touch

- **Fixed.** Tower placement on touch screens: the first tap on the field aims (ghost tower, range ring, cost or the reason it cannot be built), a second tap on the same cell builds, a tap elsewhere moves the aim. Mouse play is unchanged. `Input.touch` (systems/input.lua) records that the last press came from a finger; the info card and placement label switch to tap wording.
- **Fixed.** Field zoom: two fingers pinch-zoom (1x to 2.5x) around their midpoint and pan as they move; the mouse wheel zooms at the cursor. While zoomed, a Fit chip (bottom-right of the field, with the zoom level) shows the whole map, the world layer is masked to the field frame, and the gamepad cursor pans the view to stay inside it. `GameState:applyZoom`, `zoomAt`, `panBy`, `keepInView`; `main.lua` forwards `love.touch*`. Mouse events from a pinching finger are ignored, and fingers the system no longer reports are dropped. Every battle starts fitted. The web page sets `touch-action: none` on the canvas so a pinch zooms the field, not the page. Tests: `tests/zoom.lua`.
- Not done: hover-only details elsewhere (menu tooltips) have no touch equivalent.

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
- Screens are laid out at 1280x720 and scaled with `Theme.pushDesign()` / `Theme.toDesign()`.
- Honest placeholders go in the UI where features are missing. Remove them when the feature lands (Prestige SOON seals are gone).
- Fonts are SIL OFL 1.1 (`fonts/licenses/`). Cinzel Decorative is shipped unmodified because its license reserves the font name.

## Browser build (love.js)

- `python3 tools/web/build.py . build/web`, then copy `love.js`, `love.wasm` and the license from the npm package `love.js` (`src/compat/`) into `build/web/`. Serve the folder over HTTP.
- love.js is LOVE 11.4 on PUC Lua 5.1 with WebGL1. Keep game code Lua 5.1 clean: no `goto`, no LuaJIT-only libraries.
- `systems/web.lua` loads first in `main.lua` and only acts in the browser:
  - strips mipmaps (WebGL1 rejects them on non-power-of-two textures);
  - turns a missing file into a Lua `error()` (in love.js an engine exception inside `pcall` corrupts the stack instead of returning false);
  - validates shaders before compiling them.
- In the browser the saved window size, mode and VSync are ignored (the page frames the game at 16:9, `Prefs.applyWindow`), Settings hides those rows, F11 does nothing, and map thumbnails are the paintings themselves rather than canvases (a canvas thumbnail drew blank on a phone).
- `tools/web/index.html` counts the engine's animation frames: an uncaught script error only shows "The game stopped" when frames stop after it, with the file and line; otherwise it is logged to the console.
- Only git-tracked files ship, so `git add` new files before building.
