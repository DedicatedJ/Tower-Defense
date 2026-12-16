-- Art asset data. tools/artkit builds art/prompts.md from this file.
-- Edit here, then rebuild:  lovec tools/artkit <absolute repo root>
-- Rules followed (from the tower defense prompting guide):
--   say what the image is first, details second, style block last;
--   describe what to show, not what to avoid;
--   paint nothing that moves (cloth, flame, smoke, water are added in code);
--   one dominant color and one silhouette feature per enemy.

local A = {}

A.style = "Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, " ..
    "warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, " ..
    "grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; " ..
    "the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. " ..
    "Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos."

-- Settings shared by a group. draft/final are what to pick on Higgsfield.
A.settings = {
    tower = { model = "GPT Image 2.6", aspect = "1:1", background = "transparent",
              draft = "quality low, 1K", final = "quality high, 2K" },
    sheet = { model = "GPT Image 2.6", aspect = "3:4", background = "transparent",
              draft = "quality low, 1K", final = "quality high, 2K" },
    -- map_level1_v1 on GPT Image 2.6 ignored the road layout. Trying Nano
    -- Banana Pro next is a guess (it takes image references), not tested.
    map   = { model = "GPT Image 2.6; if it moves the road again, try Nano Banana Pro", aspect = "4:3", background = "opaque",
              draft = "quality low, 1K", final = "quality high, 2K (4K if offered)" },
    backdrop = { model = "GPT Image 2.6 or Nano Banana Pro", aspect = "16:9", background = "opaque",
              draft = "quality low, 1K", final = "quality high, 2K" },
    thumb = { model = "GPT Image 2.6", aspect = "4:3", background = "opaque",
              draft = "quality low, 1K", final = "quality medium, 1K" },
    icons = { model = "GPT Image 2.6", aspect = "16:9", background = "transparent",
              draft = "quality low, 1K", final = "quality high, 2K" },
    sfx   = { model = "Mirelo SFX (text to audio)", aspect = "-", background = "-",
              draft = "-", final = "duration as listed" },
}

------------------------------------------------------------------------
-- Towers. The first one is the master: approve it, then attach it as
-- image 1 for every other tower so the base and scale match.
------------------------------------------------------------------------
A.towerTemplate = "A single %s for a tower defense game, alone and centered on a transparent background, " ..
    "top-down three-quarter view. %s It stands on a square grey stone base that fills the lower third. " ..
    "The whole tower is in frame with clear space on all sides. No ground, no shadow under it, no people."

A.towerRedo = "Image 1 is an approved tower from the same set. Draw a different tower in the same set: " ..
    "keep exactly the square stone base, its size and shape, the camera angle, the scale, the light and the " ..
    "painting style. Change only the tower above the base. "

A.towers = {
    { id = "tower_archer", file = "sprites/towers/archer.png", master = true,
      name = "archer tower",
      desc = "A round tower of fitted grey stone topped by a wooden lookout platform with a ring of " ..
             "pointed wooden stakes along its edge and a bare wooden flagpole with a gold finial." },
    { id = "tower_cannon", file = "sprites/towers/cannon.png",
      name = "cannon tower",
      desc = "A squat square stone bastion with thick crenellated walls and one short black iron mortar " ..
             "on top pointing straight up, gold bands around its muzzle." },
    { id = "tower_magic", file = "sprites/towers/magic.png",
      name = "mage tower",
      desc = "A slender tower of pale stone with smooth carved bands, open at the top, where one large " ..
             "violet crystal floats upright above the rim." },
    { id = "tower_frost", file = "sprites/towers/frost.png",
      name = "frost tower",
      desc = "A tower of blue-grey stone whose crown is a cluster of tall pale ice-blue crystals, with " ..
             "frost on the upper stones." },
    { id = "tower_crossbow", file = "sprites/towers/crossbow.png",
      name = "crossbow tower",
      desc = "A sturdy tower of dark timber over stone, bound with iron straps, with a roofed firing deck " ..
             "on top and narrow firing slits on all four sides." },
    { id = "tower_bombard", file = "sprites/towers/bombard.png",
      name = "bombard tower",
      desc = "A low, wide round drum tower of stone wrapped in iron bands, with one fat iron mortar on top " ..
             "pointing straight up and a small stack of round iron bombs beside it." },
}

