#!/usr/bin/env python3
"""The prompts of the champion attack sheets painted 2026-12-24 and 2026-12-25.

  python3 tools/artkit/attack_prompts.py <hero> fight|map

Prints the prompt exactly as it was sent; art/attack_prompts.md has the
settings and Galahad's two, which these follow. The only attached image is the
champion's walk sheet (its job id is the fourth value of each entry).
"""
import sys

# who: (noun, he, his, ref job, look, weapon name, fight attack x3, cast name, cast x3, map attack x3, holds)
H = {
"celestia": ("light mage", "she", "her", "1c4b162b-3231-4177-8a11-637884b8a73b", "face, long silver hair, white and gold robe, pale blue cape, gold sun staff", "staff", "a staff strike that throws a bolt of light", [
 "Wind up: weight on her back foot, the staff drawn back in both hands beside her rear hip, its sun head raised behind her shoulder, pointing up and to the right.",
 "Strike: a step to the left onto her front foot, both arms stretched out, the staff thrust level to the left at chest height with the sun head foremost, cape and hair streaming back to the right.",
 "Follow through: front foot still forward, the staff dipped so the sun head points down and to the left near her knee, one hand open behind her for balance."],
 "a prayer of light", [
 "Gather: standing with head bowed and eyes closed, the staff held upright close in front of her chest in both hands.",
 "Release: standing tall, the staff lifted high in one hand with the sun head straight above her, the other hand open at her side with the palm up, chin lifted, cape and hair lifting behind her.",
 "Settle: the foot of the staff resting on the ground beside her, one hand on it, the other hand on her heart, a calm face."], [
 "Wind up: weight on her back foot, the staff drawn back in both hands, its sun head raised behind her shoulder.",
 "Strike: a step forward in the direction that row faces, both arms stretched forward, the staff thrust where she faces with the sun head foremost.",
 "Follow through: front foot still forward, the staff dipped so the sun head points low toward the ground in front of her."],
 "She holds exactly one staff with one sun head at its top end"),
"seraphiel": ("winged lancer", "she", "her", "ea60491a-929f-424d-b905-555678a20a02", "face, short golden hair, white and gold plate armor, white feathered wings, sunburst lance", "lance", "a lance thrust", [
 "Wind up: weight on her back foot, knees bent, both hands on the shaft, the lance drawn back level beside her rear hip, its point toward the left, wings folded tight.",
 "Strike: a long lunge to the left on her front foot, both arms driving the lance level to the left at chest height, the point far out in front of her, wings swept back to the right.",
 "Follow through: front foot still forward, body bent low, the lance point dipped down and to the left just above the ground, wings half folded."],
 "a call to the sun", [
 "Gather: standing with feet apart, head bowed, the lance held upright close in front of her in both hands, wings folded.",
 "Release: standing tall, one arm thrust straight up holding the lance to the sky, point straight up, wings half open behind her, chin lifted.",
 "Settle: the foot of the lance resting on the ground beside her, one hand on the shaft, wings folding, head level."], [
 "Wind up: weight on her back foot, knees bent, both hands on the shaft, the lance drawn back beside her hip with its point toward where she faces, wings folded.",
 "Strike: a lunge forward in the direction that row faces, both arms driving the lance where she faces, wings swept back.",
 "Follow through: front foot still forward, body bent low, the lance point dipped low toward the ground in front of her, wings half folded."],
 "She holds exactly one lance with one point and one sunburst below it, and has exactly two wings"),
"malachi": ("soul reaper", "he", "his", "fb8abf65-7d24-4d30-87b0-963db5d2edd0", "face, long silver hair, spiked black armor with dark red cloth, black skull staff with a red crystal", "staff", "a staff strike that throws dark magic", [
 "Wind up: weight on his back foot, body coiled, the staff drawn back in both hands over his rear shoulder, the skull head pointing up and to the right.",
 "Strike: a heavy step to the left onto his front foot, one arm thrusting the staff level to the left at chest height with the skull head foremost, the other hand clawed at his side, hair and cloth streaming back to the right.",
 "Follow through: front foot still forward, shoulders low, the staff swept down so the skull head points down and to the left near the ground."],
 "a harvest of souls", [
 "Gather: standing with feet apart and head lowered, the staff upright in one hand, the other hand held out in front of his chest with fingers curled, palm up.",
 "Release: standing tall, the staff lifted high in one hand with the skull head straight above him, the other hand stretched out low to the left with clawed fingers, hair lifting behind him.",
 "Settle: the foot of the staff resting on the ground beside him, his free hand closed into a fist at his chest, a cold stare."], [
 "Wind up: weight on his back foot, body coiled, the staff drawn back in both hands over his shoulder.",
 "Strike: a heavy step forward in the direction that row faces, one arm thrusting the staff where he faces with the skull head foremost.",
 "Follow through: front foot still forward, shoulders low, the staff swept down so the skull head points low toward the ground in front of him."],
 "He holds exactly one staff with one skull head and one red crystal at its top end"),
"morgana": ("moon sorceress", "she", "her", "f26033bc-bb6d-42c1-a926-d477487a7a5d", "face, long black hair, black robe with silver moon embroidery, gold crescent staff with a moon orb", "staff", "a sweeping hex", [
 "Wind up: body turned away, weight on her back foot, the staff held back low in one hand so the crescent points up and to the right behind her, her free hand raised in front of her face.",
 "Strike: a gliding step to the left, the staff swung out level to the left at chest height with the crescent foremost, her free hand stretched back, robe and hair sweeping to the right.",
 "Follow through: the staff carried on down so the crescent points down and to the left near the ground, shoulders turned, robe settling."],
 "a binding", [
 "Gather: standing still, the staff upright close to her body, her free hand in front of her with fingers spread and palm down, head slightly bowed.",
 "Release: standing tall, the staff lifted high in one hand with the crescent straight above her, her free hand stretched out to the left and closed into a tight fist as if pulling chains, hair lifting behind her.",
 "Settle: the foot of the staff resting on the ground beside her, her free hand lowering at her side, a proud calm face."], [
 "Wind up: weight on her back foot, the staff held back in one hand with the crescent behind her shoulder, her free hand raised in front of her.",
 "Strike: a gliding step forward in the direction that row faces, the staff swung out where she faces with the crescent foremost, robe and hair sweeping back.",
 "Follow through: the staff carried on down so the crescent points low toward the ground in front of her, robe settling."],
 "She holds exactly one staff with one crescent and one moon orb at its top end"),
"vesper": ("dirge singer", "she", "her", "147a0061-032a-42d3-8cf8-df9f48b69778", "face, ash-grey hair under a sheer veil, black high-collared gown with silver leaf trim, pale blue sash, silver hand-bell", "hand-bell", "a toll of the bell", [
 "Wind up: weight on her back foot, the hand-bell drawn back and up beside her ear on the right, her free hand held out low to the left for balance.",
 "Strike: a step to the left, her bell arm swung out straight to the left at chest height, the bell tilted so its mouth points left, veil and gown sweeping back to the right.",
 "Follow through: her arm carried on down, the bell low by her front knee with its mouth to the ground, head bowed, veil falling forward."],
 "a dirge", [
 "Gather: standing still with head bowed, both hands cupping the bell in front of her chest.",
 "Release: standing tall, the bell lifted high above her in one hand, the other arm opened wide at her side with the palm up, chin lifted, lips parted in song, veil lifting behind her.",
 "Settle: the bell lowered at her side, the other hand on her heart, eyes closed."], [
 "Wind up: weight on her back foot, the hand-bell drawn back and up beside her ear, her free hand held out for balance.",
 "Strike: a step forward in the direction that row faces, her bell arm swung out straight where she faces with the mouth of the bell foremost, veil and gown sweeping back.",
 "Follow through: her arm carried on down, the bell low by her front knee, head bowed."],
 "She holds exactly one small silver bell by its handle"),
"ossian": ("gravedigger", "he", "his", "26d674cb-f1bb-44fe-b26c-e1197bc66362", "gaunt face with grey stubble, raised hood, black leather coat over a grey tunic, blue-green lantern at the hip, grave spade", "spade", "a heavy chop with the spade", [
 "Wind up: weight on his back foot, knees bent, both hands on the shaft, the spade raised back over his rear shoulder, its blade up and to the right behind his hood.",
 "Strike: a lunge to the left on his front foot, both arms driving the spade out to the left at chest height, the blade foremost with its edge forward, coat swinging back to the right.",
 "Follow through: front foot still forward, body bent low, the spade chopped down so its blade points down and to the left just above the ground."],
 "a raising of the dead", [
 "Gather: standing with feet apart, the spade held upright in both hands in front of him, blade down just above the ground, head bowed under the hood.",
 "Release: on one knee, the spade driven straight down into the ground in front of him with one hand on its shaft, his other hand raised high with the palm up and fingers curled, as if lifting something out of the earth.",
 "Settle: standing, leaning on the upright spade with both hands, blade resting on the ground, head level."], [
 "Wind up: weight on his back foot, knees bent, both hands on the shaft, the spade raised back over his shoulder.",
 "Strike: a lunge forward in the direction that row faces, both arms driving the spade where he faces with the blade foremost.",
 "Follow through: front foot still forward, body bent low, the spade chopped down so its blade points low toward the ground in front of him."],
 "He holds exactly one spade with one blade, and one lantern hangs from his belt"),
"zephyr": ("storm duelist", "he", "his", "3acb848a-b4de-4b88-8f74-7c61a6da9ec2", "face, short black hair, steel plate over crimson cloth, long sword", "sword", "a fast one-handed slash", [
 "Wind up: a low crouch on his back foot, body twisted away, the sword in his rear hand drawn back low at his hip, blade pointing back to the right, his free hand reaching out to the left.",
 "Strike: springing far forward to the left off his back foot, his sword arm whipped out straight, the blade level and pointing left at shoulder height, his free arm flung back to the right.",
 "Follow through: landed on his bent front leg, the blade carried up and past so it points up and to the left above his head height, body turned with the cut."],
 "a call to the storm", [
 "Gather: standing with feet apart, the sword held flat across his chest in one hand, two fingers of his free hand resting on the blade, eyes down.",
 "Release: feet wide, the sword thrust straight up to the sky in one hand, blade pointing straight up, his free hand thrust out to the left with the palm open, crimson cloth blowing back to the right.",
 "Settle: the sword lowered at his side with its point to the ground, his free hand lowering, a steady stare to the left."], [
 "Wind up: a low crouch on his back foot, body twisted away, the sword drawn back low at his hip in one hand, blade pointing behind him.",
 "Strike: springing forward in the direction that row faces, his sword arm whipped out straight, the blade pointing where he faces, his free arm flung back.",
 "Follow through: landed on his bent front leg, the blade carried up and across his body, pointing up past his shoulder."],
 "He holds exactly one sword, one blade. No cloak"),
"lyra": ("star weaver", "she", "her", "e9152944-e743-4f2b-92d5-bb30d1cd612f", "face, silver bobbed hair, night-blue cloak with gold stars and a crescent moon on the back, gold ring staff", "staff", "a wave of the staff that sends out a mote of light", [
 "Wind up: weight on her back foot, the staff held in both hands and tipped back so its ring is up and to the right behind her shoulder.",
 "Strike: a light step to the left on her toes, both arms out, the staff swung level to the left at chest height with the ring foremost, cloak swirling back to the right.",
 "Follow through: the staff drawn on down so the ring points down and to the left near her knee, cloak wrapping around her."],
 "a weaving of harmony", [
 "Gather: standing with head bowed, the staff held level in front of her at waist height in both hands, the ring to the left.",
 "Release: standing on her toes, both arms stretched up, the staff held upright high above her in both hands with the ring at the top, cloak opening behind her, chin lifted.",
 "Settle: the foot of the staff resting on the ground beside her, one hand on it, her free hand open in front of her with the palm up, a soft smile."], [
 "Wind up: weight on her back foot, the staff held in both hands and tipped back so its ring is behind her shoulder.",
 "Strike: a light step forward in the direction that row faces, both arms out, the staff swung where she faces with the ring foremost, cloak swirling back.",
 "Follow through: the staff drawn on down so the ring points low toward the ground in front of her, cloak settling."],
 "She holds exactly one staff with one ring at its top end"),
"rowan": ("wildwarden archer", "she", "her", "f88c8c79-2795-4b88-b821-b52ef1a6a59d", "face, long brown braid, hood down, moss-green cloak with a leaf clasp, brown leather armor, wooden longbow", "longbow", "one bowshot", [
 "Draw: standing side on with feet apart, her front arm stretched out to the left holding the longbow upright, her rear hand pulling the string back to her cheek, one arrow on the string pointing left.",
 "Loose: the same stance, the bow still held out to the left, the string straight and empty with no arrow anywhere, her rear hand flown open behind her ear on the right, braid and cloak jumping back.",
 "Follow through: the bow lowered in front of her in her front hand, no arrow, her rear hand reaching down to her belt, eyes still on the target."],
 "a shot at the sky", [
 "Gather: down on one knee, the longbow held low in front of her, one arrow resting on the string pointing down and to the left, head bowed.",
 "Release: standing with feet wide and body leaning back, the longbow aimed steeply up and to the left, the string drawn back to her cheek with one arrow on it.",
 "Settle: standing, the bow held upright at her side with its lower tip near the ground, no arrow, her free hand pointing out to the left."], [
 "Draw: feet apart, her front arm stretched out where she faces holding the longbow upright, her rear hand pulling the string back to her cheek, one arrow on the string pointing where she faces.",
 "Loose: the same stance, the bow still held out where she faces, the string straight and empty with no arrow anywhere, her rear hand flown open behind her ear, braid and cloak jumping back.",
 "Follow through: the bow lowered in front of her, no arrow, her rear hand reaching down to her belt."],
 "She holds exactly one longbow in her hands and no second bow is on her back; one coil of rope hangs from her belt"),
"cassia": ("master archer", "she", "her", "087907f4-3b36-4b78-b2f2-5f993649b3fc", "face, black crown braid, white coat with gold trim over a gold breastplate, white trousers, brown boots, quiver of white-feathered arrows, white and gold longbow", "longbow", "one heavy bowshot", [
 "Draw: standing side on with feet wide and weight on her back foot, her front arm stretched out to the left holding the longbow upright, her rear hand pulling the string back to her cheek, one arrow on the string pointing left.",
 "Loose: the same stance, the bow still held out to the left, the string straight and empty with no arrow anywhere, her rear hand flown open behind her ear on the right, coat tails jumping back.",
 "Follow through: the bow lowered in front of her in her front hand, no arrow, her rear hand reaching up over her shoulder to the quiver, eyes still on the target."],
 "a shot at the sun", [
 "Gather: standing with feet together and head bowed, the longbow held upright close in front of her chest in both hands, no arrow.",
 "Release: standing with feet wide and body leaning back, the longbow aimed steeply up and to the left, the string drawn back to her cheek with one arrow on it, chin lifted.",
 "Settle: standing tall, the bow held upright at her side with its lower tip near the ground, no arrow, her free hand shading her eyes as she looks to the left."], [
 "Draw: feet wide, her front arm stretched out where she faces holding the longbow upright, her rear hand pulling the string back to her cheek, one arrow on the string pointing where she faces.",
 "Loose: the same stance, the bow still held out where she faces, the string straight and empty with no arrow anywhere, her rear hand flown open behind her ear, coat tails jumping back.",
 "Follow through: the bow lowered in front of her, no arrow in her hands, her rear hand reaching up over her shoulder to the quiver."],
 "She holds exactly one longbow in her hands and no second bow is on her back; one quiver is on her back"),
"torren": ("greatsword fighter", "he", "his", "4b1725c5-a3e7-41df-a0ab-56ff283f846b", "face, dark auburn beard, tied-back auburn hair, dark bark plate armor over a violet leather coat, green bramble vine on his left shoulder guard, plain steel greatsword", "greatsword", "a heavy two-handed cut", [
 "Wind up: weight on his back foot, knees bent, both hands on the grip, the greatsword raised back over his rear shoulder, its blade up and to the right behind his head.",
 "Strike: a heavy step to the left onto his front foot, both arms stretched out, the greatsword swung level to the left at chest height with its point foremost, coat streaming back to the right.",
 "Follow through: front foot still forward, body bent low, the greatsword carried on down so its point is down and to the left just above the ground."],
 "a call to the old wood", [
 "Gather: standing with feet apart and head bowed, the greatsword held upright close in front of his chest in both hands, point up.",
 "Release: standing tall with feet wide, both arms stretched up, the greatsword held high above his head in both hands with its point straight up, chin lifted.",
 "Settle: the point of the greatsword resting on the ground in front of him, both hands on the grip, head level, a stern stare to the left."], [
 "Wind up: weight on his back foot, knees bent, both hands on the grip, the greatsword raised back over his shoulder.",
 "Strike: a heavy step forward in the direction that row faces, both arms stretched out, the greatsword swung where he faces with its point foremost.",
 "Follow through: front foot still forward, body bent low, the greatsword carried on down so its point is low toward the ground in front of him."],
 "He holds exactly one greatsword with one blade, both hands on its grip. No cloak and no shield"),
}

