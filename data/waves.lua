-- Waves: hand-written for each battlefield.
--
-- A level's script is a list of waves, one string per wave. A wave is
-- groups separated by ";". A group is a count and a foe type, then any of:
--   @g   seconds between this group's foes (default Waves.GAP)
--   +w   seconds of quiet before the group's first foe (default: its gap)
--   >n   entrance: 1 is the main road, 2 and up the level's branches
--        (data/levels.lua). Without it foes take turns between entrances.
-- Example: "6 zombie; 4 skeleton @0.8 +3; 1 necromancer >2"
--
-- Foe health still grows each wave (GameState.WAVE_HP_STEP) and with the
-- level's hpScale, so a script sets the mix and the pacing, not the toughness.
-- Levels without a script use Waves.generated (the old formula).
--
-- Rosters (data/campaign.lua, docs/DESIGN.md): Radiant lands are raided by the Restless Dead
-- (zombie, skeleton, necromancer, banshee), Shadow lands by the Iron Warband
-- (orc, goblin, shaman, troll), Twilight lands by the Feral Wilds (wisp,
-- stone golem, harpy and the drake, still the "dragon" type).
local Waves = {}

Waves.GAP = 1.5

Waves.SCRIPTS = {
    -- Radiant: the Restless Dead -------------------------------------
    sunlit_meadows = {
        "3 zombie; 3 skeleton",
        "5 zombie; 3 skeleton +3",
        "4 skeleton @1.0; 5 zombie +3",
        "6 zombie; 5 skeleton @1.0 +2",
        "5 zombie; 1 necromancer; 6 skeleton @1.0 +3",
        "6 skeleton @0.8; 4 zombie +2; 2 necromancer @2.5; 2 zombie; 1 banshee +3",
        "5 zombie; 2 necromancer @2.5; 8 skeleton @0.9 +4",
        "6 zombie; 2 necromancer @2.5; 8 skeleton @0.9 +3; 2 banshee @2.5 +4",
        "8 skeleton @0.7; 4 zombie +2; 3 necromancer @2.5; 2 zombie; 2 banshee @2.5 +4",
        "6 zombie; 6 skeleton @0.8; 3 necromancer @2.5 +3; 3 zombie; 4 banshee @2 +5",
    },
    crystal_spires = {
        "3 zombie >1; 3 skeleton >2",
        "4 zombie >1; 4 skeleton @1.0 >2",
        "5 skeleton @0.9 >2; 4 zombie +2 >1",
        "6 zombie; 5 skeleton @1.0",
        "6 skeleton @0.8 >1; 6 skeleton @0.8 +1 >2",
        "5 zombie >2; 2 necromancer @2.5 >2; 7 skeleton @0.9 +3 >1; 1 banshee +3",
        "8 zombie; 3 necromancer @2.5; 4 skeleton @0.8",
        "6 skeleton @0.8 >1; 6 skeleton @0.8 >2; 4 zombie +3; 2 banshee @2.5 +4",
        "9 zombie >1; 3 necromancer @2.5 +2 >2; 5 skeleton @0.8 >2; 2 banshee @2.5 +4",
        "8 skeleton @0.7 >2; 8 zombie +2 >1; 3 necromancer @2.5; 2 banshee @2.5 +4",
        "6 zombie; 6 skeleton @0.8; 4 necromancer @2.5 +3; 3 zombie; 4 banshee @2 +5",
        "10 skeleton @0.6 >1; 6 zombie +2 >2; 4 necromancer @2.5 >2; 5 banshee @2 +5",
    },
    celestial_citadel = {
        "4 zombie; 2 skeleton",
        "5 zombie; 3 skeleton +3",
        "6 skeleton @0.9; 3 zombie +3",
        "7 zombie; 4 skeleton @1.0 +2",
        "6 zombie; 2 necromancer @2.5; 4 skeleton @1.0 +2",
        "8 skeleton @0.8; 4 zombie +2; 2 necromancer @2.5; 1 banshee +3",
        "6 zombie; 3 necromancer @2.5; 6 skeleton @0.9 +3",
        "10 skeleton @0.7; 4 zombie +3; 2 necromancer @2.5; 2 banshee @2.5 +4",
        "8 zombie; 4 necromancer @2.5 +2; 5 skeleton @0.8; 2 banshee @2.5 +4",
        "6 skeleton @0.6; 6 skeleton @0.6 +2; 5 zombie +2; 2 necromancer @2.5; 2 banshee @2.5 +4",
        "8 zombie; 4 necromancer @2.5; 7 skeleton @0.8 +3; 4 banshee @2 +4",
        "10 skeleton @0.6; 6 zombie +2; 4 necromancer @2.5; 2 zombie; 2 banshee @2.5 +4",
        "8 zombie; 5 necromancer @2.5 +2; 8 skeleton @0.7 +3; 5 banshee @2 +5",
        -- 13 waves: the Bone Colossus fight comes after the last (data/bosses.lua)
    },

    -- Map 4, the road out: the Unbound join from wave 6 (docs/DESIGN.md)
    dawnward_pass = {
        "5 zombie; 3 skeleton",
        "6 zombie; 4 skeleton +3",
        "7 skeleton @0.9; 4 zombie +3",
        "7 zombie; 2 necromancer @2.5; 4 skeleton @1.0 +2",
        "8 skeleton @0.8; 5 zombie +2; 1 banshee +3",
        "6 zombie; 2 necromancer @2.5; 6 skeleton @0.9 +2; 2 wraith @2.0 +4",
        "8 zombie; 6 skeleton @0.8 +2; 2 rift_sapper @3.0 +4",
        "10 skeleton @0.7; 4 zombie +3; 2 necromancer @2.5; 2 banshee @2.5 +3; 3 wraith @2.0 +4",
        "8 zombie; 3 necromancer @2.5 +2; 6 skeleton @0.8; 3 rift_sapper @2.5 +3; 3 wraith @1.8 +3",
        "6 skeleton @0.6; 6 skeleton @0.6 +2; 4 zombie +2; 3 banshee @2.5 +3; 5 wraith @1.6 +3",
        "8 zombie; 4 necromancer @2.5; 6 skeleton @0.8 +3; 4 rift_sapper @2.2 +3; 4 wraith @1.6 +3",
        "10 skeleton @0.6; 6 zombie +2; 3 necromancer @2.5; 6 wraith @1.5 +3; 3 rift_sapper @2.5 +2",
        "8 zombie; 4 necromancer @2.5 +2; 8 skeleton @0.7 +3; 4 banshee @2.0 +3; 6 wraith @1.5 +3; 4 rift_sapper @2.2 +2",
        "12 skeleton @0.6; 6 zombie +2; 5 necromancer @2.5 +2; 5 banshee @2.0 +4; 8 wraith @1.4 +3; 5 rift_sapper @2.0 +2",
    },

    -- Map 5, the road out: about half Unbound, rising through the waves
    cinder_flats = {
        "5 zombie >1; 4 skeleton @1.0 >2",
        "6 zombie >1; 5 skeleton @1.0 +3 >2",
        "4 husk @1.4 >1; 6 skeleton @0.9 +2 >2",
        "7 zombie; 2 necromancer @2.5; 4 husk @1.4 +3",
        "8 skeleton @0.8 >2; 5 husk @1.3 +2 >1; 1 banshee +3",
        "6 zombie >1; 6 rift_hound @0.7 +3 >2; 2 necromancer @2.5",
        "8 skeleton @0.7; 6 husk @1.2 +2; 2 wraith @2.0 +3; 1 voidplate +4",
        "8 zombie >1; 3 necromancer @2.5 >1; 8 rift_hound @0.6 +3 >2; 2 banshee @2.5 +3",
        "6 husk @1.2 >1; 6 husk @1.2 >2; 8 skeleton @0.7 +2; 2 voidplate @4 +4",
        "8 zombie; 3 necromancer @2.5; 6 wraith @1.6 +3; 8 rift_hound @0.6 +3",
        "10 skeleton @0.6 >2; 8 husk @1.1 +2 >1; 3 voidplate @4 +4; 3 banshee @2.5 +3",
        "6 zombie; 10 rift_hound @0.5 +3; 6 wraith @1.5 +3; 4 necromancer @2.5",
        "10 husk @1.0 >1; 8 skeleton @0.6 >2; 4 voidplate @3.5 +4; 6 wraith @1.4 +3",
        "8 zombie >1; 4 necromancer @2.5 >1; 12 rift_hound @0.5 +3 >2; 8 husk @1.0 +2; 4 banshee @2.0 +3",
        "10 skeleton @0.6; 12 husk @0.9 +2; 5 voidplate @3.5 +4; 8 wraith @1.3 +3; 10 rift_hound @0.5 +3",
    },

    -- Map 6, the road out: Unbound only
    ashen_causeway = {
        "6 husk @1.4",
        "8 husk @1.3; 3 rift_hound @0.8 +3",
        "6 rift_hound @0.7; 6 husk @1.3 +2",
        "8 husk @1.2; 2 wraith @2.0 +3; 1 voidplate +4",
        "10 rift_hound @0.6; 6 husk @1.2 +2; 1 brood_mother +4",
        "8 husk @1.1; 4 wraith @1.8 +3; 2 voidplate @4 +3",
        "10 husk @1.0; 1 hollow_priest +2; 8 rift_hound @0.6 +3",
        "6 wraith @1.6; 3 voidplate @4 +3; 8 husk @1.0 +2; 1 brood_mother +4",
        "12 rift_hound @0.5; 10 husk @1.0 +2; 2 hollow_priest @4 +3; 4 shardwing @1.2 +3",
        "4 voidplate @3.5; 8 wraith @1.5 +3; 10 husk @0.9 +2; 2 brood_mother @5 +4",
        "14 rift_hound @0.5; 12 husk @0.9 +2; 2 hollow_priest @4 +3; 2 voidplate @4 +3",
        "10 wraith @1.4; 5 voidplate @3.5 +3; 3 brood_mother @5 +4; 12 husk @0.8 +2",
        "16 rift_hound @0.45; 12 husk @0.8 +2; 3 hollow_priest @4 +3; 4 voidplate @3.5 +3; 6 shardwing @1.0 +3",
        "10 wraith @1.3; 6 voidplate @3.0 +3; 3 brood_mother @5 +4; 14 husk @0.8 +2; 2 hollow_priest @4 +3",
        "18 rift_hound @0.4; 16 husk @0.7 +2; 8 voidplate @3.0 +3; 12 wraith @1.2 +3; 4 brood_mother @4 +4; 3 hollow_priest @4 +3; 8 shardwing @0.9 +3",
    },

    -- Shadow: the Iron Warband ---------------------------------------
    haunted_forest = {
        "3 orc @2.0; 4 goblin @0.9",
        "4 orc @1.8; 5 goblin @0.9 +3",
        "5 orc @1.8; 6 goblin @0.8 +3",
        "6 orc @1.6; 1 shaman; 5 goblin @0.8 +2",
        "5 orc @1.6; 1 troll +2; 6 goblin @0.8 +3",
        "7 orc @1.4; 1 shaman; 7 goblin @0.7 +3",
        "7 orc @1.4; 2 shaman @2.5; 1 troll +2; 6 goblin @0.7",
        "8 orc @1.3; 8 goblin @0.7 +3; 2 troll @3 +3",
        "9 orc @1.2; 2 shaman @2.5; 6 goblin @0.6 +2; 2 troll @3 +3",
        "8 orc @1.2; 8 goblin @0.6 +2; 2 shaman @2.5; 3 troll @3 +4",
    },
    obsidian_caves = {
        "3 orc @2.0; 4 goblin @0.9",
        "5 orc @1.8; 4 goblin @0.9 +3",
        "4 orc @1.8; 7 goblin @0.8 +3",
        "7 orc @1.6; 1 shaman; 4 goblin @0.8 +2",
        "6 orc @1.6; 1 troll +2; 6 goblin @0.8 +2",
        "9 orc @1.4; 1 shaman; 6 goblin @0.7 +3",
        "8 orc @1.4; 2 shaman @2.5 +2; 1 troll +2; 5 goblin @0.7",
        "10 orc @1.3; 7 goblin @0.7 +3; 2 troll @3 +3",
        "6 orc @1.0; 6 orc @1.0 +4; 1 shaman; 6 goblin @0.6 +2; 1 troll +3",
        "12 orc @1.2; 2 shaman @2.5 +2; 6 goblin @0.6; 2 troll @3 +3",
        "10 orc @1.1; 8 goblin @0.6 +2; 2 shaman @2.5; 3 troll @3 +4",
        "14 orc @1.0; 3 shaman @2.5 +3; 6 goblin @0.6; 3 troll @3 +4",
    },
    necropolis = {
        "3 orc @2.0; 4 goblin @0.9",
        "4 orc @1.8; 5 goblin @0.9 +3",
        "5 orc @1.8; 6 goblin @0.8 +3",
        "6 orc @1.6; 1 shaman; 6 goblin @0.8 +2",
        "6 orc @1.6; 1 troll +2; 6 goblin @0.8 +2",
        "8 orc @1.4; 1 shaman; 7 goblin @0.7 +3",
        "7 orc @1.4; 2 shaman @2.5 +2; 1 troll +2; 6 goblin @0.7",
        "10 orc @1.3; 8 goblin @0.7 +3; 2 troll @3 +3",
        "8 orc @1.2; 3 shaman @2.5 +2; 6 goblin @0.6; 2 troll @3 +3",
        "6 orc @1.0; 6 orc @1.0 +4; 8 goblin @0.6 +2; 2 troll @3 +3",
        "10 orc @1.2; 3 shaman @2.5 +2; 6 goblin @0.6; 3 troll @3 +4",
        "12 orc @1.1; 10 goblin @0.5 +3; 2 shaman @2.5; 2 troll @3 +3",
        "10 orc @1.0; 4 shaman @2.5 +2; 8 goblin @0.5; 3 troll @3 +4",
        -- 13 waves: the Warlord Grimtusk fight comes after the last (data/bosses.lua)
    },

    -- Map 4, the road out: two roads; the Unbound join from wave 6
    ossuary_road = {
        "4 orc @2.0 >1; 4 goblin @0.9 >2",
        "5 orc @1.8 >1; 5 goblin @0.9 +3 >2",
        "6 orc @1.6; 6 goblin @0.8 +3",
        "6 orc @1.6 >1; 1 shaman >1; 6 goblin @0.8 +2 >2",
        "7 orc @1.5; 1 troll +2; 7 goblin @0.7 +2",
        "8 orc @1.4 >1; 1 shaman >1; 6 goblin @0.7 +3 >2; 2 wraith @2.0 +4 >2",
        "7 orc @1.4; 2 shaman @2.5 +2; 1 troll +2; 6 goblin @0.7; 2 rift_sapper @3.0 +4",
        "10 orc @1.3 >1; 8 goblin @0.7 +3 >2; 2 troll @3 +3; 3 wraith @1.8 +3 >2",
        "8 orc @1.2; 3 shaman @2.5 +2; 6 goblin @0.6; 2 troll @3 +3; 3 rift_sapper @2.5 +3; 3 wraith @1.8 +3",
        "6 orc @1.0 >1; 6 orc @1.0 +4 >2; 8 goblin @0.6 +2; 2 troll @3 +3; 5 wraith @1.6 +3",
        "10 orc @1.2; 3 shaman @2.5 +2; 6 goblin @0.6; 2 troll @3 +3; 4 rift_sapper @2.2 +3; 4 wraith @1.6 +3",
        "12 orc @1.1 >1; 8 goblin @0.5 +3 >2; 2 shaman @2.5; 6 wraith @1.5 +3 >2; 3 rift_sapper @2.5 +2 >1",
        "10 orc @1.0; 4 shaman @2.5 +2; 8 goblin @0.5; 3 troll @3 +4; 6 wraith @1.5 +3; 4 rift_sapper @2.2 +2",
        "14 orc @1.0 >1; 10 goblin @0.5 +3 >2; 3 shaman @2.5; 3 troll @3 +4; 8 wraith @1.4 +3; 5 rift_sapper @2.0 +2",
    },

    -- Map 5, the road out: about half Unbound, rising through the waves
    fenwatch_crossing = {
        "5 orc @1.8 >1; 5 goblin @0.9 >2",
        "6 orc @1.6 >1; 6 goblin @0.8 +3 >2",
        "5 husk @1.4 >1; 6 goblin @0.8 +2 >2",
        "7 orc @1.5; 1 shaman; 4 husk @1.3 +3",
        "8 goblin @0.7 >2; 5 husk @1.3 +2 >1; 1 troll +3",
        "7 orc @1.4 >1; 4 shardwing @1.4 +3 >2; 2 shaman @2.5",
        "8 goblin @0.6; 6 husk @1.2 +2; 2 rift_sapper @3.0 +3; 1 voidplate +4",
        "8 orc @1.3 >1; 2 shaman @2.5 >1; 6 shardwing @1.2 +3 >2; 2 troll @3 +3",
        "6 husk @1.2 >1; 6 husk @1.2 >2; 8 goblin @0.6 +2; 2 voidplate @4 +4",
        "8 orc @1.2; 3 shaman @2.5; 4 rift_sapper @2.5 +3; 8 shardwing @1.0 +3",
        "10 goblin @0.5 >2; 8 husk @1.1 +2 >1; 3 voidplate @4 +4; 2 troll @3 +3",
        "8 orc @1.1; 8 shardwing @0.9 +3; 4 rift_sapper @2.2 +3; 3 shaman @2.5",
        "10 husk @1.0 >1; 8 goblin @0.5 >2; 4 voidplate @3.5 +4; 8 shardwing @0.9 +3",
        "10 orc @1.0 >1; 4 shaman @2.5 >1; 10 shardwing @0.8 +3 >2; 8 husk @1.0 +2; 3 troll @3 +3",
        "10 goblin @0.5; 12 husk @0.9 +2; 5 voidplate @3.5 +4; 6 rift_sapper @2.0 +3; 10 shardwing @0.8 +3",
    },

    -- Map 6, the road out: Unbound only
    drowned_road = {
        "6 husk @1.4",
        "8 husk @1.3; 3 rift_hound @0.8 +3",
        "6 rift_hound @0.7; 6 husk @1.3 +2",
        "8 husk @1.2; 2 rift_sapper @3.0 +3; 1 voidplate +4",
        "10 rift_hound @0.6; 6 husk @1.2 +2; 1 brood_mother +4",
        "8 husk @1.1; 4 rift_hound @0.7 +3; 2 voidplate @4 +3",
        "10 husk @1.0; 1 hollow_priest +2; 8 rift_hound @0.6 +3",
        "4 rift_sapper @2.5; 3 voidplate @4 +3; 8 husk @1.0 +2; 1 brood_mother +4",
        "4 shardwing @1.2; 10 husk @1.0 +2; 2 hollow_priest @4 +3; 8 rift_hound @0.6 +3",
        "4 voidplate @3.5; 6 rift_sapper @2.2 +3; 10 husk @0.9 +2; 2 brood_mother @5 +4",
        "6 shardwing @1.0; 12 husk @0.9 +2; 2 hollow_priest @4 +3; 2 voidplate @4 +3; 8 rift_hound @0.5 +3",
        "8 rift_hound @0.5; 5 voidplate @3.5 +3; 3 brood_mother @5 +4; 12 husk @0.8 +2; 4 wraith @1.6 +3",
        "8 shardwing @0.9; 12 husk @0.8 +2; 3 hollow_priest @4 +3; 4 voidplate @3.5 +3; 8 rift_hound @0.5 +3",
        "8 rift_sapper @2.0; 6 voidplate @3.0 +3; 3 brood_mother @5 +4; 14 husk @0.8 +2; 2 hollow_priest @4 +3",
        "10 shardwing @0.8; 16 husk @0.7 +2; 8 voidplate @3.0 +3; 8 rift_sapper @1.8 +3; 4 brood_mother @4 +4; 3 hollow_priest @4 +3; 8 wraith @1.3 +3",
    },

    -- Twilight: the Feral Wilds --------------------------------------
    misty_borderlands = {
        "8 wisp @0.4; 2 harpy @2 +3",
        "10 wisp @0.35; 3 harpy @1.5 +3",
        "1 golem; 10 wisp @0.35 +3",
        "4 harpy @1.2; 2 golem @3 +2; 8 wisp @0.3",
        "12 wisp @0.3; 2 golem @3 +2; 4 harpy @1.2 +2",
        "3 golem @3; 14 wisp @0.3 +2; 1 dragon +4",
        "6 harpy @1.0; 3 golem @3 +2; 12 wisp @0.3; 1 dragon +4",
        "16 wisp @0.25; 4 golem @2.5 +2; 5 harpy @1.0; 1 dragon +4",
        "4 golem @2.5; 8 harpy @0.9 +2; 16 wisp @0.25; 2 dragon @4 +4",
        "20 wisp @0.25; 5 golem @2.5 +2; 8 harpy @0.8; 2 dragon @4 +5",
    },
    ethereal_ruins = {
        "6 wisp @0.4 >1; 6 wisp @0.4 >2",
        "12 wisp @0.35 >2",
        "1 golem >1; 8 wisp @0.35 +2 >2; 1 harpy +2",
        "2 golem @3 >2; 10 wisp @0.3 >1; 2 harpy @2",
        "12 wisp @0.3 >1; 2 golem @3 +2 >2; 2 harpy @2",
        "3 golem @3 >1; 12 wisp @0.3 +2 >2; 3 harpy @1.5; 1 dragon +4",
        "4 harpy @1.2 >2; 3 golem @3 >1; 14 wisp @0.3 +2; 1 dragon +4",
        "16 wisp @0.25 >1; 4 golem @2.5 +2 >2; 5 harpy @1.0; 1 dragon +4",
        "4 golem @2.5 >2; 8 harpy @0.9 +2 >1; 16 wisp @0.25; 2 dragon @4 +4",
        "10 wisp @0.25 >1; 10 wisp @0.25 >2; 5 golem @2.5 +2; 6 harpy @0.9; 2 dragon @4 +4",
        "5 golem @2.5 >1; 8 harpy @0.8 +2 >2; 18 wisp @0.25; 2 dragon @4 +5",
        "20 wisp @0.2 >2; 6 golem @2.5 +2 >1; 8 harpy @0.8; 3 dragon @4 +5",
    },
    nexus_of_balance = {
        "6 wisp @0.4 >1; 6 wisp @0.4 >2",
        "12 wisp @0.35 >1",
        "1 golem >2; 8 wisp @0.35 +2 >1; 1 harpy +2",
        "2 golem @3 >1; 10 wisp @0.3 >2; 3 harpy @1.5",
        "12 wisp @0.3 >2; 2 golem @3 +2 >1; 2 harpy @2; 1 dragon +4",
        "3 golem @3 >2; 12 wisp @0.3 +2 >1; 3 harpy @1.5",
        "6 harpy @1.0 >1; 3 golem @3 >2; 14 wisp @0.3 +2; 1 dragon +4",
        "16 wisp @0.25 >2; 4 golem @2.5 +2 >1; 5 harpy @1.0; 1 dragon +4",
        "4 golem @2.5 >1; 8 harpy @0.9 +2 >2; 16 wisp @0.25; 2 dragon @4 +4",
        "10 wisp @0.25 >1; 10 wisp @0.25 >2; 5 golem @2.5 +2; 6 harpy @0.9; 2 dragon @4 +4",
        "5 golem @2.5 >2; 8 harpy @0.8 +2 >1; 18 wisp @0.25; 2 dragon @4 +5",
        "20 wisp @0.2 >1; 6 golem @2.5 +2 >2; 8 harpy @0.8; 2 dragon @4 +5",
        "6 golem @2.2 >1; 6 golem @2.2 >2; 10 harpy @0.7 +2; 3 dragon @4 +5",
        -- 13 waves: the Elder Dragon fight comes after the last (data/bosses.lua)
    },
    -- Map 4, the road out: from the north; the Unbound join from wave 6
    thornveil_hollow = {
        "12 wisp @0.35",
        "1 golem; 10 wisp @0.35 +2; 1 harpy +2",
        "2 golem @3; 12 wisp @0.3 +2; 2 harpy @1.5",
        "14 wisp @0.3; 2 golem @3 +2; 3 harpy @1.5",
        "3 golem @3; 12 wisp @0.3 +2; 3 harpy @1.5; 1 dragon +4",
        "6 harpy @1.0; 3 golem @3 +2; 12 wisp @0.3 +2; 4 wraith @1.8 +4",
        "16 wisp @0.25; 4 golem @2.5 +2; 4 harpy @1.0; 3 rift_sapper @3.0 +4; 1 dragon +4",
        "4 golem @2.5; 8 harpy @0.9 +2; 14 wisp @0.25; 6 wraith @1.6 +3",
        "16 wisp @0.25; 4 golem @2.5 +2; 6 harpy @0.9; 4 rift_sapper @2.5 +3; 5 wraith @1.6 +3; 1 dragon +4",
        "5 golem @2.5; 8 harpy @0.8 +2; 16 wisp @0.25; 8 wraith @1.5 +3; 2 dragon @4 +4",
        "18 wisp @0.2; 5 golem @2.5 +2; 6 harpy @0.8; 5 rift_sapper @2.2 +3; 6 wraith @1.5 +3; 2 dragon @4 +5",
        "6 golem @2.2; 10 harpy @0.7 +2; 16 wisp @0.2; 9 wraith @1.4 +3; 4 rift_sapper @2.5 +2; 2 dragon @4 +5",
        "20 wisp @0.2; 6 golem @2.2 +2; 10 harpy @0.7; 9 wraith @1.4 +3; 5 rift_sapper @2.2 +2; 3 dragon @4 +5",
        "22 wisp @0.2; 8 golem @2.0 +2; 10 harpy @0.7; 12 wraith @1.3 +3; 6 rift_sapper @2.0 +2; 3 dragon @3.5 +5",
    },

    -- Map 5, the road out: about half Unbound, rising through the waves
    rimeglass_ford = {
        "10 wisp @0.35 >1; 1 golem >2",
        "12 wisp @0.35 >1; 2 harpy @1.5 +2 >2",
        "5 husk @1.4 >2; 12 wisp @0.3 +2 >1",
        "2 golem @3; 6 husk @1.3 +3; 3 harpy @1.5",
        "14 wisp @0.3 >1; 6 husk @1.3 +2 >2; 1 dragon +4",
        "3 golem @3 >1; 8 rift_hound @0.7 +3 >2; 4 harpy @1.2",
        "14 wisp @0.25; 8 husk @1.2 +2; 4 shardwing @1.2 +3; 2 wraith @2.0 +3",
        "4 golem @2.5 >1; 6 harpy @1.0 >1; 10 rift_hound @0.6 +3 >2; 1 dragon +4",
        "8 husk @1.2 >1; 8 husk @1.2 >2; 16 wisp @0.25 +2; 2 voidplate @4 +4",
        "4 golem @2.5; 6 harpy @0.9; 8 shardwing @1.0 +3; 6 wraith @1.6 +3",
        "18 wisp @0.2 >1; 10 husk @1.1 +2 >2; 3 voidplate @4 +4; 2 dragon @4 +4",
        "5 golem @2.2; 12 rift_hound @0.5 +3; 8 shardwing @0.9 +3; 6 harpy @0.8",
        "12 husk @1.0 >2; 16 wisp @0.2 >1; 4 voidplate @3.5 +4; 8 wraith @1.4 +3",
        "6 golem @2.2 >1; 8 harpy @0.7 >1; 14 rift_hound @0.5 +3 >2; 10 shardwing @0.8 +3; 2 dragon @4 +5",
        "20 wisp @0.2; 14 husk @0.9 +2; 5 voidplate @3.5 +4; 10 wraith @1.3 +3; 12 rift_hound @0.5 +3; 3 dragon @3.5 +5",
    },

    -- Map 6, the road out: Unbound only
    whiteveil_pass = {
        "8 rift_hound @0.7",
        "8 husk @1.3; 4 rift_hound @0.7 +3",
        "4 shardwing @1.4; 6 husk @1.3 +2; 4 rift_hound @0.7 +2",
        "8 husk @1.2; 3 wraith @2.0 +3; 1 voidplate +4",
        "12 rift_hound @0.6; 4 shardwing @1.2 +2; 1 brood_mother +4",
        "8 husk @1.1; 5 wraith @1.8 +3; 2 voidplate @4 +3",
        "12 rift_hound @0.5; 1 hollow_priest +2; 6 shardwing @1.0 +3",
        "6 wraith @1.6; 3 voidplate @4 +3; 10 husk @1.0 +2; 1 brood_mother +4",
        "14 rift_hound @0.5; 8 shardwing @0.9 +2; 2 hollow_priest @4 +3; 6 husk @1.0 +3",
        "4 voidplate @3.5; 8 wraith @1.5 +3; 10 husk @0.9 +2; 2 brood_mother @5 +4",
        "16 rift_hound @0.45; 10 shardwing @0.8 +2; 2 hollow_priest @4 +3; 2 voidplate @4 +3",
        "10 wraith @1.4; 5 voidplate @3.5 +3; 3 brood_mother @5 +4; 12 husk @0.8 +2",
        "18 rift_hound @0.4; 12 shardwing @0.7 +2; 3 hollow_priest @4 +3; 4 voidplate @3.5 +3",
        "10 wraith @1.3; 6 voidplate @3.0 +3; 3 brood_mother @5 +4; 14 husk @0.8 +2; 2 hollow_priest @4 +3",
        "20 rift_hound @0.4; 14 shardwing @0.6 +2; 8 voidplate @3.0 +3; 12 wraith @1.2 +3; 4 brood_mother @4 +4; 3 hollow_priest @4 +3; 10 husk @0.7 +2",
    },

    -- The world: Frostmarch, maps 7 to 9 (Levels.WORLD). One script for every
    -- faction. Unbound only, a chosen mix on each map, always with Armored
    -- (Voidplate) and Warded (Shardwing) foes (docs/DESIGN.md section 1).

    -- Map 7: a siege on two roads. Sappers and Hollow Priests behind the line;
    -- no Wraith, no Brood Mother
    world_ancient_ruins = {
        "3 husk @1.5 >1; 3 husk @1.5 >2",
        "7 husk @1.3; 3 rift_hound @0.9 +3",
        "6 rift_hound @0.8; 6 husk @1.3 +2; 2 shardwing @1.5 +3",
        "8 husk @1.2; 2 rift_sapper @3.0 +3; 1 voidplate +4",
        "4 rift_hound @0.7 >1; 4 rift_hound @0.7 >2; 8 husk @1.1 +2; 1 hollow_priest +3",
        "1 voidplate; 10 husk @1.1 +2; 3 shardwing @1.3 +3",
        "8 rift_hound @0.7; 3 rift_sapper @2.5 +3; 8 husk @1.1 +2; 1 hollow_priest +3",
        "2 voidplate @5 >1; 2 voidplate @5 >2; 10 husk @1.0 +2",
        "5 shardwing @1.2; 9 rift_hound @0.7 +3; 10 husk @1.0 +2; 2 hollow_priest @4 +3",
        "3 voidplate @4; 4 rift_sapper @2.5 +2; 12 husk @1.0 +2; 1 hollow_priest +3",
        "6 rift_hound @0.6 >1; 6 rift_hound @0.6 >2; 12 husk @0.9 +2; 7 shardwing @1.0 +3; 3 voidplate @4",
        "4 voidplate @4; 15 husk @0.9 +2; 1 hollow_priest +3; 5 rift_sapper @2.5 +2",
        "18 rift_hound @0.45; 4 voidplate @4 +2; 13 shardwing @0.8 +2; 16 husk @0.8 +2",
        "9 husk @0.8 >1; 9 husk @0.8 >2; 7 voidplate @3.5 +2; 8 rift_sapper @2.0 +2; 3 hollow_priest @4 +3",
        "9 voidplate @3.0; 22 rift_hound @0.35 +2; 16 shardwing @0.7 +2; 16 husk @0.8 +2; 4 hollow_priest @4 +3",
        "10 husk @0.7 >1; 10 husk @0.7 >2; 11 voidplate @2.8 +2; 8 rift_sapper @2.0 +2; 24 rift_hound @0.35 +3; 4 hollow_priest @4 +3; 16 shardwing @0.7 +3",
    },

    -- Map 8: packs on one long road over open snow. Rift Hounds and Brood
    -- Mothers lead; no Wraith, Rift Sapper or Hollow Priest
    world_wilderness = {
        "6 rift_hound @0.9",
        "8 husk @1.3; 3 rift_hound @0.8 +3",
        "6 rift_hound @0.9; 7 husk @1.2 +2; 1 shardwing +3",
        "1 voidplate; 8 husk @1.2 +2; 1 brood_mother +3; 6 rift_hound @0.6 +3",
        "2 voidplate @4; 9 rift_hound @0.7 +2; 7 husk @1.2 +2",
        "2 brood_mother @5; 10 husk @1.1 +2; 3 shardwing @1.3 +3",
        "3 voidplate @4; 13 rift_hound @0.6 +2; 8 husk @1.1 +2",
        "3 brood_mother @5; 12 husk @1.0 +2; 8 rift_hound @0.5 +3; 4 shardwing @1.0 +2",
        "4 voidplate @3.5; 14 rift_hound @0.55 +2; 6 shardwing @1.1 +2",
        "5 voidplate @3.5; 4 brood_mother @4 +2; 14 husk @0.9 +2",
        "3 voidplate @4; 17 rift_hound @0.5 +2; 9 shardwing @1.0 +2; 14 husk @0.9 +2",
        "7 voidplate @3.0; 5 brood_mother @4 +2; 16 husk @0.8 +2; 8 shardwing @0.9 +2",
        "5 voidplate @3.0; 23 rift_hound @0.4 +2; 16 shardwing @0.7 +2; 3 brood_mother @5 +2",
        "9 voidplate @2.8; 7 brood_mother @4 +2; 18 husk @0.7 +2; 12 rift_hound @0.4 +2",
        "9 voidplate @2.8; 30 rift_hound @0.3 +2; 20 shardwing @0.6 +2; 18 husk @0.7 +2",
        "12 voidplate @2.5; 24 rift_hound @0.35 +2; 9 brood_mother @3.0 +3; 20 shardwing @0.6 +2; 22 husk @0.6 +2; 14 rift_hound @0.3 +2",
    },

    -- Map 9: what the veils hide. Wraiths from the first waves, on both
    -- roads; no Rift Hound, Rift Sapper or Brood Mother
    world_veiled_heights = {
        "8 husk @1.4; 2 wraith @2.0 +3",
        "8 husk @1.3; 4 wraith @2.0 +3",
        "6 wraith @1.8; 8 husk @1.2 +2; 2 shardwing @1.5 +3",
        "1 voidplate; 10 husk @1.2 +2; 4 shardwing @1.2 +3",
        "9 wraith @1.6; 1 hollow_priest +2; 8 husk @1.1 +2; 2 voidplate @4",
        "3 voidplate @4; 12 husk @1.0 +2; 6 shardwing @1.1 +3",
        "5 wraith @1.6 >1; 5 wraith @1.6 >2; 2 hollow_priest @4 +2; 10 husk @1.0 +2",
        "5 voidplate @3.5; 14 husk @0.9 +2; 9 shardwing @1.0 +3",
        "4 voidplate @3.5; 12 wraith @1.4 +2; 2 hollow_priest @4 +2; 12 husk @0.9 +2",
        "6 voidplate @3.5; 14 husk @0.9 +2; 13 shardwing @0.8 +2; 8 wraith @1.4 +2",
        "4 voidplate @3.5; 8 wraith @1.3 >1; 8 wraith @1.3 >2; 3 hollow_priest @4 +2; 16 husk @0.8 +2",
        "9 voidplate @3.0; 18 husk @0.8 +2; 15 shardwing @0.7 +2; 8 wraith @1.3 +2",
        "8 voidplate @3.0; 20 wraith @1.1 +2; 4 hollow_priest @4 +2; 18 husk @0.7 +2",
        "11 voidplate @2.8; 18 shardwing @0.6 +2; 16 wraith @1.1 +2; 18 husk @0.7 +2; 4 hollow_priest @4 +2",
        "13 voidplate @2.5; 14 wraith @1.0 >1; 14 wraith @1.0 >2; 5 hollow_priest @3.5 +2; 22 husk @0.6 +2; 20 shardwing @0.6 +2",
        -- 15 waves: the Veil Matron fight comes after the last (data/bosses.lua)
    },

    -- The world: Emberwaste, maps 10 to 12 -------------------------------

    -- Map 10: out of the smoke. Rift Hounds and Wraiths on two roads that
    -- stay apart until late; no Rift Sapper, Brood Mother or Hollow Priest
    world_cinder_fields = {
        "3 husk @1.5 >1; 3 husk @1.5 >2",
        "7 husk @1.4; 2 rift_hound @1.0 +3",
        "2 wraith @2.0 >1; 2 wraith @2.0 >2; 6 husk @1.3 +2",
        "5 rift_hound @0.8; 8 husk @1.2 +2; 1 shardwing +3",
        "1 voidplate; 9 husk @1.2 +2; 4 wraith @1.8 +3",
        "4 rift_hound @0.7 >1; 4 rift_hound @0.7 >2; 9 husk @1.1 +2; 2 shardwing @1.5 +2",
        "2 voidplate @4; 6 wraith @1.6 +2; 9 husk @1.1 +2",
        "10 rift_hound @0.6; 10 husk @1.0 +2; 4 shardwing @1.2 +3",
        "3 voidplate @4; 11 husk @1.0 +2; 7 wraith @1.5 +2",
        "3 voidplate @4; 13 rift_hound @0.55 +2; 6 shardwing @1.1 +2; 11 husk @0.9 +2",
        "6 wraith @1.4 >1; 6 wraith @1.4 >2; 13 husk @0.9 +2; 4 voidplate @3.5 +2",
        "7 voidplate @3.0; 20 rift_hound @0.45 +2; 14 husk @0.8 +2",
        "6 voidplate @3.0; 14 shardwing @0.8 +2; 14 wraith @1.2 +2; 14 husk @0.8 +2",
        "8 voidplate @3.0; 12 rift_hound @0.4 >1; 12 rift_hound @0.4 >2; 16 husk @0.8 +2; 8 shardwing @0.9 +2",
        "9 voidplate @2.8; 20 wraith @1.0 +2; 18 husk @0.7 +2",
        "10 voidplate @2.8; 28 rift_hound @0.35 +2; 18 shardwing @0.6 +2; 16 husk @0.7 +2",
        "11 voidplate @2.5; 10 wraith @1.1 >1; 10 wraith @1.1 >2; 20 rift_hound @0.35 +2; 20 husk @0.6 +2; 16 shardwing @0.7 +2",
    },

    -- Map 11: the tombs. Hollow Priests and Brood Mothers behind the line.
    -- The keep is mid-field, so a flyer has about half the usual way: few
    -- Shardwings. No Wraith, Rift Hound or Rift Sapper
    world_cairn_of_kings = {
        "3 husk @1.5 >1; 3 husk @1.5 >2",
        "7 husk @1.4; 1 hollow_priest +3",
        "8 husk @1.3; 1 brood_mother +3",
        "2 voidplate @5; 9 husk @1.2 +2",
        "2 brood_mother @5; 9 husk @1.1 +2; 1 hollow_priest +3",
        "3 voidplate @4; 10 husk @1.1 +2; 1 shardwing +3",
        "3 brood_mother @4; 11 husk @1.0 +2; 1 hollow_priest +3",
        "2 voidplate @4 >1; 2 voidplate @4 >2; 12 husk @1.0 +2; 2 shardwing @1.6 +2",
        "5 brood_mother @4; 2 voidplate @4 +2; 13 husk @0.9 +2; 2 hollow_priest @4 +2",
        "7 voidplate @3.5; 16 husk @0.8 +2; 3 shardwing @1.5 +2",
        "3 brood_mother @4 >1; 3 brood_mother @4 >2; 16 husk @0.8 +2; 3 hollow_priest @4 +2",
        "8 voidplate @3.0; 18 husk @0.8 +2; 5 shardwing @1.3 +2",
        "8 brood_mother @3.5; 5 voidplate @3.5 +2; 16 husk @0.8 +2; 3 hollow_priest @4 +2",
        "10 voidplate @3.0; 20 husk @0.7 +2; 7 shardwing @1.1 +2; 2 hollow_priest @4 +2",
        "10 brood_mother @3.0; 7 voidplate @3.0 +2; 20 husk @0.7 +2; 4 hollow_priest @4 +2",
        "12 voidplate @2.8; 10 shardwing @1.0 +2; 24 husk @0.6 +2; 3 hollow_priest @4 +2",
        "6 voidplate @2.8 >1; 7 voidplate @2.8 >2; 11 brood_mother @2.8 +2; 24 husk @0.6 +2; 5 hollow_priest @3.5 +2; 10 shardwing @1.0 +2",
    },

    -- Map 12: they come for the wards. Rift Sappers from wave 2 on one very
    -- long road; no Wraith or Hollow Priest
    world_broken_wardline = {
        "6 husk @1.5",
        "7 husk @1.3; 1 rift_sapper +3",
        "4 rift_hound @0.9; 8 husk @1.2 +2; 1 rift_sapper +2",
        "1 voidplate; 9 husk @1.2 +2; 2 shardwing @1.4 +2",
        "1 rift_sapper; 1 brood_mother +2; 9 husk @1.1 +2",
        "3 voidplate @4; 10 rift_hound @0.6 +2; 10 husk @1.0 +2",
        "3 rift_sapper @3.0; 3 voidplate @4 +2; 11 husk @1.0 +2; 4 shardwing @1.2 +2",
        "3 brood_mother @4; 13 rift_hound @0.55 +2; 2 rift_sapper @3.0 +2; 11 husk @1.0 +2",
        "7 voidplate @3.0; 16 husk @0.8 +2; 10 shardwing @0.9 +2",
        "7 rift_sapper @2.2; 5 voidplate @3.0 +2; 16 husk @0.8 +2; 4 brood_mother @4 +2",
        "7 voidplate @3.0; 24 rift_hound @0.4 +2; 14 husk @0.8 +2; 12 shardwing @0.8 +2",
        "8 rift_sapper @2.0; 7 brood_mother @3.5 +2; 18 husk @0.7 +2; 5 voidplate @3.0 +2",
        "10 voidplate @2.8; 26 rift_hound @0.35 +2; 16 shardwing @0.7 +2; 6 rift_sapper @2.2 +2",
        "10 rift_sapper @1.8; 9 voidplate @2.8 +2; 20 husk @0.7 +2; 7 brood_mother @3.5 +2",
        "12 voidplate @2.5; 30 rift_hound @0.3 +2; 20 shardwing @0.6 +2; 20 husk @0.6 +2",
        "13 voidplate @2.5; 11 rift_sapper @1.8 +2; 9 brood_mother @3.0 +2; 26 rift_hound @0.3 +2; 24 husk @0.6 +2; 20 shardwing @0.6 +2",
        -- 16 waves: the Riftbreaker fight comes after the last (data/bosses.lua)
    },

    -- The world: Mirefen, maps 13 to 15 ----------------------------------

    -- Map 13: from both sides. West and east at once, then one winding road.
    -- The keep is mid-field, so a flyer has about 19 units, not 32: few
    -- Shardwings. No Wraith or Rift Sapper
    world_reedwater_causeway = {
        "3 husk @1.5 >1; 3 husk @1.5 >2",
        "4 husk @1.3 >1; 4 husk @1.3 >2; 2 rift_hound @1.0 +3",
        "3 rift_hound @0.8 >1; 3 rift_hound @0.8 >2; 8 husk @1.2 +2",
        "1 voidplate >1; 1 voidplate >2; 9 husk @1.2 +2; 1 hollow_priest +2",
        "2 brood_mother @4; 10 husk @1.1 +2; 1 hollow_priest +2",
        "6 rift_hound @0.6 >1; 6 rift_hound @0.6 >2; 10 husk @1.0 +2; 1 hollow_priest +2",
        "2 voidplate @4 >1; 2 voidplate @4 >2; 12 husk @1.0 +2; 2 shardwing @1.6 +2",
        "4 brood_mother @4; 12 husk @0.9 +2; 10 rift_hound @0.5 +3; 1 hollow_priest +2",
        "5 voidplate @3.0; 14 husk @0.9 +2; 3 hollow_priest @4 +2",
        "10 rift_hound @0.45 >1; 10 rift_hound @0.45 >2; 14 husk @0.8 +2; 4 shardwing @1.3 +2",
        "7 brood_mother @3.5; 5 voidplate @3.5 +2; 16 husk @0.8 +2; 2 hollow_priest @4 +2",
        "11 rift_hound @0.4 >1; 11 rift_hound @0.4 >2; 6 voidplate @3.5 +2; 15 husk @0.8 +2; 3 hollow_priest @4 +2",
        "4 voidplate @3.0 >1; 4 voidplate @3.0 >2; 22 rift_hound @0.4 +2; 16 husk @0.8 +2; 5 shardwing @1.2 +2",
        "8 brood_mother @3.5; 6 voidplate @3.0 +2; 18 husk @0.7 +2; 4 hollow_priest @4 +2",
        "5 voidplate @3.0 >1; 5 voidplate @3.0 >2; 26 rift_hound @0.35 +2; 18 husk @0.7 +2; 7 shardwing @1.1 +2",
        "10 brood_mother @3.0; 8 voidplate @3.0 +2; 20 husk @0.7 +2; 5 hollow_priest @3.5 +2",
        "6 voidplate @2.8 >1; 6 voidplate @2.8 >2; 30 rift_hound @0.3 +2; 20 husk @0.6 +2; 9 shardwing @1.0 +2",
        "6 voidplate @2.5 >1; 6 voidplate @2.5 >2; 11 brood_mother @2.8 +2; 24 husk @0.6 +2; 5 hollow_priest @3.5 +2; 16 rift_hound @0.35 +2; 8 shardwing @1.1 +2",
    },

    -- Map 14: thicker than anywhere. Husks in crowds, Wraiths and Rift
    -- Sappers between the houses, on three roads. Shardwings come in by the
    -- first two: from the third it is only 14 units to the keep. No Rift
    -- Hound or Hollow Priest
    world_drowned_streets = {
        "6 husk @1.6",
        "9 husk @1.4",
        "10 husk @1.2; 1 wraith +3",
        "12 husk @1.1; 1 rift_sapper +2",
        "1 voidplate; 12 husk @1.1 +2; 2 wraith @1.8 +2",
        "1 brood_mother; 14 husk @1.0 +2; 1 shardwing +2 >1",
        "2 voidplate @4; 14 husk @1.0 +2; 1 rift_sapper +2",
        "1 wraith >1; 1 wraith >2; 1 wraith >3; 16 husk @0.9 +2; 1 shardwing +2 >2",
        "3 brood_mother @4; 16 husk @0.9 +2; 2 rift_sapper @3.0 +2",
        "3 voidplate @4; 16 husk @0.9 +2; 3 wraith @1.8 +2",
        "6 husk @0.9 >1; 6 husk @0.9 >2; 6 husk @0.9 >3; 3 rift_sapper @2.5 +2; 3 brood_mother @4 +2; 1 shardwing +2 >1",
        "4 voidplate @3.5; 6 wraith @1.6 +2; 19 husk @0.8 +2",
        "5 brood_mother @4; 4 rift_sapper @2.5 +2; 20 husk @0.8 +2; 2 shardwing @1.5 +2 >2",
        "6 voidplate @3.5; 23 husk @0.7 +2; 8 wraith @1.4 +2",
        "8 husk @0.7 >1; 8 husk @0.7 >2; 8 husk @0.7 >3; 6 rift_sapper @2.2 +2; 7 brood_mother @3.5 +2; 3 shardwing @1.3 +2 >1",
        "9 voidplate @2.8; 14 wraith @1.1 +2; 30 husk @0.5 +2; 5 rift_sapper @2.0 +2",
        "10 brood_mother @2.8; 32 husk @0.5 +2; 6 shardwing @1.0 +2 >1; 7 voidplate @2.8 +2",
        "11 voidplate @2.5; 10 brood_mother @2.8 +2; 12 husk @0.6 >1; 12 husk @0.6 >2; 12 husk @0.6 >3; 16 wraith @1.0 +2; 8 rift_sapper @1.8 +2; 4 shardwing @1.0 +2 >1; 4 shardwing @1.0 +2 >2",
    },

    -- Map 15: the court of the last king, out of the Rift mid-field on one
    -- very long road. A flyer has about 18 units to the keep, so few
    -- Shardwings. No Brood Mother
    world_hollow_throne = {
        "8 husk @1.4",
        "8 husk @1.2; 4 rift_hound @0.9 +2",
        "1 voidplate; 9 husk @1.2 +2; 2 wraith @2.0 +2",
        "1 hollow_priest; 11 husk @1.1 +2; 1 rift_sapper +2",
        "3 voidplate @4; 10 rift_hound @0.6 +2; 11 husk @1.0 +2",
        "8 wraith @1.5; 12 husk @1.0 +2; 3 rift_sapper @2.5 +2; 2 voidplate @4 +2",
        "3 hollow_priest @4; 4 voidplate @4 +2; 15 husk @0.9 +2; 2 shardwing @1.5 +2",
        "7 voidplate @3.0; 18 rift_hound @0.45 +2; 14 husk @0.8 +2; 3 rift_sapper @2.5 +2",
        "14 wraith @1.2; 5 voidplate @3.0 +2; 16 husk @0.8 +2; 3 hollow_priest @4 +2",
        "4 hollow_priest @4; 6 rift_sapper @2.0 +2; 20 husk @0.7 +2; 5 voidplate @3.5 +2; 4 shardwing @1.3 +2",
        "9 voidplate @3.0; 26 rift_hound @0.35 +2; 10 wraith @1.2 +2; 16 husk @0.7 +2",
        "9 voidplate @3.0; 14 wraith @1.1 +2; 22 husk @0.7 +2; 4 hollow_priest @4 +2; 7 shardwing @1.1 +2",
        "11 voidplate @2.8; 9 rift_sapper @1.8 +2; 18 wraith @1.0 +2; 20 husk @0.6 +2",
        "30 rift_hound @0.3; 12 voidplate @2.8 +2; 8 rift_sapper @1.8 +2; 22 husk @0.6 +2; 8 shardwing @1.0 +2",
        "13 voidplate @2.5; 20 wraith @0.9 +2; 10 rift_sapper @1.8 +2; 24 husk @0.6 +2; 5 hollow_priest @3.5 +2",
        "15 voidplate @2.5; 28 rift_hound @0.3 +2; 20 wraith @0.9 +2; 26 husk @0.5 +2; 10 rift_sapper @1.8 +2; 10 shardwing @1.0 +2; 6 hollow_priest @3.5 +2",
    },
}

