# Art pipeline

You generate on Higgsfield (site or Claude chat, where the free unlimited generations work). Claude Code
cuts, sizes and wires the results into the game. Claude Code cannot use the unlimited generations.

| File | What it is |
|---|---|
| `art/prompts.md` | Ready-to-paste prompts, one per asset, with model, settings, what to attach and the file name to save as |
| `art/assets.lua` | The data `prompts.md` is built from. Change prompts here, never in `prompts.md` |
| `art/guides/` | Gray layout guides to attach as image 1 |
| `art/incoming/` | Drop folder for what you generate |
| `art/manifest.md` | Record of every accepted and rejected file (kept by Claude Code when processing) |
| `tools/artkit/` | Rebuilds the guides and `prompts.md` |

Rebuild after editing `art/assets.lua` (run from the repo root):

```bash
"/c/Program Files/LOVE/lovec.exe" tools/artkit "$(pwd -W)"
```

## Order of work

1. **Set the look.** Run section 1 of `prompts.md`: `tower_archer`, `enemy_zombie`, `map_level1`. Draft at low
   quality first, then run the final of the pick. Drop the picks in `art/incoming/` and tell Claude Code.
   These three get cut and put in the game first, so the look can be judged on the real map at real size.
2. **Towers.** Each remaining tower attaches the approved `tower_archer` final as image 1, so the base and
   scale match.
3. **Enemies.** Each remaining sheet attaches the approved `enemy_zombie` sheet as image 1.
4. **Screens, thumbnails, icons, sound.** Sections 4 to 7, any order.
5. **Map plates for the other levels (optional).** Section 8. Until a level has one, the game builds its plate
   from the approved `map_level1` (`systems/plate.lua`), so this only raises the finish. Process each with
   `mapfix` against its own blockout and save as `sprites/maps/<level id>.png` (for example
   `sprites/maps/necropolis.png`); the game picks it up with no code change. A painting whose road does not
   match its blockout can still be used: refit the level's road to the painting in `data/levels.lua` and mark
   it `painted = true` (see the comment at the top of that file and the Higgsfield section of `art/manifest.md`).
   Opaque plates can ship as `.jpg` (quality 92 is about 400 KB against 2.5 MB as PNG).

Level roads live in `data/levels.lua`. After changing one, rebuild (command above) so its blockout and prompt
match.

## Saving files

- Name: `<id>_v<N>.<ext>`, for example `tower_cannon_v2.png`. The id is the heading in `prompts.md`.
- Never overwrite. A redo is the next version number. Rejected versions stay until you say to delete them.
- Download the full-size file, not a preview or a screenshot. Sprites and sheets must be PNG with transparency.
- Higgsfield share links work too: Claude Code downloads the full image from the link and files it here.
- `art/incoming/` is not committed to git (originals run to several MB each). It lives on the local
  disk only; `art/manifest.md` records the share link for every file so it can be fetched again.

## Settings that matter

- Transparent background for towers, walk sheets and icons. If the result has a solid or checkerboard
  background baked in, it is not transparent: run it again, or run Higgsfield's background remover on it.
- Walk sheets at 3:4 and 2K. At 1K a figure ends up too small to cut cleanly.
- The size of an object inside the image does not matter. Size is set in code per asset.

## Redos

Attach the last output as image 1 and change one thing: "Image 1 is the previous version. Change only one
thing: [the change]. Keep everything else exactly." Rewriting the whole prompt loses what was right.

## Prompt rules

Rules every new prompt follows. `tools/artkit` applies the first one and the two map rules itself; the
champion rules go into `art/assets.lua` with each new champion.

- **Next free version.** Each "Save as" names the next `_vN` that no file in `art/incoming/` uses yet
  (cleaned copies such as `_v1_clean.png` count). A retry never overwrites a download.
- **Do not copy the reference person.** A portrait or walk sheet attached as a style reference gives the
  look (paint, light, framing), never the face, hair or build. Say so in the prompt.
