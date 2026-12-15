# Roadmap: campaign, heroes, foes, towers

Plan agreed on 2026-12-15. Status per step at the bottom. Counts in this
file are targets; `docs/HANDOFF.md` describes what is built.

## 1. Campaign: home, borderlands, world

Each faction's campaign has three acts. Every faction ends up on the same
world maps, so the world is shared content and the home acts are the
faction's own story.

| Act | Maps | Where | Foes |
|---|---|---|---|
| I. Home | 1 to 4 | The faction's own land (3 exist per faction, 1 new each) | That faction's invaders only (section 3) |
| II. Borderlands | 5 and 6 | Where two homelands meet the world. Three border maps, each shared by the two factions it touches | The two neighbors' invaders, then the first world foes |
| III. World | 7 to 15 | The world map screen: three biomes, three maps each, the same for every faction | Every invader roster plus the world-only foes |

Borderlands (each faction plays the two that touch its land):

| Border | Between | Look |
|---|---|---|
| Duskmarch | Radiant and Shadow | Meadow fading into dead forest |
| Hollow Fen | Shadow and Twilight | Black water, ruined causeways |
| Gilded Steppe | Twilight and Radiant | Dry gold grass, standing stones |

World biomes (looks only; the foe types are the shared roster):

| Biome | Look | Plates |
|---|---|---|
| Frostmarch | Snow, pine, frozen rivers | Generated from the plate builder with a cold grade until painted |
| Emberwaste | Ash, lava cracks, black rock | Warm dark grade |
| Mirefen | Swamp, reeds, fog | Green-grey grade |

The world map screen opens after map 6. Biome 1 opens first; each biome's
third map is a boss map and opens the next biome. The last world map holds
the world boss; winning it completes the campaign (prestige then restarts
the run stronger, as now).

Totals: 12 home maps + 3 borderlands + 9 world maps = 24 maps; 15 battles
per faction campaign. Existing levels Training Grounds, Wilderness and
Ancient Ruins become the first map of each biome.

## 2. Heroes: a third champion per faction

Each faction gets a front-liner, a caster and a specialist. The third
champion also gives each faction a way to see stealthed foes.

| Faction | Have | New third champion | Role | Abilities (Q, W, E) |
|---|---|---|---|---|
| Radiant | Galahad (guardian), Celestia (healer) | **Seraphiel, the Archangel** (portrait already generated) | Winged lancer: flies over the road and walls | Lance of Dawn: piercing line, 90 magic damage. Wings of Mercy: dash anywhere and shield nearby towers from sappers for 6 s. Choir of Heaven: reveals stealthed foes on the whole field and +20% tower range for 8 s |
| Shadow | Malachi (reaper), Morgana (hexer) | **Ossian, the Gravecaller** | Summoner and road blocker | Raise Thralls: two skeleton thralls hold the road. Bone Wall: blocks a road cell for 3 s. Grave Tide: foes slain in 10 s rise as thralls. Thralls sense stealthed foes near them |
| Twilight | Zephyr (duelist), Lyra (support) | **Rowan, the Wildwarden** | Ranger and trapper | Snare Trap: roots the first 4 foes on a cell. Volley: arrows over an area, 60 damage. Spirit Hawk: marks the toughest foe (+30% damage taken) and reveals stealth near it |

## 3. Foes: rosters and archetypes

Mechanics are archetypes the engine knows; each roster dresses them in its
own creatures. Totals: 14 regular foes (5 exist), 1 split-off, 4 bosses.

| Archetype | What it does | What it asks of the player |
|---|---|---|
| Grunt | Plain walker | Nothing special |
| Runner | Fast, frail | Slows, spread coverage |
| Armored | Physical hits deal less (exists: orc) | Magic damage |
| Warded | Magic hits deal less | Physical damage |
| Flyer | Ignores the road (exists: dragon) | Towers that can hit air |
| Healer | Heals foes near it | Focus fire, targeting priority |
| Summoner | Raises foes as it walks (exists: necromancer) | Kill it early |
| Shieldbearer | Blocks the first few hits | Fast-firing towers |
| Splitter | Breaks into smaller foes on death | Area damage |
| Swarm | Many tiny foes | Splash, chain |
| Stealth | Unseen until a detector is near | Detection (Light Bringer, Soul Harvester, Balance Keeper, third heroes) |
| Sapper | Stops to wreck a tower (disabled 4 s) | Champion, Holy Guardian Bastion |

Rosters (who invades which homeland):

| Roster | Foes | Boss (home map 4) |
|---|---|---|
| **The Restless Dead** (Radiant home) | Zombie (grunt, exists), Skeleton (runner, exists), Necromancer (summoner, exists), **Banshee** (flyer, warded) | **Bone Colossus**: crumbles into skeletons at 66% and 33% health |
| **The Iron Warband** (Shadow home) | Orc (armored, exists), **Goblin Skirmisher** (runner), **Orc Shaman** (healer), **Troll Bulwark** (shieldbearer) | **Warlord Grimtusk**: war cry speeds nearby foes, calls goblins |
| **The Feral Wilds** (Twilight home) | **Wisp** (swarm), **Stone Golem** (splitter, warded; splits into 2 Shards), **Harpy** (flying runner), Drake (the current dragon, as a regular flyer) | **Elder Dragon**: breath silences towers in a cone, lands and takes off |
| **The Unbound** (world only) | **Wraith** (stealth), **Rift Sapper** (sapper) | **The Hollow King** (last world map): phases that summon each roster |

