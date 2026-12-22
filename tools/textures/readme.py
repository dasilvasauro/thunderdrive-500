"""Writes assets/textures/README.md listing every generated texture."""
import os
from PIL import Image
from common import OUT

NOTES = {
    "backdrop_day.png": "Day panorama: cumulus sky, blimp, city skyline, hills, treeline. Seamless L/R.",
    "backdrop_canyon.png": "Canyon panorama: mesas/buttes, snowy peaks, pine band. Seamless L/R.",
    "backdrop_twilight.png": "Dusk panorama: sunset gradient, stars, stadium light towers. Seamless L/R.",
    "backdrop_night.png": "Night city (from backdrop_night_src.jpg), mirror-tiled. Seamless L/R.",
    "crowd.png": "Pixel-art grandstand crowd, 4 rows, tiles both ways.",
    "crowd_night.png": "Night crowd: bluish, flashes, glow sticks. Tiles both ways.",
    "asphalt.png": "Tileable asphalt, V = driving direction (rubber streaks vertical).",
    "grass.png": "Tileable grass.", "sand.png": "Tileable sand.", "concrete.png": "Tileable concrete slabs with seams.",
    "rock.png": "Tileable canyon rock strata.", "dirt.png": "Tileable dirt.",
    "curb.png": "Red/white curb, 2 blocks along U.", "curb_blue.png": "Blue/yellow curb, 2 blocks along U.",
    "wall.png": "SAFER barrier, blue band + bolts.", "fence.png": "Chain-link catch fence with top pipe (alpha holes).",
    "checker.png": "8x8 checkerboard.", "garage.png": "Pit garage door; number plate area left blank.",
    "building_day.png": "Tileable office facade (day).", "building_night.png": "Tileable office facade (night, lit windows).",
    "tree_pine.png": "Billboard pine sprite.", "tree_round.png": "Billboard deciduous tree sprite.", "palm.png": "Billboard palm sprite.",
    "flare.png": "Radial glow (additive).", "smoke.png": "Smoke puff.", "spark.png": "Spark streak (horizontal).",
    "carving.png": "Stone mountain carving of the helmet mascot.", "light_tower.png": "Floodlight lamp panel.",
    "tire_stack.png": "Tire wall, tiles horizontally.", "startgantry.png": "START/FINISH gantry banner.",
    "sponsors.png": "4x4 sponsor decal atlas (256px cells, index=row*4+col).",
    "billboards.png": "8 billboard ads, 1024x128 each, row i at y=i*128.",
    "portraits.png": "6 rival portraits 128x128 (index 0..5).", "portrait_player.png": "Player portrait (helmet, visor down).",
    "title_logo.png": "Title logo (transparent).", "title_bg.png": "Title screen pixel-art background.",
    "menu_bg.png": "Tileable menu background pattern.",
}

SPONSORS = ["TURBOX", "MAXOIL", "BOLT COLA", "HYPERFUEL", "NITRO-X", "RADIX TIRES", "SPEEDMART", "VORTEX",
            "BLAZE", "ZOOM PLUGS", "STARLINE", "KING BURGER", "ACE BRAKES", "GALAXY TV", "ROCKET GUM", "THUNDER"]
PORTRAITS = ['ROCKET RICO VALENTE', 'MAX "MAD DOG" KRUGER', 'SAKURA HAYASHI', 'DUKE BRANNIGAN',
             'VIKTOR "ICE" NOVAK', 'LUCKY JOE McCALL']


def write(tops, billboard_rows=None):
    lines = ["# THUNDERDRIVE 500 textures", "",
             "Generated procedurally by `tools/textures/gen_textures.py` (deterministic seeds).",
             "Re-run: `python3 tools/textures/gen_textures.py [backdrops|scenery|brands|ui]`.", "",
             "## Backdrop top-row sky colours", "",
             "Each backdrop's top row is a flat colour; set the engine sky top/horizon to match.", "",
             "| File | Top row colour |", "|---|---|"]
    for k in sorted(tops):
        lines.append(f"| {k} | `{tops[k]}` |")
    lines += ["", "## Files", "", "| File | Size | Mode | Notes |", "|---|---|---|---|"]
    for f in sorted(os.listdir(OUT)):
        if not f.endswith(".png"):
            continue
        im = Image.open(os.path.join(OUT, f))
        lines.append(f"| {f} | {im.width}x{im.height} | {im.mode} | {NOTES.get(f, '')} |")
    lines += ["", "## Sponsor atlas indices (sponsors.png)", ""]
    for i, s in enumerate(SPONSORS):
        lines.append(f"- {i}: {s}")
    try:
        import brands
        lines += ["", "## Billboard rows (billboards.png)", ""]
        for i, (name, slogan) in enumerate(brands.BILLBOARDS):
            lines.append(f"- row {i} (y={i * 128}): {name} - \"{slogan}\"")
    except Exception:
        pass
    lines += ["", "## Portraits (portraits.png)", ""]
    for i, s in enumerate(PORTRAITS):
        lines.append(f"- {i}: {s}")
    lines += ["", "All brands are fictional. Fonts used at generation time: PressStart2P (OFL, in assets/fonts), "
              "Roboto Black / Bebas Neue / League Spartan (system packages, only needed to regenerate).", ""]
    with open(os.path.join(OUT, "README.md"), "w") as fh:
        fh.write("\n".join(lines))
    print("wrote README.md")