- **Same-faction champions are visibly distinct.** Each champion gets a silhouette, a dominant color and
  a hair or head detail that no other champion of the same faction shares, written into the prompt as a
  "not" line too (for example Galahad has no wings, so a winged Radiant champion reads apart from him).
- **Per-level rock material.** Map prompts name the level's own stone (`A.mapRocks`, keyed by grade).
- **No open ground in road colors.** Map prompts forbid brown, tan or sandstone on open ground, so the
  road is the only thing in those colors and `tools/artcut mapcheck` can find it.

## Accept checklist

- [ ] Full size (not silently dropped to 1K when 2K was asked)
- [ ] Transparent where it should be
- [ ] Right count: 12 figures on a walk sheet, 8 icons, one tower
- [ ] Nothing copied from the guide: no gray boxes or mannequin shapes left in
- [ ] Nothing leaked from the reference that was not asked for (the zombie's hood on the skeleton)
- [ ] Nothing painted that should move: no flames, smoke, waving cloth or ripples with fish
- [ ] No lettering or numerals anywhere
- [ ] Enemies tell apart by color and outline at a glance

## Processing (Claude Code)

`tools/artcut` turns files in `art/incoming/` into runtime assets. Run from the repo root with
`"/c/Program Files/LOVE/lovec.exe" tools/artcut <command> ...` and absolute paths.

| Command | Use | Output |
|---|---|---|
| `info <in> [floor]` | Size, transparency report, bounding box | report only |
| `tower <in> <out> <width>` | One transparent object: strip glow below alpha 200, trim, scale | `sprites/towers/*.png`, 96 px wide |
| `sheet <in> <out.png> <out.lua> <figureH> [floor] [rows] [cols] [feet\|mass]` | 4x3 walk sheet: find figures by shape, align (feet for walkers, body for flyers), scale | sheet PNG plus frame layout `.lua` |
| `backdrop <in> <out> <w> <h> [--stretch]` | Opaque image: center crop to aspect (or stretch the whole image), scale | `assets/backgrounds/*.png` at 1280x960 |
| `mapcheck <map> <blockout> <cols> <rows> [--stretch] [--road=stone\|auto]` | Cell-by-cell road match against the blockout. Near-black blockout cells are rock, not road | report and grid |
| `mapfix <map> <blockout> <out> <w> <h> [--stretch] [--road=stone\|auto]` | Stretch the painted road onto the grid (runs at most one cell off) | `sprites/maps/*.png` at 1536x1152 (4:3 era; 16:9 plates are traced instead, docs/DESIGN.md section 2) |

Map flags: `--stretch` uses the whole painting stretched to the layout's aspect (for a painting made at
another aspect that kept the layout by stretching); the default crops. `--road=stone` finds a grey stone
road; `--road=auto` learns the painting's own road, ground and rock colors from the cells the layout says
they are (any road color; it trusts that most of the road is in place). Default `earth` finds brown earth.
| `icons <in> <outDir> <size> <rows> <cols> <names>` | Round icons on a sheet; keys out a painted-in checkerboard | one PNG per icon |

## Rights

The Grok-watermarked hero portraits and backdrops were replaced on 2026-12-11 with Higgsfield art (see the
"Watermark replacements" section of `manifest.md`); the old files are gone from the repo (still in git history).
Higgsfield's terms on ownership and training were not reviewed here.

Champions for the boss fight are cut larger from the same `hero_<id>_v1.png` originals, after any new walk sheet:

    python3 tools/artkit/fight_figures.py [hero ...]

Champion attack sheets (prompts in `art/attack_prompts.md`) are cut with:

    python3 tools/artkit/attack_sheets.py [hero ...]

The hero creator's figures (prompts in `art/creator_prompts.md`) are cut, with their hair masks from `art/hair`, with:

    python3 tools/artkit/creator_sheets.py [figure ...]

Foe attack sheets (prompts in `tools/artkit/foe_prompts.py`) are cut, scaled and placed to match the walk sheets in
`sprites/enemies` with:

    python3 tools/artkit/foe_attacks.py [foe ...]
