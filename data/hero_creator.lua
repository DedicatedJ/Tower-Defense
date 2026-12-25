-- What the hero creator offers (states/hero_creator.lua): classes, looks,
-- hair and abilities (owner, 2026-12-25). systems/custom_hero.lua turns the
-- choices into a champion like those in data/heroes.lua.
--
-- Built one faction and one class at a time: the Radiant tank is first. A
-- class with no looks under its faction shows as not ready.

local Creator = {}

Creator.MAX_NAME = 16
Creator.OPENS_AFTER = 3        -- the faction's map whose boss opens it (owner)

Creator.classes = { "tank", "healer", "bard", "melee", "ranged" }

-- start: the numbers a new hero of the class starts from; the tank's are Sir
-- Galahad's. text: what the class does, and the champion's description.
Creator.start = {
    tank = {
        health = 480, hold = 3, strike = "slash",
        attack = { damage = 24, range = 80, interval = 0.8 },
        color = { 1.0, 0.86, 0.45 },
        text = "Stands in the road, holds foes there and takes the blows.",
    },
}

-- Three looks each for a man and a woman; a figure is
-- <faction>_<class>_<m|f><look> (sprites/heroes, assets/heroes/custom)
Creator.looks = {
    radiant = { tank = { "Shield knight", "Hammer knight", "Gate warden" } },
}

-- Classes that speak their faction's lines (Story.world.lines) on the Victory
-- scroll of maps 7 to 15; the others stay silent until the owner approves
-- theirs. A look by its number may have its own words for a map: the Hammer
-- knight has no shield (owner, 2026-12-25)
Creator.worldLines = {
    radiant = { tank = {
        [2] = {
            [10] = "Heat makes the hammer heavy. Carry it anyway.",
            [15] = "It is over. Rest the hammer.",
        },
    } },
}

Creator.sexes = { { id = "m", name = "Male" }, { id = "f", name = "Female" } }
Creator.hair = { { id = "short", name = "Short" }, { id = "med", name = "Medium" }, { id = "long", name = "Long" } }
Creator.shades = { { id = "dark", name = "Dark" }, { id = "medium", name = "Medium" }, { id = "light", name = "Light" } }

-- One pick per key. from: that champion's ability on the same key; the class
-- is the same in every faction, so all its champions' abilities are offered.
-- The rest are new, in the form of data/heroes.lua.
Creator.abilities = {
    tank = {
        {
            { from = "galahad" }, { from = "ossian" }, { from = "zephyr" },
            {
                id = "shoulder_charge", name = "Shoulder Charge", cooldown = 14,
                description = "45 damage to the 4 nearest foes; foes near him walk 40% slower for 3 seconds.",
                effects = { { kind = "strike", damage = 45, radius = 110, count = 4 },
                    { kind = "slow", amount = 0.4, time = 3, radius = 110 } },
            },
        },
        {
            { from = "galahad" }, { from = "ossian" }, { from = "zephyr" },
            {
                id = "hold_the_gate", name = "Hold the Gate", cooldown = 24,
                description = "He takes 50% less damage for 8 seconds; 30 damage to nearby foes.",
                effects = { { kind = "ward", cut = 0.5, time = 8 }, { kind = "nova", damage = 30, radius = 110 } },
            },
        },
        {
            { from = "galahad" }, { from = "ossian" }, { from = "zephyr" },
            {
                id = "last_stand", name = "Last Stand", cooldown = 50,
                description = "Restores 2 lives, stuns nearby foes for 2 seconds; he takes 40% less damage for 8 seconds.",
                effects = { { kind = "mend", lives = 2 }, { kind = "stun", time = 2, radius = 150 },
                    { kind = "ward", cut = 0.4, time = 8 } },
            },
        },
    },
}

-- The dice's suggestions
Creator.names = {
    m = { "Aldwin", "Bertram", "Cedric", "Doran", "Emeric", "Fulk", "Godric", "Hadrian", "Leofric", "Osric", "Rainald", "Wystan" },
    f = { "Adela", "Brunhild", "Edith", "Freya", "Gisela", "Hilda", "Maude", "Oriel", "Rosamund", "Sigrid", "Thea", "Winifred" },
}

return Creator
