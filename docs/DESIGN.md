# Game design

Agreed 2026-12-15 and 2026-12-16 between the owner and Claude, from the design proposal, two rounds of answers and the
November PR audit (`docs/AUDIT_NOVEMBER_PRS.md`). This file says what the game is meant to be. `docs/ROADMAP.md` says
in what order it gets built and what is done; `docs/HANDOFF.md` describes what exists in the code.

Labels: **Decided** is settled. **Open** is for the owner to decide; do not build around either answer. **On hold**
waits for the owner.

## 1. Campaign

**Decided.** Each faction's campaign is 15 battles in three groups.

| Group | Maps | Look | Foes |
|---|---|---|---|
| 1. Home | 1 to 3 (the three each faction has now) | The faction's own terrain | That faction's invaders only. Map 3 ends with a mini boss fight |
| 2. The road out | 4 to 6, each faction its own three (9 in all) | The biome where that faction's road arrives (table below), so the road previews the world | Map 4: mostly the faction's invaders, Unbound only in the later waves (about a quarter of foes). Map 5: about half and half. Map 6: Unbound only. The Unbound share rises within each map, not just between maps |
| 3. The world | 7 to 15: one fixed path, 3 biomes of 3 maps | Biome looks | A chosen mix of Unbound per map (not all archetypes on every map). Every world map has both Armored and Warded foes |

- **Totals:** 27 campaign maps (9 home, 9 road, 9 world) plus Training Grounds, which stays as the tutorial and fallback map.
- **World progress is per faction.** Clearing a world map with one faction does not clear it for the others: results on
  world maps are keyed by faction.
- **Map 7** is where the three roads meet: a story beat, not a boss.

### Flow between screens

**Decided (owner, 2026-12-16).** Walked by `tests/flow.lua`; the board "Tower Defense screen flow" draws the same routes.

- **World map:** opens from the Hub once map 6 is won. Each faction's homeland is a node on it; the homeland node
  opens Choose a Battlefield (maps 1 to 6). Each faction's road (maps 4 to 6) is drawn as the path from its homeland
  node to map 7. Back returns to the Hub. **Built 2026-12-24** (`states/world_map.lua`); it shares the details panel,
  saved battle and start of Choose a Battlefield. The rest is (mine): the Hub's March row splits in two, with
  World Map (or W) starting focused; the homelands are three cards under the map and only the player's own opens; maps
  open one by one. Results and story cards of maps 7 to 15 are stored as
  `<level id>@<faction>` (`Save.resultKey`).
- **Map 6 Victory** goes to the World map with map 7 highlighted.
- **Abandon Battle** (pause, with a confirm): maps 1 to 6 return to Choose a Battlefield, maps 7 and later to the
  World map. Save and Quit still goes to the Main Menu.
- **Defeat** offers Try Again, Choose a Battlefield ("World Map" on world maps) and Hub.
- **Settings** opens over the screen that called it: Main Menu, Pause and the Hub (gear button left of the crowns).
- **Prestige** asks for the faction's maps 1 to 3 won (`Prestige.fields`). What it asks once maps 4 to 15 exist is
  **open**.

### World layout

**Decided.**

- The three homelands sit on the south edge of the world: Radiant southwest, Twilight south, Shadow southeast.
- Their roads meet at a crossroads where the three biomes touch: Emberwaste to the northwest, Frostmarch to the north,
  Mirefen to the northeast. From there one fixed path climbs north to the Rift.
- The painted World map lays the biomes side by side instead, Frostmarch west to Mirefen east with the Rift at the
  east edge, so on screen the path runs west to east and the three roads meet at map 7 in the Frostmarch (mine).

| Faction | Leaves by | Maps 4 to 6 look like |
|---|---|---|
| Twilight | North gate | Frostmarch |
| Radiant | North-east gate | Emberwaste |
| Shadow | North-west gate | Mirefen |

| Maps | Biome | Notes |
|---|---|---|
| 7 to 9 | Frostmarch | 7 is Ancient Ruins and 8 is Wilderness, both re-graded to Frostmarch. 9 ends with the Veil Matron |
| 10 to 12 | Emberwaste | 12 ends with the Riftbreaker |
| 13 to 15 | Mirefen | 15 ends with the Hollow King, at the Rift |

The biome names are working names.

Map names (owner, 2026-12-23): 7 Ancient Ruins, 8 Wilderness, 9 The Veiled Heights, 10 The Cinder Fields, 11 The Cairn of
Kings, 12 The Broken Wardline, 13 Reedwater Causeway, 14 The Drowned Streets, 15 The Hollow Throne. Map 13's card has foes
coming from both sides, so its layout needs a road in from each side. A color grade cannot put snow on the green Ancient
Ruins painting; whether map 7 gets a snowy repaint is **open**.

### Waves

**Decided.** Battles are capped at 18 waves. Boss maps get one or two fewer, since the boss fight follows.

| Map | 1 | 2 | 3 (boss) | 4 | 5 | 6 | 7 | 8 | 9 (boss) | 10 | 11 | 12 (boss) | 13 | 14 | 15 (boss) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Waves | 10 | 12 | 13 | 14 | 15 | 15 | 16 | 16 | 15 | 17 | 17 | 16 | 18 | 18 | 16 |

The three existing map 3s (Celestial Citadel 14, Necropolis 15, Nexus of Balance 15) drop to 13. Battle length is fine
as it is: a 15-wave map takes up to about 21 to 23 minutes at normal speed (an upper bound). Measured by the balance bot
(2026-12-23): the 15-wave maps take 18 to 27 minutes with auto-call waits (`docs/ROADMAP.md`). Pause, mid-battle save and autosave cover long maps.

### Data checks

**Decided.** `data/campaign.lua` holds the rosters and the rules; `tests/campaign.lua` runs them on every level and
proves each rule catches a bad map.

1. Maps 1 to 3: only the faction's invaders.
2. Map 4: the faction's invaders plus at least one Unbound.
3. Map 6: no faction invaders.
4. Maps 7 and up: one shared level per map (`faction = "world"`), so identical for every faction.
5. Each map 4 to 6 belongs to exactly one level of one faction.
6. Map 4: Unbound are 15 to 35% of foes, and none appear in the first third of the waves.
7. Map 5: Unbound are 35 to 65% of foes.
8. Maps 4 and 5: the Unbound share in the second half of the waves is higher than in the first half.
9. World maps (2026-12-23): Unbound only, a chosen mix (never every kind on one map), both Armored and Warded foes, and
   as many waves as the table above.

Also checked: every foe the game knows, and every foe a script names, belongs to a roster.

## 2. Screen: 16:9

**Decided.** The game switches from 4:3 (1024x768) to 16:9 before any group 2 map is made, so no new map is laid out or
painted twice. Until then, no map paintings are made.

**Decided when the step started (roadmap step 5):**
- Design size 1280x720. The battlefield is PR #4's 32 x 18 units of 40 px with 80 px roads. In the code a unit is 32
  world px (world 1024 x 576, drawn at 1.25), so tower ranges and foe speeds keep their meaning.
- PR #4's road model: roads are pixel paths with rounded corners (`systems/path.lua`), foes walk them by distance at
  their own sideways offset, flyers take a straight line to the keep, and towers stand anywhere open: off the road, the
  painted obstacles and the HUD, and apart from other towers (`systems/level.lua`).
- The battle HUD sits over the map's edges in PR #4's boxes; roads keep out of them. On screens that are not 16:9 the
  map stays whole, painted ground fills the spare strips and the HUD is pinned to the screen edges.
- The 12 maps get 16:9 layouts traced on the 16:9 originals; Sunlit Meadows is repainted at 16:9 (1 credit, about 2
  with a retry).