# The hero creator's figures (data/hero_creator.lua): one entry per look, the
# man and the woman alike but for the pronoun, the build and the walk sheet
def figures(prefix, look):
    noun, kit, weapon, atk, a3, cast, c3, m3, holds, who = look
    for fig, he, his, him, body, ref in who:
        fix = lambda t: t.format(he=he, his=his, him=him, He=he.capitalize(), His=his.capitalize())
        H[prefix + fig] = (noun, he, his, ref, body + ", " + kit, weapon, atk, [fix(t) for t in a3], cast,
                           [fix(t) for t in c3], [fix(t) for t in m3], fix(holds))


figures("radiant_tank_", ("shield knight", "thick white plate armor with gold edges, high gold collar, tall white kite shield with a gold sun, short broad sword", "sword", "a sword cut from behind the shield", [
 "Wind up: weight on {his} back foot, knees bent, the shield held in front of {him} on the left, the sword arm drawn back at shoulder height, blade pointing up and to the right behind {his} head.",
 "Strike: a heavy step to the left onto {his} front foot, the shield pulled in close to {his} chest, the sword arm stretched out straight, the blade level and pointing left at chest height.",
 "Follow through: front foot still forward, body bent low, the sword carried on down so its point is down and to the left near {his} front knee, the shield still close to {his} chest."],
 "a stand behind the shield", [
 "Gather: standing with feet apart and head bowed, the sword held upright close in front of {his} chest, the shield low at {his} side.",
 "Release: feet wide, the shield planted upright on the ground in front of {him} on the left, the sword thrust straight up to the sky with its point up, chin lifted.",
 "Settle: standing behind the planted shield with one hand on its rim, the sword lowered at {his} side with its point to the ground, a steady stare to the left."], [
 "Wind up: weight on {his} back foot, knees bent, the shield held in front of {him}, the sword arm drawn back at shoulder height, blade up behind {his} shoulder.",
 "Strike: a heavy step forward in the direction that row faces, the shield close to {his} chest, the sword arm stretched out, the blade pointing where {he} faces.",
 "Follow through: front foot still forward, body bent low, the sword carried on down so its point is low toward the ground in front of {him}."],
 "{He} holds exactly one sword with one blade in {his} right hand and exactly one kite shield on {his} left arm. No cape and no helmet", [
 ("m1", "he", "his", "him", "very broad heavy body, face, brown jaw-length hair", "ecb61d7e-bab7-4497-8b7b-2363ed87bcf8"),
 ("f1", "she", "her", "her", "broad-shouldered muscular body, face, brown jaw-length hair", "003807a6-34a3-4985-9218-4599a5365bb2")]))
