-- Deeds (achievements). Earned once per player (not per campaign), kept in
-- save/achievements.json; each pays crowns into the campaign that earned it
-- (systems/treasury.lua). The battle (states/game.lua) reports events:
--
--   Achievement.notify(game, event)  -> list of deeds earned by this event
--     events: "tower_placed", "tower_upgraded", "gold", "wave_cleared",
--             "victory", "cast"
--   Achievement.list()                -> definitions, easiest first
--   Achievement.isEarned(id)
--   Achievement.progress(id)          -> value, target (nil when the deed
--                                        has no counter)
--
-- Icons: sprites/ui/achievements/<id>.png.

local json = require 'utils.json'

local Achievement = {}

Achievement.FILE = "save/achievements.json"

local DEFS = {
    { id = "first_tower", title = "First Tower", description = "Raise your first tower", crowns = 25 },
    { id = "wave_survivor", title = "Wave Survivor", description = "Hold 5 waves in one battle", crowns = 40 },
    { id = "perfect_wave", title = "Perfect Defense", description = "Win a battle without losing a life", crowns = 60 },
    { id = "tower_master", title = "Tower Master", description = "Have 10 towers on the field at once", crowns = 80,
      target = 10, stat = "bestTowers" },
    { id = "resource_king", title = "Resource King", description = "Hold 1000 gold at once", crowns = 80,
      target = 1000, stat = "bestGold" },
    { id = "tower_synergy", title = "Tower Synergy",
      description = "Field every tower your faction builds at rank II or higher in one battle", crowns = 100 },
    { id = "hero_legend", title = "Hero Legend", description = "Cast 50 champion abilities", crowns = 120,
      target = 50, stat = "casts" },
    { id = "faction_master", title = "Faction Master", description = "Win a battle with each faction", crowns = 200,
      target = 3, stat = "factionWins" },
}
local BY_ID = {}
for i, d in ipairs(DEFS) do
    d.order = i
    d.icon = "sprites/ui/achievements/" .. d.id .. ".png"
    BY_ID[d.id] = d
end

local state -- { earned = { id = time }, stats = { ... } }

local function load()
    if state then return state end
    state = { earned = {}, stats = {} }
    local raw = love.filesystem.getInfo(Achievement.FILE) and love.filesystem.read(Achievement.FILE)
    if raw then
        local ok, data = pcall(json.decode, raw)
        if ok and type(data) == "table" then
            state.earned = type(data.earned) == "table" and data.earned or {}
            state.stats = type(data.stats) == "table" and data.stats or {}
        end
    end
    state.stats.factions = type(state.stats.factions) == "table" and state.stats.factions or {}
    return state
end

local function save()
    love.filesystem.createDirectory("save")
    local ok, err = pcall(function()
        love.filesystem.write(Achievement.FILE, json.encode(state))
    end)
    if not ok then print("Achievements: save failed: " .. tostring(err)) end
end

-- Forget the cached state (tests, or after the file is removed)
function Achievement.reload()
    state = nil
    return load()
end

function Achievement.list()
    return DEFS
end

function Achievement.get(id)
    return BY_ID[id]
end

function Achievement.isEarned(id)
    return load().earned[id] ~= nil
end

function Achievement.progress(id)
    local d = BY_ID[id]
    if not d or not d.target then return nil end
    local s = load().stats
    local v
    if d.stat == "factionWins" then
        v = 0
        for _ in pairs(s.factions) do v = v + 1 end
    else
        v = s[d.stat] or 0
    end
    return math.min(v, d.target), d.target
end

local function earn(id, out)
    local st = load()
    if st.earned[id] then return end
    st.earned[id] = os.time()
    local d = BY_ID[id]
    local paid = false
    local okT, Treasury = pcall(require, 'systems.treasury')
    if okT and Treasury.grant then paid = Treasury.grant(d.crowns) end
    out[#out + 1] = { def = d, paid = paid }
end

local function raise(stat, value)
    local s = load().stats
    if value > (s[stat] or 0) then
        s[stat] = value
        return true
    end
    return false
end

-- True when every tower type the battle offers stands at rank II or more
local function allRanked(game)
    local need = 0
    for id in pairs(game.towerData or {}) do
        need = need + 1
        local found = false
        for _, t in ipairs(game.towers or {}) do
            if t.id == id and (t.level or 1) >= 2 then found = true; break end
        end
        if not found then return false end
    end
    return need > 0
end

-- Reports a battle event; returns the deeds it earned (possibly empty).
function Achievement.notify(game, event)
    local st = load()
    local out, dirty = {}, false
    if event == "tower_placed" then
        earn("first_tower", out)
        dirty = raise("bestTowers", #game.towers) or dirty
        if #game.towers >= 10 then earn("tower_master", out) end
    elseif event == "tower_upgraded" then
        if allRanked(game) then earn("tower_synergy", out) end
    elseif event == "gold" then
        dirty = raise("bestGold", math.floor(game.resources or 0)) or dirty
        if (game.resources or 0) >= 1000 then earn("resource_king", out) end
    elseif event == "wave_cleared" then
        if (game.wave or 0) >= 5 then earn("wave_survivor", out) end
    elseif event == "victory" then
        if (game.lives or 0) >= (game.maxLives or math.huge) then earn("perfect_wave", out) end
        local f = game.factionKey and game:factionKey()
        if f and not st.stats.factions[f] then
            st.stats.factions[f] = true
            dirty = true
        end
        local n = 0
        for _ in pairs(st.stats.factions) do n = n + 1 end
        if n >= 3 then earn("faction_master", out) end
    elseif event == "cast" then
        st.stats.casts = (st.stats.casts or 0) + 1
        dirty = true
        if st.stats.casts >= 50 then earn("hero_legend", out) end
    end
    if dirty or #out > 0 then save() end
    return out
end

return Achievement
