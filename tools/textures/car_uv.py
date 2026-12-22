"""Exact Daytona USA Model-2 stock car UV textures for ARIZONA 500.

Generates:
  - car_shading.png   (512x512 RGBA): windows, NASCAR vertical bars, safety net,
                                      grille, headlights, taillights, wheel arches,
                                      hood pins, panel seams, contingency decals.
  - car_patterns.png  (1024x512 RGBA): 4x2 grid of 256x256 livery paint masks
                                       (R=c1, G=c2, B=c3, A=skirt_col).
  - car_digits.png    (640x96 RGBA): 10 slanted bold NASCAR digits 0..9.
  - car_tire.png      (128x128 RGBA): slick tire with yellow RADIX EAGLE sidewall
                                     lettering + 5-lug metallic deep-dish rim.

UV Layout (matches scripts/car/car_visual.gd sculpted loft):
  Left half  u=[0.00..0.50]: Top/front/rear shell (front nose v=0 -> rear bumper v=1)
    v=0.05..0.11  front grille & headlights
    v=0.12..0.33  hood (hood logo u=[0.09..0.41], v=[0.15..0.30])
    v=0.34..0.48  windshield (+ 3 vertical silver braces)
    v=0.49..0.63  roof (roof number u=[0.11..0.39], v=[0.49..0.63])
    v=0.64..0.78  fastback rear window (+ 3 vertical silver braces)
    v=0.79..0.89  trunk deck (trunk logo u=[0.10..0.40], v=[0.79..0.89])
    v=0.90..1.00  rear fascia + bumper (fascia logo u=[0.07..0.43], v=[0.905..0.955])
  Right half u=[0.50..1.00]: Side profile (front nose u=0.52 -> rear tail u=0.98)
    v=0.06..0.34  side greenhouse (window net front, tinted quarter rear)
    v=0.35..0.95  side body flanks, arches, contingency cluster, door number
"""
import os
import math
import numpy as np
from PIL import Image, ImageDraw
from common import OUT, save, font, text_size, text_mask, dilate_mask, hexc


