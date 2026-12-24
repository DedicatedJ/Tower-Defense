# Champion attack sheets: prompts

Two sheets a champion, each with the champion's own accepted walk sheet as the only attached image, which keeps the
face, armor, colors and light. GPT Image 2.6, 2K, quality high, transparent, 2 credits each. All twenty-four came out
on the first try (2026-12-24, 48 credits). Galahad's two are below; the other eleven champions' are printed by

    python3 tools/artkit/attack_prompts.py <hero> fight|map

Save as `art/incoming/hero_<id>_fight_attack_v1.png` and `art/incoming/hero_<id>_attack_v1.png`, add the head
positions to `HEROES` in `tools/artkit/attack_sheets.py`, then:

    python3 tools/artkit/attack_sheets.py [hero ...]

## hero_galahad_fight_attack (boss fight, 3:2)

```text
Scene: An attack sheet for a 2D game: six full-body drawings of the same knight in a grid of 2 rows and 3 columns on a transparent background. Image 1 is this knight's approved walk sheet. Keep exactly his face, hair, body, armor, cloak, sword, colors, painting style and light. Change only the poses.

Camera: Side view. In all six drawings he faces LEFT, exactly like row 3 of image 1.

Row 1, a sword attack, read left to right as one swing:
1. Wind up: weight on his back foot, knees bent, both hands on the grip, the sword cocked back over his rear shoulder, blade pointing up and to the right behind his head.
2. Strike: a long lunge to the left on his front foot, both arms stretched out to the left, the blade level and pointing left at chest height, cloak streaming back to the right.
3. Follow through: front foot still forward, body bent low, the sword swept down past his front knee, blade pointing down and to the left just above the ground.

Row 2, a holy prayer, read left to right:
4. Gather: standing with feet apart, head bowed, both hands holding the sword upright in front of his chest, blade pointing straight up.
5. Release: standing tall, right arm thrust straight up holding the sword to the sky, blade pointing straight up, left hand open at his side, chin lifted, cloak lifting behind him.
6. Settle: the sword lowered in front of him, tip resting on the ground, both hands on the pommel, head level.

Layout: Every drawing is the same knight at the same body size: his head and body never change scale between drawings. His body without the sword fills about 60 percent of the height of its cell, so the raised sword fits inside the cell. Wide empty space between all drawings; no sword, cloak or foot touches or overlaps another drawing or the edge. The three drawings in a row stand on the same ground line.

He holds exactly one sword, one blade, and has two arms and two legs in every drawing. No shield, no helmet, no wings. No glow, no light rays, no motion lines, no slash trail, no dust, no ground, no shadow: the game draws those itself.

Style: Painterly 2D game art in a clean hand-painted style, warm light from the upper left, muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no numbers, no grid lines.
```

## hero_galahad_attack (map, 3:4)

```text
Scene: An attack sheet for a 2D game: twelve full-body drawings of the same knight in a grid of 4 rows and 3 columns on a transparent background. Image 1 is this knight's approved walk sheet. Keep exactly his face, hair, body, armor, cloak, sword, colors, painting style, camera and light, and the facing of each row. Change only the poses: every row is now one sword swing.

Facing: row 1 faces toward the camera, row 2 faces RIGHT, row 3 faces LEFT, row 4 is seen from behind, facing away from the camera.

Columns, the same three moments in every row, read left to right as one swing:
1. Wind up: weight on his back foot, knees bent, both hands on the grip, the sword cocked back over his shoulder.
2. Strike: a lunge forward on his front foot in the direction that row faces, both arms stretched forward, the blade pointing where he faces. In row 1 the blade comes down in front of him toward the camera; in row 4 it is thrust forward past his right shoulder, away from the camera.
3. Follow through: front foot still forward, body bent low, the sword swept down across his body, blade pointing low toward the ground.

Layout: Every drawing is the same knight at the same body size: his head and body never change scale between drawings. His body without the sword fills about 65 percent of the height of its cell, so the raised sword fits inside the cell. Wide empty space between all drawings; no sword, cloak or foot touches or overlaps another drawing or the edge. The three drawings in a row stand on the same ground line.

He holds exactly one sword, one blade, and has two arms and two legs in every drawing. No shield, no helmet, no wings. No glow, no motion lines, no slash trail, no dust, no ground, no shadow: the game draws those itself.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left, muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no numbers, no grid lines.
```