------------------------------------------------------------------------
-- Enemy walk sheets. 4 rows (toward camera, right, left, away) x
-- 3 columns (left foot forward, standing, right foot forward).
-- The first one is the master and uses the gray pose guide; every other
-- sheet is a redo of the approved master.
------------------------------------------------------------------------
A.sheetMaster = "Scene: A character walk sheet for a 2D game: twelve full-body drawings of the same %s " ..
    "in a grid of 4 rows and 3 columns on a transparent background, laid out exactly as in image 1. " ..
    "Image 1 is the pose and layout guide: twelve gray mannequins. Replace each mannequin with the %s, " ..
    "in the same cell, the same pose, the same facing and the same size.\n\n" ..
    "Layout: Row 1 walks toward the camera. Row 2 walks right. Row 3 walks left. Row 4 walks away, seen " ..
    "from behind. Each row is left foot forward, standing still, right foot forward. Big, obvious strides " ..
    "with arms swinging. One figure per cell, centered, every foot in a row on one line, wide clear space " ..
    "between figures. The same %s, the same gear and the same height in all twelve.\n\n" ..
    "Character: %s\n\nGear: %s Plain surfaces throughout.\n\n" ..
    "Details: Drawn from slightly above, to match a top-down three-quarter game map. Large head, compact " ..
    "body. Transparent background, with empty space under the feet."

A.sheetRedo = "Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different %s. " ..
    "Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of " ..
    "the figures, the proportions, the painting style and the transparent background. Change only the " ..
    "creature and its gear.\n\nCharacter: %s\n\nGear: %s Plain surfaces throughout.\n\nNot carried over: %s"

