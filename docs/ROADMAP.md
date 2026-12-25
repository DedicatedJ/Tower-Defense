# Roadmap

Order of work for the design in `docs/DESIGN.md`, agreed 2026-12-16. Status per step is at the bottom. Counts here are
targets; `docs/HANDOFF.md` describes what is built.

## 1. Campaign at a glance

| Group | Maps per faction | Exists | To build |
|---|---|---|---|
| 1. Home | 1 to 3 | All 9 (3 per faction) | Map 3s drop to 13 waves; three mini boss fights |
| 2. The road out | 4 to 6 | None | 9 maps (3 per faction) |
| 3. The world | 7 to 15, shared | All nine painted and traced; maps 7 to 15 have waves, gold and foe health (2026-12-24); the World map screen and per-faction world results (2026-12-24); all three world boss fights (2026-12-24) | The ending (on hold) |

27 campaign maps plus Training Grounds; 15 battles per faction; 6 boss fights. Rules and checks: `docs/DESIGN.md`
section 1, `data/campaign.lua`, `tests/campaign.lua`.

## 2. Steps, in order

| # | Step | Size | Depends on | Contents |
|---|---|---|---|---|
| 1 | November PR audit | S | none | `docs/AUDIT_NOVEMBER_PRS.md`; ports (CI, removed 2026-12-16 for the local `tools/check.sh`; release build, art tools, screen and sound tests); PRs #2 to #4 closed |
| 2 | Design docs and campaign checks | S | 1 | `docs/DESIGN.md`, this file, `data/campaign.lua` (rosters, rules), `tests/campaign.lua` |
| 3 | Balance bot learns flying lines | S to M | none | The bot covers straight flying lines, and prints the real time per map |
| 4 | Batch C: the first Unbound | M | 3 | Wraith (stealth), Rift Sapper (sapper), detection on Light Bringer, Soul Harvester and Balance Keeper. Walk sheets (about 5 credits) |
| 5 | 16:9 switch | L | none | Before any group 2 map. Design size, battle grid, HUD, every screen, the web page, the 12 existing maps (refit, or adopt PR #4's 16:9 layouts and paintings; measured first). Questions in `docs/DESIGN.md` section 2 are asked when it starts |
| 6 | Map 4 for each faction | M | 4, 5 | Three road maps in their arrival biome's look; Shadow's all-magic trait labelled on the faction select screen |
| 7 | Boss fight pilot: Bone Colossus | L | 6 | Bosses for maps 3 and 9 defined in `docs/DESIGN.md` section 6. `states/boss_fight.lua`, turns, menu, carry-over, phases, seeded generator, mid-fight save, tests. Radiant's map 3 drops to 13 waves. Boss image (count before painting) |
| 8 | Rest of group 2 | L | 7 | Maps 5 and 6 for each faction; Unbound needed there (from Husk, Rift Hound, Voidplate, Shardwing, Brood Mother, Hollow Priest); Grimtusk and Elder Dragon fights, with their map 3s dropping to 13 waves |
| 9 | The world | L | 8 | World map screen (M), per-faction world results (S), maps 7 to 15 (Ancient Ruins and Wilderness re-graded as 7 and 8), the remaining Unbound, biome tints (S), Veil Matron, Riftbreaker, Hollow King |
| 10 | Third champions | M each | 9 | Seraphiel, Ossian, Rowan; tank-only blocking rewritten against `systems/hero.lua`, Zephyr's hold and health boost, then a balance pass; credit estimate for 6 (later 9) champion walk sheets |
| 11 | Role bonus objectives | M to L | 10 | **Done 2026-12-25** (`data/objectives.lua`, `systems/objective.lua`): gate, ally and mark tasks, fourth star plus crowns |
| 12 | Story | S to M | 9 | `data/story.lua`, cards before and after battles, three role versions per faction plus world text. Shadow's direction on hold |
| 13 | Rank III fork | M | none | **Done 2026-12-25** (`Tiers.PATHS`): 24 paths, picked per tower in battle; Arcane Lance answers Warded foes |
| 14 | Challenges, bestiary, endless | M | 9 | Heroic and Iron challenges per map; the bestiary screen is done (2026-12-24, `states/bestiary.lua`) |

## 3. Art budget

Credits are estimates at about 2.5 per image; each batch gets a count before it is painted.

| Item | Count | Credits | When |
|---|---|---|---|
| Unbound walk sheets | 8 (Mites reuse the Brood Mother sheet) | Batch C cost 1 credit per sheet (GPT Image 2.6, 2 credits, no retries); the other 6 about 6, about 9 with retries | Batch C done (2), the rest in steps 8 and 9 |
| Boss battle images | 6 | All painted; the three world bosses with backgrounds and 36 poses on 2026-12-23 (55.5 credits, no retries) | Done |
| Champion portraits | 2 (Ossian, Rowan); Seraphiel to confirm | Counted at step 10 | Step 10 |
| Champion attack sheets | Done 2026-12-24: 24 sheets, all twelve champions, first try | 2 credits each; 48 spent | Done |
| Foe attack sheets | Done 2026-12-24: 16 sheets for the 18 foe types that strike, first try | 2 credits each; 32 spent of 36 approved | Done |
| Fourth champions (Cassia, Torren) | Done 2026-12-24: 2 portraits, 2 walk sheets (the 4 attack sheets are in the row above), first try | 9 spent, 17 with the attack sheets, of 26 approved | Done |
| Hero creator, Radiant tank | Done 2026-12-25: 36 portraits and 18 sheets; built into the game. The other 14 faction and class pairs need a new approval | 126 spent (90 portraits, 36 sheets, no retries paid for) | Waiting for the owner's look |
| Champion walk sheets | 6, later 9 | Estimate at step 10 | Not now |
| Map plates | 16 new layouts, plus the 12 existing maps refitted to 16:9 | 0 while generated by `systems/plate.lua`; any painting gets a count first | No paintings before step 5 |
| Biome looks for foes | Grades on existing sheets | 0 | Step 9 |

Done so far: batch A, B and C foe sheets (Banshee, Goblin, Shaman, Troll, Wisp, Golem, Harpy, Wraith, Rift Sapper).

## 4. Status

| Step | Status |
|---|---|
| Earlier work | Done: hand-written waves for all 12 levels (`data/waves.lua`); targeting priority; the healer, shieldbearer, warded, swarm and splitter archetypes; batch A and batch B foes with painted walk sheets; every homeland uses only its own invaders |
| 1 | Done: audit, ports (af55278, 75b134d, abe7a92, 3709737), PRs closed, branches kept |
| 2 | Done: this file, `docs/DESIGN.md`, rosters and the 8 campaign checks |
| 3 | Done: the bot weighs every cell by the foe health-seconds still to come, flyers on their straight line counted double; champion posted 10 road cells before the keep. Flyers leaked over the 9 maps: 6 before, 1 after. Measured lengths below |
| 4 | Done: Wraith (stealth) and Rift Sapper (sapper) with painted walk sheets; Light Bringer, Soul Harvester and Balance Keeper detect; `tests/unbound.lua`. No map uses them until step 6 |
| 5 | Done: road model done (pixel roads, free tower placement, the 12 layouts converted); painted maps use their painted road width; the battle HUD over the map in PR #4's boxes; champions walk the map as painted figures and keep to the road; a ? button opens the key help; every screen laid out at 1280x720 with 16:9 backdrops, window 1280x720 (minimum 960x540); the web page frames the game at 16:9; the 8 painted maps retraced on their 16:9 originals, Celestial Citadel clear of the HUD; Sunlit Meadows, Crystal Spires and Nexus of Balance repainted at 16:9, so every road clears the HUD |
| 6 | Done: The Dawnward Pass, The Ossuary Road and Thornveil Hollow, each after its faction's map 3, painted in the arrival biome's look (14 waves; Unbound about a fifth of foes, none in the first third, more in the second half); story card and after line from the lore bible; faction select labels Shadow "All magic: easy on Armored foes, hard on Warded" from its towers' damage types. The balance bot now plays stealth by the rule a player reads: one detector on every road stealth foes walk plus one per 8 towers, saving up for it when one is due; other towers count a stealth foe only where a detector sees it. All 12 maps won |
| 7 | Done: the Bone Colossus fight after Celestial Citadel's last wave (now 13 waves). Rules in `systems/boss_fight.lua` with a seeded generator; `data/bosses.lua`; `states/boss_fight.lua` with the menu (Attack, Q, W, E, Item, Guard), target and satchel pickers, telegraph banner, fight log, pause, defeat card (Fight Again, Hub) and victory card to the results scroll; mid-fight save and Continue; reward 100 crowns and 150 experience on top. `tests/boss.lua` and 10 flow routes. Boss image painted (1.75 credits). Rules approved by the owner 2026-12-17: `docs/DESIGN.md` section 6 |
| 8 | Built: Warlord Grimtusk and the Elder Dragon fights (`docs/DESIGN.md` section 6), Necropolis and Nexus of Balance at 13 waves; the six Unbound foes with walk sheets (section 3); maps 5 and 6 for each faction (2026-12-18; names, story text and order approved 2026-12-22): Radiant The Pilgrim Road and The Scorched Approach, Shadow Blackwater Crossing and The Sunken Graves, Twilight Rimeglass Mere and The Silent Pass, roads traced on the paintings (`tools/maps/curbs.py`), 15-wave scripts, Choose a Battlefield at 3 columns. The balance bot wins all 18 fields (The Sunken Graves 19 lives, The Silent Pass 13, the rest 19 or 20) |
| 9 | Started: all nine world maps painted and traced, boss art and music for the three world bosses, waves for maps 7 to 9 (2026-12-23) and 10 to 15 (2026-12-24, `docs/DESIGN.md` section 2). The balance bot wins all nine with every faction, 12 to 20 lives. The World map screen and per-faction world results (2026-12-24) let the player reach them. Veil Matron fight on map 9 built 2026-12-24 (`docs/DESIGN.md` section 6, `tests/matron.lua`), Riftbreaker fight on map 12 (`tests/riftbreaker.lua`) and Hollow King fight on map 15 (`tests/hollow_king.lua`) the same day. The ending after him is on hold. |
| 10 to 14 | Not started as steps. Parts are built already: the third champions (step 10) and `data/story.lua` with its cards (step 12), see `docs/DESIGN.md` |

Measured battle lengths (balance bot run of 2026-12-23, seed 1, normal speed, with the 12 s auto-call wait before each
wave after the first; the bot raises and mixes towers, `docs/DESIGN.md` section 6):

| Map | Waves | Played | With waits |
|---|---|---|---|
| The Sunken Graves | 15 | 23:48 | 26:36 |
| The Silent Pass | 15 | 22:39 | 25:27 |
| Thornveil Hollow | 14 | 20:54 | 23:30 |
| The Scorched Approach | 15 | 17:44 | 20:32 |
| Rimeglass Mere | 15 | 17:11 | 19:59 |
| Blackwater Crossing | 15 | 16:11 | 18:59 |
| Nexus of Balance | 13, then the boss fight | 16:04 | 18:28 |
| The Pilgrim Road | 15 | 15:29 | 18:17 |
| Celestial Citadel | 13, then the boss fight | 15:42 | 18:06 |
| The Dawnward Pass | 14 | 14:22 | 16:58 |
| The Ossuary Road | 14 | 14:10 | 16:46 |
| Ethereal Ruins | 12 | 13:27 | 15:39 |
| Necropolis | 13, then the boss fight | 11:05 | 13:29 |
| Sunlit Meadows | 10 | 10:54 | 12:42 |
| Misty Borderlands | 10 | 10:35 | 12:23 |
| Crystal Spires | 12 | 9:50 | 12:02 |
| Haunted Forest | 10 | 10:09 | 11:57 |
| Obsidian Caves | 12 | 9:25 | 11:37 |

The Sunken Graves and The Silent Pass run past 25 minutes with the waits.

Open items from the owner: credit names; the questions for step 5 when it starts.

## 5. Campaign items logged, not scheduled

| Item | Logged | Note |
|---|---|---|
| Ethereal Ruins XP gap | Owner, 2026-12-18 | Ethereal Ruins pays the lead 464 XP in the balance bot's run (128 kills, mostly wisps) against 225 for Crystal Spires and 189 for Obsidian Caves, so Twilight reaches the Elder Dragon at level 6 while the other factions reach their bosses at level 4 (arrival XP with the first bot: Radiant 566, Shadow 516, Twilight 988; with the bot of 2026-12-23: 637, 542, 1169, so Radiant arrives at level 5). The boss fights are tested at the levels each faction really arrives at (L5/L2, L4/L2, L6/L2); the gap itself is not fixed yet |
| Non-default leads on the regular maps | Owner, 2026-12-19 | A lead other than the bot's default can be far weaker on the tower-defense maps. One bot pass with Morgana leading Shadow (Dark Binding 60, 2026-12-18): Blackwater Crossing 12 lives against Malachi's 19, The Sunken Graves 16 against 19, Ossuary Road 18 against 20; Haunted Forest, Obsidian Caves and Necropolis 20 either way. Not scheduled |
| Balance bot builds like a player | Owner, 2026-12-19 | Done 2026-12-23: it buys ranks with crowns, raises towers and mixes types (`tests/build_bot.lua`, results in `docs/DESIGN.md` section 6). Open for the owner: Radiant now reaches the Bone Colossus at level 5 (the fight is tuned for L4), and the cheapest tower is still the best value |
