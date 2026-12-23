# Art prompt pack

Generated from `art/assets.lua` by `tools/artkit`. Do not edit by hand: change the data and rebuild.
Workflow, file naming and the accept checklist are in `art/README.md`.

Every image prompt below already ends with the style block:

```text
Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

## 1. Set the look first

Run these three, pick one of each, and send them to me before anything else. Everything after redraws from them.

### tower_archer

- Save as: `art/incoming/tower_archer_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 1:1. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: nothing

```text
A single archer tower for a tower defense game, alone and centered on a transparent background, top-down three-quarter view. A round tower of fitted grey stone topped by a wooden lookout platform with a ring of pointed wooden stakes along its edge and a bare wooden flagpole with a gold finial. It stands on a square grey stone base that fills the lower third. The whole tower is in frame with clear space on all sides. No ground, no shadow under it, no people.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_zombie

- Save as: `art/incoming/enemy_zombie_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = `art/guides/walk_sheet_guide.png`

```text
Scene: A character walk sheet for a 2D game: twelve full-body drawings of the same zombie in a grid of 4 rows and 3 columns on a transparent background, laid out exactly as in image 1. Image 1 is the pose and layout guide: twelve gray mannequins. Replace each mannequin with the zombie, in the same cell, the same pose, the same facing and the same size.

Layout: Row 1 walks toward the camera. Row 2 walks right. Row 3 walks left. Row 4 walks away, seen from behind. Each row is left foot forward, standing still, right foot forward. Big, obvious strides with arms swinging. One figure per cell, centered, every foot in a row on one line, wide clear space between figures. The same zombie, the same gear and the same height in all twelve.

Character: A hunched, shambling zombie with sickly green skin, sunken dark eyes and thin limbs. One dominant color: sickly green.

Gear: A ragged brown hooded tunic with a torn hem and bare green feet. Plain surfaces throughout.

Details: Drawn from slightly above, to match a top-down three-quarter game map. Large head, compact body. Transparent background, with empty space under the feet.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### map_level1

- Save as: `art/incoming/map_level1_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6; if it moves the road again, try Nano Banana Pro. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality high, 2K (4K if offered).
- Attach: image 1 = `art/guides/map_level1_blockout.png`

```text
Scene: Repaint image 1 as a finished painted map for a tower defense game, seen from directly above. Image 1 is a gray layout: the dark gray band is the road and the light gray is grass. Keep the road exactly where the dark band is: the same path, the same width, the same square corners, in the same places across the whole image. Do not add, move, straighten, widen or smooth any part of it.

Road: packed brown earth. Any stone edging lies inside the dark band, so the road with its edging is no wider than the band. The road runs along the very top edge from the top left corner and has exactly eight right-angle turns. Its far end is the short stretch in the lower part of the image, right of center, where a small ruined stone gate stands across the road.

Ground: open, flat mossy grass, even and uncluttered so a tower can stand on any patch of it, with small rocks, wildflowers and short tufts only. No trees, no buildings, no towers, no units, no animals, no smoke, no flags.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

## 2. Other towers

### tower_cannon

- Save as: `art/incoming/tower_cannon_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 1:1. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `tower_archer` final

```text
Image 1 is an approved tower from the same set. Draw a different tower in the same set: keep exactly the square stone base, its size and shape, the camera angle, the scale, the light and the painting style. Change only the tower above the base. A single cannon tower for a tower defense game, alone and centered on a transparent background, top-down three-quarter view. A squat square stone bastion with thick crenellated walls and one short black iron mortar on top pointing straight up, gold bands around its muzzle. It stands on a square grey stone base that fills the lower third. The whole tower is in frame with clear space on all sides. No ground, no shadow under it, no people.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### tower_magic

- Save as: `art/incoming/tower_magic_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 1:1. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `tower_archer` final

```text
Image 1 is an approved tower from the same set. Draw a different tower in the same set: keep exactly the square stone base, its size and shape, the camera angle, the scale, the light and the painting style. Change only the tower above the base. A single mage tower for a tower defense game, alone and centered on a transparent background, top-down three-quarter view. A slender tower of pale stone with smooth carved bands, open at the top, where one large violet crystal floats upright above the rim. It stands on a square grey stone base that fills the lower third. The whole tower is in frame with clear space on all sides. No ground, no shadow under it, no people.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### tower_frost

- Save as: `art/incoming/tower_frost_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 1:1. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `tower_archer` final