A.enemies = {
    { id = "enemy_zombie", file = "sprites/enemies/zombie.png", master = true,
      name = "zombie",
      character = "A hunched, shambling zombie with sickly green skin, sunken dark eyes and thin limbs. " ..
                  "One dominant color: sickly green.",
      gear = "A ragged brown hooded tunic with a torn hem and bare green feet." },
    { id = "enemy_skeleton", file = "sprites/enemies/skeleton.png",
      name = "skeleton warrior",
      character = "An upright skeleton with bone-white bones and a grinning skull. One dominant color: bone white.",
      gear = "A small round wooden shield on its left forearm and a rusted short sword in its right hand. No armor.",
      notCarried = "No hood, no tunic, no green skin. The skull is bare." },
    { id = "enemy_orc", file = "sprites/enemies/orc.png",
      name = "orc brute",
      character = "A broad, heavy orc with rust-red skin, small tusks and a thick neck, taller and wider in " ..
                  "the shoulders than the zombie. One dominant color: rust red.",
      gear = "A dented iron helmet with two short horns, a leather kilt and a heavy wooden club in its right hand.",
      notCarried = "No hood, no tunic. Skin is rust red, not green." },
    { id = "enemy_necromancer", file = "sprites/enemies/necromancer.png",
      name = "necromancer",
      character = "A gaunt pale figure whose face is in deep shadow under a tall pointed hood. " ..
                  "One dominant color: violet.",
      gear = "A long violet robe that reaches the ankles with a bone-white trim, and a tall dark staff in its " ..
             "right hand topped with a pale green orb.",
      notCarried = "No green skin, no torn hem. The hood is tall and pointed and the robe is whole." },
    { id = "enemy_dragon", file = "sprites/enemies/dragon.png",
      name = "young dragon flying",
      character = "A young dragon with ember-orange scales, a cream belly, two short horns and a long tail, " ..
                  "flying with its wings spread. In each row the three frames are wings raised, wings level, " ..
                  "wings lowered, instead of footsteps. It hovers with empty space below it and no feet on a line. " ..
                  "One dominant color: ember orange.",
      gear = "No gear.",
      notCarried = "No hood, no clothing, no human body. It is a four-legged winged dragon." },
    -- Batch A (docs/ROADMAP.md), generated 2026-12-15 with the zombie runtime
    -- sheet as image 1; see art/manifest.md for the jobs.
    { id = "enemy_banshee", file = "sprites/enemies/banshee.png",
      name = "banshee",
      character = "A floating female ghost with long streaming silver-white hair, a pale blue-white translucent " ..
                  "body and hollow glowing pale cyan eyes. Her body ends in a long tattered wisp instead of legs; " ..
                  "she hovers above the ground. In each row the three frames are hair and robe swept back, level, " ..
                  "swept forward, instead of footsteps. One dominant color: pale ghostly blue-white.",
      gear = "A long tattered grey-blue funeral shroud.",
      notCarried = "No hood, no brown tunic, no green skin, no feet." },
    { id = "enemy_goblin", file = "sprites/enemies/goblin.png",
      name = "goblin skirmisher",
      character = "A small, wiry, quick goblin with mustard-yellow skin, huge pointed ears, a long nose and a sly " ..
                  "grin, a little shorter than the zombie, leaning forward as if running. One dominant color: mustard yellow.",
      gear = "A rust-red bandana, a patched leather vest, bare feet and a curved iron dagger in each hand.",
      notCarried = "No hood, no tunic, no green skin." },
    { id = "enemy_shaman", file = "sprites/enemies/shaman.png",
      name = "orc shaman",
      character = "An old, stooped orc with rust-red skin, small tusks and white braided hair, a little taller than " ..
                  "the zombie. One dominant color: teal, from his cloak and the glow.",
      gear = "A teal feathered hide cloak over the shoulders, a bone necklace, a leather kilt and a gnarled wooden " ..
             "staff in his right hand topped with a ram skull and a soft teal-green glow.",
      notCarried = "No hood, no brown tunic, no green skin." },
    { id = "enemy_troll", file = "sprites/enemies/troll.png",
      name = "troll bulwark",
      character = "A huge hulking troll with slate blue-grey skin, a heavy brow, a big underbite with two tusks and " ..
                  "long arms, taller and much wider than the zombie. One dominant color: slate blue-grey.",
      gear = "A huge rectangular wooden tower shield bound with dark iron bands held in front on its left arm, iron " ..
             "shoulder plates and a hide loincloth.",
      notCarried = "No hood, no tunic, no green skin." },
    -- Batch B (docs/ROADMAP.md), generated 2026-12-15 the same way
    { id = "enemy_wisp", file = "sprites/enemies/wisp.png",
      name = "forest wisp",
      character = "A small floating forest spirit, about half the height of the zombie: a round glowing body of pale " ..
                  "lime-green light with a darker green core, two small dark eyes, two tiny leaf-like wings and a short " ..
                  "trailing tail of light. It hovers above the ground. In each row the three frames are wings up, level, " ..
                  "down. Crisp edges with no glow or haze around it. One dominant color: pale lime green.",
      gear = "A tiny crown of twigs and leaves.",
      notCarried = "No hood, no tunic, no body, no arms, no legs, no feet." },
    { id = "enemy_golem", file = "sprites/enemies/golem.png",
      name = "stone golem",
      character = "A hulking golem built of heavy grey boulders held together by moss and roots, with small glowing " ..
                  "amber rune eyes and amber cracks between the stones, a small head sunk between huge rocky shoulders, " ..
                  "long arms with boulder fists. Taller and much wider than the zombie. One dominant color: mossy stone grey.",
      gear = "No gear. Patches of green moss and a few small ferns growing on the shoulders.",
      notCarried = "No hood, no tunic, no skin, no cloth." },
    { id = "enemy_harpy", file = "sprites/enemies/harpy.png",
      name = "harpy flying",
      character = "A wild harpy: the head and upper body of a gaunt woman with tangled dark hair and fierce yellow eyes, " ..
                  "large wings of rust-brown and tawny feathers instead of arms, and the scaly legs and hooked talons of a " ..
                  "bird of prey. She flies with her wings spread, hovering. In each row the three frames are wings raised, " ..
                  "level, lowered, instead of footsteps. One dominant color: rust brown.",
      gear = "A ragged feather skirt and a necklace of small bones.",
      notCarried = "No hood, no tunic, no green skin, no human arms." },
    -- Batch C, the first Unbound (docs/ROADMAP.md step 4), generated
    -- 2026-12-16 the same way; see art/manifest.md for the jobs.
    { id = "enemy_wraith", file = "sprites/enemies/wraith.png",
      name = "wraith",
      character = "A gaunt, tall wraith that glides low above the road with no legs: a ragged hooded cloak of deep " ..
                  "ink-black and dark indigo cloth that ends in long torn tatters just above the ground, two long thin " ..
                  "grey-blue clawed hands, and inside the hood no face, only darkness with two small cold magenta eyes. " ..
                  "Thin magenta cracks of light run along the hem like fractures. In each row the three frames are cloak " ..
                  "tatters swept back, level, swept forward, instead of footsteps. Crisp edges with no glow, haze or smoke " ..
                  "around it. One dominant color: ink black with indigo.",
      gear = "No weapon. A rusted iron chain loosely wrapped around the waist.",
      notCarried = "No brown tunic, no green skin, no visible face, no feet, no pale or white ghost body." },
    { id = "enemy_rift_sapper", file = "sprites/enemies/rift_sapper.png",
      name = "rift sapper",
      character = "A stocky, hunched rift creature a little shorter and wider than the zombie, with ash-grey hide covered " ..
                  "in dark charcoal chitin plates on the back and shoulders, four small glowing magenta eyes, a wide jaw " ..
                  "and thick clawed hands. Crisp edges with no glow or haze around the figure or the crystals. One " ..
                  "dominant color: ash grey with charcoal plates.",
      gear = "A heavy iron pry bar held in both hands, and a lumpy leather sack on its back with a few sharp magenta " ..
             "crystals poking out of the top.",
      notCarried = "No hood, no tunic, no green skin, no robe." },
}

