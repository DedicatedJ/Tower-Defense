#!/usr/bin/env python3
"""The prompts of the sixteen foe attack sheets painted 2026-12-24.

  python3 tools/artkit/foe_prompts.py <foe>

Prints the prompt exactly as it was sent. GPT Image 2.6, 2K, 3:4, quality high,
transparent, 2 credits each; the only attached image is the foe's walk sheet.
The Stone Shard is drawn with the Golem's sheet and the Mite with the Brood
Mother's, so the eighteen foes that strike need sixteen sheets.
"""
import sys

# foe: (noun, it, its, look kept, attack name, wind up, strike, follow through, count line)
FOES = {
    "zombie": ("shambling corpse", "it", "its", "green rotting skin, brown hooded rags and bare feet",
               "a clumsy two-handed claw swipe",
               "leaning back on its rear foot, both arms raised to shoulder height with bent elbows, hands open like claws",
               "lurching forward on its front foot, both arms stretched out in front of it, clawing hands reaching where it faces",
               "bent low over its front foot, both arms swung down across its body toward the ground",
               "It carries no weapon and has two arms and two legs"),
    "skeleton": ("skeleton warrior", "it", "its", "bare bones, short brown sword in the right hand and round wooden shield on the left arm",
                 "a quick sword chop",
                 "weight on its back foot, the shield held in front of its chest, the short sword raised back over its right shoulder",
                 "a lunge on its front foot, the sword arm stretched out where it faces, the blade pointing the same way, the shield pulled back",
                 "front foot still forward, body bent, the sword swept down so its tip points low toward the ground",
                 "It holds exactly one short sword and one round shield, and has two arms and two legs"),
    "orc": ("orc brute", "he", "his", "rust-red skin, horned iron helmet, brown kilt and wooden club",
            "a heavy club blow",
            "weight on his back foot, knees bent, the club raised back over his shoulder in both fists",
            "a stomp forward on his front foot, both arms driving the club out where he faces",
            "bent low, the club smashed down so its head points to the ground in front of his front foot",
            "He holds exactly one club, and has two arms and two legs"),
    "necromancer": ("robed necromancer", "he", "his", "dark purple hooded robe with a pale trim, shadowed face and staff with a pale green orb",
                    "a curse thrown with the staff",
                    "leaning back, the staff drawn back beside his shoulder, the free hand raised with crooked fingers",
                    "stepping forward, the staff thrust out where he faces, orb foremost, sleeves streaming back",
                    "standing hunched, the staff lowered in front of him with its orb near his knees, the free hand open",
                    "He holds exactly one staff, and has two arms and two legs"),
    "goblin": ("goblin skirmisher", "he", "his", "mustard skin, long ears, red bandana, brown rags and a dagger in each hand",
               "a leaping double stab",
               "crouched low on his back foot, both daggers drawn back beside his hips",
               "springing forward with one leg stretched behind him, both arms thrust out where he faces, both blades pointing the same way",
               "landed in a low crouch, arms crossed in front of his knees, the blades pointing down",
               "He holds exactly two small daggers, one in each hand, and has two arms and two legs"),
    "shaman": ("old orc shaman", "he", "his", "red skin, white braids, teal feather cloak and ram-skull staff",
               "a blow with the staff",
               "leaning back, the staff raised beside his head in both hands, its ram skull on top",
               "stepping forward, both arms pushing the staff out where he faces, the ram skull foremost",
               "bent over, the staff struck down in front of him with the ram skull near the ground",
               "He holds exactly one staff, and has two arms and two legs. The skull on the staff has no glow"),
    "troll": ("troll bulwark", "it", "its", "slate-grey skin, shoulder armor, brown kilt and tall iron-banded wooden shield on the left arm",
              "a heavy punch from behind the shield",
              "crouched behind the shield, the free right fist drawn back beside its ear",
              "a stomp forward, the shield swung aside, the right arm punching straight out where it faces",
              "bent forward, the right fist hammered down near the ground in front of its front foot, the shield back at its side",
              "It carries exactly one shield on its left arm and no weapon, and has two arms and two legs"),
    "wisp": ("leaf sprite", "it", "its", "round lime-green body, two dark eyes, twig crown, two leaf wings and a curled wisp tail",
             "a darting headbutt",
             "tilted back in the air, both wings swept up and back, the tail curled under it, eyes narrowed",
             "diving where it faces, body tilted forward, wings folded straight back, the tail streaming out behind it",
             "bouncing back upright, wings spread wide to brake, the tail swung forward under it",
             "It has exactly two leaf wings, two eyes and one tail, no arms and no legs. It floats and never touches the ground"),
    "golem": ("mossy stone golem", "it", "its", "rounded grey-tan boulders, green moss on the shoulders and huge stone fists",
              "a two-fisted slam",
              "leaning back, both stone fists raised above its head",
              "leaning forward on its front foot, both fists coming down in front of it at chest height where it faces",
              "bent low, both fists planted on the ground in front of its feet",
              "It carries no weapon and has two arms and two legs, all made of stone"),
    "wraith": ("hooded wraith", "it", "its", "ink-black hood and tattered indigo robe, grey clawed hands, no face and no legs",
               "a raking claw",
               "drawn up tall, one clawed arm raised back over its shoulder, the robe's hem curled under it",
               "sweeping forward, the clawed arm stretched far out where it faces, fingers spread, the robe streaming out behind",
               "bent forward, the clawed arm swept down across its body, the hem swinging after it",
               "It carries no weapon, has two arms, and its robe ends in tatters with no legs or feet. It floats"),
    "rift_sapper": ("hunched sapper beast", "it", "its", "ash-grey skin, charcoal plates, four magenta eyes, a brown sack of magenta crystals on its back and an iron pry bar",
                    "a swing with the pry bar",
                    "weight on its back foot, the pry bar raised back over its shoulder in both hands, the hook up",
                    "a lunge on its front foot, both arms driving the pry bar out where it faces, the hook foremost",
                    "bent low, the pry bar struck down so its hook touches the ground in front of it",
                    "It holds exactly one iron pry bar, carries one sack on its back, and has two arms and two legs"),
    "husk": ("hollow husk", "it", "its", "ash-grey skin over bones, skull-like face, small magenta crack in the chest and torn black cloth",
             "a one-armed claw swipe",
             "leaning back on its rear foot, the right arm raised back beside its head, fingers bent like claws",
             "lurching forward on its front foot, the right arm raking out where it faces, the left arm hanging back",
             "stumbling low, the right arm swung down across its body, head hanging",
             "It carries no weapon and has two arms and two legs"),
    "rift_hound": ("lean dark hound", "it", "its", "dark indigo fur, long thin legs, long tail and magenta crystals growing along the spine",
                   "a pouncing bite",
                   "crouched on its hind legs, front body low, ears flat, jaws closed, ready to spring",
                   "leaping where it faces, front legs stretched out, jaws wide open, hind legs stretched behind",
                   "landed on its front paws, head low and turned a little, jaws snapped shut, hindquarters high",
                   "It is a four-legged animal with exactly four legs, one head and one tail, and it carries nothing"),
    "voidplate": ("empty suit of black plate armor", "it", "its", "gunmetal plates, closed helmet, faint magenta seams, plain black gauntlets and a tall black kite shield with a small magenta crack on the left arm",
                  "a bash with the shield",
                  "crouched behind the shield, the shield pulled in against its left shoulder, weight on its back foot",
                  "a heavy step forward, the left arm punching the shield out flat where it faces, the right fist drawn back",
                  "leaning over its front foot, the shield's point rammed down to the ground in front of it",
                  "It carries exactly one kite shield on its left arm and no sword, and has two arms and two legs"),
    "brood_mother": ("giant armored beetle", "it", "its", "charcoal shell, a swollen back covered in violet eggs, short jaws and six jointed legs",
                     "a lunging bite",
                     "rocked back on its rear legs, the two front legs lifted off the ground, jaws open",
                     "lunging low where it faces, the two front legs stabbing out ahead of it, jaws snapping",
                     "settled low on all six legs, the front legs dug into the ground in front of it, head down",
                     "It has exactly six legs, one head and no weapon"),
    "hollow_priest": ("tall hollow priest", "he", "his", "bone-white hooded robe, plain porcelain mask and dark staff topped with a small magenta crystal",
                      "a curse thrown with the staff",
                      "standing tall, the staff lifted beside his head in one hand, the free hand open at his chest",
                      "stepping forward, the staff swept out level where he faces, crystal foremost, robe streaming back",
                      "bowed forward, the staff lowered with its crystal near the ground, the free hand held behind him",
                      "He holds exactly one staff, and has two arms and two legs"),
}


