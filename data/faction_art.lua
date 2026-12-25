-- Presentation data for factions and heroes: display titles, faction card
-- facts and scenes, and hero portraits. Gameplay data stays in
-- data/factions.lua; the cards' lore line is data/story.lua (select).
--
-- faces  the darkness the Rift turns on that land (docs/DESIGN.md section 7)
-- road   the biome its road out crosses, maps 4 to 6 (section 1; working names)
-- scene  painted card scene (art/manifest.md, 29_scene_*)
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
        faces = "the Restless Dead",
        road = "the Emberwaste",
        scene = "sprites/ui/factions/radiant.jpg",
    },
    shadow = {
        title = "Shadow Covenant",
        blurb = "Dark magic and chaos. Drain their life and let the darkness linger.",
        sigil = "shadow",
        faces = "the Iron Warband",
        road = "the Mirefen",
        scene = "sprites/ui/factions/shadow.jpg",
    },
    twilight = {
        title = "Twilight Balance",
        blurb = "Balance and harmony. Fields that bend any battle your way.",
        sigil = "twilight",
        faces = "the Feral Wilds",
        road = "the Frostmarch",
        scene = "sprites/ui/factions/twilight.jpg",
    },
}

FactionArt.portraits = {
    galahad  = "assets/heroes/galahad.jpg",
    celestia = "assets/heroes/celestia.jpg",
    malachi  = "assets/heroes/malachi.jpg",
    morgana  = "assets/heroes/morgana.jpg",
    zephyr   = "assets/heroes/zephyr.jpg",
    lyra     = "assets/heroes/lyra.jpg",
    -- painted 2026-12-18 and 2026-12-19 (owner approved)
    vesper    = "assets/heroes/vesper.jpg",
    seraphiel = "assets/heroes/seraphiel.jpg",
    ossian    = "assets/heroes/ossian.jpg",
    rowan     = "assets/heroes/rowan.jpg",
    -- painted 2026-12-24
    cassia    = "assets/heroes/cassia.jpg",
    torren    = "assets/heroes/torren.jpg",
}

-- Champions built before their art (owner: no art until a credit count is
-- approved). Screens draw the faction's sigil, the battle the token with the
-- champion's initial. None pending since 2026-12-19.
FactionArt.artPending = {}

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
    if hero == "custom" then hero = require('data.heroes').get(hero) end
    if type(hero) == "table" and hero.portrait then return hero.portrait end   -- the player's own champion
    local id = type(hero) == "table" and hero.id or hero
    if id and not FactionArt.portraits[id] then
        id = require('data.heroes').legacy[id] or id
    end
    return id and FactionArt.portraits[id] or nil
end

return FactionArt