------------------------------------------------------------------------
-- Champion walk sheets: the same 4x3 layout as the foes. Image 1 is the
-- approved zombie sheet (for the grid and the painting), image 2 is the
-- champion's own portrait (assets/heroes/<id>.jpg) for the outfit and
-- hair. Generated 2026-12-16; see art/manifest.md for the jobs.
------------------------------------------------------------------------
A.heroSheet = "Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different character, %s. " ..
    "Keep exactly: the grid of 4 rows and 3 columns, the place of every figure, every facing (row 1 toward the " ..
    "camera, row 2 facing right, row 3 facing left, row 4 seen from behind), every stride (left foot forward, " ..
    "standing, right foot forward), the camera, the height of the figures, the painting style and the transparent " ..
    "background. Change only the character and their gear. This character stands upright and tall, not hunched " ..
    "like image 1.\n\nImage 2 is this character's portrait: take the outfit, colors, hair and weapon from it. " ..
    "Paint the face small and simple in the sheet's own style.\n\nCharacter: %s\n\nGear: %s Plain surfaces " ..
    "throughout.\n\nNot carried over: %s"

A.heroes = {
    { id = "hero_galahad", file = "sprites/heroes/galahad.png", portrait = "assets/heroes/galahad.jpg",
      name = "Sir Galahad, a guardian knight",
      character = "A broad-shouldered young man with short swept golden-blond hair and a bare head, standing upright " ..
                  "and tall. One dominant color: white with gold trim.",
      gear = "White plate armor with gold trim, gold sun-shaped pauldrons, a white cloak hanging straight to the " ..
             "knees, and a longsword held point-down in his right hand.",
      notCarried = "No hood, no brown tunic, no green skin. No wings on the back, no staff, no helmet." },
    { id = "hero_celestia", file = "sprites/heroes/celestia.png", portrait = "assets/heroes/celestia.jpg",
      name = "Lady Celestia, a healer and light mage",
      character = "A slender woman with long straight silver-white hair falling past her shoulders, standing upright. " ..
                  "One dominant color: pale sky blue with white.",
      gear = "A long white robe with gold trim that reaches the ankles, small gold shoulder plates, a pale " ..
             "sky-blue cape, and a tall gold staff in her right hand topped with a gold sun disc with short rays. " ..
             "Crisp edges, no glow or light rays around the sun disc.",
      notCarried = "No hood, no brown tunic, no green skin. No armor on the legs, no sword, no helmet. The hair is long " ..
                   "and loose, not short and not blond." },
    { id = "hero_malachi", file = "sprites/heroes/malachi.png", portrait = "assets/heroes/malachi.jpg",
      name = "Malachi, a soul reaper",
      character = "A tall gaunt man with grey-pale skin, a hollow-cheeked stern face and long straight silver hair to " ..
                  "the shoulders, standing upright. One dominant color: black with dark blood red.",
      gear = "Spiked black plate armor with sharp curved spikes on the shoulders, thin dark-red rune lines across " ..
             "the chest, a small bone skull on the chest, and a tall black staff in his right hand topped with a " ..
             "horned skull holding a red crystal. Crisp edges, no glow, no smoke.",
      notCarried = "No hood, no brown tunic, no green skin. No long robe, no moon symbols, no gold. The hair is silver, " ..
                   "not black." },
    { id = "hero_morgana", file = "sprites/heroes/morgana.png", portrait = "assets/heroes/morgana.jpg",
      name = "Morgana, a hexer and binder",
      character = "A pale woman with long straight jet-black hair past her shoulders, standing upright. One dominant " ..
                  "color: black with silver moon patterns.",
      gear = "A long black robe to the ankles with wide sleeves and silver-white crescent moon and rune " ..
             "embroidery, a black mantle at the shoulders, and a tall gold staff in her right hand topped with an " ..
             "open crescent holding a pale full-moon orb. Crisp edges, no glow.",
      notCarried = "No hood up, no brown tunic, no green skin. No armor, no spikes, no skulls. The hair is black, not " ..
                   "silver." },
    { id = "hero_zephyr", file = "sprites/heroes/zephyr.png", portrait = "assets/heroes/zephyr.jpg",
      name = "Zephyr, a storm duelist",
      character = "A weathered man of about thirty with short black hair, a strong jaw and a small scar over one brow, " ..
                  "standing upright with a fighter's bearing. One dominant color: polished steel silver with crimson " ..
                  "red.",
      gear = "Polished steel plate armor over a crimson-red tunic with red sleeves showing at the elbows, steel " ..
             "gauntlets and boots, and a long straight steel sword in his right hand with a thin pale-blue edge " ..
             "along the blade. Crisp edges, no lightning, no glow.",
      notCarried = "No hood, no brown tunic, no green skin. No cloak, no cape, no staff, no wings. The hair is short and " ..
                   "black." },
    { id = "hero_lyra", file = "sprites/heroes/lyra.png", portrait = "assets/heroes/lyra.jpg",
      name = "Lyra, a balance mage",
      character = "A young woman with chin-length straight silver-white hair cut in a bob, standing upright. One " ..
                  "dominant color: deep night blue with gold stars.",
      gear = "A deep night-blue cloak worn with the hood down, reaching the ankles, scattered with small gold " ..
             "stars, one large gold crescent moon on the back, a round gold brooch at the throat, and a tall gold " ..
             "staff in her right hand topped with an open gold ring holding a small pale orb. Crisp edges, no " ..
             "glow.",
      notCarried = "No hood up, no brown tunic, no green skin. No armor, no sword. The hair is short, not long." },
}