def prompt(foe):
    noun, it, its, look, name, a, b, c, count = FOES[foe]
    It = it.capitalize()
    return """Scene: An attack sheet for a 2D game: twelve full-body drawings of the same %(noun)s in a grid of 4 rows and 3 columns on a transparent background. Image 1 is this creature's approved walk sheet. Keep exactly %(its)s %(look)s, %(its)s body, proportions, colors, painting style, camera and light, and the facing of each row. Change only the poses: every row is now one attack, %(name)s.

Facing: row 1 faces toward the camera, row 2 faces RIGHT, row 3 faces LEFT, row 4 is seen from behind, facing away from the camera.

Columns, the same three moments in every row, read left to right as one motion:
1. Wind up: %(a)s.
2. Strike: %(b)s.
3. Follow through: %(c)s.
In row 1 the strike comes toward the camera and a little down; in row 4 it goes away from the camera.

Layout: Every drawing is the same creature at the same body size: %(its)s head and body never change scale between drawings. %(Its)s body fills about 62 percent of the height of its cell, so raised arms and weapons fit inside the cell. Wide empty space between all drawings; nothing touches or overlaps another drawing or the edge. The three drawings in a row stand on the same ground line.

%(count)s in every drawing. No glow, no light rays, no magic, no fog, no haze, no motion lines, no trail, no dust, no ground, no shadow: the game draws those itself. Clean hard edges on full transparency.

Style: Painterly 2D game art in a clean hand-painted style, top-down three-quarter view, warm light from the upper left, muted natural palette, crisp edges, readable at small size. No text, no numbers, no grid lines.""" % {
        "noun": noun, "it": it, "It": It, "its": its, "Its": its.capitalize(), "look": look, "name": name,
        "a": a, "b": b, "c": c, "count": count}


if __name__ == "__main__":
    print(prompt(sys.argv[1]))
