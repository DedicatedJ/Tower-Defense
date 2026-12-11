-- Presentation data for factions and heroes: display titles, card blurbs
-- and hero portraits. Gameplay data stays in data/factions.lua.
--
-- Hero portraits: the painted portraits in assets/hero images/ are named
-- after the heroes in systems/faction.lua (Sir Galahad, Malachi, ...), but
-- the playable heroes come from data/factions.lua (paladin, necromancer, ...).
-- Each playable hero is matched to the portrait whose hero shares its
-- abilities:
--   paladin      -> Sir Galahad  (both have Holy Light and Divine Shield)
--   necromancer  -> Malachi      (both have Soul Harvest)
--   balance_mage -> Lyra         (Equilibrium / Equilibrium Wave)
--   dream_walker -> Zephyr       (Dream Shift / Dusk Shift)
-- Lady Celestia and Morgana have no playable hero in data/factions.lua yet.

local FactionArt = {}

-- Fixed display order on the faction screen
FactionArt.order = { "radiant", "shadow", "twilight" }

FactionArt.factions = {
    radiant = {
        title = "Radiant Order",
        blurb = "Holy warriors of light and order. Shields and healing hold the line.",
        sigil = "radiant",
    },
    shadow = {
        title = "Shadow Covenant",
        blurb = "Dark magic and chaos. Drain their life and let the darkness linger.",
        sigil = "shadow",
    },
    twilight = {
        title = "Twilight Balance",
        blurb = "Balance and harmony. Fields that bend any battle your way.",
        sigil = "twilight",
    },
}

FactionArt.portraits = {
    paladin      = "assets/hero images/radiant order/Galahad/Sir Galahad.jpg",
    necromancer  = "assets/hero images/shadow covenant/Malachi/Malachi.jpg",
    balance_mage = "assets/hero images/twilight balance/Lyra/Lyra.jpg",
    dream_walker = "assets/hero images/twilight balance/Zephyr/Zephyr.jpg",
}

-- Display title for a faction id or table ("radiant" -> "Radiant Order").
function FactionArt.title(faction)
    local id = type(faction) == "table" and faction.id or faction
    local art = id and FactionArt.factions[id]
    if art then return art.title end
    if type(faction) == "table" and faction.name then return faction.name end
    return id and tostring(id) or "Unknown"
end

-- Portrait path for a hero id or table, or nil.
function FactionArt.portrait(hero)
    local id = type(hero) == "table" and hero.id or hero
    return id and FactionArt.portraits[id] or nil
end

return FactionArt