------------------------------------------------------------------------
-- Map plate for level 1 (ground only; towers and units are sprites).
------------------------------------------------------------------------
A.map = {
    id = "map_level1", file = "sprites/maps/level1.png", guide = "art/guides/map_level1_blockout.png",
    -- v2 wording: a repaint of image 1 rather than "follow the layout", which
    -- v1 ignored (it drew its own serpentine road). Turn count is checkable.
    prompt = "Scene: Repaint image 1 as a finished painted map for a tower defense game, seen from directly " ..
        "above. Image 1 is a gray layout: the dark gray band is the road and the light gray is grass. Keep " ..
        "the road exactly where the dark band is: the same path, the same width, the same square corners, in " ..
        "the same places across the whole image. Do not add, move, straighten, widen or smooth any part of it.\n\n" ..
        "Road: packed brown earth. Any stone edging lies inside the dark band, so the road with its edging is " ..
        "no wider than the band. The road runs along the very top edge from the top left corner and has " ..
        "exactly eight right-angle turns. Its far end is the short stretch in the lower part of the image, " ..
        "right of center, where a small ruined stone gate stands across the road.\n\n" ..
        "Ground: open, flat mossy grass, even and uncluttered so a tower can stand on any patch of it, with " ..
        "small rocks, wildflowers and short tufts only. No trees, no buildings, no towers, no units, no " ..
        "animals, no smoke, no flags.",
}