- **Retraced (2026-12-16):** the 8 painted maps now use their 16:9 originals unwarped (`sprites/maps/*.jpg`,
  1920x1080) and their roads, spurs and blocked rectangles were traced on them: each road line measured on the
  painting (mirror symmetry across the road, checked against a patch registration of the old warped plate; Obsidian
  Caves' thin earth track set by eye). Celestial Citadel's generated spiral was pulled in to rows 2.5 to 14.5 so it
  clears every HUD box.
- **Sunlit Meadows repainted (2026-12-16):** GPT Image 2.6 at 16:9 from a layout guide drawn inside the HUD-free
  field, the old painting as style (1.75 credits, no retry). Its road was traced on the painting and clears every HUD
  box (`sprites/maps/sunlit_meadows.jpg`). The old 4:3 painting stays as the source for generated plates, with its old
  road kept in `systems/plate.lua`.
- **Crystal Spires and Nexus of Balance repainted (2026-12-17):** their painted roads ran under the HUD boxes, so
  both were repainted at 16:9 from layout guides with the old paintings as style (GPT Image 2.6; 5.25 credits in all,
  Crystal Spires needed one retry). Crystal Spires' bottom run moved up; Nexus of Balance's north entrance moved east of
  the status bar and its last run up. Roads traced on the paintings; every map now clears every HUD box. A spawn
  marker on the top edge is drawn just below the top HUD row (the next wave chip is not a HUD box).
- **Map 4s painted (2026-12-17, roadmap step 6):** The Dawnward Pass (Emberwaste), The Ossuary Road (Mirefen) and
  Thornveil Hollow (Frostmarch), painted from layout guides inside the HUD-free field with the Sunlit Meadows repaint as
  style (GPT Image 2.6, 5.25 credits, no retry). Ossuary Road and Thornveil Hollow follow their guides. The Dawnward
  Pass came back with a second road whose last leg turned south through the hero panel; that leg was cut and the road
  carried straight to the west edge by a copy of its own straight stretch, so the map has two west entrances that meet
  before the keep (no extra credits). Roads traced on the paintings; all three clear every HUD box.
- Done so far: the road model (the 12 layouts converted from the 24 x 18 grid by the 4:3 to 16:9 stretch of their
  paintings, `x = (cell - 0.5) * 4/3`, `y = cell - 0.5`).
- **Maps 5 and 6 wired (2026-12-18, roadmap step 8):** the 6 paintings from step 8. Map 5 is each pair's two-road
  painting, map 6 its long single road (approved, owner, 2026-12-22). Names approved 2026-12-22, with the working
  names they replace; the level ids, waves and art files keep the working names:

  | Faction | Map 5 | Id | Map 6 | Id |
  |---|---|---|---|---|
  | Radiant | The Pilgrim Road | `cinder_flats` | The Scorched Approach | `ashen_causeway` |
  | Shadow | Blackwater Crossing | `fenwatch_crossing` | The Sunken Graves | `drowned_road` |
  | Twilight | Rimeglass Mere | `rimeglass_ford` | The Silent Pass | `whiteveil_pass` |

  Roads traced on the paintings (the curb stones, measured with `tools/maps/curbs.py`); Rimeglass Mere and The Silent Pass were traced
  where they were painted, not on their guides. Each map blocks its pool, pit or boulder field. Map 5 mixes the
  faction's invaders with Unbound (Husk, Rift Hound, Voidplate, Wraith, Rift Sapper, Shardwing), rising through the
  waves; map 6 is Unbound only, with the Brood Mother and Hollow Priest. Start gold 280 and 300, foe health 160% and
  170%, difficulty 4 **(mine, first numbers)**. Story cards and after lines are in `data/story.lua` (section 7).
  Choose a Battlefield shows 3 columns once a faction has more than 4 maps.
  Its cards carry the stars on the subline row, so a long name has its own row, and its panel makes room for a long
  foe list in steps: a shorter picture, foes at full width, no key hints, and last (Largest text only) fewer foe
  power lines. Dot colors of the Unbound there are **(mine)** (2026-12-22).
- **World map layouts (approved, owner, 2026-12-23):** all nine, maps 7 to 15, are drawn in `tools/maps/guides.py`.
  Lengths are in units, one per entrance:

  | Map | Name | Entrances | Length | Road |
  |---|---|---|---|---|
  | 7 | Ancient Ruins | 2, west | 49 / 49 | The road it always had, repainted as snow |
  | 8 | Wilderness | 1, north | 65 | One long road past a frozen lake |
  | 9 | The Veiled Heights | 2, north | 57 / 48 | Both share one long stretch, so detecting towers there cover both |
  | 10 | The Cinder Fields | 2, west | 55 / 53 | Two mirrored roads that stay apart until late |
  | 11 | The Cairn of Kings | 2, west and east | 60 / 62 | Two roads spiral in to a tomb mid-field |
  | 12 | The Broken Wardline | 1, west | 84 | Back and forth past two old wardstones |
  | 13 | Reedwater Causeway | 2, west and east | 62 / 62 | Foes from both sides, then one winding road |
  | 14 | The Drowned Streets | 3, two north and one west | 43 / 48 / 44 | City streets, houses take up building room |
  | 15 | The Hollow Throne | 1, the Rift mid-field | 80 | Spirals outward to the keep in the west |

  All nine are painted (2026-12-23, GPT Image 2.6, 15.75 credits, no retry), traced on the paintings and kept in
  `Levels.WORLD`; the lengths above are the traced ones. The World map shows all nine, and all nine have waves, gold
  and foe health (below). The spawn marker's arrow follows its road since map 11 has the first
  entrance on the east edge. The old Ancient Ruins and Wilderness fields stay as they were.
- **Maps 7 to 9 have their waves (2026-12-23, all numbers and foe mixes (mine)).** One script each in `data/waves.lua`,
  the same for every faction. Map 9 ends in the Veil Matron fight (section 6).

  | Map | Waves | Gold | Foe health | Foes | Left out |
  |---|---|---|---|---|---|
  | 7 Ancient Ruins | 16 | 320 | 180% | Husk, Rift Hound, Voidplate, Shardwing, Rift Sapper, Hollow Priest | Wraith, Brood Mother |
  | 8 Wilderness | 16 | 340 | 200% | Husk, Rift Hound, Voidplate, Shardwing, Brood Mother | Wraith, Rift Sapper, Hollow Priest |
  | 9 The Veiled Heights | 15 | 360 | 230% | Husk, Wraith, Voidplate, Shardwing, Hollow Priest | Rift Hound, Rift Sapper, Brood Mother |

  Map 7 is a siege on two roads, map 8 fast packs on one long road, map 9 hidden foes on both roads from wave 1. The
  balance bot wins all three with every faction on seeds 1 to 5, going on from its own maps 1 to 6. Lives left:

  | Map | Radiant | Shadow | Twilight | Length with waits, seed 1 (Radiant, Shadow, Twilight) |
  |---|---|---|---|---|
  | 7 | 20 on all | 19, 20, 19, 20, 18 | 19, 17, 16, 19, 15 | 23:12, 23:52, 24:18 |
  | 8 | 20 on all | 19, 18, 20, 19, 20 | 19, 20, 19, 19, 20 | 23:45, 27:05, 27:57 |
  | 9 | 20 on all | 18 on all | 19, 17, 19, 17, 20 | 24:43, 25:28, 25:30 |

  The lead reaches level 10, the cap, on map 9 (Radiant, Shadow) or by the end of map 6 (Twilight).
- **Maps 10 to 12 have their waves (2026-12-24, all numbers and foe mixes (mine)).** Built like maps 7 to 9.

  | Map | Waves | Gold | Foe health | Foes | Left out |
  |---|---|---|---|---|---|
  | 10 The Cinder Fields | 17 | 460 | 240% | Husk, Rift Hound, Wraith, Voidplate, Shardwing | Rift Sapper, Brood Mother, Hollow Priest |
  | 11 The Cairn of Kings | 17 | 480 | 250% | Husk, Hollow Priest, Brood Mother, Voidplate, Shardwing | Wraith, Rift Hound, Rift Sapper |
  | 12 The Broken Wardline | 16 | 520 | 260% | Husk, Rift Sapper, Rift Hound, Voidplate, Brood Mother, Shardwing | Wraith, Hollow Priest |

  Map 10 is hounds and hidden foes on two roads that stay apart until late. Map 11 has few flyers: its keep is
  mid-field, so they have about half the usual way. Map 12 sends Sappers at the towers from wave 2 on the longest
  road. The start gold rises faster than on maps 7 to 9: in the first draft every loss came in waves 1 to 9, before the
  towers stood. The balance bot wins all three with every faction on seeds 1 to 5. Lives left:

  | Map | Radiant | Shadow | Twilight | Length with waits, seed 1 (Radiant, Shadow, Twilight) |
  |---|---|---|---|---|
  | 10 | 20 on all | 16, 16, 17, 17, 18 | 17, 18, 17, 17, 19 | 24:49, 25:10, 26:19 |
  | 11 | 20 on all | 20 on all | 18, 18, 15, 19, 14 | 26:01, 27:48, 29:13 |
  | 12 | 20 on all | 19, 18, 18, 16, 18 | 18, 16, 15, 15, 13 | 27:42, 28:38, 32:15 |

  Map 12 ends in the Riftbreaker fight (section 6). The bot's times above are from before that fight.
- **Maps 13 to 15 have their waves (2026-12-24, all numbers and foe mixes (mine)).** Built like maps 7 to 12.

  | Map | Waves | Gold | Foe health | Foes | Left out |
  |---|---|---|---|---|---|
  | 13 Reedwater Causeway | 18 | 540 | 270% | Husk, Rift Hound, Voidplate, Brood Mother, Hollow Priest, Shardwing | Wraith, Rift Sapper |
  | 14 The Drowned Streets | 18 | 720 | 230% | Husk, Wraith, Rift Sapper, Voidplate, Brood Mother, Shardwing | Rift Hound, Hollow Priest |
  | 15 The Hollow Throne | 16 | 660 | 290% | Husk, Rift Hound, Wraith, Voidplate, Hollow Priest, Rift Sapper, Shardwing | Brood Mother |

  Map 13 presses from both sides at once. Map 14 is the most crowded: many weaker foes on three short roads, so it has
  the most gold and lower foe health (at 580 gold and 280% every faction lost by wave 12). Its Shardwings use the first
  two roads only: from the third it is 14 units to the keep. Map 15 is the King's court on one long road. The balance
  bot wins all three with every faction on seeds 1 to 5. Lives left:

  | Map | Radiant | Shadow | Twilight | Length with waits, seed 1 (Radiant, Shadow, Twilight) |
  |---|---|---|---|---|
  | 13 | 20 on all | 20 on all | 17, 16, 12, 20, 20 | 28:38, 30:44, 32:36 |
  | 14 | 20 on all | 20 on all | 18, 20, 14, 20, 20 | 24:47, 24:32, 25:58 |
  | 15 | 20 on all | 14, 17, 16, 13, 14 | 16, 18, 16, 15, 16 | 22:29, 28:18, 31:15 |

  Map 15 has no after line: its win is the ending (section 7).
- Painted maps use their painted road's width, curbs included, read off each plate (world px): Sunlit Meadows 46,
  Crystal Spires 42, Haunted Forest 44, Obsidian Caves 36, Necropolis 46, Misty Borderlands 40, Ethereal Ruins 38,
  Nexus of Balance 31, Ancient Ruins 46, The Dawnward Pass 44, The Ossuary Road 44, Thornveil Hollow 48. Generated
  plates keep the 64 px road, and so does Celestial Citadel: it was painted (2026-12-23, GPT Image 2.6, 1.75 credits, no
  retry) from a guide of the road it already had, and the painting was moved onto that road (`tools/maps/align.py`),
  so its road, tower spots and balance did not change. Its painted road is about 43 wide **(mine)**. All 18 campaign
  maps are painted now.
- The battle HUD is built (`states/game.lua` Layout): PR #4's boxes (`Levels.HUD`, 1280x720 design px) plus the
  satchel box left of the towers box. Owner calls (2026-12-16): box backgrounds are see-through at 40% and solid under
  the pointer; the next wave is a small chip at the top just left of pause (orbs and counts, names on hover; auto-call
  lives in Settings > Gameplay); the tower stats card pops up only on hover, above the tower button; notices and deed
  toasts pop up and fade, top left under the status row. The selected tower's card opens beside the tower; the
  training coach card takes the first free field corner, top left first; the Fit chip sits bottom center. Towers are
  not built under the boxes. Every other screen is laid out at 1280x720 too (2026-12-16): grids and lists widen
  (level select two columns of 16:9 map cards, Hall of Deeds three columns, shop and workshop wider), simple screens
  stay centered, and the window opens at 1280x720 with a 960x540 minimum.
- **Always on (owner call 2026-12-16):** status, pause, speed, Call Wave, the champion box, the satchel and the towers
  stay as they are; nothing hides. A round **? button** just left of pause is always on and opens the key help card
  (same as F1); towers are not built under it. The champion on the map is a real figure since 2026-12-16 (section 4).
- Roads under the HUD boxes today (`Levels.hudConflicts`, tests/foes.lua): only the painted Crystal Spires and Nexus of Balance keep their roads under the see-through
  boxes (owner, 2026-12-16: no repaint).

PR #4's respec commits (31479fe, 805aa91, 751fde0, db2acc2, bc3990b, babc9cc) are the reference; its branch
`feature/game-polish` is kept.

## 3. Foes

### Archetypes

The engine knows archetypes; each roster dresses them in its own creatures.

| Archetype | What it does | What it asks of the player | Built |
|---|---|---|---|
| Grunt | Plain walker | Nothing special | Yes |
| Runner | Fast, frail | Slows, spread coverage | Yes |
| Armored | Physical hits deal less | Magic damage | Yes |
| Warded | Magic hits deal less | Physical damage | Yes |
| Flyer | Ignores the road | Towers that reach its line | Yes |
| Healer | Heals foes near it | Focus fire, targeting | Yes |
| Summoner | Raises foes as it walks | Kill it early | Yes |
| Shieldbearer | Blocks the first hits | Fast-firing towers | Yes |
| Splitter | Breaks into smaller foes on death | Area damage | Yes |
| Swarm | Many tiny foes | Splash, chain | Yes |
| Stealth | Unseen until a detector is near | Detection | Yes (batch C) |
| Sapper | Stops to wreck a tower (disabled for a while) | Champion, Holy Guardian | Yes (batch C) |

**Damage types (decided):** arrow, bolt, cannonball and bomb are physical; every other shot (holy, light, magic, frost,
soul, void, balance, harmony) is magic. Champion damage ignores both resistances. Radiant and Twilight each have two
physical and two magic towers. **Shadow stays all magic** as its identity: Warded foes are hard for it and Armored foes
easy. Shadow's answer is a rank III path: the Magic Tower's Arcane Lance ignores Ward (section 8),
and the faction select screen labels the trait.

### Rosters

**Decided.**

| Roster | Where | Foes | Boss |
|---|---|---|---|
| The Restless Dead | Radiant home | Zombie (grunt), Skeleton (runner), Necromancer (summoner), Banshee (flyer, warded) | Bone Colossus (map 3) |
| The Iron Warband | Shadow home | Orc (armored), Goblin Skirmisher (runner), Orc Shaman (healer), Troll Bulwark (shieldbearer) | Warlord Grimtusk (map 3) |
| The Feral Wilds | Twilight home | Wisp (swarm), Stone Golem (splitter, warded; splits into 2 Shards), Harpy (flyer), Drake (flyer, the `dragon` type) | Elder Dragon (map 3) |
| The Unbound | Road out and world | 8 creatures, below | Veil Matron (9), Riftbreaker (12), Hollow King (15) |

| # | Unbound | Archetypes | Notes |
|---|---|---|---|
| 1 | Wraith | Stealth | Batch C |
| 2 | Rift Sapper | Sapper | Batch C |
| 3 | Husk | Grunt | |
| 4 | Rift Hound | Runner | |
| 5 | Voidplate | Armored and shieldbearer | |
| 6 | Shardwing | Flyer and warded | Watch it against Shadow when balancing world maps |
| 7 | Brood Mother | Splitter and swarm | Bursts into Mites, which reuse her sheet drawn small (like the Shard) |
| 8 | Hollow Priest | Healer and summoner | Heals nearby foes and raises Husks |

- **Biome looks for foes:** a color grade per biome on each Unbound sheet (reusing `Levels.GRADES`), at no art cost.
  Biome looks change how a foe looks, never its stats. Painted biome variants come later, only for foes that need
  them, and only after a credit count.
- **Detection:** Light Bringer (Radiant), Soul Harvester (Shadow) and Balance Keeper (Twilight) see stealthed foes in
  their range (batch C). The third champions add more.
- **Stealth rules (built, batch C):** a hidden foe is revealed to every tower and the champion while it is within a
  detecting tower's range (a scorched or sapped detector still sees), and stays revealed 1.5 s after leaving it. While
  hidden, towers cannot aim at it, and shots, chains and splash pass it by; the champion cannot hold, strike or catch it
  in an ability. It is drawn as a faint shape with no health bar.
- **Sapper rules (built, batch C):** walking the road, it stops at the nearest tower within 2.5 units (the first row of
  towers beside the road; 1.5 cells on the old grid) that is not
  already sapped, works 2.5 s (a ring fills on the tower), then the tower cannot fire for 8 s; it walks on and may sap
  again 6 s later. A champion holding it ends the work; a stun pauses it; selling the tower ends it. Towers in a Holy
  Guardian's blessing are sapped for half as long (full immunity stays the Bastion path).
- **First numbers (tuned when maps use them):** Wraith 120 health, speed 46, 20 gold. Rift Sapper 190 health, speed 34,
  25 gold.
- **Step 8 foes (built 2026-12-17, first numbers, tuned with maps 5 and 6):**

  | Foe | Health | Speed | Gold | Powers |
  |---|---|---|---|---|
  | Husk | 110 | 38 | 10 | None |
  | Rift Hound | 70 | 76 | 12 | None (fast, frail) |
  | Voidplate | 360 | 22 | 40 | Armored 40%, shield blocks the first 6 tower hits |
  | Shardwing | 110 | 38 | 20 | Flies, warded 35% |
  | Brood Mother | 300 | 24 | 30 | Bursts into 6 Mites |
  | Mite | 22 | 56 | 2 | Swarm; drawn small from the Brood Mother's sheet |
  | Hollow Priest | 200 | 26 | 35 | Mends foes within 80 px by 10% every 4 s; raises a Husk every 7 s (60% health, at most 4) |

  Bestiary lines approved (owner, 2026-12-23), section 7. Biome color grades
  on Unbound sheets are not built yet (they come with the world maps).

## 4. Champions

**Decided.** Every faction offers a tank, a healer and a damage champion (owner, 2026-12-17, replacing tank,
damage, support). Healers come in two types: a normal **Healer** and a **Bard** (songs buff towers and weaken foes,
and heal a little). Damage champions are **Melee DPS** or **Ranged DPS** by their lore; casters are Ranged DPS on
INT with magic damage. There is no Support class. Every faction has a fourth champion, a second damage champion:
Shadow keeps Morgana; Radiant and Twilight got Cassia and Torren (owner, 2026-12-24).

| Faction | Tank | Healer | DPS | Fourth |
|---|---|---|---|---|
| Radiant | Galahad | Celestia (Healer) | Seraphiel (new, winged lancer): Melee DPS | Cassia (new, archer): Ranged DPS, AGI |
| Shadow | Ossian (new) | Vesper (new, draft below): Bard | Malachi: Ranged DPS, INT | Morgana: Ranged DPS, INT |
| Twilight | Zephyr (small boost to hold and health) | Lyra: Bard | Rowan (new, ranger): Ranged DPS, AGI | Torren (new, greatsword): Melee DPS, STR |

- **Only tanks hold foes** (decided in the audit). Galahad, Ossian and Zephyr hold ground foes on the road; damage and
  support champions hold none. This is rewritten against `systems/hero.lua` in the third champions step, together with
  Zephyr's boost, followed by a balance pass. It is not part of batch C.
- **Morgana** is Shadow's fourth champion, Ranged DPS on INT (owner, 2026-12-17). Her kit stays as built (slows,
  binds, a 50% hex), so she plays as a controller in a DPS slot **(mine: kit unchanged until the owner asks)**.
- Role matters in three places: holding the road (tank), boss fights (section 6) and bonus objectives (section 5).
- **Experience** stays campaign-wide (per champion, levels 1 to 10, kept through prestige). No run-only bonus.
- **Vesper, Shadow's Bard (approved 2026-12-17, built without art 2026-12-17).** Lore and abilities in section 11.
- **Third champion drafts** (from the earlier plan; abilities are reworked to fit the role when the step starts):
  Seraphiel, the winged lancer (the earlier plan lists a portrait as already generated; it is not in the repo, so
  confirm it in the Higgsfield project when the step starts); Ossian, the Gravecaller, whose thralls and Bone Wall hold the
  road; Rowan, the Wildwarden, ranger and trapper. Each third champion gives its faction a way to see stealthed foes.
- **Third champions: drafts for the owner's approval (mine, 2026-12-17).** Numbers sit beside the champions built
  today; new effects are marked *new* and need engine work. No art until a credit count is approved.

  **Ossian, the Gravecaller** (Shadow, Tank, STR, physical strike; **approved by the owner 2026-12-17, E renamed
  Open Graves**). "A gravedigger of the covenant who calls the
  buried back for one more night of work." Health 460, holds 3. Strike 22, reach 80, every 0.9 s.
  - Passive **Grave Sense** *new*: stealthed foes within 120 of him are revealed (Shadow's way to see stealth).
  - Q **Raise Thralls** (22 s) *new*: two thralls rise on the road beside him for 10 s; each holds 1 foe and strikes
    for 8 a second. Boss fight: the thralls take the boss's next single-target hit.
  - W **Bone Wall** (26 s): binds up to 6 foes near him for 2.5 s and he takes 30% less damage for 6 s (stun radius
    140, count 6; *new*: self damage cut).
  - E **Open Graves** (45 s): 60 damage to foes near him; each foe it fells rises as a thrall for 8 s (nova radius
    130; *new*: thralls from the fallen, at most 4).
  - Boss fight (**approved by the owner 2026-12-17**, Raise Thralls changed): thralls are a count on the party; each
    one blocks half of one single-target boss hit, then falls. Raise Thralls: 1 thrall (battle thralls stay as they
    are). **Bone Wall**: the boss loses its next turn under the stun rule, every add loses its next turn, and Ossian
    takes 30% less damage this round and the next. **Open Graves**: 60 to the boss and to every add; each add it fells
    becomes a thrall that also blocks half (at most 4 thralls at once).
  - Lines: question "Do the dead owe us their rest, or do we owe them ours?"; battle "Up. All of you. One more
    night."; victory "Lie down. You've earned it."; defeat "Even the dead tire."
  - **Built 2026-12-17, no art (token and faction sigil).** Choices that are mine: thralls stand at his feet
    (raised) or where the foe fell (Open Graves); foes a thrall holds do not strike back; a thrall strikes the foe it
    holds, else one in contact, physical through his stats; Open Graves thralls also strike 8 a second and hold 1;
    the battle has no cap on thralls standing at once (Open Graves raises at most 4 a cast). Boss fight: thralls take
    only the boss's single-target hits, not the adds'; a stunned boss's adds lose that same turn, not one more; Auto
    values a thrall at half a boss hit, the cut at 0.6 of a hit, Bone Wall's stun at one hit. Measured before the
    change (level 1, average battle, Ossian as partner, 100 seeds): Malachi 776%, Vesper 558%, Morgana 451% of boss
    health (the owner measured 711, 515, 443); after it, 179, 180, 129 (the owner: 195, 209, 141).

  **Seraphiel, the Winged Lancer** (Radiant, Melee DPS, AGI, physical strike; **approved by the owner 2026-12-17**). "A lancer of the
  dawn host who falls on the enemy from above." Health 340, holds none. Strike 20, reach 70, every 0.6 s.
  - Q **Lance Charge** (14 s): 55 damage to up to 4 foes in front of her (strike radius 150, count 4).
  - W **Wings of Dawn** (22 s): her strikes hit 50% harder and 50% faster for 6 s (empower).
  - E **Sunfall** (45 s): 260 damage to the toughest foe in reach and 60 to foes around it; stealthed foes within 200
    are revealed for 6 s (smite, nova; *new*: reveal). Radiant's way to see stealth.
  - Lines: question "If the light chooses whom to save, who chooses for the light?"; battle "Wings up. Lances
    down."; victory "Dawn, as promised."; defeat "I fell. Light, let me rise."
  - **Built 2026-12-17, no art (token and faction sigil).** Choices that are mine: Sunfall's reach is 260 (as
    Judgment) and its blast radius around the struck foe 100; the reveal is centred on her and comes after the
    strike, in the order written; Lance Charge and Sunfall deal magic damage, the default for abilities (the draft
    names no kind). Boss fight: Sunfall's 60 reaches every other foe (the boss when it strikes an add); the reveal does
    nothing there.

  **Rowan, the Wildwarden** (Twilight, Ranged DPS, AGI, physical strike; **approved by the owner 2026-12-17, built
  without art**). "A ranger of the borderwood who reads the ground and sets it against the enemy." Health 300, holds
  none. Strike 20, reach 190, every 0.6 s.
  - **Owner, 2026-12-17 (approved):** Rowan strikes 20 every 0.6 s (33 a second, level with Seraphiel); Zephyr strikes
    15 every 0.5 s (30 a second, level with Galahad). Tanks sit at 30, damage champions at 33, Bards and Healers 12
    to 20.
  - Passive **Tracker** *new*: stealthed foes that cross one of her snares stay revealed for 4 s.
  - Q **Snare** (16 s) *new*: sets a snare on the road; the first 3 foes to cross it are bound 2 s and take 60 (was 30; owner, 2026-12-18).
  - W **Hunter's Mark** (22 s): the toughest foe in reach takes 40% more damage for 15 s (was 8 s; owner, 2026-12-18) (hex on one foe; *new*:
    single target).
  - E **Wild Hunt** (45 s): her strikes hit 50% harder and twice as fast for 8 s (empower). Twilight's way to see
    stealth is the snare.
  - Boss fight (**approved by the owner 2026-12-17**): **Snare**: 60 to the boss and to up to 2 adds; those adds lose
    their next turn; the boss is too big to bind and is 30% slower for 1 round instead.
  - **Built 2026-12-17.** Choices that are mine: the snare lies at her feet, catches ground foes within 24 of it
    (flyers pass over), lasts 20 s, and deals magic damage (the default for abilities); Hunter's Mark reaches 260 (as
    Judgment and Sunfall). Boss fight: the boss's 30% slow covers the next round (a slow that ends with this round
    would never change the order); Hunter's Mark is a hex on the boss, 2 rounds since its 15 s (other hexes 1 round).
  - **Buff, draft A (owner, 2026-12-18):** at the arrival levels (lead L6, partner L2, specials on) Rowan trailed
    Twilight: max 180% of the Elder Dragon's health against 234 to 235%. With Snare 60 and Mark 15 s: 195%, 6.3
    rounds (20 seeds). Wild Hunt 15 s overshot (220%) and is not taken.
  - Lines: question "Who keeps the wild when the wardens are gone?"; battle "Quiet now. Let them come."; victory
    "Tracks end here."; defeat "Back to the trees. We go again." Rowan's story is still open (section 9).
