"""Sponsor decal atlas and trackside billboards for THUNDERDRIVE 500."""
import math
import numpy as np
from PIL import Image, ImageDraw
from common import (
    save, hexc, gradient_stops, font, text_size, text_mask, dilate_mask,
    paste_rgba,
)

BILLBOARDS = [
    ("TURBOX", "MAX BOOST EVERY LAP!"),
    ("MAXOIL", "SYNTHETIC POWER AT 9000 RPM"),
    ("BOLT COLA", "SHOCKINGLY REFRESHING!"),
    ("HYPERFUEL", "HIGH OCTANE. ZERO LIMITS."),
    ("RADIX TIRES", "GRIP THE BANKING AT 200 MPH"),
    ("KING BURGER", "FLAME-GRILLED PIT STOP!"),
    ("GALAXY TV", "LIVE IN 16-BIT SUPER VISION"),
    ("THUNDER", "FEEL THE ROAR OF THE 500!"),
]


def _star_points(cx, cy, r_outer, r_inner, n=5, angle_offset=-math.pi / 2):
    pts = []
    for i in range(n * 2):
        ang = angle_offset + i * math.pi / n
        r = r_outer if i % 2 == 0 else r_inner
        pts.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    return pts


def _bolt_points(cx, cy, scale=1.0):
    raw = [(8, -32), (-16, 4), (0, 4), (-10, 32), (18, -6), (2, -6)]
    return [(cx + x * scale, cy + y * scale) for x, y in raw]


def _draw_outlined_text(im, text, f, cx, cy, fill, outline=(12, 14, 20, 255),
                        stroke=5, shadow=True, grad_stops=None):
    """Draw centered bold text with outline, optional gradient fill, and shadow."""
    m_img = text_mask(text, f, pad=stroke + 10, stroke=0)
    m = np.asarray(m_img, dtype=np.float64) / 255.0
    mh, mw = m.shape
    out = dilate_mask(m > 0.3, stroke)

    rgba = np.zeros((mh, mw, 4), dtype=np.float64)
    if shadow:
        sh = np.roll(out, (4, 4), axis=(0, 1))
        rgba[..., :3] = 0
        rgba[..., 3] = np.clip(sh * 0.65, 0, 1) * 255.0

    om = out > 0.3
    rgba[om, :3] = outline[:3]
    rgba[om, 3] = 255.0

    fm = m > 0.3
    if grad_stops is not None:
        ty = np.linspace(0, 1, mh)[:, None]
        g = gradient_stops(np.broadcast_to(ty, (mh, mw)), grad_stops)
        rgba[fm, :3] = g[fm]
    else:
        rgba[fm, :3] = fill[:3]
    rgba[fm, 3] = 255.0

    txt_im = Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), "RGBA")
    tx = int(round(cx - txt_im.width / 2))
    ty = int(round(cy - txt_im.height / 2))
    return paste_rgba(im, txt_im, (tx, ty))


def _fit_font(kind, text, max_w, start_size=56):
    tmp = ImageDraw.Draw(Image.new("L", (4, 4)))
    sz = start_size
    while sz > 14:
        f = font(kind, sz)
        w, _, _, _ = text_size(tmp, text, f)
        if w <= max_w:
            return f
        sz -= 2
    return font(kind, 14)