Borderlands mix the two neighboring rosters; world biomes use all four.

## 4. Towers

Keep four per armory (genre norm, and every slot already has art). Add
depth instead of new towers:

- **Targeting priority** per tower: First (default), Last, Strongest,
  Closest.
- **Rank III fork**: ranks I and II stay a line; at rank III the player
  picks one of two paths (both unlocked in the Workshop with crowns).
  Switching means selling.
- **Detection**: one tower per armory sees stealthed foes in its range.

| Armory | Tower | Rank III path A | Rank III path B |
|---|---|---|---|
| Radiant | Archer | Marksmen: long range, targets strongest, 2x damage on armored-free foes | Ranger Volley: 3 arrows per shot |
| Radiant | Cannon | Siege Mortar: huge range and splash, slow | Grapeshot: short cone, strips 20% armor |
| Radiant | Holy Guardian | Sanctuary: aura also slows foes 20% | Bastion: towers in its aura cannot be sapped or silenced |
| Radiant | Light Bringer (detects) | Sunspear: smite pierces a line | Beacon: detection range doubled, +15% range to towers near it |
| Shadow | Magic | Arcane Lance: big single-target magic burst | Hex Orb: hit foes take +25% damage for 3 s |
| Shadow | Frost | Glacier: 15% chance to freeze 1.5 s | Blizzard: lasting slow field on the road |
| Shadow | Soul Harvester (detects) | Reaper: executes foes under 12% health | Soul Bank: +4 gold bounty, and 5% interest on gold each wave |
| Shadow | Void Walker | Plague: blight spreads when a foe dies | Rift: 10% chance to send a foe back 3 cells |
| Twilight | Crossbow | Repeater: fires twice as fast | Ballista: bolts pierce through the line |
| Twilight | Bombard | Firestorm: burning ground | Concussion: stuns 0.6 s on hit |
| Twilight | Balance Keeper (detects) | Equalizer: 3x damage to bosses and shieldbearers | Tipping Point: foes under 50% health are slowed 30% |
| Twilight | Harmony Weaver | Resonance: chains to 4 foes | Discord: chained foes take +20% damage |

## 5. Systems, in build order

| Step | System | Depends on | Notes |
|---|---|---|---|
| 1 | Hand-written waves (`data/waves.lua`): groups, gaps, lanes, per map | none | Replaces the one-formula generator; the generator stays as the fallback for maps without a script |
| 2 | Foe archetype engine + new foes in batches; targeting priority | 1 | Batch A: Banshee, Goblin, Shaman, Troll. Batch B: Wisp, Golem and Shard, Harpy. Batch C: Wraith, Sapper (with detection). Each foe needs a walk sheet |
| 3 | Boss fights: health bar, phases, boss moves | 1, 2 | Bone Colossus, Grimtusk, Elder Dragon, Hollow King |
| 4 | Campaign acts and the world map screen; 4th home maps, borderlands, 9 world maps with biome grades | 1, 2 | Plates are generated until painted |
| 5 | Rank III fork | none | Workshop shows both paths; the upgrade card asks which |
| 6 | Third champions | 2 (stealth) | Seraphiel, Ossian (thralls), Rowan (traps) |
| 7 | Heroic and Iron challenges per map, bestiary, endless mode | 1 to 4 | Bestiary reads the archetype text already in `systems/enemy.lua` |

## 6. Art budget

| Item | Count | Source |
|---|---|---|
| Foe walk sheets | 10 (9 new foes, Shard reuses Golem) | Higgsfield, about 2.5 credits each plus retries |
| Boss sheets | 3 (Elder Dragon reuses the dragon sheet, larger and recolored) | Higgsfield |
| Champion portraits | 2 (Seraphiel exists) | Higgsfield |
| Map plates | 15 new maps | Generated by `systems/plate.lua` now; painted later, optional |

## 7. Status

| Step | Status |
|---|---|
| 1 | Done: `data/waves.lua` scripts all 12 levels with the current foes (Radiant undead, Shadow orc-led, Twilight drake-heavy); rosters fill in as step 2 adds foes |
| 2 | In progress. Done: targeting priority (First, Last, Strongest, Closest) on every tower; the healer, shieldbearer and warded archetypes; batch A (Banshee, Goblin Skirmisher, Orc Shaman, Troll Bulwark) with painted walk sheets; Restless Dead and Iron Warband scripts now use only their own rosters; the level card lists foes from the scripts. Next: batch B (Wisp, Stone Golem and Shard, Harpy: swarm, splitter) and batch C (Wraith, Rift Sapper: stealth with detection, sapper) |
| 3 to 7 | Not started |