- **Fourth champions (approved by the owner 2026-12-24, built the same day with portraits, walk and attack sheets).**
  Every ability uses effects built before; no new rules. Ability damage is magic, the default.

  **Cassia, the Dawnshot** (Radiant, Ranged DPS, AGI, physical strike). Health 300, holds none. Strike 36, reach 200,
  every 1.1 s.
  - Q **Sunpiercer** (16 s): 60 damage to the 3 nearest foes in reach.
  - W **Beacon Arrow** (24 s): reveals stealthed foes for 8 s and burns foes near her, 12 a second for 4 s.
  - E **High Noon** (45 s): the toughest foe in reach takes 30% more damage for 8 s, then 240 damage (312 with the mark).
  - Lines: question "How far off can you stand and still call it courage?"; battle "I see them. Loose."; victory
    "Clear skies."; defeat "The light went. I'll wait for it."
  - **(mine)** Reveal radius 220, burn radius 140, High Noon reach 300.
  - Measured: leads the balance bot to a win on all 15 Radiant and world maps (19 or 20 lives); Bone Colossus with
    Galahad (L5/L2) 6.1 rounds, 98% wins, 174% power.

  **Torren, the Thornblade** (Twilight, Melee DPS, STR, physical strike). Health 360, holds 1. Strike 34, reach 110,
  every 1.0 s.
  - Q **Rending Arc** (14 s): 50 damage to every foe close to him (radius 140), slowed 40% for 3 s.
  - W **Thornblood** (22 s): his strikes hit 80% harder and 20% faster for 6 s.
  - E **Duskfall** (45 s): 240 damage to the toughest foe in reach and a 1 s stun.
  - Lines: question "What do you guard when the wood no longer knows you?"; battle "Close enough."; victory "The wood
    can breathe."; defeat "Roots hold. I'll be back."
  - **(mine)** Duskfall reach 180.
  - **Changed before release (owner, 2026-12-24).** As drafted (holds none, reach 75, Rending Arc radius 100 without a
    slow, Duskfall 280) the balance bot won 9 of 15 maps with Torren (Zephyr and Lyra 15, Rowan 14), and with Zephyr he
    beat twice the Elder Dragon's health in 55 of 100 fights (the rule is under half). The numbers above win all 15
    maps on three seeds (45 of 45); Elder Dragon with Zephyr (L6/L2) 7.1 rounds, 95% wins, twice its health in 39 of
    100, 195% power.
  - Each faction fights its own map 3 boss: Cassia speaks in the Bone Colossus dialog, Torren in the Elder Dragon's
    (sections on both below).
- **The player's own champion (owner, 2026-12-25; the Radiant tank is built as the first of 3 factions x 5 classes, the
  rest waits for the owner's look).** `data/hero_creator.lua` has what is offered, `systems/custom_hero.lua` keeps the
  hero, `states/hero_creator.lua` is the screen.
  - **Choices (owner):** a class, male or female, three looks each, hair short, medium or long and dark, medium or light,
    a name, and one ability for each key. Tanks are broad, damage classes slender, the others between. The Radiant tank's
    looks: Shield knight, Hammer knight, Gate warden. The other classes show in the picker as not ready.
  - **Opens after the map 3 boss (owner):** the first time the player leaves a Victory scroll with map 3 won; Later goes
    on where the button led. From then on it is in the camp's champion screen: the fifth card, then Remake.
  - **Abilities (owner: "what the factions have and at least 3 more per class"):** read as each class picks from the
    champions of that class in every faction, plus one new ability for each key **(mine)**. The tank: Galahad's, Ossian's
    and Zephyr's, and

    | Key | Name | Cooldown | Does |
    |---|---|---|---|
    | Q | Shoulder Charge | 14 s | 45 damage to the 4 nearest foes; foes near him walk 40% slower for 3 s |
    | W | Hold the Gate | 24 s | He takes 50% less damage for 8 s; 30 damage to nearby foes |
    | E | Last Stand | 50 s | Restores 2 lives, stuns nearby foes for 2 s; he takes 40% less damage for 8 s |
  - **Details (mine):** one per campaign, remade as often as the player likes; starts from Galahad's numbers; joins as
    the faction's fifth champion, to lead or to partner; starts with the experience of the faction's least experienced
    champion, keeps it when remade, and gets its placed points back when the class changes; names up to 16 characters;
    ability texts say "she" for a woman; silent in dialogs, the opening line and the Victory scroll,
    except that a Radiant tank says the nine Radiant tank lines of `Story.world.lines` on maps 7 to 15 (owner,
    2026-12-25; `Creator.worldLines`); the Hammer knight's say "hammer" for "shield" on maps 10 and 15 (owner).
  - **Hair:** every portrait is its own picture (54). On the map and in boss fights a figure is painted once, with medium
    brown hair, and the game colors it dark or light with a hair mask when the sheet loads (`systems/hair.lua`), so the
    length shows in the portrait only **(mine)**.
  - **Measured 2026-12-25.** Balance bot, seed 1, all 15 Radiant and world maps: Galahad, the three new abilities, and
    Galahad's set with only Q or only W new each win all 15, 20 lives on every map (14 on The Dawnward Pass with only Q
    new). Bone Colossus (L5/L2 with Celestia, 400 fights each): the three new abilities 94% wins, 9.2 rounds; Galahad 96%,
    7.1. Of the 64 combinations, 6 win under 65% there (52 to 64%): Aegis of Dawn with Open Graves and any Q, Dusk Shift
    with Aegis of Dawn and Last Stand, Dusk Shift with Elemental Burst and Open Graves. Dusk Shift with Judgment is the
    strongest (100%, 4.7 to 5.2 rounds, 58 to 76% at twice the boss's health; the rule for our own champions is under
    half). Not tuned: the hero comes after that fight, and the owner decides.
- **Walk sheets (built 2026-12-16):** the six champions walk the map as painted figures (`sprites/heroes/`), four
  facings and a walk cycle; the portrait token stays as the fallback. The four new champions (Vesper, Seraphiel,
  Ossian, Rowan) got their portraits and walk sheets on 2026-12-19 (owner approved; Seraphiel and Rowan are
  women, owner 2026-12-19), cut the same way (`feet` anchor, figure height 96).