```text
Image 1 is an approved tower from the same set. Draw a different tower in the same set: keep exactly the square stone base, its size and shape, the camera angle, the scale, the light and the painting style. Change only the tower above the base. A single frost tower for a tower defense game, alone and centered on a transparent background, top-down three-quarter view. A tower of blue-grey stone whose crown is a cluster of tall pale ice-blue crystals, with frost on the upper stones. It stands on a square grey stone base that fills the lower third. The whole tower is in frame with clear space on all sides. No ground, no shadow under it, no people.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### tower_crossbow

- Save as: `art/incoming/tower_crossbow_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 1:1. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `tower_archer` final

```text
Image 1 is an approved tower from the same set. Draw a different tower in the same set: keep exactly the square stone base, its size and shape, the camera angle, the scale, the light and the painting style. Change only the tower above the base. A single crossbow tower for a tower defense game, alone and centered on a transparent background, top-down three-quarter view. A sturdy tower of dark timber over stone, bound with iron straps, with a roofed firing deck on top and narrow firing slits on all four sides. It stands on a square grey stone base that fills the lower third. The whole tower is in frame with clear space on all sides. No ground, no shadow under it, no people.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### tower_bombard

- Save as: `art/incoming/tower_bombard_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 1:1. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `tower_archer` final

```text
Image 1 is an approved tower from the same set. Draw a different tower in the same set: keep exactly the square stone base, its size and shape, the camera angle, the scale, the light and the painting style. Change only the tower above the base. A single bombard tower for a tower defense game, alone and centered on a transparent background, top-down three-quarter view. A low, wide round drum tower of stone wrapped in iron bands, with one fat iron mortar on top pointing straight up and a small stack of round iron bombs beside it. It stands on a square grey stone base that fills the lower third. The whole tower is in frame with clear space on all sides. No ground, no shadow under it, no people.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

## 3. Other enemies

### enemy_skeleton

- Save as: `art/incoming/enemy_skeleton_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different skeleton warrior. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: An upright skeleton with bone-white bones and a grinning skull. One dominant color: bone white.

Gear: A small round wooden shield on its left forearm and a rusted short sword in its right hand. No armor. Plain surfaces throughout.

Not carried over: No hood, no tunic, no green skin. The skull is bare.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_orc

- Save as: `art/incoming/enemy_orc_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different orc brute. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: A broad, heavy orc with rust-red skin, small tusks and a thick neck, taller and wider in the shoulders than the zombie. One dominant color: rust red.

Gear: A dented iron helmet with two short horns, a leather kilt and a heavy wooden club in its right hand. Plain surfaces throughout.

Not carried over: No hood, no tunic. Skin is rust red, not green.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_necromancer

- Save as: `art/incoming/enemy_necromancer_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different necromancer. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: A gaunt pale figure whose face is in deep shadow under a tall pointed hood. One dominant color: violet.

Gear: A long violet robe that reaches the ankles with a bone-white trim, and a tall dark staff in its right hand topped with a pale green orb. Plain surfaces throughout.

Not carried over: No green skin, no torn hem. The hood is tall and pointed and the robe is whole.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_dragon

- Save as: `art/incoming/enemy_dragon_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different young dragon flying. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: A young dragon with ember-orange scales, a cream belly, two short horns and a long tail, flying with its wings spread. In each row the three frames are wings raised, wings level, wings lowered, instead of footsteps. It hovers with empty space below it and no feet on a line. One dominant color: ember orange.

Gear: No gear. Plain surfaces throughout.

Not carried over: No hood, no clothing, no human body. It is a four-legged winged dragon.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_banshee

- Save as: `art/incoming/enemy_banshee_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different banshee. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: A floating female ghost with long streaming silver-white hair, a pale blue-white translucent body and hollow glowing pale cyan eyes. Her body ends in a long tattered wisp instead of legs; she hovers above the ground. In each row the three frames are hair and robe swept back, level, swept forward, instead of footsteps. One dominant color: pale ghostly blue-white.