def _draw_sponsor_cell(idx):
    """Render one 256x256 RGBA racing sponsor decal."""
    S = 256
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    if idx == 0:  # TURBOX - tilted red/black speed bar + yellow lightning
        d.polygon([(24, 86), (242, 74), (232, 174), (14, 186)],
                  fill=(216, 24, 30, 255), outline=(14, 16, 22, 255), width=6)
        d.polygon([(20, 154), (236, 142), (232, 168), (16, 180)],
                  fill=(255, 214, 24, 255))
        d.polygon(_bolt_points(212, 78, 0.9), fill=(255, 232, 48, 255), outline=(14, 16, 22, 255), width=4)
        f = _fit_font("black_italic", "TURBOX", 196, 54)
        im = _draw_outlined_text(im, "TURBOX", f, 126, 122, (255, 255, 255), stroke=5)

    elif idx == 1:  # MAXOIL - yellow/blue racing oval + oil drop accent
        d.ellipse([16, 56, 240, 200], fill=(252, 204, 20, 255), outline=(18, 28, 72, 255), width=8)
        d.ellipse([28, 68, 228, 188], fill=(22, 68, 168, 255), outline=(255, 255, 255, 255), width=4)
        # Red oil drop icon at top
        d.polygon([(128, 52), (142, 74), (128, 86), (114, 74)], fill=(232, 34, 34, 255), outline=(255, 255, 255, 255), width=2)
        f = _fit_font("spartan", "MAXOIL", 178, 48)
        im = _draw_outlined_text(im, "MAXOIL", f, 128, 132, (255, 234, 60), stroke=4)

    elif idx == 2:  # BOLT COLA - dynamic red swoosh + electric cyan bolt
        d.rounded_rectangle([18, 66, 238, 190], radius=28, fill=(214, 18, 36, 255), outline=(255, 255, 255, 255), width=6)
        d.polygon([(26, 152), (128, 126), (230, 140), (230, 162), (128, 146), (26, 170)], fill=(255, 255, 255, 255))
        d.polygon(_bolt_points(54, 92, 0.85), fill=(72, 238, 255, 255), outline=(14, 18, 32, 255), width=3)
        f1 = _fit_font("black_italic", "BOLT", 150, 52)
        f2 = _fit_font("condensed", "COLA", 120, 40)
        im = _draw_outlined_text(im, "BOLT", f1, 142, 102, (255, 240, 64), stroke=4)
        im = _draw_outlined_text(im, "COLA", f2, 132, 158, (255, 255, 255), stroke=4)

    elif idx == 3:  # HYPERFUEL - emerald/lime hexagon speed badge
        pts = [(48, 66), (208, 66), (242, 128), (208, 190), (48, 190), (14, 128)]
        d.polygon(pts, fill=(14, 146, 74, 255), outline=(14, 20, 24, 255), width=7)
        d.polygon([(54, 78), (202, 78), (230, 128), (202, 178), (54, 178), (26, 128)],
                  fill=(24, 184, 88, 255), outline=(244, 255, 86, 255), width=4)
        f1 = _fit_font("black_italic", "HYPER", 168, 44)
        f2 = _fit_font("spartan", "FUEL", 150, 40)
        im = _draw_outlined_text(im, "HYPER", f1, 128, 104, (255, 255, 255), stroke=4)
        im = _draw_outlined_text(im, "FUEL", f2, 128, 152, (255, 238, 48), stroke=4)

    elif idx == 4:  # NITRO-X - neon purple/cyan X burst + sharp italic text
        d.polygon([(26, 48), (84, 48), (230, 208), (172, 208)], fill=(48, 224, 255, 255), outline=(12, 14, 24, 255), width=5)
        d.polygon([(172, 48), (230, 48), (84, 208), (26, 208)], fill=(176, 36, 238, 255), outline=(12, 14, 24, 255), width=5)
        d.rectangle([14, 96, 242, 160], fill=(20, 18, 44, 255), outline=(255, 255, 255, 255), width=4)
        f = _fit_font("black_italic", "NITRO-X", 204, 48)
        im = _draw_outlined_text(im, "NITRO-X", f, 128, 128, (255, 230, 48), stroke=4)

    elif idx == 5:  # RADIX TIRES - checkered tire arc + bold yellow-red banner
        d.ellipse([26, 44, 230, 212], fill=(28, 30, 36, 255), outline=(238, 242, 248, 255), width=6)
        d.ellipse([54, 72, 202, 184], fill=(224, 34, 34, 255), outline=(255, 212, 36, 255), width=5)
        f1 = _fit_font("black_italic", "RADIX", 184, 52)
        f2 = _fit_font("condensed", "TIRES", 140, 34)
        im = _draw_outlined_text(im, "RADIX", f1, 128, 114, (255, 236, 52), stroke=5)
        im = _draw_outlined_text(im, "TIRES", f2, 128, 158, (255, 255, 255), stroke=4)

    elif idx == 6:  # SPEEDMART - bright blue/orange retail chevron
        d.rounded_rectangle([14, 74, 242, 182], radius=16, fill=(24, 96, 214, 255), outline=(255, 255, 255, 255), width=6)
        d.polygon([(14, 138), (242, 122), (242, 182), (14, 182)], fill=(246, 124, 24, 255))
        d.rounded_rectangle([14, 74, 242, 182], radius=16, outline=(14, 22, 48, 255), width=5)
        f1 = _fit_font("black_italic", "SPEED", 190, 44)
        f2 = _fit_font("spartan", "MART", 170, 40)
        im = _draw_outlined_text(im, "SPEED", f1, 128, 104, (255, 255, 255), stroke=4)
        im = _draw_outlined_text(im, "MART", f2, 128, 152, (255, 244, 112), stroke=4)

    elif idx == 7:  # VORTEX - cyan/cobalt double ring swirl
        d.ellipse([22, 52, 234, 204], fill=(16, 42, 118, 255), outline=(56, 224, 255, 255), width=8)
        d.arc([38, 66, 218, 190], start=20, end=190, fill=(255, 255, 255, 255), width=8)
        d.arc([38, 66, 218, 190], start=200, end=370, fill=(255, 210, 40, 255), width=8)
        f = _fit_font("black_italic", "VORTEX", 198, 50)
        im = _draw_outlined_text(im, "VORTEX", f, 128, 128, (255, 255, 255), stroke=5,
                                 grad_stops=[(0.0, hexc("#ffffff")), (0.5, hexc("#78ecff")), (1.0, hexc("#2898ff"))])

    elif idx == 8:  # BLAZE - flame spikes + fiery orange/yellow gradient
        flame = [(26, 176), (18, 112), (56, 126), (76, 60), (112, 102), (138, 42),
                 (164, 96), (206, 62), (218, 118), (240, 104), (228, 178), (128, 198)]
        d.polygon(flame, fill=(238, 68, 18, 255), outline=(18, 14, 14, 255), width=6)
        d.polygon([(46, 170), (74, 102), (110, 128), (138, 78), (168, 126), (206, 102), (214, 170)],
                  fill=(255, 194, 24, 255))
        f = _fit_font("black_italic", "BLAZE", 190, 56)
        im = _draw_outlined_text(im, "BLAZE", f, 128, 140, (255, 255, 255), stroke=5)

    elif idx == 9:  # ZOOM PLUGS - yellow spark diamond + bold black/red text
        d.polygon([(128, 34), (242, 128), (128, 222), (14, 128)],
                  fill=(255, 216, 24, 255), outline=(18, 20, 26, 255), width=7)
        d.polygon([(128, 52), (222, 128), (128, 204), (34, 128)],
                  fill=(228, 32, 32, 255), outline=(255, 255, 255, 255), width=4)
        f1 = _fit_font("black_italic", "ZOOM", 156, 48)
        f2 = _fit_font("condensed", "PLUGS", 130, 34)
        im = _draw_outlined_text(im, "ZOOM", f1, 128, 110, (255, 242, 72), stroke=4)
        im = _draw_outlined_text(im, "PLUGS", f2, 128, 152, (255, 255, 255), stroke=4)

    elif idx == 10:  # STARLINE - giant gold star + navy wing ribbon
        d.polygon(_star_points(128, 118, 92, 42, 5), fill=(255, 204, 24, 255), outline=(16, 26, 68, 255), width=6)
        d.rectangle([14, 98, 242, 162], fill=(18, 54, 148, 255), outline=(255, 255, 255, 255), width=5)
        f = _fit_font("spartan", "STARLINE", 204, 42)
        im = _draw_outlined_text(im, "STARLINE", f, 128, 130, (255, 255, 255), stroke=4)

    elif idx == 11:  # KING BURGER - bun circle + golden crown
        d.ellipse([28, 58, 228, 216], fill=(242, 154, 34, 255), outline=(120, 34, 12, 255), width=7)
        d.rectangle([22, 112, 234, 162], fill=(214, 28, 28, 255), outline=(255, 232, 64, 255), width=4)
        # Crown on top
        d.polygon([(82, 74), (92, 34), (114, 58), (128, 28), (142, 58), (164, 34), (174, 74)],
                  fill=(255, 218, 32, 255), outline=(24, 18, 14, 255), width=4)
        f1 = _fit_font("spartan", "KING", 150, 42)
        f2 = _fit_font("condensed", "BURGER", 180, 40)
        im = _draw_outlined_text(im, "KING", f1, 128, 94, (255, 248, 220), stroke=4)
        im = _draw_outlined_text(im, "BURGER", f2, 128, 138, (255, 234, 52), stroke=4)

    elif idx == 12:  # ACE BRAKES - metallic shield + red ace banner
        shield = [(36, 48), (220, 48), (220, 146), (128, 222), (36, 146)]
        d.polygon(shield, fill=(198, 206, 218, 255), outline=(18, 22, 30, 255), width=7)
        d.polygon([(48, 60), (208, 60), (208, 140), (128, 206), (48, 140)],
                  fill=(34, 42, 56, 255), outline=(228, 32, 32, 255), width=5)
        f1 = _fit_font("black_italic", "ACE", 140, 56)
        f2 = _fit_font("condensed", "BRAKES", 150, 36)
        im = _draw_outlined_text(im, "ACE", f1, 128, 102, (255, 56, 48), stroke=4)
        im = _draw_outlined_text(im, "BRAKES", f2, 128, 152, (255, 255, 255), stroke=4)

    elif idx == 13:  # GALAXY TV - deep space oval + tilted Saturn ring + stars
        d.ellipse([24, 58, 232, 198], fill=(24, 18, 86, 255), outline=(255, 208, 48, 255), width=6)
        d.arc([8, 92, 248, 166], start=340, end=200, fill=(255, 76, 196, 255), width=10)
        for sx, sy in [(58, 82), (196, 80), (186, 174), (66, 170)]:
            d.polygon(_star_points(sx, sy, 10, 4, 4), fill=(255, 246, 140, 255))
        f1 = _fit_font("black_italic", "GALAXY", 184, 44)
        f2 = _fit_font("spartan", "TV", 90, 40)
        im = _draw_outlined_text(im, "GALAXY", f1, 128, 114, (255, 255, 255), stroke=4)
        im = _draw_outlined_text(im, "TV", f2, 128, 158, (88, 238, 255), stroke=4)

    elif idx == 14:  # ROCKET GUM - hot pink/cyan capsule + star burst
        d.rounded_rectangle([16, 72, 240, 184], radius=54, fill=(238, 42, 138, 255), outline=(255, 255, 255, 255), width=6)
        d.rounded_rectangle([26, 82, 230, 174], radius=46, fill=(255, 68, 162, 255), outline=(36, 224, 248, 255), width=5)
        f1 = _fit_font("black_italic", "ROCKET", 184, 42)
        f2 = _fit_font("spartan", "GUM", 130, 38)
        im = _draw_outlined_text(im, "ROCKET", f1, 128, 108, (255, 244, 68), stroke=4)
        im = _draw_outlined_text(im, "GUM", f2, 128, 150, (255, 255, 255), stroke=4)

    elif idx == 15:  # THUNDER - iconic gold/crimson chrome plate + giant bolt
        d.polygon([(14, 72), (242, 62), (232, 188), (24, 198)],
                  fill=(24, 34, 96, 255), outline=(255, 212, 32, 255), width=7)
        d.polygon(_bolt_points(128, 128, 2.3), fill=(255, 226, 36, 255), outline=(212, 28, 24, 255), width=5)
        f = _fit_font("black_italic", "THUNDER", 206, 44)
        im = _draw_outlined_text(im, "THUNDER", f, 128, 128, (255, 255, 255), stroke=5,
                                 grad_stops=[(0.0, hexc("#ffffff")), (0.45, hexc("#ffe45c")), (1.0, hexc("#ff5a14"))])

    return im