def _gen_car_shading():
    W = H = 512
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # ---------------- LEFT HALF: TOP / FRONT / REAR (x=0..255)
    # Front air dam & radiator grille (v=0.05..0.11 -> y=26..56)
    d.rectangle([10, 26, 246, 56], fill=(16, 18, 24, 245))
    # Grille mesh slats
    for gy in range(30, 52, 4):
        d.line([(68, gy), (188, gy)], fill=(58, 64, 76, 255), width=2)
    for gx in range(72, 188, 12):
        d.line([(gx, 28), (gx, 54)], fill=(38, 42, 52, 255), width=2)
    d.rectangle([66, 28, 190, 54], outline=(160, 168, 180, 220), width=2)
    # Twin NASCAR headlight decals
    for x0, x1 in [(18, 60), (196, 238)]:
        d.rounded_rectangle([x0, 28, x1, 50], radius=5, fill=(248, 246, 222, 255), outline=(22, 24, 30, 255), width=2)
        d.rounded_rectangle([x0 + 4, 32, x1 - 4, 42], radius=3, fill=(255, 255, 255, 255))
        d.line([(x0 + 4, 44), (x1 - 4, 44)], fill=(192, 196, 208, 255), width=2)
    # Lower front valance slot
    d.rectangle([28, 14, 228, 24], fill=(18, 20, 26, 220))

    # Hood contour seams & 4 silver hood pins (v=0.12..0.33 -> y=61..169)
    d.line([(20, 62), (26, 168)], fill=(12, 14, 18, 140), width=2)
    d.line([(236, 62), (230, 168)], fill=(12, 14, 18, 140), width=2)
    d.line([(24, 168), (232, 168)], fill=(12, 14, 18, 170), width=2)
    for px, py in [(44, 76), (212, 76), (48, 152), (208, 152)]:
        d.ellipse([px - 4, py - 4, px + 4, py + 4], fill=(42, 46, 56, 255))
        d.ellipse([px - 2, py - 2, px + 2, py + 2], fill=(224, 232, 242, 255))

    # Windshield (v=0.34..0.48 -> y=174..246)
    ws_pts = [(26, 176), (230, 176), (218, 244), (38, 244)]
    d.polygon(ws_pts, fill=(18, 28, 46, 250), outline=(12, 14, 18, 255), width=4)
    # Sky glare across windshield
    d.polygon([(52, 180), (112, 180), (88, 240), (42, 240)], fill=(96, 164, 224, 120))
    d.polygon([(130, 180), (160, 180), (144, 240), (118, 240)], fill=(180, 224, 255, 95))
    # Sun visor strip along top edge
    d.polygon([(29, 178), (227, 178), (224, 192), (32, 192)], fill=(16, 22, 34, 215))
    # 3 vertical silver NASCAR windshield support bars!
    for bx in (86, 128, 170):
        d.line([(bx, 177), (bx, 243)], fill=(186, 196, 210, 255), width=3)
        d.line([(bx - 1, 177), (bx - 1, 243)], fill=(26, 30, 38, 220), width=1)

    # Roof side rails (v=0.49..0.63 -> y=250..323)
    d.line([(26, 250), (26, 324)], fill=(16, 18, 24, 140), width=2)
    d.line([(230, 250), (230, 324)], fill=(16, 18, 24, 140), width=2)

    # Fastback Rear Window (v=0.64..0.78 -> y=328..399) with 3 vertical braces!
    rw_pts = [(36, 330), (220, 330), (230, 398), (26, 398)]
    d.polygon(rw_pts, fill=(22, 32, 52, 250), outline=(12, 14, 18, 255), width=4)
    d.polygon([(58, 334), (108, 334), (86, 394), (40, 394)], fill=(112, 176, 232, 110))
    d.polygon([(148, 334), (190, 334), (176, 394), (138, 394)], fill=(210, 235, 255, 85))
    for bx in (86, 128, 170):
        d.line([(bx, 331), (bx, 397)], fill=(186, 196, 210, 255), width=3)
        d.line([(bx - 1, 331), (bx - 1, 397)], fill=(26, 30, 38, 220), width=1)

    # Trunk deck seams (v=0.79..0.89 -> y=404..456)
    d.line([(24, 402), (232, 402)], fill=(12, 14, 18, 165), width=2)
    d.line([(28, 404), (24, 456)], fill=(12, 14, 18, 140), width=2)
    d.line([(228, 404), (232, 456)], fill=(12, 14, 18, 140), width=2)
    d.line([(16, 458), (240, 458)], fill=(12, 14, 18, 190), width=3)

    # Rear fascia & bumper ridge (v=0.90..1.00 -> y=460..511)
    d.rectangle([12, 488, 244, 511], fill=(32, 34, 42, 120))
    d.line([(10, 486), (246, 486)], fill=(14, 16, 20, 180), width=3)
    d.line([(10, 490), (246, 490)], fill=(255, 255, 255, 70), width=1)
    # Recessed license plate indent
    d.rounded_rectangle([104, 474, 152, 496], radius=3, outline=(18, 20, 26, 160), width=2)

    # ---------------- RIGHT HALF: SIDE FLANKS (x=256..511, front=262 -> rear=506)
    # Greenhouse side window area (v=0.06..0.34 -> y=30..174)
    # Dark interior backing behind windows
    d.polygon([(318, 172), (344, 34), (448, 34), (464, 172)], fill=(18, 22, 32, 235))
    # Front door opening + NASCAR black safety window net mesh
    d.polygon([(334, 166), (348, 42), (398, 42), (398, 166)], fill=(12, 16, 24, 240), outline=(10, 12, 16, 255), width=3)
    # Diagonal roll bar visible inside cockpit
    d.line([(352, 162), (392, 48)], fill=(116, 126, 142, 210), width=6)
    # Window net webbing grid
    for ny in range(52, 164, 14):
        d.line([(338, ny), (396, ny)], fill=(28, 32, 42, 245), width=4)
    for nx in range(342, 396, 12):
        d.line([(nx, 44), (nx, 164)], fill=(28, 32, 42, 245), width=4)
    # B-pillar
    d.rectangle([398, 34, 408, 172], fill=(24, 28, 36, 255))
    # Tinted rear quarter window
    d.polygon([(408, 164), (408, 44), (444, 44), (456, 164)], fill=(20, 32, 54, 250), outline=(10, 12, 16, 255), width=3)
    d.polygon([(416, 48), (434, 48), (442, 158), (424, 158)], fill=(130, 190, 245, 90))

    # Door cutlines & side body crease
    d.line([(334, 176), (334, 466)], fill=(12, 14, 18, 160), width=2)
    d.line([(408, 176), (408, 466)], fill=(12, 14, 18, 160), width=2)
    d.line([(260, 248), (506, 248)], fill=(255, 255, 255, 55), width=2)
    d.line([(260, 252), (506, 252)], fill=(12, 14, 18, 80), width=2)
    d.line([(260, 412), (506, 412)], fill=(12, 14, 18, 150), width=3)

    # Wheel well shadow arches (front ~x=305, rear ~x=456)
    for wx in (304, 456):
        d.pieslice([wx - 38, 396, wx + 38, 520], start=180, end=360, fill=(10, 10, 14, 235))
        d.arc([wx - 40, 394, wx + 40, 522], start=180, end=360, fill=(16, 18, 24, 180), width=4)

    # Twin side exhaust pipes under door
    d.rounded_rectangle([396, 472, 420, 488], radius=4, fill=(196, 206, 218, 255), outline=(18, 20, 26, 255), width=2)
    d.ellipse([402, 475, 412, 485], fill=(16, 18, 22, 255))

    # Composite 3x5 contingency sponsor decal cluster on front fender (from sponsors.png!)
    sp_path = os.path.join(OUT, "sponsors.png")
    if os.path.exists(sp_path):
        sp_atlas = Image.open(sp_path).convert("RGBA")
        idx = 0
        for row in range(5):
            for col in range(3):
                sx = (idx % 4) * 256
                sy = (idx // 4) * 256
                tile = sp_atlas.crop((sx, sy, sx + 256, sy + 256)).resize((16, 14), Image.LANCZOS)
                dx = 336 + col * 18
                dy = 224 + row * 19
                d.rectangle([dx - 1, dy - 1, dx + 16, dy + 14], fill=(248, 248, 248, 235), outline=(20, 22, 28, 220))
                im.alpha_composite(tile, (dx, dy))
                idx = (idx + 1) % 16

    # Vertical seam dividing top and side UV islands cleanly
    d.line([(256, 0), (256, 511)], fill=(14, 16, 20, 255), width=2)
    return im


def _make_pattern(idx):
    """256x256 RGBA paint zone mask: R=c1, G=c2, B=c3, A=skirt."""
    W = H = 256
    arr = np.zeros((H, W, 4), dtype=np.float64)
    yy, xx = np.mgrid[0:H, 0:W]
    u = xx / float(W)
    v = yy / float(H)
    # Default: c1 everywhere
    arr[..., 0] = 255.0

    left = u < 0.5
    right = ~left
    lu = np.clip(u * 2.0, 0.0, 1.0)  # 0..1 across width of top/hood/roof
    ru = np.clip((u - 0.5) * 2.0, 0.0, 1.0)  # 0..1 front->rear along side flank

    def set_zone(mask, ch):
        arr[mask] = 0.0
        arr[mask, ch] = 255.0

    if idx == 0:  # Hornet Classic (blue hood/roof/trunk, red flanks, yellow trim, grey skirt)
        set_zone(left & (lu > 0.14) & (lu < 0.86) & (v > 0.11) & (v < 0.90), 1)
        set_zone(left & (np.abs(lu - 0.14) < 0.03) & (v > 0.11) & (v < 0.90), 2)
        set_zone(left & (np.abs(lu - 0.86) < 0.03) & (v > 0.11) & (v < 0.90), 2)
        set_zone(right & (v > 0.72), 3)  # grey NASCAR rocker skirt
        set_zone(right & (v > 0.69) & (v <= 0.72), 2)
        set_zone(left & (v > 0.95), 3)  # lower rear bumper
    elif idx == 1:  # Scorpio Diagonal Split (bright nose sweeping diagonally back)
        split_top = v < 0.36
        set_zone(left & split_top, 1)
        set_zone(left & (v >= 0.34) & (v < 0.37), 2)
        diag_s = ru + v * 0.45
        set_zone(right & (diag_s < 0.62), 1)
        set_zone(right & (diag_s >= 0.59) & (diag_s < 0.65), 2)
        set_zone(right & (v > 0.84), 3)
        set_zone(left & (v > 0.94), 3)
    elif idx == 2:  # Lightning Bolt flash
        wave = 0.5 + 0.20 * np.sin(v * 20.0)
        set_zone(left & (np.abs(lu - wave) < 0.16), 1)
        set_zone(left & (np.abs(lu - wave) >= 0.16) & (np.abs(lu - wave) < 0.22), 2)
        sw = 0.54 + 0.16 * np.sin(ru * 14.0)
        set_zone(right & (np.abs(v - sw) < 0.10), 1)
        set_zone(right & (np.abs(v - sw) >= 0.10) & (np.abs(v - sw) < 0.15), 2)
        set_zone(right & (v > 0.88), 3)
    elif idx == 3:  # Checkered Tail
        chk = (((xx // 12) + (yy // 12)) % 2 == 0)
        set_zone(left & (np.abs(lu - 0.5) < 0.16) & (v < 0.72), 1)
        set_zone(left & (v >= 0.72) & chk, 1)
        set_zone(left & (v >= 0.72) & ~chk, 2)
        set_zone(right & (ru > 0.62) & (v > 0.35) & chk, 1)
        set_zone(right & (ru > 0.62) & (v > 0.35) & ~chk, 2)
        set_zone(right & (v > 0.84), 3)
    elif idx == 4:  # Dual Rally Stripes
        st = (np.abs(lu - 0.38) < 0.10) | (np.abs(lu - 0.62) < 0.10)
        bd = ((np.abs(lu - 0.38) >= 0.10) & (np.abs(lu - 0.38) < 0.13)) | ((np.abs(lu - 0.62) >= 0.10) & (np.abs(lu - 0.62) < 0.13))
        set_zone(left & st, 1)
        set_zone(left & bd, 2)
        set_zone(right & (v > 0.54) & (v < 0.68), 1)
        set_zone(right & (v > 0.51) & (v <= 0.54), 2)
        set_zone(right & (v > 0.84), 3)
    elif idx == 5:  # Apex V-Nose Chevron
        cv = np.abs(lu - 0.5) + v * 0.85
        set_zone(left & (cv < 0.44), 1)
        set_zone(left & (cv >= 0.44) & (cv < 0.51), 2)
        set_zone(right & (v < 0.58 - ru * 0.36), 1)
        set_zone(right & (np.abs(v - (0.58 - ru * 0.36)) < 0.04), 2)
        set_zone(right & (v > 0.84), 3)
    elif idx == 6:  # Retro Tri-Band
        set_zone(left & (v > 0.24) & (v < 0.34), 1)
        set_zone(left & (v > 0.78) & (v < 0.88), 1)
        set_zone(right & (v > 0.46) & (v < 0.64), 1)
        set_zone(right & (v > 0.64) & (v < 0.71), 2)
        set_zone(right & (v > 0.82), 3)
    else:  # 7: Rival Flame / Neon Flash
        tongues = 0.26 + 0.18 * np.abs(np.sin(lu * 18.0))
        set_zone(left & (v < tongues), 1)
        set_zone(left & (v >= tongues) & (v < tongues + 0.06), 2)
        set_zone(left & (v > 0.48) & (v < 0.64), 1)
        ft = 0.34 + 0.22 * np.abs(np.sin(v * 20.0))
        set_zone(right & (ru < ft), 1)
        set_zone(right & (ru >= ft) & (ru < ft + 0.07), 2)
        set_zone(right & (v > 0.85), 3)

    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")


def _gen_car_patterns():
    atlas = Image.new("RGBA", (1024, 512), (255, 0, 0, 0))
    for i in range(8):
        cell = _make_pattern(i)
        atlas.paste(cell, ((i % 4) * 256, (i // 4) * 256))
    return atlas


def _gen_car_digits():
    """640x96 RGBA strip of 10 bold slanted white digits (0..9) with thick black outline."""
    cw, ch = 64, 96
    strip = Image.new("RGBA", (cw * 10, ch), (0, 0, 0, 0))
    f = font("black_italic", 72)
    for dgt in range(10):
        m = np.asarray(text_mask(str(dgt), f, pad=10, stroke=0), dtype=np.float64) / 255.0
        mh, mw = m.shape
        out_b = dilate_mask(m > 0.3, 6)
        rgba = np.zeros((mh, mw, 4), dtype=np.float64)
        mb = out_b > 0.3
        rgba[mb, :3] = 10.0
        rgba[mb, 3] = 255.0
        mf = m > 0.3
        rgba[mf, :3] = 255.0
        rgba[mf, 3] = 255.0
        glyph = Image.fromarray(rgba.astype(np.uint8), "RGBA")
        # Fit cleanly inside 60x90 preserving aspect
        scale = min(56.0 / max(1, glyph.width), 84.0 / max(1, glyph.height))
        gw, gh = max(1, int(glyph.width * scale)), max(1, int(glyph.height * scale))
        glyph = glyph.resize((gw, gh), Image.LANCZOS)
        ox = dgt * cw + (cw - gw) // 2
        oy = (ch - gh) // 2
        strip.alpha_composite(glyph, (ox, oy))
    return strip


def _gen_car_tire():
    """128x128 RGBA black slick tire with yellow RADIX EAGLE letters + 5-lug metallic rim."""
    W = H = 128
    cx = cy = 64
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Rubber sidewall rings (transparent outside circular tread)
    d.ellipse([2, 2, 126, 126], fill=(24, 26, 30, 255), outline=(14, 14, 18, 255), width=2)
    d.ellipse([10, 10, 118, 118], outline=(38, 40, 48, 255), width=2)
    # Curved yellow sidewall lettering arcs
    f = font("condensed", 14)
    for txt, start_deg in [("RADIX", -125), ("EAGLE", 55)]:
        for i, ch in enumerate(txt):
            ang = math.radians(start_deg + i * 16)
            lx = cx + math.cos(ang) * 48
            ly = cy + math.sin(ang) * 48
            tw, th, _, _ = text_size(d, ch, f)
            d.text((lx - tw / 2, ly - th / 2), ch, font=f, fill=(250, 212, 32, 255))
    # Deep-dish steel rim
    d.ellipse([26, 26, 102, 102], fill=(64, 68, 78, 255), outline=(18, 20, 24, 255), width=3)
    d.ellipse([32, 32, 96, 96], fill=(176, 184, 198, 255), outline=(92, 98, 112, 255), width=3)
    d.ellipse([42, 42, 86, 86], fill=(208, 216, 228, 255), outline=(112, 118, 132, 255), width=2)
    # 5 dark racing vents + 5 lug nuts
    for i in range(5):
        ang = math.radians(i * 72 - 90)
        vx = cx + math.cos(ang) * 26
        vy = cy + math.sin(ang) * 26
        d.ellipse([vx - 5, vy - 5, vx + 5, vy + 5], fill=(26, 30, 38, 255))
        nx = cx + math.cos(ang) * 12
        ny = cy + math.sin(ang) * 12
        d.ellipse([nx - 2, ny - 2, nx + 2, ny + 2], fill=(42, 44, 52, 255))
    # Center hub cap
    d.ellipse([58, 58, 70, 70], fill=(74, 78, 88, 255), outline=(22, 24, 28, 255), width=2)
    return im


def run():
    save(_gen_car_shading(), "car_shading.png", "RGBA")
    save(_gen_car_patterns(), "car_patterns.png", "RGBA")
    save(_gen_car_digits(), "car_digits.png", "RGBA")
    save(_gen_car_tire(), "car_tire.png", "RGBA")