Gear: A long tattered grey-blue funeral shroud. Plain surfaces throughout.

Not carried over: No hood, no brown tunic, no green skin, no feet.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_goblin

- Save as: `art/incoming/enemy_goblin_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different goblin skirmisher. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: A small, wiry, quick goblin with mustard-yellow skin, huge pointed ears, a long nose and a sly grin, a little shorter than the zombie, leaning forward as if running. One dominant color: mustard yellow.

Gear: A rust-red bandana, a patched leather vest, bare feet and a curved iron dagger in each hand. Plain surfaces throughout.

Not carried over: No hood, no tunic, no green skin.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_shaman

- Save as: `art/incoming/enemy_shaman_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different orc shaman. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: An old, stooped orc with rust-red skin, small tusks and white braided hair, a little taller than the zombie. One dominant color: teal, from his cloak and the glow.

Gear: A teal feathered hide cloak over the shoulders, a bone necklace, a leather kilt and a gnarled wooden staff in his right hand topped with a ram skull and a soft teal-green glow. Plain surfaces throughout.

Not carried over: No hood, no brown tunic, no green skin.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_troll

- Save as: `art/incoming/enemy_troll_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different troll bulwark. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: A huge hulking troll with slate blue-grey skin, a heavy brow, a big underbite with two tusks and long arms, taller and much wider than the zombie. One dominant color: slate blue-grey.

Gear: A huge rectangular wooden tower shield bound with dark iron bands held in front on its left arm, iron shoulder plates and a hide loincloth. Plain surfaces throughout.

Not carried over: No hood, no tunic, no green skin.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_wisp

- Save as: `art/incoming/enemy_wisp_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different forest wisp. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: A small floating forest spirit, about half the height of the zombie: a round glowing body of pale lime-green light with a darker green core, two small dark eyes, two tiny leaf-like wings and a short trailing tail of light. It hovers above the ground. In each row the three frames are wings up, level, down. Crisp edges with no glow or haze around it. One dominant color: pale lime green.

Gear: A tiny crown of twigs and leaves. Plain surfaces throughout.

Not carried over: No hood, no tunic, no body, no arms, no legs, no feet.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_golem

- Save as: `art/incoming/enemy_golem_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different stone golem. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: A hulking golem built of heavy grey boulders held together by moss and roots, with small glowing amber rune eyes and amber cracks between the stones, a small head sunk between huge rocky shoulders, long arms with boulder fists. Taller and much wider than the zombie. One dominant color: mossy stone grey.

Gear: No gear. Patches of green moss and a few small ferns growing on the shoulders. Plain surfaces throughout.

Not carried over: No hood, no tunic, no skin, no cloth.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_harpy

- Save as: `art/incoming/enemy_harpy_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different harpy flying. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: A wild harpy: the head and upper body of a gaunt woman with tangled dark hair and fierce yellow eyes, large wings of rust-brown and tawny feathers instead of arms, and the scaly legs and hooked talons of a bird of prey. She flies with her wings spread, hovering. In each row the three frames are wings raised, level, lowered, instead of footsteps. One dominant color: rust brown.

Gear: A ragged feather skirt and a necklace of small bones. Plain surfaces throughout.

Not carried over: No hood, no tunic, no green skin, no human arms.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_wraith

- Save as: `art/incoming/enemy_wraith_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different wraith. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: A gaunt, tall wraith that glides low above the road with no legs: a ragged hooded cloak of deep ink-black and dark indigo cloth that ends in long torn tatters just above the ground, two long thin grey-blue clawed hands, and inside the hood no face, only darkness with two small cold magenta eyes. Thin magenta cracks of light run along the hem like fractures. In each row the three frames are cloak tatters swept back, level, swept forward, instead of footsteps. Crisp edges with no glow, haze or smoke around it. One dominant color: ink black with indigo.

Gear: No weapon. A rusted iron chain loosely wrapped around the waist. Plain surfaces throughout.

Not carried over: No brown tunic, no green skin, no visible face, no feet, no pale or white ghost body.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### enemy_rift_sapper

- Save as: `art/incoming/enemy_rift_sapper_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different rift sapper. Keep exactly: the grid, the place of every figure, every pose and facing, the camera, the height of the figures, the proportions, the painting style and the transparent background. Change only the creature and its gear.