def _gen_sponsors():
    atlas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    for i in range(16):
        cell = _draw_sponsor_cell(i)
        r, c = divmod(i, 4)
        atlas.paste(cell, (c * 256, r * 256))
    return atlas


def _gen_billboards():
    W, H = 1024, 1024
    atlas = Image.new("RGB", (W, H), (0, 0, 0))

    themes = [
        # (bg_top, bg_bot, accent, title_col, slogan_col, motif)
        ("#c8141c", "#6c0810", "#ffd424", "#ffffff", "#fff080", "stripes"),
        ("#103288", "#081848", "#ffcc18", "#ffdf36", "#ffffff", "oval"),
        ("#d81434", "#8a0c24", "#40ecff", "#fff058", "#ffffff", "bolt"),
        ("#0e7e3e", "#084424", "#d8ff36", "#ffffff", "#e4ff68", "chevrons"),
        ("#1a1e26", "#0e1016", "#e42424", "#ffdc36", "#ffffff", "checker"),
        ("#e66a14", "#9c240c", "#ffd424", "#fff8dc", "#ffe854", "rays"),
        ("#1a1268", "#0a0836", "#ff48c4", "#ffffff", "#78f0ff", "stars"),
        ("#142c82", "#0a1648", "#ffbe18", "#ffffff", "#ffe258", "bolt"),
    ]

    for row, ((name, slogan), (c0, c1, acc, tcol, scol, motif)) in enumerate(zip(BILLBOARDS, themes)):
        bh = 128
        y = np.linspace(0, 1, bh)[:, None]
        bg = gradient_stops(np.broadcast_to(y, (bh, W)), [(0.0, hexc(c0)), (1.0, hexc(c1))])
        banner = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
        d = ImageDraw.Draw(banner)
        ac_rgb = tuple(int(v) for v in hexc(acc)) + (255,)

        # Geometric racing backdrop motif
        if motif == "stripes":
            for sx in range(-40, 260, 48):
                d.polygon([(sx, bh), (sx + 26, bh), (sx + 74, 0), (sx + 48, 0)], fill=ac_rgb)
            for sx in range(820, 1060, 48):
                d.polygon([(sx, bh), (sx + 26, bh), (sx + 74, 0), (sx + 48, 0)], fill=ac_rgb)
        elif motif == "oval":
            d.ellipse([24, 14, 340, 114], fill=ac_rgb, outline=(255, 255, 255, 255), width=4)
            d.ellipse([34, 22, 330, 106], fill=tuple(int(v) for v in hexc(c0)) + (255,))
            d.rectangle([0, 112, W, 128], fill=ac_rgb)
        elif motif == "bolt":
            for bx in (78, 946):
                d.polygon(_bolt_points(bx, 64, 1.55), fill=ac_rgb, outline=(12, 16, 28, 255), width=4)
            d.rectangle([0, 0, W, 8], fill=ac_rgb)
            d.rectangle([0, 120, W, 128], fill=ac_rgb)
        elif motif == "chevrons":
            for cx in (40, 100, 920, 980):
                d.polygon([(cx, 0), (cx + 36, 0), (cx + 66, 64), (cx + 36, 128), (cx, 128), (cx + 30, 64)], fill=ac_rgb)
        elif motif == "checker":
            for cy in range(0, bh, 16):
                for cx in list(range(0, 96, 16)) + list(range(W - 96, W, 16)):
                    if ((cx // 16) + (cy // 16)) % 2 == 0:
                        d.rectangle([cx, cy, cx + 15, cy + 15], fill=(244, 246, 250, 255))
            d.rectangle([96, 0, W - 96, 8], fill=ac_rgb)
            d.rectangle([96, 120, W - 96, 128], fill=ac_rgb)
        elif motif == "rays":
            for k in range(0, 1024, 64):
                d.polygon([(k, 128), (k + 32, 128), (k + 52, 0), (k + 42, 0)], fill=(255, 212, 48, 70))
            d.rectangle([0, 116, W, 128], fill=ac_rgb)
        elif motif == "stars":
            for sx, sy, sr in [(64, 40, 22), (120, 92, 14), (960, 42, 24), (904, 90, 16)]:
                d.polygon(_star_points(sx, sy, sr, sr * 0.45, 5), fill=ac_rgb)
            d.rectangle([0, 0, W, 7], fill=(72, 238, 255, 255))
            d.rectangle([0, 121, W, 128], fill=ac_rgb)

        # Left/center bold sponsor name + right/bottom high-contrast slogan
        f_name = _fit_font("black_italic", name, 420, 68)
        f_slog = _fit_font("condensed", slogan, 460, 44)
        tc = tuple(int(v) for v in hexc(tcol))
        sc = tuple(int(v) for v in hexc(scol))

        banner = _draw_outlined_text(banner, name, f_name, 300, 64, tc, stroke=5)
        banner = _draw_outlined_text(banner, slogan, f_slog, 720, 66, sc, stroke=4)

        # Subtle dark border frame around each billboard row
        bd = ImageDraw.Draw(banner)
        bd.rectangle([0, 0, W - 1, bh - 1], outline=(16, 18, 24, 255), width=3)

        atlas.paste(banner.convert("RGB"), (0, row * bh))

    return atlas


def run():
    save(_gen_sponsors(), "sponsors.png", "RGBA")
    save(_gen_billboards(), "billboards.png", "RGB")