figures("radiant_tank_", ("hammer knight", "dark brown skin, white surcoat with gold trim over gold scale mail, one gold lion pauldron on the left shoulder, gold bracers, warhammer with a square white stone head banded in gold", "warhammer", "a heavy two-handed hammer blow", [
 "Wind up: weight on {his} back foot, knees bent, both hands on the shaft, the warhammer raised back over {his} rear shoulder, its head up and to the right behind {his} own head.",
 "Strike: a heavy step to the left onto {his} front foot, both arms stretched out, the warhammer swung level to the left at chest height with the stone head foremost.",
 "Follow through: front foot still forward, body bent low, the warhammer brought down so its head is down and to the left just above the ground."],
 "a call to the dawn", [
 "Gather: standing with feet apart and head bowed, the warhammer held upright close in front of {his} chest in both hands, stone head up.",
 "Release: standing tall with feet wide, both arms stretched up, the warhammer held high above {his} head in both hands with the stone head straight up, chin lifted.",
 "Settle: the stone head of the warhammer resting on the ground in front of {him}, both hands on the end of the shaft, head level, a stern stare to the left."], [
 "Wind up: weight on {his} back foot, knees bent, both hands on the shaft, the warhammer raised back over {his} shoulder.",
 "Strike: a heavy step forward in the direction that row faces, both arms stretched out, the warhammer swung where {he} faces with the stone head foremost.",
 "Follow through: front foot still forward, body bent low, the warhammer brought down so its head is low toward the ground in front of {him}."],
 "{He} holds exactly one warhammer with one square stone head, both hands on its shaft. No cape, no helmet and no shield", [
 ("m2", "he", "his", "him", "very broad muscled body with bare arms, face, short beard, wavy brown jaw-length hair", "4886a438-0705-44a0-83c7-94693f00fb8f"),
 ("f2", "she", "her", "her", "broad-shouldered muscled body with bare arms, face, wavy brown jaw-length hair", "3c7657f9-480d-4678-ac50-b9815d1801e1")]))
