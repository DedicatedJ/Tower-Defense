-- Load required libraries
local Timer = require("libs.hump.timer")
local Utils = require("utils")
local Error = require("utils.error")

-- Enemy system
local Enemy = {
    initialized = false,
    types = {},
    sprites = {},
}

-- Foes walk a road (systems/path.lua) by distance, each at its own
-- sideways offset, so a road carries several abreast. Flyers get a
-- straight road from their entrance to the keep (systems/level.lua).
Enemy.LANE_MARGIN = 4                   -- px kept between a foe and the road edge
Enemy.LANE_SPREAD = 0.7                 -- share of the free width offsets use

-- Walk sheet playback (sheet layout: art/README.md and tools/artcut)
Enemy.FACING_ROW = { down = 1, right = 2, left = 3, up = 4 }
Enemy.WALK_CYCLE = { 1, 2, 3, 2 }      -- left foot, standing, right foot, standing
Enemy.FRAME_TIME = 0.16                 -- seconds per frame at ANIM_BASE_SPEED
Enemy.ANIM_BASE_SPEED = 40              -- px/s the frame time was tuned for
-- A held foe's blow at the champion, for the types with an attack sheet
-- (mine): seconds of wind up before it lands, of the strike and of the follow
-- through. Only what is drawn: the blow lands when its timer runs out.
Enemy.SWING = { windup = 0.20, strike = 0.14, follow = 0.18 }
Enemy.SAP_CYCLE = 0.8                   -- seconds of one blow of a sapper at a tower
Enemy.FOOT_OFFSET = 10                  -- feet sit this far below the cell center
Enemy.HOVER_HEIGHT = 22                 -- flyers' body center above their ground point
-- On-map figure height in pixels, per enemy type (scale is data, per asset)
Enemy.DRAW_HEIGHT = { default = 40, zombie = 40, skeleton = 40, orc = 46, necromancer = 44, dragon = 56,
    banshee = 46, goblin = 34, shaman = 44, troll = 54, wisp = 24, golem = 56, shard = 32, harpy = 48,
    wraith = 46, rift_sapper = 44, husk = 40, rift_hound = 36, voidplate = 54, shardwing = 44, brood_mother = 50,
    mite = 20, hollow_priest = 46 }

-- Damage kinds: physical (arrows, bolts, cannon and bombard shot) and magic
-- (every other tower). Champions' damage ignores both resistances.
Enemy.PHYSICAL = { arrow = true, bolt = true, cannonball = true, bomb = true }
function Enemy.damageKind(projectileType)
    if not projectileType then return nil end
    return Enemy.PHYSICAL[projectileType] and "physical" or "magic"
end