-- Map plates for the other levels (section 8 of prompts.md). Filled in
-- per level by tools/artkit from data/levels.lua: where the road enters,
-- its turn count, where the gate stands, and the mood of the level's grade.
A.mapLevelTemplate = "Scene: Repaint image 1 as a finished painted map for a tower defense game, seen from " ..
    "directly above, in the same painting style, road and grass as image 2. Image 1 is a gray layout: the dark " ..
    "gray band is the road and the light gray is grass. Keep the road exactly where the dark band is: the same " ..
    "path, the same width, the same square corners, in the same places across the whole image. Do not add, " ..
    "move, straighten, widen or smooth any part of it.\n\n" ..
    "Road: packed brown earth with stone edging inside the dark band. It enters at the left edge %s and has " ..
    "exactly %d right-angle turns. Its far end is in the %s part of the image, %s, where a small ruined stone " ..
    "gate stands across the road, copied from image 2.\n\n" ..
    "Ground: open, flat grass, even and uncluttered so a tower can stand on any patch of it, with %s and " ..
    "short tufts only, %s. No open ground is brown, tan or sandstone: those colors belong to the road alone. " ..
    "No trees, no buildings, no towers, no units, no animals, no smoke, no flags."

-- Rock material per level, keyed by the level's grade in data/levels.lua.
-- Each biome gets its own stone so maps do not share one generic rock.
A.mapRocks = {
    meadow   = "small rounded grey fieldstones",
    highland = "small pale granite stones with crystal flecks",
    golden   = "small white limestone stones",
    gloom    = "small moss-covered black stones",
    ember    = "small cracked black basalt stones",
    grave    = "small broken grey slate stones",
    mist     = "small wet blue-grey stones",
    dusk     = "small violet-grey weathered stones",
    nexus    = "small stones of pale marble and dark slate",
}