Character: A stocky, hunched rift creature a little shorter and wider than the zombie, with ash-grey hide covered in dark charcoal chitin plates on the back and shoulders, four small glowing magenta eyes, a wide jaw and thick clawed hands. Crisp edges with no glow or haze around the figure or the crystals. One dominant color: ash grey with charcoal plates.

Gear: A heavy iron pry bar held in both hands, and a lumpy leather sack on its back with a few sharp magenta crystals poking out of the top. Plain surfaces throughout.

Not carried over: No hood, no tunic, no green skin, no robe.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

## 3b. Champion walk sheets

### hero_galahad

- Save as: `art/incoming/hero_galahad_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet; image 2 = `assets/heroes/galahad.jpg`

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different character, Sir Galahad, a guardian knight. Keep exactly: the grid of 4 rows and 3 columns, the place of every figure, every facing (row 1 toward the camera, row 2 facing right, row 3 facing left, row 4 seen from behind), every stride (left foot forward, standing, right foot forward), the camera, the height of the figures, the painting style and the transparent background. Change only the character and their gear. This character stands upright and tall, not hunched like image 1.

Image 2 is this character's portrait: take the outfit, colors, hair and weapon from it. Paint the face small and simple in the sheet's own style.

Character: A broad-shouldered young man with short swept golden-blond hair and a bare head, standing upright and tall. One dominant color: white with gold trim.

Gear: White plate armor with gold trim, gold sun-shaped pauldrons, a white cloak hanging straight to the knees, and a longsword held point-down in his right hand. Plain surfaces throughout.

Not carried over: No hood, no brown tunic, no green skin. No wings on the back, no staff, no helmet.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### hero_celestia

- Save as: `art/incoming/hero_celestia_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet; image 2 = `assets/heroes/celestia.jpg`

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different character, Lady Celestia, a healer and light mage. Keep exactly: the grid of 4 rows and 3 columns, the place of every figure, every facing (row 1 toward the camera, row 2 facing right, row 3 facing left, row 4 seen from behind), every stride (left foot forward, standing, right foot forward), the camera, the height of the figures, the painting style and the transparent background. Change only the character and their gear. This character stands upright and tall, not hunched like image 1.

Image 2 is this character's portrait: take the outfit, colors, hair and weapon from it. Paint the face small and simple in the sheet's own style.

Character: A slender woman with long straight silver-white hair falling past her shoulders, standing upright. One dominant color: pale sky blue with white.

Gear: A long white robe with gold trim that reaches the ankles, small gold shoulder plates, a pale sky-blue cape, and a tall gold staff in her right hand topped with a gold sun disc with short rays. Crisp edges, no glow or light rays around the sun disc. Plain surfaces throughout.

Not carried over: No hood, no brown tunic, no green skin. No armor on the legs, no sword, no helmet. The hair is long and loose, not short and not blond.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### hero_malachi

- Save as: `art/incoming/hero_malachi_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet; image 2 = `assets/heroes/malachi.jpg`

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different character, Malachi, a soul reaper. Keep exactly: the grid of 4 rows and 3 columns, the place of every figure, every facing (row 1 toward the camera, row 2 facing right, row 3 facing left, row 4 seen from behind), every stride (left foot forward, standing, right foot forward), the camera, the height of the figures, the painting style and the transparent background. Change only the character and their gear. This character stands upright and tall, not hunched like image 1.

Image 2 is this character's portrait: take the outfit, colors, hair and weapon from it. Paint the face small and simple in the sheet's own style.

Character: A tall gaunt man with grey-pale skin, a hollow-cheeked stern face and long straight silver hair to the shoulders, standing upright. One dominant color: black with dark blood red.

Gear: Spiked black plate armor with sharp curved spikes on the shoulders, thin dark-red rune lines across the chest, a small bone skull on the chest, and a tall black staff in his right hand topped with a horned skull holding a red crystal. Crisp edges, no glow, no smoke. Plain surfaces throughout.

Not carried over: No hood, no brown tunic, no green skin. No long robe, no moon symbols, no gold. The hair is silver, not black.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### hero_morgana

- Save as: `art/incoming/hero_morgana_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet; image 2 = `assets/heroes/morgana.jpg`

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different character, Morgana, a hexer and binder. Keep exactly: the grid of 4 rows and 3 columns, the place of every figure, every facing (row 1 toward the camera, row 2 facing right, row 3 facing left, row 4 seen from behind), every stride (left foot forward, standing, right foot forward), the camera, the height of the figures, the painting style and the transparent background. Change only the character and their gear. This character stands upright and tall, not hunched like image 1.

