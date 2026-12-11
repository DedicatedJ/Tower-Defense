-- Presentation data for factions and heroes: display titles, card blurbs
-- and hero portraits. Gameplay data stays in data/factions.lua.
--
-- Hero portraits: one painted portrait per hero in data/heroes.lua.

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
    galahad  = "assets/hero images/radiant order/Galahad/Sir Galahad.jpg",
    celestia = "assets/hero images/radiant order/Celestia/Lady Celestia.jpg",
    malachi  = "assets/hero images/shadow covenant/Malachi/Malachi.jpg",
    morgana  = "assets/hero images/shadow covenant/Morgana/Morgana.jpg",
    zephyr   = "assets/hero images/twilight balance/Zephyr/Zephyr.jpg",
    lyra     = "assets/hero images/twilight balance/Lyra/Lyra.jpg",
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
    if id and not FactionArt.portraits[id] then
        id = require('data.heroes').legacy[id] or id
    end
    return id and FactionArt.portraits[id] or nil
end

return FactionArt