-- Keyed by the level's grade in data/levels.lua
A.mapMoods = {
    meadow   = "lush green with wildflowers, warm afternoon light",
    highland = "cool green upland grass, clear bright light",
    golden   = "sunlit golden-green grass, warm late light",
    gloom    = "dark moss under a dim overcast sky, cold shadows",
    ember    = "dry russet grass and ash-dark earth, smoky dim light",
    grave    = "grey dead grass and pale stones, cold flat light",
    mist     = "grey-green grass under low mist, soft diffuse light",
    dusk     = "violet-tinged grass at dusk, soft cool light",
    nexus    = "grass in mixed gold and violet light, half warm and half cool",
}

------------------------------------------------------------------------
-- Screen backdrops (UI is drawn over the middle, so keep it calm).
------------------------------------------------------------------------
A.backdropTemplate = "A wide painted backdrop for a game menu screen, %s. The center of the image is calm " ..
    "and slightly darker so menu panels can sit over it; detail is at the edges. Evening light with mist. " ..
    "No people, no text."

A.backdrops = {
    { id = "bg_hub", file = "assets/backgrounds/hub_background.png",
      scene = "the inner courtyard of a fortified border keep at dusk, stone walls, braziers and stacked supply crates" },
    { id = "bg_level_select", file = "assets/backgrounds/level_select.png",
      scene = "seen from above, a weathered campaign map spread on a heavy wooden table, its land drawn as " ..
              "painted hills, forests and roads with no writing on it, held flat by a dagger and a candle stub" },
    { id = "bg_shop", file = "assets/backgrounds/shop.png",
      scene = "the interior of a quartermaster's armory with shelves of potions, crossbow bolts and shields " ..
              "lit by a warm lantern" },
    { id = "bg_tower_upgrade", file = "assets/backgrounds/tower_upgrade.png",
      scene = "a stonemason's workshop with small carved tower models on a workbench, chisels and blueprint " ..
              "sheets showing only drawn lines" },
    { id = "bg_pause", file = "assets/backgrounds/pause.png",
      scene = "a quiet night view from castle battlements over a misty valley, cold blue moonlight" },
}

------------------------------------------------------------------------
-- Level thumbnails (one image each; shown on 220 px wide cards).
------------------------------------------------------------------------
A.thumbTemplate = "A small painted preview of a tower defense battlefield, top-down three-quarter view: %s, " ..
    "with a winding road crossing it. Strong simple shapes that read at small size. No people, no text."

A.thumbs = {
    { id = "thumb_training_grounds", file = "assets/levels/training_grounds_thumb.png",
      scene = "a tidy training field with straw targets and a fenced dirt road" },
    { id = "thumb_wilderness", file = "assets/levels/wilderness_thumb.png",
      scene = "rolling green wilderness with scattered rocks and a stream" },
    { id = "thumb_ancient_ruins", file = "assets/levels/ancient_ruins_thumb.png",
      scene = "crumbling grey stone ruins and broken columns overgrown with moss" },
    { id = "thumb_sunlit_meadows", file = "assets/levels/sunlit_meadows_thumb.png",
      scene = "bright golden meadows with several forking roads" },
    { id = "thumb_crystal_spires", file = "assets/levels/crystal_spires_thumb.png",
      scene = "raised rock plateaus crowned with pale crystals, joined by wooden bridges" },
    { id = "thumb_celestial_citadel", file = "assets/levels/celestial_citadel_thumb.png",
      scene = "a round white-stone citadel at the center of a ring road under a gold sky" },
    { id = "thumb_haunted_forest", file = "assets/levels/haunted_forest_thumb.png",
      scene = "a dark twisted forest with a narrow winding road and pale green fog" },
    { id = "thumb_obsidian_caves", file = "assets/levels/obsidian_caves_thumb.png",
      scene = "black glassy cave tunnels lit by thin orange lava seams" },
    { id = "thumb_necropolis", file = "assets/levels/necropolis_thumb.png",
      scene = "a maze of tombs and mausoleums with two glowing violet portal arches" },
    { id = "thumb_misty_borderlands", file = "assets/levels/misty_borderlands_thumb.png",
      scene = "grey moorland half hidden by drifting banks of fog" },
    { id = "thumb_ethereal_ruins", file = "assets/levels/ethereal_ruins_thumb.png",
      scene = "pale floating stone ruins with broken walls over a soft blue glow" },
    { id = "thumb_nexus_of_balance", file = "assets/levels/nexus_of_balance_thumb.png",
      scene = "ground split into a sunlit half and a shadowed violet half, meeting at a stone circle" },
}