Image 2 is this character's portrait: take the outfit, colors, hair and weapon from it. Paint the face small and simple in the sheet's own style.

Character: A pale woman with long straight jet-black hair past her shoulders, standing upright. One dominant color: black with silver moon patterns.

Gear: A long black robe to the ankles with wide sleeves and silver-white crescent moon and rune embroidery, a black mantle at the shoulders, and a tall gold staff in her right hand topped with an open crescent holding a pale full-moon orb. Crisp edges, no glow. Plain surfaces throughout.

Not carried over: No hood up, no brown tunic, no green skin. No armor, no spikes, no skulls. The hair is black, not silver.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### hero_zephyr

- Save as: `art/incoming/hero_zephyr_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet; image 2 = `assets/heroes/zephyr.jpg`

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different character, Zephyr, a storm duelist. Keep exactly: the grid of 4 rows and 3 columns, the place of every figure, every facing (row 1 toward the camera, row 2 facing right, row 3 facing left, row 4 seen from behind), every stride (left foot forward, standing, right foot forward), the camera, the height of the figures, the painting style and the transparent background. Change only the character and their gear. This character stands upright and tall, not hunched like image 1.

Image 2 is this character's portrait: take the outfit, colors, hair and weapon from it. Paint the face small and simple in the sheet's own style.

Character: A weathered man of about thirty with short black hair, a strong jaw and a small scar over one brow, standing upright with a fighter's bearing. One dominant color: polished steel silver with crimson red.

Gear: Polished steel plate armor over a crimson-red tunic with red sleeves showing at the elbows, steel gauntlets and boots, and a long straight steel sword in his right hand with a thin pale-blue edge along the blade. Crisp edges, no lightning, no glow. Plain surfaces throughout.

Not carried over: No hood, no brown tunic, no green skin. No cloak, no cape, no staff, no wings. The hair is short and black.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### hero_lyra

- Save as: `art/incoming/hero_lyra_v2.png` (next try `_v3`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 3:4. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = the approved `enemy_zombie` sheet; image 2 = `assets/heroes/lyra.jpg`

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different character, Lyra, a balance mage. Keep exactly: the grid of 4 rows and 3 columns, the place of every figure, every facing (row 1 toward the camera, row 2 facing right, row 3 facing left, row 4 seen from behind), every stride (left foot forward, standing, right foot forward), the camera, the height of the figures, the painting style and the transparent background. Change only the character and their gear. This character stands upright and tall, not hunched like image 1.

Image 2 is this character's portrait: take the outfit, colors, hair and weapon from it. Paint the face small and simple in the sheet's own style.

Character: A young woman with chin-length straight silver-white hair cut in a bob, standing upright. One dominant color: deep night blue with gold stars.

Gear: A deep night-blue cloak worn with the hood down, reaching the ankles, scattered with small gold stars, one large gold crescent moon on the back, a round gold brooch at the throat, and a tall gold staff in her right hand topped with an open gold ring holding a small pale orb. Crisp edges, no glow. Plain surfaces throughout.

Not carried over: No hood up, no brown tunic, no green skin. No armor, no sword. The hair is short, not long.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

## 4. Screen backdrops

### bg_hub

- Save as: `art/incoming/bg_hub_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6 or Nano Banana Pro. Aspect 16:9. Background: opaque.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: nothing