-- One group: "6 zombie @0.8 +3 >2" -> { type, count, gap, wait, lane }
local function parseGroup(text)
    local count, kind, rest = text:match("^%s*(%d+)%s+([%a_]+)(.*)$")
    if not count then return nil, "bad group: " .. text end
    local g = { type = kind, count = tonumber(count) }
    for tok in rest:gmatch("%S+") do
        local sign, num = tok:match("^([@%+>])([%d%.]+)$")
        if not sign then return nil, "bad option '" .. tok .. "' in: " .. text end
        num = tonumber(num)
        if sign == "@" then g.gap = num
        elseif sign == "+" then g.wait = num
        else g.lane = math.floor(num) end
    end
    return g
end

-- Groups of one wave string
function Waves.parse(text)
    local groups = {}
    for part in (text .. ";"):gmatch("([^;]*);") do
        if part:match("%S") then
            local g, err = parseGroup(part)
            if not g then return nil, err end
            groups[#groups + 1] = g
        end
    end
    return groups
end

-- The old formula, for levels without a script: groups of three of each
-- ground foe (zombies, skeletons, orcs, then necromancers from wave 5),
-- extras cycling through them, and from wave 8 dragons at the end.
function Waves.generated(n)
    local out = {}
    local baseCount = 5 + math.floor(n * 1.5)
    local ground = { "zombie", "skeleton", "orc" }
    if n >= 5 then ground[#ground + 1] = "necromancer" end
    local dragons = n >= 8 and (1 + math.floor((n - 8) / 2)) or 0
    for i = 1, baseCount - dragons do
        out[#out + 1] = (i <= 3 * #ground) and ground[math.ceil(i / 3)] or ground[(i - 1) % #ground + 1]
    end
    for _ = 1, dragons do out[#out + 1] = "dragon" end
    return out
end

function Waves.hasScript(levelId)
    return levelId ~= nil and Waves.SCRIPTS[levelId] ~= nil
end

-- How many waves a level's script has (nil without one)
function Waves.count(levelId)
    local s = levelId and Waves.SCRIPTS[levelId]
    return s and #s or nil
end

-- The spawn queue for wave n: entries { t = type, d = seconds after the
-- previous foe, l = entrance or nil (take turns) }. Past the end of a
-- script (endless play, tests), the last wave repeats.
function Waves.queue(levelId, n)
    local script = levelId and Waves.SCRIPTS[levelId]
    local out = {}
    if not script then
        for _, t in ipairs(Waves.generated(n)) do out[#out + 1] = { t = t, d = Waves.GAP } end
        return out
    end
    local groups = assert(Waves.parse(script[math.max(1, math.min(n, #script))]))
    for _, g in ipairs(groups) do
        local gap = g.gap or Waves.GAP
        for i = 1, g.count do
            out[#out + 1] = { t = g.type, d = (i == 1) and (g.wait or gap) or gap, l = g.lane }
        end
    end
    return out
end

-- Foe types of wave n, in order (previews, tests)
function Waves.types(levelId, n)
    local out = {}
    for _, e in ipairs(Waves.queue(levelId, n)) do out[#out + 1] = e.t end
    return out
end

-- Who comes to a level, in order of first sighting: { { type, first } }
-- (first = the wave it first appears in). Levels without a script use
-- the generator, read over `waves` waves.
function Waves.roster(levelId, waves)
    local n = Waves.count(levelId) or waves or 10
    local out, seen = {}, {}
    for w = 1, n do
        for _, t in ipairs(Waves.types(levelId, w)) do
            if not seen[t] then
                seen[t] = true
                out[#out + 1] = { type = t, first = w }
            end
        end
    end
    return out
end

-- Every script parses, names known foes and real entrances, and has as many
-- waves as its level. Returns a list of problems (empty when all is well).
function Waves.validate(Levels, foeTypes)
    local problems = {}
    for id, script in pairs(Waves.SCRIPTS) do
        local level = Levels.get(id)
        if not level then
            problems[#problems + 1] = id .. ": no such level"
        else
            if #script ~= level.waves then
                problems[#problems + 1] = string.format("%s: %d waves scripted, level has %d", id, #script, level.waves)
            end
            local lanes = Levels.entrances(level)
            for w, text in ipairs(script) do
                local groups, err = Waves.parse(text)
                if not groups then
                    problems[#problems + 1] = id .. " wave " .. w .. ": " .. err
                else
                    for _, g in ipairs(groups) do
                        if foeTypes and not foeTypes[g.type] then
                            problems[#problems + 1] = id .. " wave " .. w .. ": unknown foe " .. g.type
                        end
                        if g.lane and (g.lane < 1 or g.lane > lanes) then
                            problems[#problems + 1] = id .. " wave " .. w .. ": entrance " .. g.lane .. " of " .. lanes
                        end
                    end
                end
            end
        end
    end
    return problems
end

return Waves