------------------------------------------------------------------------
-- Achievement icons: one sheet, 8 icons, box guide as image 1.
------------------------------------------------------------------------
A.icons = {
    id = "icons_achievements", guide = "art/guides/icon_sheet_8_guide.png",
    folder = "sprites/ui/achievements/",
    items = {
        { "first_tower", "one small stone tower" },
        { "tower_master", "exactly three small stone towers side by side" },
        { "wave_survivor", "a battered round shield with a crack across it" },
        { "hero_legend", "a gold crown resting on a laurel wreath" },
        { "resource_king", "a tidy stack of gold bars" },
        { "perfect_wave", "an unbroken round shield with a gold star on its face" },
        { "tower_synergy", "two small stone towers joined by a gold beam of light" },
        { "faction_master", "three crossed swords, gold, silver and violet" },
    },
    prompt = "Scene: An icon sheet of exactly 8 separate game icons on a transparent background, laid out as " ..
        "in image 1. Image 1 is the layout guide: 8 empty boxes in two rows of four. Put one icon in each box, " ..
        "centered, with clear space around it. Every icon sits on the same round bronze medallion with a thin " ..
        "gold rim, front-facing, all the same size. No ground under them and no shadows.\n\n" ..
        "Icons, left to right, top row then bottom: %s.",
}

------------------------------------------------------------------------
-- Sound effects (Mirelo SFX). Short, dry, no music.
------------------------------------------------------------------------
A.sfx = {
    { id = "sfx_enemy_death", file = "sounds/sfx/enemy_death.wav", dur = 1,
      prompt = "a short hollow crunch and a dry rattle as a small monster collapses, no voice" },
    { id = "sfx_player_damage", file = "sounds/sfx/player_damage.wav", dur = 1,
      prompt = "a heavy wooden gate being struck once, a dull thud with a short creak" },
    { id = "sfx_hero_ability", file = "sounds/sfx/hero_ability.wav", dur = 2,
      prompt = "a bright magical whoosh rising into a short shimmering chime" },
    { id = "sfx_purchase", file = "sounds/sfx/purchase.wav", dur = 1,
      prompt = "a few gold coins dropped into a leather pouch, short and crisp" },
    { id = "sfx_level_up", file = "sounds/sfx/level_up.wav", dur = 2,
      prompt = "a short triumphant rising harp glissando ending on a bell" },
    { id = "sfx_shot_arrow", file = "sounds/sfx/shot_arrow.wav", dur = 1,
      prompt = "a single bowstring twang and an arrow whoosh" },
    { id = "sfx_shot_cannon", file = "sounds/sfx/shot_cannon.wav", dur = 1,
      prompt = "a single deep mortar boom with a short echo" },
    { id = "sfx_shot_magic", file = "sounds/sfx/shot_magic.wav", dur = 1,
      prompt = "a quick crackling arcane zap" },
    { id = "sfx_shot_frost", file = "sounds/sfx/shot_frost.wav", dur = 1,
      prompt = "a quick icy crystalline shatter and hiss" },
    { id = "sfx_shot_bolt", file = "sounds/sfx/shot_bolt.wav", dur = 1,
      prompt = "a heavy crossbow thunk and a bolt whoosh" },
    { id = "sfx_shot_bomb", file = "sounds/sfx/shot_bomb.wav", dur = 1,
      prompt = "a hollow mortar thump followed by a short fizzing fuse" },
}

return A
