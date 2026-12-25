# Hero creator figures: walk sheet prompts

The Radiant tank's six figures (owner, 2026-12-25), three sheets each: this walk sheet, then the two attack sheets, whose
prompts are printed by

    python3 tools/artkit/attack_prompts.py radiant_tank_<m|f><1-3> fight|map

GPT Image 2.6, 2K, quality high, transparent, 2 credits each. Walk sheets are 3:4 with two images attached: image 1 the
approved `enemy_zombie` sheet, image 2 the figure's portrait with medium brown hair (job ids in `art/manifest.md`). Every
figure is painted once, with medium brown hair; dark and light are made in the game (`systems/hair.lua`).

Save as `art/incoming/hero_radiant_tank_<figure>_v1.png` (`_attack_v1`, `_fight_attack_v1`), then cut all of them with

    python3 tools/artkit/creator_sheets.py

which needs a hair mask for each sheet in `art/hair`.

## The part every prompt shares

`<kind>` is the name given with each figure below; its Character, Gear and Not carried over go in the middle.

```text
Scene: Image 1 is an approved walk sheet. Redraw the whole sheet as a different character, <kind>. Keep exactly: the grid of 4 rows and 3 columns, the place of every figure, every facing (row 1 toward the camera, row 2 facing right, row 3 facing left, row 4 seen from behind), every stride (left foot forward, standing, right foot forward), the camera, the height of the figures, the painting style and the transparent background. Change only the character and their gear. This character stands upright and tall, not hunched like image 1.

Image 2 is this character's portrait: take the outfit, colors, hair and gear from it. Paint the face small and simple in the sheet's own style.

<the figure>

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left. A dark-fantasy borderland of mossy grass, packed earth roads, grey stone and weathered timber. The defenders' towers are grey stone and warm wood with gold trim; the invaders are undead and monsters in sickly green, bone white, rust red, violet and ember orange. Muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no logos.
```

## radiant_tank_m1: a shield knight

```text
Character: A very broad, heavily built man with fair skin and medium-brown hair reaching the jaw, bare head, standing upright and tall. One dominant color: white with gold trim.

Gear: Thick white plate armor with gold edges, big plain rounded pauldrons, a high gold collar, a brown belt, white and gold greaves, one tall white kite shield with a gold rim and a gold sun carried on his left arm, and one short broad sword held low in his right hand. The shield is no taller than from his shoulder to his knee. Plain surfaces throughout.

Not carried over: No hood, no brown tunic, no green skin. No helmet, no wings, no cape, no second sword, no battlements or background.
```

## radiant_tank_m2: a hammer knight

```text
Character: A very broad, heavily muscled man with dark brown skin, a short beard and wavy medium-brown hair reaching the jaw, bare head, bare muscular arms, standing upright and tall. One dominant color: white with gold trim.

Gear: A white surcoat with gold trim to the knee over gold scale mail, one oversized gold pauldron shaped like a lion's head on his left shoulder, a brown belt with a gold buckle, gold bracers, brown boots with gold greaves, and one massive two-handed warhammer with a square white stone head banded in gold, resting on his right shoulder in both hands or one. The hammer head stays close to his shoulder and no higher than the top of his head. Plain surfaces throughout.

Not carried over: No hood, no brown tunic, no green skin. No helmet, no wings, no cape, no shield, no second hammer, no battlements or background.
```

## radiant_tank_m3: a veteran gate warden

```text
Character: A very broad, stocky man in his forties with tanned skin, light stubble and straight medium-brown hair reaching the jaw, bare head, standing upright and tall. One dominant color: ivory white with bronze-gold edges.

Gear: Battle-worn ivory plate armor with bronze-gold edges, a thick cream-white fur collar around the shoulders, dark chain mail at the elbows, a brown belt and chest strap, ivory greaves, one round white shield with a gold rim and a gold sunburst boss on his left arm, and one heavy flanged gold mace held low in his right hand. The shield is no wider than his torso. Plain surfaces throughout.

Not carried over: No hood, no brown tunic, no green skin. No helmet, no wings, no cape, no second weapon, no battlements or background.
```

## radiant_tank_f1: a shield knight

```text
Character: A tall, broad-shouldered, muscular woman with fair skin and medium-brown hair reaching the jaw, bare head, standing upright and tall. One dominant color: white with gold trim.

Gear: Thick white full plate armor with gold edges, a solid closed breastplate, rounded pauldrons, a high gold collar, a brown belt, white and gold greaves, one tall white kite shield with a gold rim and a gold sun carried on her left arm, and one short broad sword held low in her right hand. The shield is no taller than from her shoulder to her knee. Plain surfaces throughout.

Not carried over: No hood, no brown tunic, no green skin. No helmet, no wings, no cape, no second sword, no battlements or background.
```

## radiant_tank_f2: a hammer knight

```text
Character: A tall, broad-shouldered, very muscular woman with dark brown skin and wavy medium-brown hair reaching the jaw, bare head, bare muscular arms, standing upright and tall. One dominant color: white with gold trim.

Gear: A white surcoat with gold trim to the knee over high-necked gold scale mail, one oversized gold pauldron shaped like a lion's head on her left shoulder, a brown belt with a gold buckle, gold bracers, brown boots with gold greaves, and one massive two-handed warhammer with a square white stone head banded in gold, resting on her right shoulder. The hammer head stays close to her shoulder and no higher than the top of her head. Plain surfaces throughout.

Not carried over: No hood, no brown tunic, no green skin. No helmet, no wings, no cape, no shield, no second hammer, no battlements or background.
```

## radiant_tank_f3: a veteran gate warden

```text
Character: A broad-shouldered, stocky, muscular woman in her forties with tanned skin and straight medium-brown hair reaching the jaw, bare head, standing upright and tall. One dominant color: ivory white with bronze-gold edges.

Gear: Battle-worn ivory plate armor with bronze-gold edges, a thick cream-white fur collar around the shoulders, dark chain mail at the elbows, a brown belt and chest strap, ivory greaves, one round white shield with a gold rim and a gold sunburst boss on her left arm, and one heavy flanged gold mace held low in her right hand. The shield is no wider than her torso. Plain surfaces throughout.

Not carried over: No hood, no brown tunic, no green skin. No helmet, no wings, no cape, no second weapon, no battlements or background.
```