-- One line per power, built from the type's numbers (screens use these)
function Enemy.powers(typeId)
    if not Enemy.initialized then Enemy.init() end
    local t = Enemy.types[typeId]
    local out = {}
    if not t then return out end
    local function pct(v) return math.floor(v * 100 + 0.5) .. "%" end
    if t.flying then out[#out + 1] = { name = "Flies", short = "flies straight to the keep", text = "Takes a straight line over the field to the keep" } end
    if t.armor then out[#out + 1] = { name = "Armored", short = "shrugs off arrows, bolts and shot", text = "Arrows, bolts and shot deal " .. pct(t.armor) .. " less" } end
    if t.magicResist then
        -- warded foes resist by spellcraft, dragons by their scales
        local n = t.wardName or "Warded"
        out[#out + 1] = { name = n, short = "resists magic", text = "Magic deals " .. pct(t.magicResist) .. " less" }
    end
    if t.dotImmune then out[#out + 1] = { name = "Bloodless", short = "is immune to burns and blight", text = "Burns, rot and blight do nothing" } end
    if t.enrage then
        out[#out + 1] = { name = "Enrage", short = "runs faster when badly hurt", text = "Below " .. pct(t.enrage.at) .. " health, runs " .. pct(t.enrage.speed - 1) .. " faster" }
    end
    if t.summon then
        local s = t.summon
        local name = (Enemy.types[s.type] and Enemy.types[s.type].name or s.type):lower()
        out[#out + 1] = { name = "Raise dead", short = "raises " .. name .. "s as it walks", text = "Raises " .. s.count .. " " .. name .. (s.count > 1 and "s" or "") .. " every " .. s.every .. "s as it walks" }
    end
    if t.swarm then
        out[#out + 1] = { name = "Swarm", short = "comes in great numbers", text = "Frail alone, but comes in great numbers; splash and chains thin it fast" }
    end
    if t.split then
        local sp = t.split
        local name = (Enemy.types[sp.type] and Enemy.types[sp.type].name or sp.type):lower()
        out[#out + 1] = { name = "Splits", short = "breaks into " .. sp.count .. " " .. name .. "s when slain", text = "When slain, breaks into " .. sp.count .. " " .. name .. "s that walk on" }
    end
    if t.heal then
        local h = t.heal
        out[#out + 1] = { name = "Mend", short = "heals foes around it", text = "Every " .. h.every .. "s heals foes near it by " .. pct(h.amount) .. " of their health" }
    end
    if t.shield then
        out[#out + 1] = { name = "Shield wall", short = "blocks the first " .. t.shield .. " tower hits", text = "Its shield blocks the first " .. t.shield .. " tower hits; fast-firing towers break it sooner" }
    end
    if t.stealth then
        out[#out + 1] = { name = "Stealth", short = "is unseen until a detecting tower is near",
            text = "Towers and champions cannot see it until it comes within reach of a detecting tower; it stays seen "
                .. t.stealth.linger .. "s after leaving that reach" }
    end
    if t.sap then
        local sp = t.sap
        out[#out + 1] = { name = "Sapper", short = "stops to wreck a tower beside the road",
            text = "Stops at a tower beside the road and works " .. sp.work .. "s; the tower then cannot fire for "
                .. sp.disable .. "s (half as long in a Holy Guardian's blessing). Held by a champion, it cannot work" }
    end
    if t.breath then
        out[#out + 1] = { name = "Fire breath", short = "scorches towers so they cannot fire", text = "Scorches the nearest tower; it cannot fire for " .. t.breath.silence .. "s" }
    end
    return out
end

-- Initialize enemy types and sprites
function Enemy.init()
    if Enemy.initialized then return end
    
    -- New foes share one animation table (painted sheets replace it)
    local DEFAULT_ANIMS = {
        walk = { frames = {1, 2, 3, 4}, speed = 0.2 },
        attack = { frames = {5, 6, 7, 8}, speed = 0.15 },
        die = { frames = {9, 10, 11, 12}, speed = 0.2 },
    }

    -- Define enemy types
    Enemy.types = {
        zombie = {
            id = "zombie",
            name = "Zombie",
            health = 100,
            speed = 40,
            damage = 1,
            value = 10,
            strike = { damage = 8, interval = 1.0 }, -- against a champion holding it
            spriteSheet = "sprites/enemies/zombie.png",
            animations = {
                walk = {
                    frames = {1, 2, 3, 4},
                    speed = 0.2
                },
                attack = {
                    frames = {5, 6, 7, 8},
                    speed = 0.15
                },
                die = {
                    frames = {9, 10, 11, 12},
                    speed = 0.2
                }
            }
        },
        skeleton = {
            id = "skeleton",
            name = "Skeleton",
            health = 80,
            speed = 60,
            damage = 1,
            value = 15,
            strike = { damage = 6, interval = 0.7 }, -- against a champion holding it
            dotImmune = true,      -- burns, rot and blight do nothing
            spriteSheet = "sprites/enemies/skeleton.png",
            animations = {
                walk = {
                    frames = {1, 2, 3, 4},
                    speed = 0.15
                },
                attack = {
                    frames = {5, 6, 7, 8},
                    speed = 0.1
                },
                die = {
                    frames = {9, 10, 11, 12},
                    speed = 0.18
                }
            }
        },
        orc = {
            id = "orc",
            name = "Orc",
            health = 150,
            speed = 30,
            damage = 2,
            value = 20,
            strike = { damage = 16, interval = 1.2 }, -- against a champion holding it
            armor = 0.35,                          -- physical hits lose 35%
            enrage = { at = 0.5, speed = 1.4 },    -- below half health: 40% faster
            spriteSheet = "sprites/enemies/orc.png",
            animations = {
                walk = {
                    frames = {1, 2, 3, 4},
                    speed = 0.25
                },
                attack = {
                    frames = {5, 6, 7, 8},
                    speed = 0.2
                },
                die = {
                    frames = {9, 10, 11, 12},
                    speed = 0.22
                }
            }
        },
        necromancer = {
            id = "necromancer",
            name = "Necromancer",
            health = 200,
            speed = 25,
            damage = 3,
            value = 30,
            strike = { kind = "magic", damage = 10, interval = 1.0 }, -- against a champion holding it
            -- raises `count` zombies every `every` seconds while walking, up
            -- to `max`; they have `health` of a zombie's and pay `value`
            summon = { type = "zombie", first = 3, every = 6, count = 2, max = 6, health = 0.6, value = 2 },
            spriteSheet = "sprites/enemies/necromancer.png",
            animations = {
                walk = {
                    frames = {1, 2, 3, 4},
                    speed = 0.3
                },
                attack = {
                    frames = {5, 6, 7, 8},
                    speed = 0.25
                },
                die = {
                    frames = {9, 10, 11, 12},
                    speed = 0.3
                }
            }
        },
        dragon = {
            id = "dragon",
            name = "Dragon",
            health = 500,
            speed = 18,
            damage = 5,
            value = 100,
            flying = true,         -- straight from its entrance to the keep
            magicResist = 0.25,    -- magic hits lose 25%
            wardName = "Scaled",
            -- scorches the nearest tower in `range`: it cannot fire for `silence` s
            breath = { first = 4, every = 6, range = 110, silence = 2.5 },
            spriteSheet = "sprites/enemies/dragon.png",
            animations = {
                walk = {
                    frames = {1, 2, 3, 4},
                    speed = 0.4
                },
                attack = {
                    frames = {5, 6, 7, 8},
                    speed = 0.3
                },
                die = {
                    frames = {9, 10, 11, 12},
                    speed = 0.35
                }
            }
        },
        -- The Restless Dead: a wailing spirit that drifts over the field
        banshee = {
            id = "banshee",
            name = "Banshee",
            health = 170,
            speed = 34,
            damage = 2,
            value = 25,
            flying = true,
            magicResist = 0.4,     -- warded: magic hits lose 40%
            spriteSheet = "sprites/enemies/banshee.png",
            animations = DEFAULT_ANIMS,
        },
        -- The Iron Warband
        goblin = {
            id = "goblin",
            name = "Goblin Skirmisher",
            health = 55,
            speed = 72,
            damage = 1,
            value = 8,
            strike = { damage = 5, interval = 0.6 },
            spriteSheet = "sprites/enemies/goblin.png",
            animations = DEFAULT_ANIMS,
        },
        shaman = {
            id = "shaman",
            name = "Orc Shaman",
            health = 170,
            speed = 28,
            damage = 2,
            value = 25,
            strike = { kind = "magic", damage = 9, interval = 1.1 },
            -- every `every` s heals foes within `radius` px by `amount` of
            -- their full health (not itself)
            heal = { first = 2, every = 3.5, radius = 80, amount = 0.12 },
            spriteSheet = "sprites/enemies/shaman.png",
            animations = DEFAULT_ANIMS,
        },
        troll = {
            id = "troll",
            name = "Troll Bulwark",
            health = 340,
            speed = 22,
            damage = 3,
            value = 35,
            strike = { damage = 20, interval = 1.4 },
            shield = 8,            -- the first 8 tower hits do nothing
            spriteSheet = "sprites/enemies/troll.png",
            animations = DEFAULT_ANIMS,
        },
        -- The Feral Wilds
        wisp = {
            id = "wisp",
            name = "Wisp",
            health = 28,
            speed = 58,
            damage = 1,
            value = 4,
            swarm = true,          -- comes in big, tight groups (data/waves.lua)
            strike = { kind = "magic", damage = 3, interval = 0.8 },
            spriteSheet = "sprites/enemies/wisp.png",
            animations = DEFAULT_ANIMS,
        },
        golem = {
            id = "golem",
            name = "Stone Golem",
            health = 380,
            speed = 22,
            damage = 3,
            value = 30,
            magicResist = 0.35,    -- warded: magic hits lose 35%
            split = { type = "shard", count = 2 },
            strike = { damage = 18, interval = 1.4 },
            spriteSheet = "sprites/enemies/golem.png",
            animations = DEFAULT_ANIMS,
        },
        shard = {
            id = "shard",
            name = "Stone Shard",
            health = 90,
            speed = 34,
            damage = 1,
            value = 6,
            magicResist = 0.35,
            strike = { damage = 7, interval = 1.0 },
            spriteSheet = "sprites/enemies/golem.png", -- the golem, drawn small
            animations = DEFAULT_ANIMS,
        },
        harpy = {
            id = "harpy",
            name = "Harpy",
            health = 90,
            speed = 36,            -- the straight line is short: not too fast
            damage = 1,
            value = 15,
            flying = true,
            spriteSheet = "sprites/enemies/harpy.png",
            animations = DEFAULT_ANIMS,
        },
        -- The Unbound (batch C, docs/DESIGN.md section 3). Numbers are first
        -- drafts; no map uses them until the road out (roadmap step 6).
        wraith = {
            id = "wraith",
            name = "Wraith",
            health = 120,
            speed = 46,
            damage = 1,
            value = 20,
            strike = { kind = "magic", damage = 7, interval = 0.9 },
            -- hidden until within reach of a detecting tower; seen for
            -- `linger` s after leaving it (GameState:updateStealth)
            stealth = { linger = 1.5 },
            spriteSheet = "sprites/enemies/wraith.png",
            animations = DEFAULT_ANIMS,
        },
        rift_sapper = {
            id = "rift_sapper",
            name = "Rift Sapper",
            health = 190,
            speed = 34,
            damage = 2,
            value = 25,
            strike = { kind = "magic", damage = 12, interval = 1.1 },
            -- stops at a tower within `reach` units (Levels.UNIT) of it:
            -- the first row of towers beside the road. Works `work` s, then
            -- the tower cannot fire for `disable` s; may sap again
            -- `cooldown` s later (GameState:updateSappers)
            sap = { reach = 2.5, work = 2.5, disable = 8, cooldown = 6 },
            spriteSheet = "sprites/enemies/rift_sapper.png",
            animations = DEFAULT_ANIMS,
        },
        -- The Unbound, step 8 (docs/DESIGN.md section 3): first numbers,
        -- tuned when maps 5 and 6 use them
        husk = {
            id = "husk",
            name = "Husk",
            health = 110,
            speed = 38,
            damage = 1,
            value = 10,
            strike = { kind = "magic", damage = 8, interval = 1.0 },
            spriteSheet = "sprites/enemies/husk.png",
            animations = DEFAULT_ANIMS,
        },
        rift_hound = {
            id = "rift_hound",
            name = "Rift Hound",
            health = 70,
            speed = 76,
            damage = 1,
            value = 12,
            strike = { kind = "magic", damage = 6, interval = 0.6 },
            spriteSheet = "sprites/enemies/rift_hound.png",
            animations = DEFAULT_ANIMS,
        },
        voidplate = {
            id = "voidplate",
            name = "Voidplate",
            health = 360,
            speed = 22,
            damage = 3,
            value = 40,
            strike = { kind = "magic", damage = 20, interval = 1.4 },
            armor = 0.4,           -- physical hits lose 40%
            shield = 6,            -- the first 6 tower hits do nothing
            spriteSheet = "sprites/enemies/voidplate.png",
            animations = DEFAULT_ANIMS,
        },
        shardwing = {
            id = "shardwing",
            name = "Shardwing",
            health = 110,
            speed = 38,
            damage = 1,
            value = 20,
            flying = true,
            magicResist = 0.35,    -- warded: magic hits lose 35%
            spriteSheet = "sprites/enemies/shardwing.png",
            animations = DEFAULT_ANIMS,
        },
        brood_mother = {
            id = "brood_mother",
            name = "Brood Mother",
            health = 300,
            speed = 24,
            damage = 2,
            value = 30,
            strike = { kind = "magic", damage = 14, interval = 1.3 },
            split = { type = "mite", count = 6 },
            spriteSheet = "sprites/enemies/brood_mother.png",
            animations = DEFAULT_ANIMS,
        },
        mite = {
            id = "mite",
            name = "Mite",
            health = 22,
            speed = 56,
            damage = 1,
            value = 2,
            swarm = true,
            strike = { kind = "magic", damage = 3, interval = 0.8 },
            spriteSheet = "sprites/enemies/brood_mother.png", -- the Brood Mother, drawn small
            animations = DEFAULT_ANIMS,
        },
        hollow_priest = {
            id = "hollow_priest",
            name = "Hollow Priest",
            health = 200,
            speed = 26,
            damage = 2,
            value = 35,
            strike = { kind = "magic", damage = 9, interval = 1.1 },
            heal = { first = 2, every = 4, radius = 80, amount = 0.10 },
            summon = { type = "husk", first = 4, every = 7, count = 1, max = 4, health = 0.6, value = 2 },
            spriteSheet = "sprites/enemies/hollow_priest.png",
            animations = DEFAULT_ANIMS,
        },
    }
    
    -- Create default enemy sprites
    for id, enemy in pairs(Enemy.types) do
        Enemy.sprites[id] = Enemy.createDefaultSprite(enemy)
    end

    -- Painted walk sheets cut by tools/artcut: a PNG plus a .lua file with
    -- the frame layout next to it. Types without one keep the default.
    Enemy.sheets = {}
    local byPath = {} -- one image per file (the shard reuses the golem's)
    for id, enemy in pairs(Enemy.types) do
        local png = enemy.spriteSheet
        local metaPath = png and (png:gsub("%.png$", ".lua"))
        if png and byPath[png] then
            Enemy.sheets[id] = byPath[png]
        elseif png and love.filesystem.getInfo(png) and love.filesystem.getInfo(metaPath) then
            local okMeta, meta = pcall(function() return love.filesystem.load(metaPath)() end)
            local okImg, img = pcall(love.graphics.newImage, png, { mipmaps = true })
            if okMeta and okImg and type(meta) == "table" then
                img:setFilter("linear", "linear")
                img:setMipmapFilter("linear")
                local iw, ih = img:getDimensions()
                local quads = {}
                for r = 1, meta.rows do
                    quads[r] = {}
                    for c = 1, meta.cols do
                        quads[r][c] = love.graphics.newQuad((c - 1) * meta.frameW, (r - 1) * meta.frameH,
                            meta.frameW, meta.frameH, iw, ih)
                    end
                end
                Enemy.sheets[id] = { image = img, quads = quads, meta = meta }
                byPath[png] = Enemy.sheets[id]
            else
                print("WARNING: could not load walk sheet for " .. id)
            end
        end
    end

    Enemy.initialized = true
end

-- The attack sheet of a type that strikes (tools/artkit/foe_attacks.py): wind
-- up, strike, follow through, a row a facing as the walk sheet; nil without one
Enemy.attackSheets = {}
function Enemy.attackSheet(typeId)
    local png = Enemy.types[typeId] and Enemy.types[typeId].strike and Enemy.types[typeId].spriteSheet
    if not png then return nil end
    png = png:gsub("^sprites/enemies/", "sprites/enemies/attack/")
    if Enemy.attackSheets[png] == nil then
        Enemy.attackSheets[png] = false
        local metaPath = png:gsub("%.png$", ".lua")
        if love.filesystem.getInfo(png) and love.filesystem.getInfo(metaPath) then
            local meta = love.filesystem.load(metaPath)()
            local img = love.graphics.newImage(png, { mipmaps = true })
            img:setFilter("linear", "linear")
            img:setMipmapFilter("linear")
            local iw, ih = img:getDimensions()
            local quads = {}
            for r = 1, meta.rows do
                quads[r] = {}
                for c = 1, meta.cols do
                    quads[r][c] = love.graphics.newQuad((c - 1) * meta.frameW, (r - 1) * meta.frameH,
                        meta.frameW, meta.frameH, iw, ih)
                end
            end
            Enemy.attackSheets[png] = { image = img, quads = quads, meta = meta }
        end
    end
    return Enemy.attackSheets[png] or nil
end

-- The attack sheet's column to draw for a foe now, or nil: standing or
-- walking. Quick strikers swing faster to fit.
function Enemy.swingFrame(e)
    if e.dead or not e.strike or (e.isHeld and e:isHeld()) then return nil end
    local sw = Enemy.SWING
    if e.sapping then
        local t = (e.sapping.left or 0) % Enemy.SAP_CYCLE / Enemy.SAP_CYCLE -- runs down
        return t > 0.5 and 1 or (t > 0.25 and 2 or 3)
    end
    -- foes a thrall holds do not strike back; atAlly: the bonus objective's
    -- wardkeeper is in reach (systems/objective.lua)
    if not (e.engagedBy and e.engagedBy.thralls) and not e.atAlly then return nil end
    local k = math.min(1, e.strike.interval / (sw.windup + sw.strike + sw.follow))
    if e.swingT and e.swingT < (sw.strike + sw.follow) * k then return e.swingT < sw.strike * k and 2 or 3 end
    return (e.strikeTimer or 1) <= sw.windup * k and 1 or nil
end

-- Create a default sprite for an enemy
function Enemy.createDefaultSprite(enemy)
    -- Create a new canvas for the enemy sprite
    local size = 32
    local canvas = love.graphics.newCanvas(size, size)
    
    -- Set color based on enemy type
    local color = {0.5, 0.5, 0.5} -- Default gray
    if enemy.id == "zombie" then
        color = {0.2, 0.7, 0.2} -- Green for zombie
    elseif enemy.id == "skeleton" then
        color = {0.8, 0.8, 0.8} -- White for skeleton
    elseif enemy.id == "orc" then
        color = {0.7, 0.2, 0.2} -- Red for orc
    elseif enemy.id == "necromancer" then
        color = {0.5, 0.1, 0.5} -- Purple for necromancer
    elseif enemy.id == "banshee" then
        color = {0.8, 0.88, 0.95}
    elseif enemy.id == "goblin" then
        color = {0.85, 0.7, 0.2}
    elseif enemy.id == "shaman" then
        color = {0.2, 0.6, 0.6}
    elseif enemy.id == "troll" then
        color = {0.45, 0.5, 0.6}
    elseif enemy.id == "dragon" then
        color = {0.8, 0.4, 0.1} -- Orange for dragon
    end
    
    -- Draw to canvas; push/pop keeps the target a screen is being drawn to
    -- (the first call can come from the middle of a draw)
    love.graphics.push("all")
    love.graphics.origin()
    love.graphics.setCanvas(canvas)
    love.graphics.clear(0, 0, 0, 0)
    
    -- Body
    love.graphics.setColor(color)
    love.graphics.circle("fill", size/2, size/2, size/3)
    
    -- Eyes
    love.graphics.setColor(0, 0, 0)
    love.graphics.circle("fill", size/2 - 5, size/2 - 2, 2)
    love.graphics.circle("fill", size/2 + 5, size/2 - 2, 2)
    
    -- Outline
    love.graphics.setColor(0, 0, 0)
    love.graphics.circle("line", size/2, size/2, size/3)
    
    love.graphics.pop()
    
    return canvas
end

-- Create enemy instance on a road (a Path). opts (all optional):
--   distance  how far along the road it starts (px)
--   offset    sideways offset from the center line (px); random if nil
--   lane      the entrance it came from (battle save, bots)
function Enemy.create(type, road, opts)
    -- Initialize enemy system if not done already
    if not Enemy.initialized then
        Enemy.init()
    end
    opts = opts or {}

    -- Find enemy template
    local template = Enemy.types[type]
    if not template then
        Error.show("Enemy type '" .. type .. "' not found")
        return nil
    end

    if not (road and road.pointAt) then
        Error.show("No road for enemy '" .. type .. "'")
        return nil
    end

    local radius = 12
    local free = math.max(0, (road.width or 0) / 2 - radius - Enemy.LANE_MARGIN)
    local offset = opts.offset
    if offset == nil then offset = (love.math.random() * 2 - 1) * free * Enemy.LANE_SPREAD end
    offset = math.max(-free, math.min(free, offset))

    -- Create enemy instance
    local enemy = {
        id = Utils.generateID("enemy"),
        type = type,
        name = template.name,
        x = 0,
        y = 0,
        width = 32,
        height = 32,
        radius = radius, -- hit radius used by projectiles
        health = template.health,
        maxHealth = template.health,
        speed = template.speed,
        damage = template.damage,
        value = template.value,
        road = road,                 -- the Path it walks
        distance = opts.distance or 0, -- px along the road
        offset = offset,             -- px to the left of the center line
        lane = opts.lane,            -- entrance index
        dirX = 1, dirY = 0,          -- unit direction of travel
        state = "walking", -- walking, attacking, dead
        dead = false,       -- read by towers/projectiles
        reachedEnd = false, -- read by towers/projectiles
        direction = "right", -- left, right, up, down
        effects = {}, -- slowed, poisoned, etc.
        -- Powers (copied from the type; see Enemy.powers)
        armor = template.armor,
        magicResist = template.magicResist,
        dotImmune = template.dotImmune,
        flying = template.flying,
        strike = template.strike,
        strikeTimer = template.strike and template.strike.interval * 0.5,
        engagedBy = nil,    -- the champion holding this foe (it stops walking)
        enrageAt = template.enrage and template.enrage.at,
        enrageSpeed = template.enrage and template.enrage.speed,
        summon = template.summon,
        summonTimer = template.summon and template.summon.first,
        summoned = 0,
        breath = template.breath,
        breathTimer = template.breath and template.breath.first,
        heal = template.heal,
        healTimer = template.heal and template.heal.first,
        split = template.split,
        stealth = template.stealth,
        hidden = template.stealth and true or nil, -- towers and champions cannot see it
        revealed = 0,                               -- seconds it stays seen
        sap = template.sap,
        sapCooldown = 0,
        sapping = nil,                              -- { tower = t, left = s } while at work
        shield = template.shield,      -- tower hits it can still block
        shieldMax = template.shield,
        -- Things the battle acts on (raise, scorch, enrage); it empties this
        events = {},
        timer = Timer.new(), -- per-enemy timer instance (never the HUMP default)
        timers = {}          -- handles into self.timer
    }
    
    -- Create animations
    enemy.animations = {}
    enemy.currentAnimation = "walk"
    
    -- Functions
    
    -- Update enemy logic
    enemy.update = function(self, dt)
        -- Timers must keep running while dead: the death timer sets `removed`
        self.timer:update(dt)

        -- Skip the rest if dead (the death fade reads deadTime)
        if self.state == "dead" then
            self.deadTime = (self.deadTime or 0) + dt
            return
        end

        -- Apply effects
        self:applyEffects(dt)
        self:updatePowers(dt)
        
        -- Update current animation
        self:updateAnimation(dt)
        if self.swingT then self.swingT = self.swingT + dt end

        -- Movement logic
        if self.state == "walking" and not self.engagedBy and not self.sapping then
            self:move(dt)
        end
    end
    
    -- Road left to the keep, in pixels (towers aim "first" by this)
    enemy.remaining = function(self)
        return math.max(0, self.road:length() - self.distance)
    end

    -- Position, facing and travel direction at the current distance
    enemy.placeAt = function(self)
        local x, y, nx, ny, dx, dy = self.road:pointAt(self.distance)
        self.x, self.y = x + nx * self.offset, y + ny * self.offset
        self.dirX, self.dirY = dx, dy
        if math.abs(dx) >= math.abs(dy) then
            self.direction = dx >= 0 and "right" or "left"
        else
            self.direction = dy > 0 and "down" or "up"
        end
    end

    -- Held in place (a full slow is how stuns and freezes work)
    enemy.isHeld = function(self)
        return self.effects.slowed and self.effects.slowed.amount >= 1 or self:dragged() >= 1
    end

    -- What rank III tower paths do to a foe (data/tower_tiers.lua). Each keeps
    -- its own clock, so a light slow never takes the place of a strong one:
    -- the foe walks at the strongest slow on it
    enemy.applyDrag = function(self, key, amount, time)
        self.drags = self.drags or {}
        self.drags[key] = { amount = amount, left = time }
    end
    enemy.dragged = function(self)
        local most = 0
        for _, d in pairs(self.drags or {}) do most = math.max(most, d.amount) end
        return most
    end
    -- Stopped for `time`, and safe from the same again for `rest` after it;
    -- returns whether it took
    enemy.hold = function(self, key, time, rest)
        self.rests = self.rests or {}
        if (self.rests[key] or 0) > 0 then return false end
        self.rests[key] = rest
        self:applyDrag(key, 1, time)
        return true
    end
    -- Takes `share` more damage from everything; the same again only renews it
    enemy.makeFrail = function(self, share, time)
        self.frail = { share = share, left = time }
    end
    -- Loses `share` of its Armor
    enemy.rendArmor = function(self, share, time)
        self.rent = { share = share, left = time }
    end
    -- Sent back along its road; not a flyer, nor a foe held at its work
    enemy.throwBack = function(self, px, rest)
        self.rests = self.rests or {}
        if self.flying or self.engagedBy or self.sapping or self.atAlly or self.state ~= "walking"
            or (self.rests.thrown or 0) > 0 then return false end
        self.rests.thrown = rest
        self.distance = math.max(0, self.distance - px)
        self:placeAt()
        return true
    end
    enemy.runClocks = function(self, dt)
        for k, d in pairs(self.drags or {}) do
            d.left = d.left - dt
            if d.left <= 0 then self.drags[k] = nil end
        end
        for k, t in pairs(self.rests or {}) do self.rests[k] = t > dt and t - dt or nil end
        for _, k in ipairs({ "frail", "rent" }) do
            local e = self[k]
            if e then
                e.left = e.left - dt
                if e.left <= 0 then self[k] = nil end
            end
        end
    end

    -- Summon and breath clocks; they wait while the foe is held
    enemy.updatePowers = function(self, dt)
        if self.state ~= "walking" or self:isHeld() then return end
        local s = self.summon
        if s and self.summoned < s.max then
            self.summonTimer = self.summonTimer - dt
            if self.summonTimer <= 0 then
                self.summonTimer = s.every
                local n = math.min(s.count, s.max - self.summoned)
                self.summoned = self.summoned + n
                table.insert(self.events, { kind = "summon", type = s.type, count = n, health = s.health, value = s.value })
            end
        end
        local h = self.heal
        if h then
            self.healTimer = self.healTimer - dt
            if self.healTimer <= 0 then
                self.healTimer = h.every
                table.insert(self.events, { kind = "heal", radius = h.radius, amount = h.amount })
            end
        end
        local b = self.breath
        if b then
            self.breathTimer = self.breathTimer - dt
            if self.breathTimer <= 0 then
                -- the battle picks the tower; with none in reach, try again soon
                self.breathTimer = b.every
                table.insert(self.events, { kind = "breath", range = b.range, silence = b.silence })
            end
        end
    end

    -- Apply status effects
    enemy.applyEffects = function(self, dt)
        local currentSpeed = self.speed
        
        -- Orc rage: faster for good once badly hurt
        if self.enrageAt and not self.enraged and self.health <= self.maxHealth * self.enrageAt then
            self.enraged = true
            table.insert(self.events, { kind = "enrage" })
        end
        if self.enraged then currentSpeed = currentSpeed * (self.enrageSpeed or 1) end

        -- Apply slow effect: the strongest one on it
        self:runClocks(dt)
        local slow = math.max(self.effects.slowed and self.effects.slowed.amount or 0, self:dragged())
        currentSpeed = currentSpeed * (1 - slow)
        
        -- Apply damage over time
        if self.effects.dot then
            self.effects.dot.tick = self.effects.dot.tick - dt
            if self.effects.dot.tick <= 0 then
                self:takeDamage(self.effects.dot.damage, nil, { credit = self.effects.dot.credit })
                -- takeDamage may have killed us, which clears effects
                if self.effects.dot then
                    self.effects.dot.tick = self.effects.dot.interval
                end
            end
        end
        
        -- Update current speed
        self.currentSpeed = currentSpeed
    end
    
    -- Move along the road; at its end the foe reaches the keep
    enemy.move = function(self, dt)
        local speed = self.currentSpeed or self.speed
        -- Pushed off its line (a champion held it): walk back to it first
        local px, py, nx, ny = self.road:pointAt(self.distance)
        local gx, gy = px + nx * self.offset - self.x, py + ny * self.offset - self.y
        local gap = math.sqrt(gx * gx + gy * gy)
        if gap > 3 then
            local k = math.min(1, speed * dt / gap)
            self.x, self.y = self.x + gx * k, self.y + gy * k
            if math.abs(gx) >= math.abs(gy) then
                self.direction = gx >= 0 and "right" or "left"
            else
                self.direction = gy > 0 and "down" or "up"
            end
            return
        end
        local len = self.road:length()
        self.distance = math.min(len, self.distance + speed * dt)
        self:placeAt()
        if self.distance >= len then
            self.state = "attacking"
            self.reachedEnd = true
            self.currentAnimation = "attack"
        end
    end

    -- Update animation
    enemy.updateAnimation = function(self, dt)
        -- Walk cycle clock. Steps speed up and slow down with movement
        -- speed, so a slowed enemy also walks slower.
        local speed = self.currentSpeed or self.speed
        self.animTime = (self.animTime or 0) + dt * speed / Enemy.ANIM_BASE_SPEED
        if self.animation then
            self.animation:update(dt)
        end
    end
    
    -- Take damage
    -- kind: "physical", "magic" or nil (burns: no resistance)
    -- opts: hero = true for a champion's hit (it passes the shield wall),
    --       pen = 0..1 of Armor or Ward it ignores, credit = 0..1 of the
    --       damage that counts as the champion's (experience, Stats)
    enemy.takeDamage = function(self, amount, kind, opts)
        if self.state == "dead" then return end
        opts = opts or {}
        -- Shield wall: a tower hit (it has a kind) is spent on the shield
        if kind and not opts.hero and (self.shield or 0) > 0 then
            self.shield = self.shield - 1
            self.blocked = (self.blocked or 0) + 1
            if self.shield == 0 then table.insert(self.events, { kind = "shieldBroken" }) end
            return
        end
        local pen = 1 - math.min(1, math.max(0, opts.pen or 0))
        if kind == "physical" and self.armor then
            local armor = self.armor * (1 - (self.rent and self.rent.share or 0))
            amount = amount * (1 - armor * pen)
        elseif kind == "magic" and self.magicResist then
            amount = amount * (1 - self.magicResist * pen)
        end

        if self.frail then amount = amount * (1 + self.frail.share) end

        -- Who dealt it: the champion's share pays its experience
        local dealt = math.max(0, math.min(amount, self.health))
        self.dmgTotal = (self.dmgTotal or 0) + dealt
        self.dmgHero = (self.dmgHero or 0) + dealt * math.max(0, math.min(1, opts.credit or 0))

        self.health = self.health - amount
        
        -- Create floating damage text
        -- This would be implemented in the game state
        
        if self.health <= 0 then
            self:die()
        end
    end
    
    -- Die
    enemy.die = function(self)
        self.state = "dead"
        self.dead = true
        self.currentAnimation = "die"
        -- a Void Walker's Plague: the battle passes the blight on
        local dot = self.effects.dot
        self.plague = dot and dot.plague and dot or nil
        self.effects = {}

        -- Clear all timers (slow/dot expiry no longer matters)
        self.timer:clear()
        self.timers = {}

        -- Remove from the game after the death animation
        self.timers.death = self.timer:after(1, function()
            self.removed = true
        end)
    end
    
    -- Apply slow effect
    enemy.applySlowEffect = function(self, amount, duration)
        self.effects.slowed = {
            amount = amount,
            duration = duration
        }
        
        -- Clear existing slow timer
        if self.timers.slowTimer then
            self.timer:cancel(self.timers.slowTimer)
        end

        -- Set timer to remove slow effect
        self.timers.slowTimer = self.timer:after(duration, function()
            self.effects.slowed = nil
        end)
    end
    
    -- Apply damage over time effect
    -- credit: share of the burn that counts as the champion's (see takeDamage)
    enemy.applyDotEffect = function(self, damage, duration, interval, credit)
        if self.dotImmune then
            self.resisted = (self.resisted or 0) + 1
            return
        end
        self.effects.dot = {
            damage = damage,
            duration = duration,
            interval = interval or 1,
            tick = interval or 1,
            credit = credit
        }
        
        -- Clear existing dot timer
        if self.timers.dotTimer then
            self.timer:cancel(self.timers.dotTimer)
        end

        -- Set timer to remove dot effect
        self.timers.dotTimer = self.timer:after(duration, function()
            self.effects.dot = nil
        end)
    end

    -- Names used by systems/tower.lua projectiles
    enemy.applySlow = enemy.applySlowEffect
    enemy.applyDot = enemy.applyDotEffect
    
    -- Drawn by systems/battle_fx.lua (Fx.drawEnemy): sprite, health bar, badges

    enemy:placeAt()
    return enemy
end


return Enemy 