```text
A wide painted backdrop for a game menu screen, the inner courtyard of a fortified border keep at dusk, stone walls, braziers and stacked supply crates. The center of the image is calm and slightly darker so menu panels can sit over it; detail is at the edges. Evening light with mist. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### bg_level_select

- Save as: `art/incoming/bg_level_select_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6 or Nano Banana Pro. Aspect 16:9. Background: opaque.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: nothing

```text
A wide painted backdrop for a game menu screen, seen from above, a weathered campaign map spread on a heavy wooden table, its land drawn as painted hills, forests and roads with no writing on it, held flat by a dagger and a candle stub. The center of the image is calm and slightly darker so menu panels can sit over it; detail is at the edges. Evening light with mist. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### bg_shop

- Save as: `art/incoming/bg_shop_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6 or Nano Banana Pro. Aspect 16:9. Background: opaque.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: nothing

```text
A wide painted backdrop for a game menu screen, the interior of a quartermaster's armory with shelves of potions, crossbow bolts and shields lit by a warm lantern. The center of the image is calm and slightly darker so menu panels can sit over it; detail is at the edges. Evening light with mist. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### bg_tower_upgrade

- Save as: `art/incoming/bg_tower_upgrade_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6 or Nano Banana Pro. Aspect 16:9. Background: opaque.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: nothing

```text
A wide painted backdrop for a game menu screen, a stonemason's workshop with small carved tower models on a workbench, chisels and blueprint sheets showing only drawn lines. The center of the image is calm and slightly darker so menu panels can sit over it; detail is at the edges. Evening light with mist. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### bg_pause

- Save as: `art/incoming/bg_pause_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6 or Nano Banana Pro. Aspect 16:9. Background: opaque.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: nothing

```text
A wide painted backdrop for a game menu screen, a quiet night view from castle battlements over a misty valley, cold blue moonlight. The center of the image is calm and slightly darker so menu panels can sit over it; detail is at the edges. Evening light with mist. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

## 5. Level thumbnails

### thumb_training_grounds

- Save as: `art/incoming/thumb_training_grounds_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality medium, 1K.
- Attach: nothing

```text
A small painted preview of a tower defense battlefield, top-down three-quarter view: a tidy training field with straw targets and a fenced dirt road, with a winding road crossing it. Strong simple shapes that read at small size. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### thumb_wilderness

- Save as: `art/incoming/thumb_wilderness_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality medium, 1K.
- Attach: nothing

```text
A small painted preview of a tower defense battlefield, top-down three-quarter view: rolling green wilderness with scattered rocks and a stream, with a winding road crossing it. Strong simple shapes that read at small size. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### thumb_ancient_ruins

- Save as: `art/incoming/thumb_ancient_ruins_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality medium, 1K.
- Attach: nothing

```text
A small painted preview of a tower defense battlefield, top-down three-quarter view: crumbling grey stone ruins and broken columns overgrown with moss, with a winding road crossing it. Strong simple shapes that read at small size. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### thumb_sunlit_meadows

- Save as: `art/incoming/thumb_sunlit_meadows_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality medium, 1K.
- Attach: nothing

```text
A small painted preview of a tower defense battlefield, top-down three-quarter view: bright golden meadows with several forking roads, with a winding road crossing it. Strong simple shapes that read at small size. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### thumb_crystal_spires

- Save as: `art/incoming/thumb_crystal_spires_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality medium, 1K.
- Attach: nothing

```text
A small painted preview of a tower defense battlefield, top-down three-quarter view: raised rock plateaus crowned with pale crystals, joined by wooden bridges, with a winding road crossing it. Strong simple shapes that read at small size. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### thumb_celestial_citadel

- Save as: `art/incoming/thumb_celestial_citadel_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality medium, 1K.
- Attach: nothing

```text
A small painted preview of a tower defense battlefield, top-down three-quarter view: a round white-stone citadel at the center of a ring road under a gold sky, with a winding road crossing it. Strong simple shapes that read at small size. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### thumb_haunted_forest

- Save as: `art/incoming/thumb_haunted_forest_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality medium, 1K.
- Attach: nothing

```text
A small painted preview of a tower defense battlefield, top-down three-quarter view: a dark twisted forest with a narrow winding road and pale green fog, with a winding road crossing it. Strong simple shapes that read at small size. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### thumb_obsidian_caves

- Save as: `art/incoming/thumb_obsidian_caves_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality medium, 1K.
- Attach: nothing