figures("radiant_tank_", ("veteran gate warden", "ivory plate armor with bronze-gold edges, thick cream-white fur collar, brown chest strap, round white shield with a gold sunburst, flanged gold mace", "mace", "a swing of the mace from behind the shield", [
 "Wind up: weight on {his} back foot, knees bent, the round shield held in front of {him} on the left, the mace arm drawn back and up, the mace head up and to the right behind {his} own head.",
 "Strike: a heavy step to the left onto {his} front foot, the round shield pulled in close to {his} chest, the mace arm stretched out straight, the mace level to the left at chest height with its head foremost.",
 "Follow through: front foot still forward, body bent low, the mace carried on down so its head is down and to the left near {his} front knee, the shield still close to {his} chest."],
 "a stand at the gate", [
 "Gather: standing with feet apart and head bowed, the mace held upright close in front of {his} chest, the round shield low at {his} side.",
 "Release: feet wide, the round shield raised in front of {him} on the left, the mace lifted straight up to the sky with its head up, chin lifted.",
 "Settle: standing square with the round shield held in front of {his} body, the mace lowered at {his} side with its head near the ground, a steady stare to the left."], [
 "Wind up: weight on {his} back foot, knees bent, the round shield held in front of {him}, the mace arm drawn back and up behind {his} shoulder.",
 "Strike: a heavy step forward in the direction that row faces, the round shield close to {his} chest, the mace arm stretched out where {he} faces with the mace head foremost.",
 "Follow through: front foot still forward, body bent low, the mace carried on down so its head is low toward the ground in front of {him}."],
 "{He} holds exactly one mace with one head in {his} right hand and exactly one round shield on {his} left arm. No cape and no helmet", [
 ("m3", "he", "his", "him", "very broad stocky body, face with light stubble, straight brown jaw-length hair", "94a3cccb-48bf-4989-a4e6-c9f262e9731b"),
 ("f3", "she", "her", "her", "broad stocky body, face, straight brown jaw-length hair", "f14fdb01-46c5-4a09-abde-88cf4557f4c2")]))
