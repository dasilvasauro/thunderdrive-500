# THUNDERDRIVE 500 textures

Generated procedurally by `tools/textures/gen_textures.py` (deterministic seeds).
Re-run: `python3 tools/textures/gen_textures.py [backdrops|scenery|brands|ui]`.

## Backdrop top-row sky colours

Each backdrop's top row is a flat colour; set the engine sky top/horizon to match.

| File | Top row colour |
|---|---|
| backdrop_canyon.png | `#164ca8` |
| backdrop_day.png | `#0d3b9e` |
| backdrop_night.png | `#0a0e22` |
| backdrop_twilight.png | `#0d1236` |

## Files

| File | Size | Mode | Notes |
|---|---|---|---|
| asphalt.png | 512x512 | RGB | Tileable asphalt, V = driving direction (rubber streaks vertical). |
| backdrop_canyon.png | 2048x512 | RGB | Canyon panorama: mesas/buttes, snowy peaks, pine band. Seamless L/R. |
| backdrop_day.png | 2048x512 | RGB | Day panorama: cumulus sky, blimp, city skyline, hills, treeline. Seamless L/R. |
| backdrop_night.png | 2048x512 | RGB | Night city (from backdrop_night_src.jpg), mirror-tiled. Seamless L/R. |
| backdrop_twilight.png | 2048x512 | RGB | Dusk panorama: sunset gradient, stars, stadium light towers. Seamless L/R. |
| billboards.png | 1024x1024 | RGB | 8 billboard ads, 1024x128 each, row i at y=i*128. |
| building_day.png | 256x256 | RGB | Tileable office facade (day). |
| building_night.png | 256x256 | RGB | Tileable office facade (night, lit windows). |
| car_digits.png | 640x96 | RGBA |  |
| car_patterns.png | 1024x512 | RGBA |  |
| car_shading.png | 512x512 | RGBA |  |
| car_tire.png | 128x128 | RGBA |  |
| carving.png | 512x512 | RGB | Stone mountain carving of the helmet mascot. |
| checker.png | 64x64 | RGB | 8x8 checkerboard. |
| concrete.png | 256x256 | RGB | Tileable concrete slabs with seams. |
| crowd.png | 512x256 | RGB | Pixel-art grandstand crowd, 4 rows, tiles both ways. |
| crowd_night.png | 512x256 | RGB | Night crowd: bluish, flashes, glow sticks. Tiles both ways. |
| curb.png | 128x32 | RGB | Red/white curb, 2 blocks along U. |
| curb_blue.png | 128x32 | RGB | Blue/yellow curb, 2 blocks along U. |
| dirt.png | 256x256 | RGB | Tileable dirt. |
| fence.png | 128x128 | RGBA | Chain-link catch fence with top pipe (alpha holes). |
| flare.png | 64x64 | RGBA | Radial glow (additive). |
| from_the_woods_16bit.png | 480x240 | RGBA |  |
| from_the_woods_logo.png | 1024x512 | RGBA |  |
| garage.png | 256x256 | RGB | Pit garage door; number plate area left blank. |
| grass.png | 256x256 | RGB | Tileable grass. |
| light_tower.png | 64x64 | RGBA | Floodlight lamp panel. |
| menu_bg.png | 320x180 | RGB | Tileable menu background pattern. |
| palm.png | 128x256 | RGBA | Billboard palm sprite. |
| pedal_brake.png | 160x150 | RGBA |  |
| pedal_brake_pressed.png | 160x150 | RGBA |  |
| pedal_gas.png | 128x200 | RGBA |  |
| pedal_gas_pressed.png | 128x200 | RGBA |  |
| pit_arrows.png | 256x256 | RGBA |  |
| pit_sign.png | 512x128 | RGB |  |
| portrait_player.png | 128x128 | RGBA | Player portrait (helmet, visor down). |
| portraits.png | 768x128 | RGBA | 6 rival portraits 128x128 (index 0..5). |
| rock.png | 512x512 | RGB | Tileable canyon rock strata. |
| sand.png | 256x256 | RGB | Tileable sand. |
| smoke.png | 64x64 | RGBA | Smoke puff. |
| spark.png | 32x32 | RGBA | Spark streak (horizontal). |
| sponsors.png | 1024x1024 | RGBA | 4x4 sponsor decal atlas (256px cells, index=row*4+col). |
| startgantry.png | 512x128 | RGB | START/FINISH gantry banner. |
| tire_stack.png | 64x64 | RGB | Tire wall, tiles horizontally. |
| title_bg.png | 640x360 | RGB | Title screen pixel-art background. |
| title_logo.png | 1024x320 | RGBA | Title logo (transparent). |
| tree_pine.png | 128x256 | RGBA | Billboard pine sprite. |
| tree_round.png | 128x128 | RGBA | Billboard deciduous tree sprite. |
| wall.png | 256x64 | RGB | SAFER barrier, blue band + bolts. |
| wheel_icon.png | 128x128 | RGBA |  |

## Sponsor atlas indices (sponsors.png)

- 0: TURBOX
- 1: MAXOIL
- 2: BOLT COLA
- 3: HYPERFUEL
- 4: NITRO-X
- 5: RADIX TIRES
- 6: SPEEDMART
- 7: VORTEX
- 8: BLAZE
- 9: ZOOM PLUGS
- 10: STARLINE
- 11: KING BURGER
- 12: ACE BRAKES
- 13: GALAXY TV
- 14: ROCKET GUM
- 15: THUNDER

## Billboard rows (billboards.png)

- row 0 (y=0): TURBOX - "MAX BOOST EVERY LAP!"
- row 1 (y=128): MAXOIL - "SYNTHETIC POWER AT 9000 RPM"
- row 2 (y=256): BOLT COLA - "SHOCKINGLY REFRESHING!"
- row 3 (y=384): HYPERFUEL - "HIGH OCTANE. ZERO LIMITS."
- row 4 (y=512): RADIX TIRES - "GRIP THE BANKING AT 200 MPH"
- row 5 (y=640): KING BURGER - "FLAME-GRILLED PIT STOP!"
- row 6 (y=768): GALAXY TV - "LIVE IN 16-BIT SUPER VISION"
- row 7 (y=896): THUNDER - "FEEL THE ROAR OF THE 500!"

## Portraits (portraits.png)

- 0: ROCKET RICO VALENTE
- 1: MAX "MAD DOG" KRUGER
- 2: SAKURA HAYASHI
- 3: DUKE BRANNIGAN
- 4: VIKTOR "ICE" NOVAK
- 5: LUCKY JOE McCALL

All brands are fictional. Fonts used at generation time: PressStart2P (OFL, in assets/fonts), Roboto Black / Bebas Neue / League Spartan (system packages, only needed to regenerate).