```text
A small painted preview of a tower defense battlefield, top-down three-quarter view: black glassy cave tunnels lit by thin orange lava seams, with a winding road crossing it. Strong simple shapes that read at small size. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### thumb_necropolis

- Save as: `art/incoming/thumb_necropolis_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality medium, 1K.
- Attach: nothing

```text
A small painted preview of a tower defense battlefield, top-down three-quarter view: a maze of tombs and mausoleums with two glowing violet portal arches, with a winding road crossing it. Strong simple shapes that read at small size. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### thumb_misty_borderlands

- Save as: `art/incoming/thumb_misty_borderlands_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality medium, 1K.
- Attach: nothing

```text
A small painted preview of a tower defense battlefield, top-down three-quarter view: grey moorland half hidden by drifting banks of fog, with a winding road crossing it. Strong simple shapes that read at small size. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### thumb_ethereal_ruins

- Save as: `art/incoming/thumb_ethereal_ruins_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality medium, 1K.
- Attach: nothing

```text
A small painted preview of a tower defense battlefield, top-down three-quarter view: pale floating stone ruins with broken walls over a soft blue glow, with a winding road crossing it. Strong simple shapes that read at small size. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

### thumb_nexus_of_balance

- Save as: `art/incoming/thumb_nexus_of_balance_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality medium, 1K.
- Attach: nothing

```text
A small painted preview of a tower defense battlefield, top-down three-quarter view: ground split into a sunlit half and a shadowed violet half, meeting at a stone circle, with a winding road crossing it. Strong simple shapes that read at small size. No people, no text.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

## 6. Achievement icons

### icons_achievements

- Save as: `art/incoming/icons_achievements_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6. Aspect 16:9. Background: transparent.
- Draft: quality low, 1K. Final: quality high, 2K.
- Attach: image 1 = `art/guides/icon_sheet_8_guide.png`