STYLE = "Style: Painterly 2D game art in a clean hand-painted style, %swarm light from the upper left, muted natural palette with warm gold accents, crisp edges, readable at small size. No text, no numbers, no grid lines."
def pair(h, big):
    noun, he, his, ref, look, weapon, atk, a3, cast, c3, m3, holds = H[h]
    He = he.capitalize()
    no = "No glow, no light rays, no magic, no motion lines, no trail, no dust, no ground, no shadow: the game draws those itself."
    lay = ("Layout: Every drawing is the same %s at the same body size: %s head and body never change scale between drawings. "
           "%s body without the %s fills about %d percent of the height of its cell, so the raised %s fits inside the cell. "
           "Wide empty space between all drawings; no weapon, cloth, hair or foot touches or overlaps another drawing or the edge. "
           "The three drawings in a row stand on the same ground line.") % (noun, his, his.capitalize(), weapon, 60 if big else 65, weapon)
    end = "%s. %s has two arms and two legs in every drawing. %s" % (holds, He, no)
    if big:
        t = ["Scene: An attack sheet for a 2D game: six full-body drawings of the same %s in a grid of 2 rows and 3 columns on a transparent background. Image 1 is this %s's approved walk sheet. Keep exactly %s %s, body, colors, painting style and light. Change only the poses." % (noun, noun, his, look),
             "Camera: Side view. In all six drawings %s faces LEFT, exactly like row 3 of image 1." % he,
             "Row 1, %s, read left to right as one motion:\n%s" % (atk, "\n".join("%d. %s" % (i + 1, p) for i, p in enumerate(a3))),
             "Row 2, %s, read left to right:\n%s" % (cast, "\n".join("%d. %s" % (i + 4, p) for i, p in enumerate(c3))), lay, end, STYLE % ""]
    else:
        t = ["Scene: An attack sheet for a 2D game: twelve full-body drawings of the same %s in a grid of 4 rows and 3 columns on a transparent background. Image 1 is this %s's approved walk sheet. Keep exactly %s %s, body, colors, painting style, camera and light, and the facing of each row. Change only the poses: every row is now one attack, %s." % (noun, noun, his, look, atk),
             "Facing: row 1 faces toward the camera, row 2 faces RIGHT, row 3 faces LEFT, row 4 is seen from behind, facing away from the camera.",
             "Columns, the same three moments in every row, read left to right as one motion:\n%s\nIn row 1 the strike comes toward the camera and a little down; in row 4 it goes away from the camera, past %s right shoulder." % ("\n".join("%d. %s" % (i + 1, p) for i, p in enumerate(m3)), his), lay, end, STYLE % "top-down three-quarter view, "]
    return "\n\n".join(t)


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] not in H or sys.argv[2] not in ("fight", "map"):
        sys.exit("usage: attack_prompts.py %s fight|map" % "|".join(H))
    print(pair(sys.argv[1], sys.argv[2] == "fight"))