- **Attack animations (owner asked 2026-12-24; all twelve champions and the towers).** Drawing only: strikes and shots land
  at the same moments for the same damage (`tests/attack.lua`). A champion without an attack sheet looks as before.
  Details **(mine)**:
  - **Map** (`sprites/heroes/attack/`): wind up 0.18 s before a strike lands, the strike 0.14 s, the follow through
    0.16 s, in four facings, faster when the strikes come faster. Casts reuse the strike.
  - **Strikes by weapon** (`strike` in `data/heroes.lua`, drawn by `Fx.strike` from the weapon's end, `tips` in the
    sheet's `.lua`): slash for Galahad, Ossian, Zephyr and Torren; thrust for Seraphiel; a bolt in the champion's color for
    Celestia, Malachi, Morgana and Lyra; the bell's rings for Vesper; an arrow for Rowan and Cassia. On the map the damage still
    lands as the strike starts, so a bolt or an arrow arrives just after its number.
  - **Boss fight** (`sprites/heroes/fight/attack/`): Attack plays the swing, an ability plays the cast. The number,
    sound and health bar change as the blow lands, a third into the beat; the beat is no longer than before. Sword,
    spear and spade step in; the others stay back and shoot.
  - **Casts by faction** (`Fx.cast`): Radiant a pillar of light, Shadow rising ghost fire, Twilight circling stars, on
    each foe hit. An ability that hits nobody plays on the party, or on the boss when all it does is weaken foes.
- **Foe attack animations (owner asked 2026-12-24, built the same day).** The 18 foe types that strike a champion have
  attack sheets (`sprites/enemies/attack/`, 16 paintings: the Stone Shard uses the Stone Golem's, the Mite the Brood
  Mother's). Drawing only: the same blows at the same moments for the same damage (`tests/attack.lua`). The four flyers
  that never strike have none. Details **(mine)**: wind up 0.20 s before the blow lands, the strike 0.14 s, the follow
  through 0.18 s; a foe in its place before the champion stands still between blows; the Rift Sapper swings while it
  works on a tower; a foe charging the keep's gate uses the same three poses; foes held by a thrall do not swing, as
  they do not strike back.
- **Bestiary screen (owner asked 2026-12-24, built the same day).** Opened from the camp (button, or B): the 22 foes by host
  (the three homelands' invaders and the Unbound), and for the chosen one its figure walking, its approved entry, its
  numbers and its powers, read from `systems/enemy.lua`. Choices **(mine)**: a foe not met yet is a dark shape with no
  name and no numbers; it is met the first time it shows up in a battle; campaigns from before the screen count every foe
  of the maps they have won; a prestige keeps what was met. It gives no reward. The bosses are not in it: they have no
  entries yet.
  - **Towers** (`Tower.MOUTHS`): a firing tower leans back from its shot and flashes at its mouth (powder, bowstring or
    glow) for 0.3 s. The shot is drawn leaving the mouth and sinks to its true path; what it hits is unchanged. In the
    boss fight the tower fires across the field and its number lands with the shot, a third into the beat.
  - **Tower shots (owner asked 2026-12-24: more than a dot)** (`systems/shots.lua`, drawn in code, no art): each of the
    12 has its own shot, trail and burst, on the map and larger in the boss fight. Archer a feathered arrow, Crossbow a
    heavy bolt, Cannon an iron ball with smoke, Bombard a lobbed bomb with a lit fuse, Holy Guardian a turning sun, Light
    Bringer a lance of light (greater when it smites), Magic a violet orb with circling sparks, Frost an ice shard that
    opens as a snowflake, Soul Harvester a green spirit, Void Walker a hole that snaps shut, Balance Keeper a sun and moon
    disc, Harmony Weaver three braided threads. The foe struck gets the burst; foes caught by splash or a leap a spark.
  - **Reduced motion** keeps the poses and flashes and drops the steps, sweeps and recoil; shots do not
    spin, sway or rise, and trails are short.
- **Champions keep to the road (owner call 2026-12-16, built):** a click off the road walks to the nearest road point;
  the walk follows the road's bends; a champion changes roads only where road center lines meet (the keep, or a merge
  before it); portals carry foes only (no map has one today). The exception is any skill that flies, ports or moves
  off the road: it uses `Hero:moveTo(x, y, { free = true })` or `Hero:place(x, y)`. No current skill does. After one,
  the next order hops back to the nearest road point first. Spurs (painted road nobody walks) are not walked.

## 5. Role bonus objectives

**Decided.** Some maps carry one optional objective that a role is best at. It is shown on the level card and the HUD,
pays an **extra star plus crowns** (no new currency), and never blocks a win. It is one line on the battlefield card, a
persistent line under the HUD status row (fading notices stack below it) and a line on the Victory card (owner,
2026-12-16).

| Role | Objective | Towers can earn it by |
|---|---|---|
| Tank | Hold a gate or bridge cell for N seconds while a wave passes | Holding the line some other way (slower) |
| Healer (Healer or Bard; was Support until 2026-12-17) | Keep an ally unit alive | Killing the ally's attackers before it falls; healing makes it easier |
| Damage | Kill a marked target before it reaches the keep | Focus fire |

The healer objective needs two new pieces: a **champion heal effect** (nothing heals a unit today; `mend` restores keep lives) and an
**ally unit that foes attack**. The heal effect is also used in the boss fight.

**Built (2026-12-25):** `data/objectives.lua` (maps and numbers), `systems/objective.lua` (rules and drawing).
- **Maps:** the lore bible's suggested placement: map 2 of each faction the ally, map 5 the gate; world map 8 the gate,
  10 the mark, 11 and 13 the ally, 14 the mark. None on boss maps. No faction map has a Damage task.
- **Gate (tank):** from wave 8 a 60 s clock. It runs at full speed while the champion holds a foe at the gate, four
  times slower in a wave of which nobody on foot has got past the gate yet, and never runs back (assumed, mine).
- **Ally (healer or bard):** a wardkeeper at the road's edge. Foes on foot that strike do so in passing, without
  stopping; a foe the champion holds does not. `mend` also heals them (10% of their health for each life), and a Healer or
  Bard standing near restores 2% a second (assumed, mine).
  A WARDKEEPER tag at their feet and a shield by their health bar tell them from the champion (owner, 2026-12-25).
- **Moving the wardkeeper (owner, 2026-12-25):** between waves only. Click them, then a spot on the blue dots: either edge
  of the road, up to 4 units each way from their first post (range assumed, mine). They walk there; a wave that starts first stops them, and
  they go on after it. Mid-battle saves keep the post.
  Because the best post in range takes about half the damage, their health was lowered so that it is about as hard as the
  fixed post was (mine): Obsidian Caves 500 to 250, Ethereal Ruins 900 to 550, The Cairn of Kings 400 to 250, The
  Reedwater Causeway 1,200 to 600; Crystal Spires stays at 800, its posts are alike. With the bot, every healer and bard
  keeps them alive from the first post and from the one nearest the keep; the others often need the move.
  Bot settings: `BOT_BONUS=1 BOT_MOVE=<units> BOT_SIDE=1`.
- **Mark (damage):** one foe of a set wave, ringed in red, comes with several times its health (assumed, mine).
- **Reward (assumed, mine):** the fourth star pays the usual 20 crowns and 30 more on every win with it. It is kept
  apart from the three rules' stars (`best.bonus`) and, once earned, stays.
- The task changes nothing else in the battle: no foe is slowed, stopped or hurt by it (checked in the objectives suite).
- **Not built, waits for the owner:** the bible's in-world reasons for each task (refugee cart, old bridge, last
  wardstone, lantern-shrine, piece of the crown), which are still PROPOSED. The screens use plain task lines.

## 6. Boss fights

**Decided.** On boss maps, once the last wave is cleared, the battle turns into a turn-based fight in the style of a
90s console RPG, in a new `states/boss_fight.lua`. **Layout (owner, 2026-12-17, approved on the Bone Colossus, then
Grimtusk and the Elder Dragon):** the boss on the left facing right, the party on the right, blue windows below for
the foes, the commands and the party, each round played back beat by beat (`states/boss_fight_jrpg.lua`; a boss uses
it with `style = "jrpg"`). Boss maps: 3 (each faction's mini boss), 9, 12 and 15.

- **Menu:** Attack, Q, W, E, Item (Satchel supplies), Guard (halves the next hit). Keyboard, gamepad and touch through
  the existing focus navigation; text size applies.
- **Turns (turn rules A, owner 2026-12-17, replacing "champion, then boss" and the extra-turn meter):**
  1. The player picks a move; the boss picks one in secret, a weighted roll from its phase's pool on the fight's
     generator (a move listed twice is twice as likely).
  2. The higher Speed acts first; ties go to the party. A champion's Speed is its strikes per second, raised by
     Haste; the boss's is its data speed (first drafts: Bone Colossus 0.9, Grimtusk 1.35, Elder Dragon 1.6), cut by
     a slow.
  3. Guard and items always act first, whatever the Speed.
  4. Then burns, and the round ends (the per-round volley became the limit break, see Party).
  5. The big move is still warned one turn ahead; phase rules and adds are unchanged.
  6. A stun that lands before the boss acts cancels this round's move; after it, the next one.
  7. No extra turns: Haste already raises strike speed and shortens cooldowns.
  Ability cooldowns become turns: seconds divided by 10, rounded (so 1 to 5 turns).
- **Party (owner, 2026-12-17; replaces the lone champion):** the lead champion, a partner and one standing tower fight
  together. Numbers marked **(mine)** are first drafts the party balance step tunes.
  - **Partner:** a default is picked by class: a Tank lead gets the faction's Healer, else its Bard; any other lead
    gets the faction's Tank. The player can pick another before the first round, from the lead's faction **(mine)**;
    the pick is kept per lead in the profile. With no champion of the wanted class, the first other faction champion.
  - **Tower:** the player picks one standing tower, or none, before the first round. It joins with
    100 + 100 x rank health **(mine)**, its shots per second as Speed, and Fire (3x its battle damage per second, cut by
    the boss's Armor or Ward by its kind) or Shield (Guard). Tower specials: to draft and approve.
  - **Commands:** each round the player gives every living member a command, lead first; Esc goes back one member. A
    partner or the tower can be put on Auto (acts on its own until its card is clicked) **(mine)**; with the lead down,
    Auto is ignored.
  - **Order:** Guard and items first, then Speed, highest first; ties go to the party, then by slot.
  - **The boss's target:** a living member at random **(mine)**. A Tank on Guard covers: the boss's next
    single-target hit on another member lands on the Tank (owner). Grave Quake and Firestorm hit every member
    **(mine)**.
  - **Shield:** lives left become one shield the party shares **(mine)**.
  - **Healing:** mend heals every member; heal heals the most hurt member **(mine)**. Rally boosts the whole party;
    empower the caster.
  - **Down:** a fallen member is out for this fight; the fight is lost when every champion is down.
  - **Limit break (owner: the volley becomes the limit break):** the gauge fills at the same rate however many
    towers stand (owner, 2026-12-17): 25% a round **(mine: 1 / 4, so over a long fight the Volley matches the old
    volley a round)**, plus the damage the party takes over its total health **(mine)**. More towers make the Volley
    stronger, not more frequent.
    Full, the lead can fire the Volley: each tower's 10% x damage per second x rank, times 4 rounds **(mine)**, cut by
    Armor or Ward by kind, with the faction's flavor (Radiant: the party deals 15% more for 2 rounds; Shadow: the
    boss's next hit is 15% weaker; Twilight: each add takes a quarter).
  - **Experience (owner, changed 2026-12-17):** after every battle, won or lost, every other champion of the
    faction earns `HeroLevel.FACTION_SHARE`, 25% of the lead's experience from it (boss experience included), into
    its own levels. Points: a champion on Auto (`Stats.isAuto`, the default **(mine)**) fights as a partner with a
    plain build for its level; points come with levels (section 11).
- **Tower specials (approved by the owner 2026-12-17, the two redrafts too; built 2026-12-18).** A tower in the party gets a third command
  beside Fire and Shield, from its battle special. "Fire" is 3x the tower's battle damage per second, cut by Armor or
  Ward by its kind. Cooldowns in rounds.

  | Armory | Tower | Special | Effect | Cooldown |
  |---|---|---|---|---|
  | Radiant | Archer Tower | Arrow Storm | Fire at the boss and at every add | 3 |
  | Radiant | Cannon Tower | Breaching Shot | 2x Fire on the boss; counts as a big hit for the Shield Wall | 3 |
  | Radiant | Holy Guardian | Sanctuary | the party takes 20% less damage this round and the next | 4 |
  | Radiant | Light Bringer | Smite | 2.5x Fire on the boss (its battle smite); reveals a hidden boss | 3 |
  | Shadow | Magic Tower | Arcane Lance | 2x Fire that ignores half the boss's Ward | 3 |
  | Shadow | Frost Tower | Brittle Frost (redraft, approved) | Fire on the boss, and it takes 15% more damage for 2 rounds | 4 |
  | Shadow | Soul Harvester | Soul Siphon | Fire on the boss; the most hurt member heals half of what lands | 3 |
  | Shadow | Void Walker | Void Rot | the boss burns for half a Fire each round for 3 rounds | 4 |
  | Twilight | Crossbow Tower | Rapid Bolts | 3 hits of 0.8x Fire, adds first | 3 |
  | Twilight | Bombard Tower | Heavy Shell (redraft, approved) | 1.5x Fire on the boss; half a Fire also splashes on every add | 3 |
  | Twilight | Balance Keeper | Even the Scales | 3x Fire while the boss is above 70% health, else 1.5x | 3 |
  | Twilight | Harmony Weaver | Resonance | the party's hits deal 15% more this round and the next | 4 |

  Built in `systems/boss_fight.lua` (`BossFight.SPECIALS`), on Q in both fight screens; the tower picker names each
  tower's special. Calls the table did not cover, all **(mine)**, for the owner to confirm:
  - Cooldowns count like a champion's ability: used in round r, ready again in round r + 3 (or r + 4). Specials start
    ready.
  - Specials are not Attacks: Airborne's half on Attack does not cut them. Towers never crit.
  - "For 2 rounds" and "this round and the next" both mean the round used and the next.
  - Sanctuary stacks with a member's own ward. Resonance, like Rally, also raises the Volley.
  - Brittle Frost and Void Rot are their own effects, so a champion's hex or burn neither replaces them nor is
    replaced. Void Rot is cut by Armor or Ward when used.
  - Rapid Bolts: each bolt at the first standing add, else the boss.
  - Soul Siphon heals no one when nobody is hurt.
  - Smite's reveal: a standing Light Bringer already finds the Veil Matron, so the reveal only matters when that tower
    falls in the same round; she then stays found until the round ends.
  - On Auto, a tower uses its special when ready; Sanctuary waits for a warned big move.
  - **Balance:** tuned with specials on, at the arrival levels (Arrival-party balance, section 6). Before that
    tuning three default parties broke the level 1 targets (Malachi + Ossian 4.5 rounds, Zephyr + Lyra 4.8,
    Ossian + Vesper beat twice the health 11 of 20).
- **Effects** reuse `data/heroes.lua`: nova, strike and smite deal damage (strike also hits adds); stun skips the
  boss's next turn (diminishing when repeated); slow delays the boss; burn deals damage each turn; hex raises damage
  taken; mend and the new heal effect heal the champion; rally and empower boost the champion's next hits and the
  tower volley.
- **Carry-over:** lives left become a shield for the champion. Each standing tower adds a support volley every turn,
  scaled by count and rank, with its faction's flavor (Radiant auras raise damage, Shadow weakens the boss's next
  hit by 15% (owner, 2026-12-17; first draft), Twilight chains to adds). A strong defense can carry a weak champion and the reverse.
- **Bosses** have 2 or 3 phases. The big move is telegraphed one turn ahead, so Guard and stun are real choices. Tanks
  guard and soak, support heals and buffs the volley, damage races.
  - Veil Matron (map 9): vanishes for a turn; only standing detecting towers reveal her.
  - Riftbreaker (map 12): each phase shuts off part of the tower volley, one tower type at a time.
- **Randomness** comes from the fight's own seeded generator, so fights are repeatable and testable.
- **Losing** restarts the boss fight only, with the same carry-over; the tower defense result is kept. Abandon stays.
  The boss Defeat card offers Fight again and Hub (owner, 2026-12-16).
- **Continue** from the Main Menu resumes into the boss fight, also when the save was made between the last wave and
  the fight.
- **Rewards:** crowns, a large chunk of champion experience and the map's stars.
- **Saving:** the fight saves mid-fight the same way as a battle (`systems/battle_save.lua`): boss health and phase,
  cooldowns, effects and whose turn it is. Resume puts the player back on the same turn.
- **Tests:** deterministic fights. A mid-level champion with average carry-over wins in a reasonable number of turns; a
  level 1 champion with a strong defense can win; a high-level champion with a weak defense can win; a save in the
  middle of a fight resumes exactly.
- **Art:** one battle image per boss; the champion portraits; a painted scene behind the fight (`scene` in
  `data/bosses.lua`; owner, 2026-12-23: "an actual background"). All three bosses have
  one: the Bone Colossus in the Citadel courtyard at sunset, the burst catacomb gate behind it; Warlord Grimtusk in a
  burial court under the moon; the Elder Dragon on a stone terrace where night meets dawn. A boss without one keeps the
  darkened map plate. A scene takes a 20% dark tint, damage numbers a dark rim **(mine)**.

### Fight scale

**Decided (owner, 2026-12-16).** Numbers are first drafts; the deterministic tests above tune them.

- **Turn scale:** one turn is about 10 seconds of battle (the cooldown rule). Attack deals 3x the champion's strike
  damage per second (Galahad 90, Zephyr 108, Lyra 37 at level 1); abilities deal the damage `data/heroes.lua` lists
  (Judgment 320). Champion levels scale both as in battle (`systems/hero_level.lua`).
- **Lives to shield:** each life left gives the champion 10 shield.
- **Volley:** each standing tower adds 10% of its battle damage per second, times its rank, every turn.
- **Detectors:** a sapped or scorched detecting tower still counts as standing and still reveals, as in battle.

| | Map 3 bosses | Veil Matron (map 9) |
|---|---|---|
| Target length (mid-level champion, average carry-over) | about 12 turns | about 16 turns |
| Health | about 3,000 | about 5,000 |
| Normal hit | about 15% of a mid-level champion's health | about 18% |
| Big move | 2.5x a normal hit | 2.5x a normal hit |

### Bone Colossus (Radiant map 3, the Restless Dead; the pilot)

**Decided (owner, 2026-12-16).**

| Phase | Health | Moves |
|---|---|---|
| 1 | 100 to 60% | **Bone Slam**: one hit. **Raise Dead**: 2 Zombie adds join. **Grave Quake**: the big move, shown a turn ahead, 2.5x unless the champion Guards |
| 2 | 60 to 25% | Sheds bone plating: takes 25% more damage, attacks twice every third turn |
| 3 | under 25% | **Reassemble**: heals 10% of his health each turn while any Zombie add lives. Grave Quake every 3 turns |

Lesson: kill the adds, Guard the Quake.

**Built (2026-12-17).** Rules in `systems/boss_fight.lua`, numbers in `data/bosses.lua`, screen in
`states/boss_fight.lua`, checks in `tests/boss.lua` and the flow suite. Celestial Citadel now has 13 waves: the fight
takes the place of the 14th.

- **Owner calls (2026-12-17):** Repair Kit gives 50 shield (5 lives x 10). Freeze Potion makes the boss lose its next
  turn, under the stun rule. Extra turns come from a strike-speed meter: each round it fills by 0.2 x (strikes per
  second - 0.75) and a full meter is an extra turn (Zephyr about every 4th round, Galahad about every 10th); a slowed
  boss fills it faster. A boss win pays 100 crowns and 150 champion experience on top of the map's victory payout;
  the stars come from the tower defense result.
- **Rules approved by the owner (2026-12-17):**
  - Normal hit: 12% of the fighting champion's health at level 5, per champion (at 15%, Lady Celestia with an average
    carry-over won 0 of 20 test fights). The big move is 2.5x that.
  - Stun and freeze: the boss and its adds skip their next turn; after a skip the boss shrugs off stuns for 2 turns.
  - A warned Grave Quake comes on the boss's next turn whatever its cycle or phase; a stun only puts it off.
  - Phase 2 keeps Raise Dead (cap 4 Zombies); phase 3 raises none, so Reassemble feeds on the Zombies left standing.
  - Zombie adds: 50 health, each hits for 2% of the champion's level 5 health.
  - Mend heals 8% of the champion's health per life it would restore in battle.
  - Rally and empower: times the champion's hits and the volley, this round and the next.
  - Faction volley: Radiant, the champion's hits deal 15% more while any tower stands; Shadow, the volley also fills
    the speed meter by 0.1 a round (the "slows the boss" flavor); Twilight, the volley also hits each add for a quarter
    of its damage.
  - Damage rolls 90% to 110%.
  - Supplies used in the fight are spent as they are used, also when the fight is lost or abandoned.
- **Tuning results** (20 seeds each, a plain policy player, `tests/boss.lua`): average carry-over is 15 lives and 20
  towers at 18 damage per second, rank 1.5; strong is 20 lives and 35 towers at 20, rank 2.5; weak is 4 lives and 6
  towers at 15, rank 1.

  | Champion | Level 5, average | Level 1, strong | Level 10, weak |
  |---|---|---|---|
  | Sir Galahad | 20 wins, 10.9 rounds | 20 wins, 7.8 rounds | 20 wins, 11.7 rounds |
  | Lady Celestia | 18 wins, 13.6 rounds | 20 wins, 8.0 rounds | 20 wins, 15.1 rounds |

### Bone Colossus dialog (approved as written and built, owner, 2026-12-18)

In `data/story.lua` (`Story.bosses`), shown by `states/boss_fight.lua`. Each moment is a short narration line, then one line from the lead,
written per role like the rest of the champion text (Galahad the tank, Seraphiel damage, Celestia support). Mid-fight
lines also teach the fight's lesson: kill the adds, Guard the Quake. No em dashes, as everywhere.

| Moment | Narration | Galahad (tank) | Seraphiel (damage) | Celestia (support) | Cassia (damage) |
|---|---|---|---|---|---|
| Fight starts | The Colossus climbs out of the catacombs on a thousand borrowed bones. The bells stop. | Those are Citadel bones. I will give them back to the ground. | Something wears our dead like armor. Strip it. | Each of these was someone's. Forgive us for what we must do. | I could shoot from the far wall. For this one, I stand here. |
| First Raise Dead | It calls, and the catacombs answer. | More of ours. Put them down quickly. | Clear the risen, then the giant. | Rest. All of you, rest. | More of them, low and left. Drop those first. |
| First Grave Quake warning | The Colossus lifts both fists. The floor groans. | Brace! Shields up! | It is winding up. Guard! | Hold together. Guard yourselves! | Fists up! Guard, now! |
| Phase 2 (sheds its plating) | Its bone plating cracks and falls away. It is weaker now, and angrier. | It is open. Press it! | There is the gap. Lances in! | It is breaking. Do not let it break you first. | I can see daylight through it. Aim there. |
| Phase 3 (reassembles) | The fallen bones crawl back toward it. | It is pulling itself together. Kill the dead first! | It feeds on the risen. Cut them off! | It mends itself with them. Free them first. | It is pulling the bones back in. Shoot the risen first! |
| Victory | The Colossus comes apart. The bones lie still, and the bells ring once more. | Back to the ground. Rest well. | Fall, and stay fallen. | Sleep now. I will carry your names. | There is the sky again. Sleep under it. |
| Defeat | The Colossus stands over the broken line. | (none: the Defeat scroll already carries his line) | (none) | (none) | (none) |

The partner speaks once, right after the lead at the start:

| Partner | Line |
|---|---|
| Galahad | I have the front. Go. |
| Seraphiel | From above, then. Keep its eyes on you. |
| Celestia | I will keep you standing. Do not look at their faces. |
| Cassia | I have the long shot. Keep it busy. |

How it shows **(mine)**: in the console window's message box, a narration line in plain text and a champion line as
"Name: line", one beat each (a key or 2.5 seconds moves on), with Skip. Mid-fight lines play once per fight, when the
moment first happens.

Cassia's seven lines: approved as written (owner, 2026-12-24).

Answered (owner, 2026-12-18): the Colossus is silent; the dialog shows on the first attempt at the boss only (a
Continue of that attempt goes on with it, kept in the fight's save); a defeat gets the narration only. Keys: Enter,
Space or a click moves to the next line, Escape skips the rest; during the plain beats of a round a key jumps to the
next dialog line **(mine)**.

### Warlord Grimtusk dialog (approved as written and built, owner, 2026-12-25)

Shown as the Colossus's is: first attempt only, narration, then Grimtusk where he speaks, then the lead. His two lines
are the lore bible's. The lines teach the fight: one strong blow breaks the Shield Wall, Guard the Cleave, clear the
Shaman first. None says who was right about the covenant (on hold). He has no third phase.

| Moment | Narration | Grimtusk | Malachi (damage) | Morgana (damage) | Vesper (bard) | Ossian (tank) |
|---|---|---|---|---|---|---|
| Fight starts | Grimtusk walks out of the iron smoke, the covenant's mark cut through on his chest. | Forty years we bled for your bargains. Now you bleed. | Forty years, counted. Come and settle it. | I wrote the words that held you. I came to hear yours. | There is a song for every oath. Yours ends tonight. | My dead have no quarrel with you. Turn back, old soldier. |
| First War Cry | Grimtusk fills his chest and roars. The whole Warband goes quiet to hear it. | (none) | He means to collect. Guard! | That cry has a blow behind it. Guard! | I know that verse. Guard, all of you! | The axe is coming down. Guard! |
| Phase 2 (berserk, no shield) | Grimtusk throws down his shield. The light in his war paint burns brighter. | (none) | No wall now. Spend everything. | He has cast off the shield too. Nothing holds him now. | He is faster now. Stay on the beat. | He has stopped guarding himself. Do not do the same. |
| The Shaman joins | An Orc Shaman answers him and takes up the Warband's war song. | (none) | The shaman mends him. Cut that debt short. | That song closes his wounds. Silence the shaman first. | A rival singer. End the song, then the warlord. | The healer first. Then him. |
| Victory | The axe falls first. Grimtusk goes down after it, slowly, like a gate. | No master... at the end. Good. | The account is closed. | No master. I heard you. | I will sing his name with the others. | Rest, soldier. No one will wake you. |
| Defeat | Grimtusk stands over the broken line, and the Warband beats its shields. | (none) | (none) | (none) | (none) | (none) |

The partner speaks once, right after the lead at the start:

| Partner | Line |
|---|---|
| Malachi | Break that shield. I will collect the rest. |
| Morgana | One strong blow opens him. I will wait for it. |
| Vesper | I will keep the time. Strike on it. |
| Ossian | I stand in front. My friends stand with me. |

### Elder Dragon dialog (approved as written and built, owner, 2026-12-24)

Shown as the Colossus's is: first attempt only, a narration line, then the lead's. The dragon has no words of its own.
The lines teach the fight: abilities while it flies, Guard the Firestorm, clear the Wisps. They settle nothing about
Rowan's story or Zephyr's secret.

| Moment | Narration | Zephyr (tank) | Lyra (support) | Rowan (damage) | Torren (damage) |
|---|---|---|---|---|---|
| Fight starts | The oldest guardian of the Veilwood comes down on the Nexus. Where its song should be, there is nothing. | You came a long way down. Look at me, not at them. | You sang with us once. Listen. Please. | I hoped these tracks led somewhere else. | I swore to guard your wood. I will guard it from you. |
| Phase 2 (takes to the air) | The dragon beats its wings and leaves the ground. Few blades will reach it there. | Up there, is it? Then spend what you saved. | A blade falls short up there. Hold nothing back. | On the wing. Strikes will only sting it. Use the rest. | Out of my reach. Then I use more than the blade. |
| First Draws Breath | The dragon draws a breath, and the forest stops making any sound. | Fire next. Guard, all of you! | The sound is gone. Guard yourselves! | Breathing in. Guard, and keep low! | I know that breath. Guard! |
| Phase 3 (lands, enraged) | The dragon crashes back to the stone. It will not fly again, and it knows it. | It is down, and it is angry. Good. So am I. | It is hurt and furious. Stay in time with me. | It is grounded. It will not run now, and neither will we. | Down where I can reach it. Finish this. |
| First Wisp Swarm | Wisps pour out of the dusk and circle their guardian. | Sparks everywhere. Swat them, then the dragon. | The wisps still follow it. Quiet them first. | Wisps. Clear them before they gather. | Lights in its shadow. Cut them down first. |
| Victory | The roar breaks into one clear note, as if remembering a song. Then the dragon lies still. | Still standing. I wish it was. | One note. It remembered. | Easy now. The trail is over. | The wood will remember you better than this. |
| Defeat | The dragon stands over the broken line, and the wood makes no sound. | (none) | (none) | (none) | (none) |

The partner speaks once, right after the lead at the start:

| Partner | Line |
|---|---|
| Zephyr | It will chase me. Let it. |
| Lyra | I will hold the tune. You hold the line. |
| Rowan | I will mark it. Keep its eyes on you. |
| Torren | I go in close. Do not wait for me. |

### Bone Colossus poses (approved and built, owner, 2026-12-18)

New art, GPT Image 2.6 high 1k, made from the boss image as reference: 13 images, 16.25 credits (8 poses at 10,
then 4 without plating at 5, then the summoning without plating at 1.25). 12 are in the game in `sprites/bosses/bone_colossus/`, all cut from one shared canvas so
they draw at one scale (481x600). The plated collapse was not used: the boss falls in phase 3, with no plating.
`data/bosses.lua` lists them as `poses`, one set per phase, a later phase using the last set.

| Pose | Phase 1 | Phase 2 and 3 | Shows when |
|---|---|---|---|
| rest | idle | plating shed | between moves |
| warn | fists raised | fists raised, no plating | the warning beat, then held until the Grave Quake lands |
| slam | punch | punch, no plating | Bone Slam, the double slam and the Grave Quake |
| raise | summoning | summoning, no plating | Raise Dead |
| hurt | recoil | recoil, no plating | 0.3 seconds when the boss is struck |
| mend | reassembling | reassembling | Reassemble (its own beat) and the phase 3 entrance |
| down | collapse, no plating | collapse, no plating | the boss at 0 health |

Poses crossfade over 0.15 seconds **(mine)**; with reduced motion they swap at once. The fight engine marks every
event of the boss's turn with the move's kind (`bossMove`) and Reassemble with `mend`; it changes no numbers.

### Grimtusk and Elder Dragon poses (approved and built, owner, 2026-12-18)

Full option approved (43.13 credits at most): 23 images at 1.25 credits, 28.75 spent, no retry. Each phase's
first pose came from the boss image; the rest of a later phase from that phase's first pose. One shared canvas per
boss: Grimtusk 486x600 in `sprites/bosses/grimtusk/`, the Elder Dragon 720x487 in `sprites/bosses/elder_dragon/`.

| Boss | Phase set | Poses |
|---|---|---|
| Grimtusk | 1, Shield Wall | rest (shield up), warn (War Cry), slam (Axe Blow, also Cleave), hurt |
| Grimtusk | 2, Berserk, no shield | rest, warn, slam, raise (Call the Shaman), hurt, down (on his knees) |
| Elder Dragon | 1, ground | rest, slam (Claw and Tail Sweep), hurt |
| Elder Dragon | 2, airborne | rest, warn (Draws Breath), slam (diving Claw), big (Firestorm), hurt |
| Elder Dragon | 3, landed, enraged | rest, slam (Claw), raise (Wisp Swarm), hurt, down (collapsed) |

- A pose set may have `big`, for the big move; without it the big move shows `slam` (the Bone Colossus and Grimtusk).
- A boss with no pose for a moment shows its phase's rest (no mend pose on Grimtusk or the Dragon).
- Firestorm's flame ran off the painting's edge; its last 80 px fade out so it does not end in a hard line
  **(mine)**.
- A test checks every boss with poses: one canvas, a rest and a down pose in every set, and a pose for every move
  each phase can pick.

### Warlord Grimtusk (Shadow map 3, the Iron Warband)

**Decided (owner, 2026-12-16).**

| Phase | Health | Moves |
|---|---|---|
| 1 | 100 to 50% | **Shield Wall**: takes half damage until a stun or a single hit of 150 or more breaks it (down 2 turns). **War Cry**: shown a turn ahead, his next hit deals double |
| 2 | under 50% | **Berserk**: drops the shield, hits harder. Calls an Orc Shaman add that heals him each turn |

Lesson: break the shield with stun or burst, then kill the healer first.

**Built (2026-12-17).** Same engine as the Bone Colossus; numbers in `data/bosses.lua`. Choices made here,
flagged for the owner:

- Health 2600 (not about 3000: at 3000 Malachi lost too often on a weak battle at level 10). Normal hit 12% of the
  champion's level 5 health.
- Phase 1 cycle: Axe Blow, Axe Blow, War Cry. War Cry deals no hit that turn; the next turn is **Cleave**, 2x a
  hit (Guard halves it).
- The Shield Wall halves damage before other multipliers. A single hit of 150 or more (after the 90 to 110% roll)
  breaks it and lands in full. Any stun breaks it, also one he shrugs off. A burn tick counts as its own hit.
  It comes back after 2 boss turns.
- Phase 2 (under 50%): no wall, hits 1.3x, cycle Call the Shaman, Axe Blow, Axe Blow, War Cry. The call also
  strikes with Axe Blow. One Orc Shaman at a time: 80 health, hits for 2% of the champion's health, mends him 3%
  of his max health each boss turn. Chip: BERSERK.

### Elder Dragon (Twilight map 3, the Feral Wilds)

**Decided (owner, 2026-12-16).**

| Phase | Health | Moves |
|---|---|---|
| 1 | 100 to 65% | Grounded: **Claw** and **Tail Sweep** |
| 2 | 65 to 30% | **Airborne**: the champion's Attack deals half; abilities and the tower volley hit fully. **Firestorm**: shown a turn ahead ("draws breath"), a big hit plus burn on the champion |
| 3 | under 30% | Lands, enraged. Wisp adds swarm in every 2 turns |

Lesson: save abilities for the air phase, Guard the Firestorm, clear the Wisps.

**Built (2026-12-17).** Choices made here, flagged for the owner:

- Health 3000, normal hit 12%. Phase 1 cycle: Claw, Claw, Tail Sweep (1.4x a hit).
- Phase 2 (65 to 30%), chip AIRBORNE: cycle Claw, Draws Breath. Draws Breath deals no hit; the next turn is
  **Firestorm**, 2.5x a hit, then the champion burns for 25% of a hit at the start of each of the next 2 rounds.
- Phase 3 (under 30%), chip ENRAGED: hits 1.25x; cycle Wisp Swarm, Claw, so the swarm comes every 2 turns. A swarm
  brings 3 Wisps (at most 6 alive) and the dragon also claws. Wisps: 30 health, hit for 1.2% each. No Firestorm in
  phase 3.

**Support champions (owner, 2026-12-17: "Same boss for everyone").** One health per boss. Morgana and Lyra are
expected to need a strong battle behind them or a higher level; the tests only require the damage champions to
win on an average battle.

| Boss | Champion | Level 5, average | Level 1, strong | Level 10, weak | Level 10, strong |
|---|---|---|---|---|---|
| Warlord Grimtusk | Malachi | 20 wins, 9.7 rounds | 20 wins, 3.7 | 19 wins, 16.6 | |
| Warlord Grimtusk | Morgana | 0 wins | 20 wins, 13.0 | | 20 wins, 12.0 |
| Elder Dragon | Zephyr | 20 wins, 10.3 rounds | 20 wins, 4.2 | 20 wins, 15.0 | |
| Elder Dragon | Lyra | 0 wins | 18 wins, 9.9 | | 20 wins, 9.0 |

These solo tables are history: the fight is a party now.

**Arrival-party balance (owner, 2026-12-18).** The targets stay (6 to 8 rounds for each faction, the factions close,
no default party beats twice the boss's health), measured at the levels a party arrives with instead of level 1:
Bone Colossus and Grimtusk L4 lead, L2 partner; Elder Dragon L6/L2 (Radiant now L5/L2, see the recheck below). Points placed by Auto, tower specials on (the 20
towers carry their armory type), each of the 4 cheapest towers taken in turn as the party's tower, 100 seeds a pick.
Rounds average the 4 picks; "2x" is the best pick's wins in 100 at twice the health; power is the health the best
pick beats in half its fights.

Changes, all owner-approved:
- Bone Wall rescored for Auto and the bot (`BossFight:wardWorth`, `BossFight:addStunWorth`): the ward counts the
  boss's hit split across the living members, the stun counts the boss's hit (unless it is already skipping or
  immune) plus each standing add's hit.
- Malachi's Dark Ritual 3x to 2x damage.
- Morgana's Dark Binding 30 to 60 damage (the Vesper drafts all missed; Shadow did not fit on health alone).
- Boss health: Bone Colossus 1650 to 2063 (x1.25), Grimtusk 950 to 1064 (x1.12), Elder Dragon 1225 to 1531 (x1.25).
- Zephyr's Dusk Shift stays at 50%: the 25% draft only shortened his rounds (Zephyr + Lyra 7.6 rounds without it at
  x1.25) and cost Twilight 1 to 3 lives on its three hardest maps.

| Faction | Lead + partner | Rounds | Wins | 2x (best pick) | Power |
|---|---|---|---|---|---|
| Radiant | Galahad + Celestia | 7.2 | 93.5% | 44 (Holy Guardian) | 188% |
| Radiant | Celestia + Galahad | 8.4 | 95.0% | 41 (Holy Guardian) | 184% |
| Radiant | Seraphiel + Galahad | 6.9 | 97.0% | 43 (Holy Guardian) | 182% |
| Shadow | Malachi + Ossian | 7.7 | 99.0% | 43 (Magic Tower) | 186% |
| Shadow | Morgana + Ossian | 8.0 | 95.3% | 42 (Magic Tower) | 190% |
| Shadow | Vesper + Ossian | 8.5 | 96.5% | 31 (Magic Tower) | 158% |
| Shadow | Ossian + Vesper | 7.5 | 96.3% | 47 (Magic Tower) | 197% |
| Twilight | Zephyr + Lyra | 7.6 | 85.5% | 45 (Crossbow) | 199% |
| Twilight | Lyra + Zephyr | 6.7 | 100% | 46 (Crossbow) | 193% |
| Twilight | Rowan + Zephyr | 8.2 | 97.5% | 14 (Crossbow) | 160% |

Faction averages: Radiant 7.5 rounds, Shadow 7.9, Twilight 7.5. Floor (a player who skips kills arrives at L4/L2
for every boss): the Twilight parties at L4/L2 still win, Zephyr + Lyra 80.5%, Lyra + Zephyr 100%, Rowan + Zephyr
99.5%. The Crossbow's Rapid Bolts stay flagged: likely the matchup with the Elder Dragon (Armor 0.1, Ward 0.4),
recheck with later bosses (owner).

Vesper's attack damage (owner asked, 2026-12-19): the fight reads it (`BossFight:attackDamage`), but her basic
attack never wins the choice. Counted over 400 Shadow fights at x1.12: as lead (the bot) she attacks the boss 0
times and an add 0.2 times a fight (Wake Song 3.9, Lament 1.7, Last Rites 0.6, Volley 1.8, guard 1.1); as partner
(Auto) she never attacks (Lament 4.0, Wake Song 3.3, Last Rites 1.0). Raising her attack from 10 to 15 (42 to 63 a
hit) changed no choice, so it moved nothing.

**Bone Colossus recheck at level 5 (owner, 2026-12-23: "leave the health and switch the test to level 5").** The balance
bot brings Radiant to the Bone Colossus at L5/L2 on all 5 seeds. Same method, health unchanged at 2063:

| Lead + partner | Rounds, L4 / L5 | Wins, L4 / L5 | 2x (Holy Guardian), L4 / L5 | Power, L4 / L5 |
|---|---|---|---|---|
| Galahad + Celestia | 7.2 / 7.1 | 93.5% / 95.8% | 44 / 43 | 188% / 192% |
| Celestia + Galahad | 8.4 / 8.3 | 95.0% / 95.8% | 41 / 45 | 184% / 186% |
| Seraphiel + Galahad | 6.9 / 6.7 | 97.0% / 96.3% | 43 / 49 | 181% / 198% |

Radiant averages 7.4 rounds at L5 (7.5 at L4), inside 6 to 8. Seraphiel with the Holy Guardian sits one win under the
2x limit (43% on 300 other seeds), so a small buff to either can trip that check. The test plays Radiant at L5/L2 and
keeps L4/L2 as its floor.

`tests/boss.lua` checks this at fixed health, no bisection (the power search stays in the measurement scripts):
the faction targets at x1.00, every pick under half its fights at x2.00, each party at least 65% wins and 5 to 10
rounds, and the floor at 65% wins. Accepted (owner, 2026-12-19): 6 to 8 rounds is the target for the faction
average; 5 to 10 rounds and 65% wins are each party's tripwire, not its target; the floor bar is 65% wins.

**The balance bot (2026-12-23, owner: "Make it upgrade and build a faction mix").** `tests/build_bot.lua` spends the gold and
crowns, `tests/foes.lua` plays. Rules marked (mine) are first choices:

- **Buys by lives saved per gold:** for each wave still to come, the damage the towers can deal while it passes against
  its health, with Armor, Ward, slow, blessing, splash, chains and blight counted. A covered wave is worth little.
- **Mix (mine):** no tower type takes more than half of a battle's gold, after the first 500.
- **Workshop (mine):** between maps, crowns go to the rank of the tower type with the most gold in the last battle per
  crown of the price. It never buys relics or supplies.
- **Boss wins now pay** the map's victory and the boss's XP and crowns, as in the game. Before, the bot skipped them, so
  maps 4 to 6 were measured with a weaker champion.
- **Each faction is its own new campaign** (crowns, deeds), so one faction alone plays the same as the full run.
- `BOT_MIX=1` lifts the mix rule, `BOT_NO_RANKS=1` skips the Workshop. With `BOT_LEVEL` the map starts with no crowns.

All 18 battlefields and all 3 boss fights won on seeds 1 to 5. Lives left where any were lost (first bot: seed 1):

| Map | First bot | Mixed, seeds 1 to 5 | No mix rule, seeds 1 to 5 |
|---|---|---|---|
| Thornveil Hollow | 18 | 5, 10, 13, 9, 5 | 18, 14, 15, 14, 12 |
| The Silent Pass | 13 | 14, 11, 13, 14, 14 | 16, 16, 13, 20, 16 |
| Rimeglass Mere | 20 | 20, 14, 20, 20, 20 | 20 on all |
| Blackwater Crossing | 19 | 20, 17, 18, 20, 19 | 20 on all |
| Nexus of Balance | 11 | 20 on all | 20 on all |
| The Sunken Graves | 19 | 20 on all | 20 on all |

Without the mix rule nearly all gold still goes to the cheapest tower (Archer, Magic Tower, Crossbow): it is the best
value on most maps.

**The bot's real carry, a tripwire only (owner, 2026-12-19).** The bosses stay tuned to the assumed carry above. The
bot's carry at the boss maps (2026-12-23, seed 1), 20 lives each: Celestial Citadel 23 towers (12 Archers, 6 Light
Bringers, 4 Cannons, 1 Holy Guardian), Necropolis 24 (12 Magic Towers, 9 Soul Harvesters, 3 Frost), Nexus of Balance 23
(13 Crossbows, 7 Balance Keepers, 2 Bombards, 1 Harmony Weaver); ranks I and II. `tests/boss.lua` replays the 10 default
parties on it (a fixed snapshot, each carried tower type taking a turn as the party's tower): each party 5 to 10 rounds
and 65% wins, no twice-the-health check.

| Party | Rounds | Wins | Party | Rounds | Wins |
|---|---|---|---|---|---|
| Galahad + Celestia | 6.3 | 99% | Ossian + Vesper | 5.4 | 100% |
| Celestia + Galahad | 7.2 | 97% | Zephyr + Lyra | 5.9 | 100% |
| Seraphiel + Galahad | 6.0 | 99% | Lyra + Zephyr | 5.5 | 100% |
| Malachi + Ossian | 5.4 | 100% | Rowan + Zephyr | 6.1 | 100% |
| Morgana + Ossian | 6.1 | 96% | | | |
| Vesper + Ossian | 5.9 | 99% | | | |

Replayed at the arrival levels (Radiant L5/L2, Shadow L4/L2, Twilight L6/L2). The bot arrives at L5/L2 for Radiant (all
5 seeds), L4/L2 for Shadow, and L6 with a level 2 or 3 partner for Twilight.

**Party balance, history (2026-12-17, the owner's targets: level 1, zero points, 6 to 8 rounds, the factions close,
no default party beats more than twice the boss's health).** Each champion leads its default partner and one tower (the first in
the party, the other 19 fill the gauge), an average battle behind them (15 lives, 20 towers of 18 dps at rank 1.5,
the real armory). Power is the boss health the party beats in half of 100 fights; rounds are the average of the wins
at the boss's own health. Raised Twilight through the Elder Dragon's numbers (owner), not Zephyr's.

| Boss | Health | Normal hit | Add hit | Was |
|---|---|---|---|---|
| Bone Colossus | 1650 | 18% | Zombie 3% | 3000, 12%, 2% |
| Warlord Grimtusk | 950 | 33% | Orc Shaman 5.5% | 2600, 12%, 2% |
| Elder Dragon | 1225 | 15% | Wisp 1.5% | 3000, 12%, 1.2% |

| Faction | Lead + partner | Power | Rounds |
|---|---|---|---|
| Radiant | Galahad + Celestia | 163% | 5.7 |
| Radiant | Celestia + Galahad | 169% | 7.4 |
| Radiant | Seraphiel + Galahad | 169% | 6.1 |
| Shadow | Malachi + Ossian | 188% | 6.7 |
| Shadow | Morgana + Ossian | 148% | 9.1 |
| Shadow | Vesper + Ossian | 165% | 8.2 |
| Shadow | Ossian + Vesper | 177% | 7.5 |
| Twilight | Zephyr + Lyra | 181% | 6.8 |
| Twilight | Lyra + Zephyr | 175% | 6.8 |
| Twilight | Rowan + Zephyr | 139% | 8.7 |

Faction averages: Radiant 167% over 6.4 rounds, Shadow 170% over 7.9, Twilight 165% over 7.4. With the stat
weights (Armor and Ward on a curve) Zephyr + Lyra beat twice the health in 11 of 20, so the Dragon went from 1200 to
1225 health; Twilight rows are measured there.

### Veil Matron (map 9, the Unbound, Frostmarch)

**Decided (owner, 2026-12-16).**

| Phase | Health | Moves |
|---|---|---|
| 1 | 100 to 60% | **Veil Lash**: one hit. **Shroud**: vanishes for a turn and cannot be targeted unless a detecting tower is still standing; the next turn **Frost Embrace** hits big unless Guarded |
| 2 | 60 to 30% | Calls 2 Wraith adds, also hidden: only the champion's area effects or a detector reach them |
| 3 | under 30% | Shrouds every other turn. **Chill**: slows the champion (no extra turns) |

Lesson: keep a Light Bringer, Soul Harvester or Balance Keeper alive through the last wave, or she cannot be found.

**Built (owner, 2026-12-24: "build the Veil Matron fight as drafted").** Data in `data/bosses.lua`, hiding in
`systems/boss_fight.lua` (`detector`, `seen`), tests in `tests/matron.lua`. The numbers replace the 2026-12-16 fight
scale above, which predates parties.

| | Value |
|---|---|
| Health, Speed, Armor, Ward | 3,800, 1.2, 40%, 0 (all of Shadow's armory is magic) |
| Normal hit | 22% of a mid-level champion's health; every hit 1.75x in phase 3 |
| Frost Embrace | 2.5x a hit, magic, one member, so a Tank on Guard covers |
| Wraith | 100 health, hits for 3%, at most 2 standing |
| Reward | 200 crowns, 300 experience |

- **Picks:** phase 1 Lash twice as often as Shroud; phase 2 Lash, Call and Shroud alike; phase 3 always Chill, then
  Frost Embrace. With both Wraiths standing, Call strikes with Veil Lash instead.
- **Hidden** lasts the whole round after Shroud or Chill. With no detecting tower standing, no attack, ability, special,
  Freeze Potion or Volley reaches her, and nothing new sticks to her; what already burns on her burns on. Area effects
  still reach the Wraiths.
- **Chill:** a normal magic hit, she vanishes, and the party is 40% slower through the next round.
- **Lines (approved as written):** she speaks at the start and at her defeat, the first Shroud has a narration line, and
  Lyra as the lead answers her at the end. Once per faction, since every faction fights her **(mine)**.
- **Screen (mine):** hidden, she fades to half when a tower finds her and to a trace when none does, and is solid while
  she strikes; a notice under the warning names the tower that finds her. Her fight has the world boss track; Shroud
  and Chill play the fade sound, Frost Embrace the ice sound.
- **Measured** at L10 with a L5 or L6 partner, 15 lives, 32 towers of 25 damage a second at rank II **(mine)**:

  | | Radiant | Shadow | Twilight |
  |---|---|---|---|
  | Average battle | 94%, 8.6 rounds | 95%, 11.3 | 89%, 9.8 |
  | No detecting tower | 88%, 10.5 | 89%, 12.8 | 54%, 11.7 |

  Rowan with Zephyr is the weakest pair: 79%, and 35% without a detecting tower. The balance bot wins 9 of 9 campaigns
  in 4 to 8 rounds.

### Riftbreaker (map 12, the Unbound, Emberwaste)

**Built (owner, 2026-12-24: "build the Riftbreaker fight as drafted").** Data in `data/bosses.lua` (`swallow`, `devour`,
`heat`, `open`), rules in `systems/boss_fight.lua` (`devour`, `silenced`, `phaseHit`), tests in `tests/riftbreaker.lua`.
That each phase shuts off part of the Volley was decided on 2026-12-16; the rest was drafted, measured and approved
together.

| | Value |
|---|---|
| Health, Speed, Armor, Ward | 4,300, 0.7 (the slowest boss), 40%, 0 (all of Shadow's armory is magic) |
| Normal hit | 19% of a mid-level champion's health |
| Wardbreak | 1.6x a hit, physical, the whole party; Guard halves it |
| Open chest | 8% of its health (344) frees the ward, and Wardbreak then does half damage |
| Reward | 250 crowns, 400 experience |

| Phase | Health | Moves |
|---|---|---|
| 1 | 100 to 60% | **Ram** twice as often as **Flare** |
| 2 | 60 to 30% | Ram, **Twin Rams** (two hits) and Flare alike |
| 3 | under 30% | The same, Flare twice as often. Hits 1.1x; from its fourth round here they grow by half a hit each round |

- **Swallowing a ward:** as it appears and at each new phase it silences the tower type outside the party that adds most
  to the Volley after Armor and Ward, for at most half of the whole Volley. It holds one type at a time and never takes
  the same one twice in a row. The tower in the party is not affected.
- **Flare** deals no damage, warns of Wardbreak and opens its chest until the blow lands; a stun puts both off. With no
  ward inside, the chest stays shut. After a ward is freed the Volley is whole until the next phase.
- An army of one type loses half its Volley, and keeps losing it if the ward is not freed, since there is no other type
  to take.
- **Lines (approved as written):** the swallowed ward and the first Flare have a narration line, and Galahad as the lead
  answers it at the start. It has no voice. The lines play once per faction; which tower falls silent, and by how much
  the Volley is weaker, shows every time.
- **Screen (mine):** it eats the ward in a pose of its own, and turns white-hot after the last one. Its window names the
  swallowed tower and the Volley's loss, and the heat as a multiplier; a notice under the warning says how much damage
  frees the ward. World boss track; Wardbreak uses the boss slam sound.
- **Measured** at L10 with a L6 or L7 partner, 15 lives, 50 towers of 25 damage a second at rank II **(mine)**:

  | | Radiant | Shadow | Twilight |
  |---|---|---|---|
  | Average battle | 96%, 9.3 rounds | 94%, 11.5 | 93%, 10.6 |

  Rowan with Zephyr is the weakest pair: 82%, and 70% at the lowest arrival (L9 with L5). Zephyr with Lyra beats twice
  its health in 51 of 100, just over the usual half; accepted with the draft. The Crossbow is not an outlier here.
  The balance bot wins 3 of 3 campaigns, in 7, 10 and 7 rounds.

### Hollow King (map 15, the last king of Eldreth, Mirefen)

**Built (owner, 2026-12-24: "build the Hollow King fight as drafted").** Data in `data/bosses.lua` (`muster`, `alone`,
`first`, `drain`, `echo`, `empties`), rules in `systems/boss_fight.lua` (`raise`, `drain`, `echo`), tests in
`tests/hollow_king.lua`. The moves, the four phases and every line come from the lore bible; the numbers, his servants
and what each ability comes back as were drafted, measured and approved together.

| | Value |
|---|---|
| Health, Speed, Armor, Ward | 4,600, 1.0, 40%, 0 (all of Shadow's armory is magic) |
| Normal hit | 17% of a mid-level champion's health, magic |
| The Emptying | 2.3x a hit, magic, the whole party; Guard halves it |
| Zombie, Orc Shaman, Wisp | 110, 160, 60 health; hit for 4%, 5%, 2%; a Shaman heals him 2% a turn |
| Reward | 300 crowns, 500 experience |

| Phase | Health | Moves |
|---|---|---|
| 1 The Dead | 100 to 80% | **Hollow Touch** twice as often as **Call the Dead** (2 Zombies, at most 3) or **Opens His Hands** |
| 2 The Warband | 80 to 60% | The same with **Call the Warband** (1 Orc Shaman, at most 2) |
| 3 The Wild | 60 to 40% | The same with **Call the Wild** (3 Wisps, at most 6) |
| 4 The Hollow | under 40% | **Echo** three times as often as Opens His Hands. Hits 1.1x |

- **Phase split:** the bible had 75, 50 and 25%. At that split 35% of fights ended without an Echo, at this one 9%.
- **His servants:** each phase opens with its call, and the last roster fades as the next one comes. In The Hollow the
  last of them fade. With no room left, a call is a Hollow Touch instead.
- **Hollow Touch** drains the member it hits: the next ability, or tower special, takes one turn more to come back.
- **Opens His Hands** deals nothing and warns of The Emptying, which also takes half the Limit gauge and every thrall.
- **Echo:** his first turn in The Hollow (after an Emptying already warned of). He copies the lead's last ability; with
  none used yet he strikes with Hollow Touch.

  | In the ability | Comes back as |
  |---|---|
  | Area or multi-target damage | 0.6x a hit on the whole party |
  | A single big hit | 1.4x a hit on one member |
  | Burn | 15% of a hit a turn on everyone, 2 turns |
  | Slow | The party 30% slower next round |
  | Stun | The whole party drained |
  | Hex or mark | The party takes 25% more, this round and the next |
  | Rally or empower | His hits deal 25% more, this round and the next |
  | Mend or heal | He heals 4% |
  | Ward | He takes 30% less, this round and the next |
  | Thralls | The party's thralls become his Zombies, at least one |

  With no blow in it, a Hollow Touch lands as well. If the lead has used no other ability since his last Echo, damage
  and healing are doubled. An Attack does not break the repeat.
- **Lines (from the bible):** he speaks at the start, as The Hollow begins and at his defeat; the first Opens His Hands
  has a narration line; Ossian as the lead answers him at the start. Once per faction.
- **Screen (mine):** in The Hollow he wears his torn robe, and his window names what he would copy and whether it is a
  repeat. Members show Drained or Exposed. His own track; his hands play the fade sound; The Emptying has its own.
- **Ending (approved, owner, 2026-12-25):** his defeat leads to the painted ending, then the Victory scroll (section 7).
- **Measured** at L10 with a L7 partner, 15 lives, 55 towers of 25 damage a second at rank II **(mine)**:

  | | Radiant | Shadow | Twilight |
  |---|---|---|---|
  | Average battle | 94%, 10.6 rounds | 88%, 11.9 | 92%, 11.1 |

  Malachi with Ossian is the weakest pair: 79%, and 74% at the lowest arrival (L10 with L5). No pair beats twice his
  health in half its fights (Ossian with Vesper is closest, 47%). The Crossbow is not an outlier here.
- **Campaign check:** the balance bot used to fight each boss once, always with the same dice. It now fights 40 times
  with what it brought and must win 65%.

### Sound (2026-12-23, round 2 2026-12-25)

- **Decided (round 1):** the owner listened to 11 tracks and 41 sounds and kept 8 tracks and 10 sounds: menu, battle,
  boss fight and defeat music; build, upgrade, victory, defeat, arrow and cannon sounds; the boss slam, the raise, and
  the Veil Matron's fade and ice.
- **Decided (round 2):** 28 more sounds and the Frostmarch, World map and Victory tracks. Coins and the wave horn keep
  their old sound.
- **Music:** each world biome has its own battle track (`Music.BIOMES`), and the World map screen has its own.
- **Boss fights:** a blow of the boss, a warning, a phase change, a blow of the party and the fall have shared sounds.
  Own sounds: Bone Slam, War Cry, the dragon's roar and Firestorm, the swallowed ward, Flare, The Emptying and the
  crown. Champions with a blade or a spear swing it; Guard, party heals, shields, the Volley and a champion's fall sound too.
- **Battle:** level up, a champion's fall, a foe at the keep, a jammed tower, frost shots, bombs, sword blows,
  heals and wards by ability, and the Void Walker's Rift path.
- **Assumed (mine):** the dragon roars when it takes to the air and when it lands enraged; a boss's own sound replaces
  its plain blow but plays along with the warning or the phase change; champions with a bow or a staff have no blow of
  their own; the boss victory fanfare waits for the result box; the crown falls 1.2 s after the king.
- **Decided:** Settings > Audio > Vintage sounds plays the original music and effects. A moment that had another sound
  before gets that one back; one that had none stays silent. Off by default **(mine)**.
- **Assumed (mine):** the volume of each new track and sound, matched by measurement and not by ear.
- **Open:** the source and license of the original audio are not recorded anywhere; settle this before any release.

### Champion figures in the fight (2026-12-24)

- The owner found the champions soft next to the bosses. The fight drew the battle map's sheets (figures 96 px tall)
  at 150 px. It now uses `sprites/heroes/fight/`: the same approved originals cut again at 300 px, only the row facing
  left, by `tools/artkit/fight_figures.py`. No repaint and no credits; the map keeps its small sheets.

### World boss art (2026-12-23)

- The Veil Matron, the Riftbreaker and the Hollow King each have a boss image, a fight background and 12 poses:
  six for the main phases, five for the last phase and one defeat. All three
  are in their fights. 57.25 credits with the world map screen background, 1 more for the ally's walk sheet, no retry.
- **Assumed (mine), from the lore bible:** the looks; the Riftbreaker's "devours a ward" pose; the last-phase looks (torn
  veils, a white-hot body with one gate piece left, a robe with light pouring out). The Hollow King's
  poses follow the shared kinds: rest, warning, hit, great move, hurt, defeat, and raise for his calls.
- **Assumed (mine):** the ally of the healer objective is a Wardkeeper, a watchman with a lantern staff and no weapon.

## 7. Story

**Decided as a direction.**

- **The Rift** opens at the top of the world. Its creatures are the **Unbound**. It turns each land's own darkness
  against it: the Restless Dead rise in the Radiant lands, the Iron Warband marches on the Shadow lands, the Feral Wilds
  turn on Twilight. The map 3 bosses are the first things the Rift corrupted in each land.
- **Map 7:** the three factions meet and do not trust each other. The world maps are them learning to hold one line.
- **Finale:** the Hollow King, behind the Rift.
- **Delivery:** a short card before each battle and one line after it. The one cutscene is the ending (below). Text lives in `data/story.lua`.
  The card shows by itself on a map's first attempt only, with a Skip button; replays and Continue skip it. On maps 7
  and later it sits between the World map and the battle (owner, 2026-12-16).
  Maps 1 to 6 have faction text; maps 7 and up have shared world text plus a line from the champion.
- **Champion text** is written per role: three versions per faction (one each for tank, damage and support), plus the
  shared world text. Keep it short.
  **Built (approved as written, owner, 2026-12-25):** all 81 lines, `Story.world.lines`. On maps 7 to 15 the line takes
  the place of the champion's usual victory line, last on the Victory scroll. Healers and bards share the support
  line; the melee and ranged champions the damage line.
- **The ending (approved and built, owner, 2026-12-25):** `states/ending.lua`, text in `Story.ending`. It plays on a
  faction's first win of map 15, after the win is saved and before the Victory scroll. Each shot is one painting with a
  slow camera move and its line underneath; Enter or a click shows the next, Escape skips the rest.

  | Shot | Painting | Line |
  |---|---|---|
  | 1 | The fight's backdrop with the king's fallen robe | The Hollow King is gone, and the Rift is quiet. Not closed: quiet. |
  | 2 | Three banners over drowned Highcrown | Three banners stand over the ruins of Highcrown, and for the first time since the Sundering, no one has asked whose ground it is. |
  | 3 | Three keepers at one fire | The keepers of light, endings and balance agree on one thing: the next watch will be kept together. |
  | 4, Radiant | The Dawn Keep, gate open | The Dawn Keep's gate stands open, for the first time in thirty years. |
  | 4, Shadow | The Necropolis with every lamp lit | The Necropolis closes its oldest account. The last king has his ending. |
  | 4, Twilight | Wisps leading travelers home | In the Veilwood, the wild is singing again. |
  | 5 | Words on black | The Rift stirs again. Begin a new chronicle, stronger than the last. |

  **(mine):** a shot stays 6 seconds, longer for a long line (17 characters a second); once per faction, also after
  Prestige; the menu track under it, the victory track opens with the scroll; Reduce motion holds the camera still.
- **On hold:** whether Shadow is the hero of its own story or a path that wrestles with what it is.
- **Approved text (owner, 2026-12-16):** from the lore bible, as written, in `data/story.lua`: faction select lines,
  maps 1 to 3 cards and after lines, the six built champions' questions and lines, victory and defeat lines, prestige
  wording, Quartermaster flavor, and bestiary entries for the 13 home foes plus Wraith and Rift Sapper. Map 4 names,
  cards and after lines approved as written (owner, 2026-12-17). Map 5 and 6 names, cards and after lines approved
  (owner, 2026-12-22): the bible's text where the painting fits it, reworked where it does not (no bridge, wood or
  lanterns are painted). The six other Unbound entries and the Mite
  approved (owner, 2026-12-23): the bible's lines for Husk, Voidplate, Shardwing and Hollow Priest; the Rift Hound and
  Brood Mother reworded, since the painted hound is black with crystals and runs the road, and the Mites come out when
  she dies; the Mite line is new. Map 7 to 15 names, cards and after lines approved
  (owner, 2026-12-23), in `Story.world.maps` until the maps are built: reworked from the bible where it named foes or
  towers the game does not show, gave away its own after line, or leaned on a backstory still on hold. Awaiting review:
  the biome boss tie-ins and Rowan's story. `tests/story.lua`
  checks ids, dashes and the placements below.
- **Fixes (owner, 2026-12-16):** Power Core's flavor says every tower hits harder; the Rift Sapper goes for a tower
  beside the road; the young dragon stays "Dragon" (no "Drake"); champion world lines are three per faction (this
  section wins over the bible's open question).
- **Placements (owner, 2026-12-16):** the story card is its own screen (`states/story_card.lua`) between Choose a
  Battlefield and the battle: map painting behind a parchment card, area, map name, the card text, Skip and March
  (both start the battle; Esc skips). It counts as seen once shown, and a prestige does not show it again. The
  Victory scroll carries the faction's line above the facts line, the map's after line below it, and the champion's
  line last (left out when it repeats the faction's, as Galahad's "The dawn holds." does); Defeat carries the
  faction's and the champion's lines. The champion's battle line is a notice when a battle starts; their question
  sits above their story on Choose Your Champion. The prestige line sits under the Prestige title and the confirm
  line is the confirm body (title kept). The Quartermaster's greeting sits under the shop title, each ware's flavor
  under its effect. The bestiary entries are on the bestiary screen (section 4). The bible's unique map 3 lines for
  Celestia, Morgana and Lyra are approved (owner, 2026-12-16): on a win on that champion's map 3 the line takes the
  map's after line's place, as the bible says; the champion's own victory line still follows.
- **Choose Your Allegiance (owner, 2026-12-17):** the cards are about the faction, not its champions. Each card: a
  painted scene (`sprites/ui/factions/`), crest and name, the approved select line (it replaces the old card blurb,
  which the Hub still shows), then Faces (the darkness its land faces), Road out (its maps 4 to 6 biome), its
  Physical and Magic towers, and the strength line (Shadow's all-magic line, else "Physical and magic: no foe
  resists them all"). The bottom line reads "Your allegiance: <faction>". Champions are picked only on Choose Your
  Champion, which starts on the faction's last chosen champion, else its first.

## 8. Towers

**Decided.** Four towers per faction armory (two basic, two faction towers with their own mechanics), with ranks II
and III unlocked in the Workshop for crowns and raised in battle for gold. Depth instead of more towers:

- **Targeting priority** per tower: First, Last, Strongest, Closest. Built.
- **Rank III fork.** Built 2026-12-25 (`Tiers.PATHS` in `data/tower_tiers.lua`). Raising a tower to rank III in battle
  picks one of two paths. Both cost the crowns and gold rank III always cost, one Workshop unlock opens both, and a path
  is final until the tower is sold. Shadow's answer to Warded foes (section 3) is the Arcane Lance.
- **Detection:** one tower per armory (built in batch C: Light Bringer, Soul Harvester, Balance Keeper).

Rank III paths (owner, 2026-12-25). A stat a path does not name stays at the tier's value:

| Tower | Path A | Path B |
|---|---|---|
| Archer | Marksmen: 90 every 1.4 s, range 230, aims at the strongest | Ranger Volley: 3 arrows of 18 every 0.8 s, each at a different foe, range 165 |
| Cannon | Siege Mortar: 90 every 2.6 s, range 230, half damage within 80 | Grapeshot: 70 every 1.5 s to all in a 60 degree cone, range 100; cuts their Armor by a fifth for 4 s |
| Holy Guardian | Sanctuary: blesses +25%; foes in the aura walk 20% slower | Bastion: blesses +25%; towers in the aura cannot be sapped or silenced |
| Light Bringer | Sunspear: the x3.5 smite hits every foe on its line, 240 long | Beacon: smite x2.5; sees hidden foes at 480; towers within 120 reach 15% further |
| Magic | Arcane Lance: 150 every 2.6 s, ignores Ward | Hex Orb: 40 every 1.0 s; foes it hits take +25% damage for 3 s, does not stack |
| Frost | Glacier: 15% chance to freeze for 1.5 s, then 3 s safe from it | Blizzard: leaves ice 60 wide on the road for 4 s that slows 45%; one field a tower |
| Soul Harvester | Reaper: kills any foe it leaves under 12% health; +4 gold a kill | Soul Bank: +8 gold a kill; 5% of your gold each wave, at most 60, one tower pays |
| Void Walker | Plague: a blighted foe's death passes the blight to 2 foes within 70 | Rift: 10% chance to send a foe 96 back along the road, once a foe every 6 s; not flyers |
| Crossbow | Repeater: 12 every 0.2 s | Ballista: 45 every 0.9 s to every foe on its line |
| Bombard | Firestorm: 60 every 2.1 s and burning ground, 15 a second for 3 s | Concussion: 75 every 2.3 s; stuns all it hits for 0.6 s, each foe at most every 2 s |
| Balance Keeper | Equalizer: x3 against shieldbearers, x2 above 70% health, x1.5 in a boss Volley | Tipping Point: x2.5 above 70% health; foes under half health walk 30% slower |
| Harmony Weaver | Resonance: chains to 6 at 85% each | Discord: chains to 3 at 80%; chained foes take +20% damage for 3 s |

Rules the drafts left open **(mine)**:

- Slows do not add up: a foe walks at the strongest one on it. Flyers pass over ice and fire.
- A volley's arrows pass other foes by. Burning ground is 80 wide, burns as blight does (no Armor or Ward, nothing on
  foes immune to it), and overlapping fire of one tower burns once.
- A jumped blight lasts its full time and can jump again. Interest is on the gold held after the wave's reward.
- A sapper walks past a tower in a Bastion's aura. Dragon fire still comes at it and does nothing.
- Rift does not move a foe that is fighting a champion, working on a tower or striking the objective's ally.
- In a boss fight a path counts by its damage per second, plus the Arcane Lance's Ward and the Equalizer's x1.5.
- A battle saved with a rank III tower from before the fork keeps that tower's old stats.

Measured 2026-12-25: 6 towers on a path and 6 basic towers at rank II, the same spots, on one wave of three maps; the
foe health they hold with at most one foe in ten through, against today's single rank III (100%). Three draft damages
changed: Marksmen 70 to 90, Ranger Volley 22 to 18, Siege Mortar 130 to 90 (from 90%, 138% and 166%).

| Tower | A | B | Tower | A | B |
|---|---|---|---|---|---|
| Archer | 103 | 121 | Soul Harvester | 108 | 100 and gold |
| Cannon | 128 | 108 | Void Walker | 103 | 101 |
| Holy Guardian | 108 | 100 and the ward | Crossbow | 113 | 131 |
| Light Bringer | 111 | 91 and sight | Bombard | 94 | 96 |
| Magic | 124 | 106 | Balance Keeper | 104 | 102 |
| Frost | 102 | 106 | Harmony Weaver | 110 | 120 |

Not adopted from PR #4: the tower range cut and enemy health x0.75, and overlapping early wave calls.

## 9. Art rules

Prompt rules are in `art/README.md` ("Prompt rules"): next free version number; do not copy the reference person;
same-faction champions visibly distinct; per-level rock material; no open ground in road colors. Credits are counted and
shown to the owner before any batch is painted. The art budget is in `docs/ROADMAP.md`.

## 10. Project

- **License:** none chosen yet; the README says so.
- **Credits:** the names are still to come from the owner.
- **Releases:** `tools/build/build.py` (desktop) and `tools/web/build.py` (browser). No hosted CI: `tools/check.sh` runs lint, tests and both builds, and `.githooks/pre-push` runs it before every push.

## 11. Stats

Owner, 2026-12-17: real stats for the whole game, base stats by class, stats from points spent on each level, XP
by damage share and killing blow, physical and magic damage mattering for every unit, and towers picked for a boss
fight should matter. **Approved by the owner, 2026-12-17:** the stats table, the points rules and the boss Armor and
Ward. The engine is built (`systems/stats.lua`); see "Second round" below for what changed. Lines still marked
**(mine)** are my choices awaiting a yes.

### Second round (owner, 2026-12-17)

- **Approved:** Tank base 5 Mastery (so 25 Mastery is reachable under the 20-point cap on spent points); the main
  stat raises all of a champion's damage, physical and magic alike (the damage type only picks the target's Armor
  or Ward); crits deal x2; typed champion hits against foe Armor and Ward; the class layer below with these Armor
  and Ward numbers; boss turn rules A (section 6); Shadow's volley weakens the boss's next hit.
- **Not approved:** main stat 2% and Stamina 4% per point; halving Versatility; Shadow +10 Penetration. **All
  faction bonuses are on hold** until the stat weights are fixed.
- **Order:** turn rules, then level 1 balance with zero points, then stat weights, then points per level, then the
  Bone Colossus pilot with dialog and animation. Stat values and points per level are not raised before that.

Class base sheets, 20 points each of main / Stamina / Crit / Haste / Mastery, then Armor / Ward:

| Class | Main | STA | Crit | Haste | Mastery | Armor | Ward |
|---|---|---|---|---|---|---|---|
| Tank | 5 | 10 | 0 | 0 | 5 | 20 | 5 |
| Healer | 8 | 4 | 0 | 4 | 4 | 5 | 20 |
| Bard | 6 | 4 | 0 | 4 | 6 | 5 | 15 |
| Melee DPS | 8 | 4 | 4 | 4 | 0 | 10 | 5 |
| Ranged DPS | 10 | 2 | 8 | 0 | 0 | 5 | 10 |

A champion's numbers in `data/heroes.lua` are its level 1 values: the base main stat, Stamina, Crit and Haste are
counted inside them, so a bare level 1 sheet changes nothing there. Mastery, Armor and Ward are the class's
strengths from level 1. The sheet shows where each value comes from ("Stamina 10: Tank 10").

### What exists today

- Foes already have **Armor** (physical hits lose a share) and **Ward** (`magicResist`, magic hits lose a share).
  Arrows, bolts, cannonballs and bombs are physical; every other tower shot is magic.
- Champions have health, strike damage, interval, range, hold and 3 abilities. A level adds 8% health and 6%
  damage. Their hits have no damage type, so they ignore Armor and Ward.
- Champion XP: a killing blow gives the foe's XP value, a tower kill inside the champion's reach gives 1, each
  wave held gives 10, a victory 40.
- Bosses have health and phase multipliers only. The tower volley is one number from the towers carried over.

### Stats (the owner's list)

| Stat | Kind | Effect per point (approved) |
|---|---|---|
| Strength (STR) | main | +1% damage (all kinds, as the main stat) |
| Agility (AGI) | main | +1% damage (all kinds, as the main stat) |
| Intellect (INT) | main | +1% damage (all kinds, as the main stat) and +1% healing |
| Stamina (STA) | health | +1% max health |
| Crit | secondary | +1% chance a hit deals 2x (owner, 2026-12-17) |
| Haste | secondary | +1% strike speed and 1% shorter cooldowns |
| Mastery | secondary | +1% of the class bonus below |
| Versatility | secondary | +1% damage dealt, 0.5% less damage taken |
| Armor | defense | physical hits taken lose points / (points + 80): 20 points cut 20% (foes have a share) |
| Ward | defense | magic hits taken lose points / (points + 80) (foes have a share) |
| Penetration | secondary | ignores 2% of the target's Armor and Ward |

Mana and mana regen are left out **(mine)**: champions run on cooldowns, so Haste covers that role.

### Classes (owner, 2026-12-17)

Tank, Healer and DPS per faction; two healer types (Healer, Bard); DPS split Melee or Ranged by lore; casters are
Ranged DPS on INT. No Support class.

| Class | Main stat | Mastery bonus (approved 2026-12-17) | Strong | Weak | Champions |
|---|---|---|---|---|---|
| Tank | STR | Block: chance to take no damage from a hit; holds +1 foe at 25 points | high Armor, Stamina | low Ward, low damage | Galahad, Ossian (new), Zephyr |
| Healer | INT | healing and mend +2% each | high Ward, big heals | low Armor, low Stamina, low damage | Celestia |
| Bard | INT | +1% to tower buffs (rally) and foe weakening (hex, slow), strength and length | buffs towers, weakens foes, Ward | small heals, low Armor | Lyra, Vesper (new) |
| Melee DPS | STR or AGI by lore | +1% damage to foes within 100 of the champion | Crit, Haste | short range, takes hits | Seraphiel (new, AGI **(mine)**), Torren (new, STR) |
| Ranged DPS | AGI (archers, physical) or INT (casters, magic) | +1% damage to foes beyond 100 (always in a boss fight), +0.5% range | range, Crit | low Armor, low Stamina | Malachi (INT), Morgana (INT), Rowan (new, AGI), Cassia (new, AGI) |

### Vesper, Shadow's Bard (approved by the owner, 2026-12-17)

Approved as written. **Built (2026-12-17)** without art (owner: "Build Vesper now with a portrait token"): screens
show the Shadow sigil, the battle shows her token with a V. Portrait and walk sheet wait for an approved credit count.
She holds no foes, so the heroes suite checks that she lands hits rather than kills (mine).

- Name and role: **Vesper, the Dirge-singer.** "A singer of last rites whose dirges steady the living and weigh
  down the foe."
- Story lines (same shape as the others): question "Who sings for the ones the covenant forgot?"; battle "Listen.
  This is your ending."; victory "The last verse is sung."; defeat "The song is not finished."
- Strike: magic, 10 damage, range 150, every 0.8 s. Health 290, holds none.
- Q **Lament** (18 s): foes near her take 30% more damage and walk 20% slower for 6 seconds (hex 1.3, slow 0.2,
  radius 150).
- W **Wake Song** (24 s): towers near her fire 35% faster for 8 seconds (rally rate 1.35, radius 170).
- E **Last Rites** (50 s): restores 2 lives; every foe in reach takes 25% more damage for 6 seconds (mend 2, hex
  1.25, radius 220).
- Against Lyra (Twilight's Bard): Lyra leans on tower buffs, Vesper on weakening foes.
- Art: a portrait and a walk sheet, counted in credits and shown before painting.

Each champion's level 1 stats are set so level 1 plays as it does now, apart from the class's Mastery, Armor and Ward
and typed hits (see "Second round").

### Damage types for every unit **(mine)**

- Every champion strike and ability gets a type: Galahad's and Zephyr's strikes: physical. Celestia, Malachi, Morgana,
  Lyra, Vesper, Holy Light, Elemental Burst, Primal Storm: magic.
- Every foe strike gets a type (Orcs, Trolls, Skeletons physical; Banshees, Shamans, Wraiths, Unbound magic), so a
  champion's Armor and Ward both matter.
- Bosses get Armor and Ward, and each move a type. Proposed: Bone Colossus high Armor, low Ward (bring magic
  towers); Grimtusk high Armor, low Ward, physical hits (bring magic, Tank or Healer helps); Elder Dragon high Ward,
  low Armor, magic Firestorm (bring physical towers).
- Towers get a stat line per rank: damage type (as today), Power, Haste, Crit, Penetration. Ranks raise them;
  towers get no points.

### The boss fight volley **(mine)**

The volley splits into a physical part and a magic part, from the towers carried over, and each part is cut by the
boss's Armor or Ward. Picking towers that suit the boss is the lever the owner asked for. The carry-over screen
shows the boss's Armor and Ward before the fight.

### XP (the owner's rule, with numbers **(mine)**)

- Each foe's XP value splits: 50% to the killing blow, 50% shared by damage dealt to it.
- Buffs and weakening count as damage (owner: "Yes, counts as damage"): tower damage dealt while the champion's rally is on those towers, or to a foe the
  champion has hexed, slowed or stunned, counts as the champion's damage at half.
- Towers earn no XP; the share a tower takes is simply not given out.
- Wave XP (10) and victory XP (40) stay. The flat 1 XP tower-kill assist goes.

### Points (the owner's rule, with numbers **(mine)**)

- Each level up gives **10 points**; level 10 has 90 (owner, 2026-12-18; was 5). One point is one point of any stat on
  the sheet.
- The class sets the level 1 stats and caps any one secondary at 20 points so a build cannot dump everything in
  Crit.
- The flat 8% health and 6% damage per level goes; points replace it.
- Respec: free on the champion screen, outside a battle.
- **Auto in every battle (owner, 2026-12-22):** on by default for every champion, in normal battles and boss fights,
  lead and partner alike (`Stats.build`). Until then a level's points only counted for a boss fight partner. Balance
  bot lives without points, then with Auto (one seed): The Silent Pass 2 to 13, The Sunken Graves 17 to 19, Thornveil
  Hollow 19 to 18, the other 15 fields unchanged.
- Saves made before stats: a champion gets the points for its current level, unspent, and a notice says so.

### Balance targets **(mine)**

- Damage champions keep the current boss test results.
- Morgana, Lyra and the Bards ("just a little balance"): at level 5 with an average battle and towers picked for the
  boss, win at least 8 of 20; with towers that do not suit the boss they may lose.
- All 12 maps still won by the balance bot.

### Screens

- Champion screen: stat sheet, class, points to spend, respec. **Built (owner, 2026-12-22)** as a Stats tab beside
  Overview (`systems/stat_panel.lua`, `tests/stat_tab.lua`):
  - Nine stats serve the class: its main stat, Stamina, the secondaries, Armor and Ward. **Show all** adds the other
    two main stats and says what they do for this champion. Of those only Galahad's Intellect does anything
    (healing); one with no effect takes no points **(mine)**, and one with points in it always shows **(mine)**.
  - Auto on: Auto's build, no plus or minus. Turned off for the first time it starts from Auto's build; after that
    the player's own build comes back. Take back all returns every point.
  - Plus and minus repeat while held (mouse, Enter, gamepad A); Shift moves 5. No Apply button: changes save 0.8 s
    after the last one and on every way out of the tab.
- Battle: the champion card shows main stat, Armor and Ward. A tower's info card shows its stat line.
- Foe cards (Bestiary and battle) show Armor and Ward as numbers, as now, plus the strike's type.
- Boss fight: boss Armor and Ward chips; the volley line shows physical and magic parts.

### Stat weights (approved by the owner and built, 2026-12-17)

Rule (approved): one point gives about 1% of the one thing its stat drives (damage, healing, health, or damage
taken). How much a level adds is the next step (points per level), not this one. Level 1 stays as balanced: stats
are counted relative to the class base, so only the Armor and Ward curve and Healer Mastery move level 1 at all
(by about 1 point of cut, and healing 1.04 to 1.08).

| Stat | Now | Draft | Why |
|---|---|---|---|
| STR, AGI, INT | +1% damage; AGI also +0.2% Crit; INT also +1% healing | +1% damage; INT also +1% healing | The AGI rider made AGI worth more than STR. |
| Stamina | +2% health | **+1% health** | Worth about 3 main stat points in a boss fight. |
| Crit | +1% chance of x2 | same; in a boss fight the crit count starts half full | Starting at zero, a crit chance under about 15% never fires in a 7 round fight. |
| Haste | +1% strike speed, 1% shorter cooldowns | same | See "found" below. |
| Mastery, Tank, Bard, Melee | as approved | same | |
| Mastery, Healer | +1% healing and mending | **+2%** | INT gives the same +1% healing plus damage, so Mastery never won. |
| Mastery, Ranged | +1% range | **+1% damage to foes beyond 100 (always in a boss fight), +0.5% range** | Range did nothing in a boss fight; this mirrors Melee. |
| Versatility | +1% dealt, 0.5% less taken | same (not halved, owner) | Stays the strongest secondary; the 20 point cap limits it. |
| Armor, Ward | 1% cut per point, cap 60% | **cut = points / (points + 80)** | Same 20% at 20 points. Every point is +1.25% effective health against that kind, at any total; today each point is worth more than the last. 60% is at 120 points. |
| Penetration | ignores 1% of the target's Armor and Ward | **2%** | At 1% it measured close to nothing. At 2%: +1.3% damage a point into a 40% Armor boss, +0.2% into 10%. |

Measured: boss power added per point, average of the 10 leads, 20 points in one stat on the lead, level 1 default
party, 200 seeds (noise about 0.1 point either way):

| Stat | Now | Draft |
|---|---|---|
| Main stat | 0.22% | 0.22% |
| Stamina | 0.63% | 0.40% |
| Crit | 0.05% | 0.10% |
| Haste | 0.18% | 0.18% |
| Mastery | 0.26% | 0.29% |
| Versatility | 0.47% | 0.48% |
| Armor (20 points) | 0.55% | 0.44% |
| Armor (40 points) | 0.64% | 0.37% |
| Penetration | 0.04% | 0.09% (0.37 to 0.40% for Galahad and Zephyr into Armor) |

Found while measuring (not changed by this draft):

- In a boss fight the lead's own damage is a small share of the party's, so defense points beat damage points.
  A main stat at 2% would even that out; that value was not approved.
- Morgana, Lyra and Rowan gain about nothing from their main stat in a boss fight: their worth is in abilities that
  do not scale with it. This belongs with their kit fixes.
- Haste can cost Ossian 9 to 20% of his boss power: 5 points round Bone Wall's cooldown from 3 rounds to 2, and the
  extra Bone Walls replace strikes. A Policy or kit issue, not a weight.
- Battles (tower defense) are not measured here; the boss fight is the yardstick.

### Points per level (approved by the owner and built, 2026-12-18)

The balance bot after the stat weights (2c8caf5): all 12 battlefields and all 3 boss fights won; the champions reach
level 4 to 6 by their boss and the partner level 2.

Measured: boss power added over level 1, the lead's points placed by Auto (main stat, main stat, Stamina, Mastery,
Crit, in turn), 100 seeds, averaged over the 10 default parties. "Partner too" puts the partner at the same level.

| Points a level | Level 10 total | Level 5, lead only | Level 10, lead only | Level 10, partner too |
|---|---|---|---|---|
| 5 (today) | 45 | +4% | +11% | +27% |
| 10 | 90 | +11% | +28% | +65% |
| 15 | 135 | +16% | +43% | +109% |

For scale: the old flat growth (+8% health, +6% damage a level) gave a level 10 champion +72% health and +54% damage.

- **Approved: 10 points a level**, 90 at level 10. A level 10 party is then about two thirds stronger than a
  level 1 party, and a level 5 lead about a tenth, so the level 1 boss balance stays meaningful for the first boss.
- The 20 point cap on each secondary stays.
- Saves: a champion's unspent points grow with the new rate, and the notice says so (as for the first stats).

Found:

- As lead, Morgana, Lyra and Rowan gain little from levels (level 10 at 10 a level: +29%, +9%, +8%): Auto puts
  points in their main stat, which does nothing for them in a boss fight. **Approved:** their Auto places Haste and
  Stamina (Haste to its 20 point cap, the rest in Stamina; data/heroes.lua `auto`).
- **Morgana back on the plain build (owner, 2026-12-18):** Haste and Stamina did worse for her, see below.
- Saves: the champion screen says once that champions now earn 10 points a level and the new points are unspent.

Measured with 10 a level and the new Auto builds (boss power added over level 1, 100 seeds):

| Lead | Level 5, lead only | Level 10, lead only | Level 10, partner too |
|---|---|---|---|
| Galahad | +12% | +34% | +88% |
| Celestia | +7% | +27% | +88% |
| Seraphiel | +25% | +32% | +89% |
| Malachi | +20% | +49% | +66% |
| Morgana (Haste and Stamina, now reverted) | +6% | +12% | +40% |
| Vesper | +10% | +24% | +49% |
| Ossian | +8% | +17% | +40% |
| Zephyr | +14% | +48% | +97% |
| Lyra | +17% | +27% | +84% |
| Rowan | +10% | +22% | +76% |
| Average | +13% | +29% | +72% |

Haste and Stamina helped Lyra (level 10 lead +9% to +27%) and Rowan (+8% to +22%) but not Morgana (+29% with the
plain build, +12% with Haste and Stamina). Likely the same cause as Ossian's Bone Wall, Haste rounding her
cooldowns into turns the Policy spends badly **(mine, not checked)**.

**Checked 2026-12-18 (nothing changed):** Haste and its rounding work as designed; the loss is the test bot's
choices. Level 1 lead, default partner and tower, 1.5x boss health, 100 seeds, Haste points only:

| Lead | Haste 0 | Haste 5 | Haste 20 | What changes |
|---|---|---|---|---|
| Ossian | 72 wins | 56 | 41 | Bone Wall 3 rounds to 2: the bot casts it 4.1 to 5.6 times a fight, Open Graves 1.6 to 0.6 |
| Morgana | 46 | 47 | 52 | Haste does not hurt her; the guess above was wrong |
| Malachi | 85 | 80 | 81 | small |
| Vesper | 65 | 65 | 77 | helps |

- The bot (`tests/boss_policy.lua`) scores Bone Wall's ward as if Ossian took the boss's hit twice; in a party of
  three he is the target about a third of the time, and most casts land while the boss shrugs off stuns. Scored
  fairly (ward / living members, the add stun by the adds standing), Haste stops costing Ossian (52 / 52 / 46 wins),
  but his no-Haste result drops from 72 to 52: the over-scored Bone Wall was helping at 3 rounds.
- Carrying the rounding remainder from cast to cast (a smoother rule, tried) did not help: Ossian 42 / 45 / 31.
- Auto builds never put Haste on Ossian, so this only touches a player who picks Haste for him. Changing the bot
  moves the approved party balance: owner to decide.
- **Decided (owner, 2026-12-18): the corrected rescore**, the fair split plus the boss's stun valued again (the first
  fair version dropped it, and Ossian on Auto nearly stopped casting Bone Wall). Haste check on it, level 1 lead,
  default partner, 1.5x health, 100 seeds, wins at Haste 0 / 5 / 20: Ossian 59 / 55 / 54 (Bone Wall 3.4 to 4.3 a
  fight; was 72 / 56 / 41), Morgana 57 / 61 / 46, Malachi 77 / 69 / 74, Vesper 44 / 44 / 55.

Thornveil Hollow (owner asked, 2026-12-18): the drop from 18 to 12 lives was not the points. Foes take a random lane
offset and the game seeds from the clock, so the bot varied run to run (9 to 15 lives with the same code). The bot
now seeds each field (BOT_SEED, default 1). Over seeds 1 to 4, lives left with points 18 / 15 / 15 / 15, without
19 / 15 / 12 / 13. The wave 5 dragon leaks in 3 of 4 seeds and costs most of those lives.
Owner, 2026-12-18: leave Thornveil Hollow as it is.
- Bosses are tuned for a level 1 party; at higher rates the later boss maps need their own targets.

### Questions for the owner

1. Answered 2026-12-17: tank, healer and DPS per faction; Healer and Bard; Melee or Ranged DPS by lore, casters
   Ranged on INT; no Support class; Morgana kept as Shadow's fourth.
2. Answered 2026-12-17: the stats table, points rules and boss Armor and Ward approved.
3. Answered 2026-12-17: Mastery bonuses and Vesper approved; build stats now.
4. Open: Seraphiel's main stat (AGI, mine) and Morgana's kit unchanged (mine).