```text
Scene: An icon sheet of exactly 8 separate game icons on a transparent background, laid out as in image 1. Image 1 is the layout guide: 8 empty boxes in two rows of four. Put one icon in each box, centered, with clear space around it. Every icon sits on the same round bronze medallion with a thin gold rim, front-facing, all the same size. No ground under them and no shadows.

Icons, left to right, top row then bottom: one small stone tower; exactly three small stone towers side by side; a battered round shield with a crack across it; a gold crown resting on a laurel wreath; a tidy stack of gold bars; an unbroken round shield with a gold star on its face; two small stone towers joined by a gold beam of light; three crossed swords, gold, silver and violet.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

## 7. Sound effects

### sfx_enemy_death

- Save as: `art/incoming/sfx_enemy_death_v1.wav` (next try `_v2`; never overwrite). Format: wav or mp3.
- Model: Mirelo SFX (text to audio). Duration: 1 s.
- Attach: nothing

```text
a short hollow crunch and a dry rattle as a small monster collapses, no voice
```

### sfx_player_damage

- Save as: `art/incoming/sfx_player_damage_v1.wav` (next try `_v2`; never overwrite). Format: wav or mp3.
- Model: Mirelo SFX (text to audio). Duration: 1 s.
- Attach: nothing

```text
a heavy wooden gate being struck once, a dull thud with a short creak
```

### sfx_hero_ability

- Save as: `art/incoming/sfx_hero_ability_v1.wav` (next try `_v2`; never overwrite). Format: wav or mp3.
- Model: Mirelo SFX (text to audio). Duration: 2 s.
- Attach: nothing

```text
a bright magical whoosh rising into a short shimmering chime
```

### sfx_purchase

- Save as: `art/incoming/sfx_purchase_v1.wav` (next try `_v2`; never overwrite). Format: wav or mp3.
- Model: Mirelo SFX (text to audio). Duration: 1 s.
- Attach: nothing

```text
a few gold coins dropped into a leather pouch, short and crisp
```

### sfx_level_up

- Save as: `art/incoming/sfx_level_up_v1.wav` (next try `_v2`; never overwrite). Format: wav or mp3.
- Model: Mirelo SFX (text to audio). Duration: 2 s.
- Attach: nothing

```text
a short triumphant rising harp glissando ending on a bell
```

### sfx_shot_arrow

- Save as: `art/incoming/sfx_shot_arrow_v1.wav` (next try `_v2`; never overwrite). Format: wav or mp3.
- Model: Mirelo SFX (text to audio). Duration: 1 s.
- Attach: nothing

```text
a single bowstring twang and an arrow whoosh
```

### sfx_shot_cannon

- Save as: `art/incoming/sfx_shot_cannon_v1.wav` (next try `_v2`; never overwrite). Format: wav or mp3.
- Model: Mirelo SFX (text to audio). Duration: 1 s.
- Attach: nothing

```text
a single deep mortar boom with a short echo
```

### sfx_shot_magic

- Save as: `art/incoming/sfx_shot_magic_v1.wav` (next try `_v2`; never overwrite). Format: wav or mp3.
- Model: Mirelo SFX (text to audio). Duration: 1 s.
- Attach: nothing

```text
a quick crackling arcane zap
```

### sfx_shot_frost

- Save as: `art/incoming/sfx_shot_frost_v1.wav` (next try `_v2`; never overwrite). Format: wav or mp3.
- Model: Mirelo SFX (text to audio). Duration: 1 s.
- Attach: nothing

```text
a quick icy crystalline shatter and hiss
```

### sfx_shot_bolt

- Save as: `art/incoming/sfx_shot_bolt_v1.wav` (next try `_v2`; never overwrite). Format: wav or mp3.
- Model: Mirelo SFX (text to audio). Duration: 1 s.
- Attach: nothing

```text
a heavy crossbow thunk and a bolt whoosh
```

### sfx_shot_bomb

- Save as: `art/incoming/sfx_shot_bomb_v1.wav` (next try `_v2`; never overwrite). Format: wav or mp3.
- Model: Mirelo SFX (text to audio). Duration: 1 s.
- Attach: nothing

```text
a hollow mortar thump followed by a short fizzing fuse
```

## 8. Map plates for the other levels (optional)

Every level already has a plate built in code from the Sunlit Meadows painting (`systems/plate.lua`).
A painted plate replaces it. Run `map_level1` first: these attach its approved final as image 2 so the
look matches. Process each with `tools/artcut mapfix <map> art/guides/<blockout> sprites/maps/<level id>.png 1536 1152`.

Already painted (the level's road was fitted to the painting, so no blockout): `crystal_spires`, `haunted_forest`, `obsidian_caves`, `necropolis`, `misty_borderlands`, `ethereal_ruins`, `nexus_of_balance`, `ancient_ruins`.

### map_celestial_citadel

Done (2026-12-23): painted at 16:9 from `tools/maps/guides.py`, see `art/manifest.md`. The 4:3 prompt below was not used.

- Save as: `art/incoming/map_celestial_citadel_v1.png` (next try `_v2`; never overwrite). Format: png.
- Model: GPT Image 2.6; if it moves the road again, try Nano Banana Pro. Aspect 4:3. Background: opaque.
- Draft: quality low, 1K. Final: quality high, 2K (4K if offered).
- Attach: image 1 = `art/guides/map_celestial_citadel_blockout.png`, image 2 = the approved `map_level1` final

```text
Scene: Repaint image 1 as a finished painted map for a tower defense game, seen from directly above, in the same painting style, road and grass as image 2. Image 1 is a gray layout: the dark gray band is the road and the light gray is grass. Keep the road exactly where the dark band is: the same path, the same width, the same square corners, in the same places across the whole image. Do not add, move, straighten, widen or smooth any part of it.

Road: packed brown earth with stone edging inside the dark band. It enters at the left edge near the top and has exactly 8 right-angle turns. Its far end is in the middle part of the image, near the center, where a small ruined stone gate stands across the road, copied from image 2.

Ground: open, flat grass, even and uncluttered so a tower can stand on any patch of it, with small white limestone stones and short tufts only, sunlit golden-green grass, warm late light. No open ground is brown, tan or sandstone: those colors belong to the road alone. No trees, no buildings, no towers, no units, no animals, no smoke, no flags.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```
