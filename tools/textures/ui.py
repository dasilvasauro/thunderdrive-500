"""UI, portraits, title screen, logo, menu background, and app icon for THUNDERDRIVE 500."""
import os
import math
import numpy as np
from PIL import Image, ImageDraw
from common import (
    ROOT, rng, save, hexc, lerp, smoothstep, gradient_stops, banded_gradient,
    upscale, font, text_size, text_mask, dilate_mask, paste_rgba, blur,
)


# ---------------------------------------------------------------- portraits
def _make_portrait_canvas(bg_top, bg_bot, stripe_col):
    """32x32 RGBA pixel-art portrait base with arcade speed-stripe backdrop."""
    W = H = 32
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    px = im.load()
    for y in range(H):
        t = y / (H - 1)
        c = tuple(int(round(bg_top[i] + (bg_bot[i] - bg_top[i]) * t)) for i in range(3))
        for x in range(W):
            if (x + y * 2) % 9 == 0 and y < 22:
                sc = tuple(min(255, int(c[i] * 0.72 + stripe_col[i] * 0.28)) for i in range(3))
                px[x, y] = sc + (255,)
            else:
                px[x, y] = c + (255,)
    return im


def _fill_rect(px, x0, y0, x1, y1, col):
    for y in range(max(0, y0), min(32, y1 + 1)):
        for x in range(max(0, x0), min(32, x1 + 1)):
            px[x, y] = col + (255,) if len(col) == 3 else col


def _set_px(px, x, y, col):
    if 0 <= x < 32 and 0 <= y < 32:
        px[x, y] = col + (255,) if len(col) == 3 else col


def _draw_suit_and_neck(px, suit_main, suit_hi, suit_sh, stripe, skin, skin_sh):
    # Shoulders / racing suit (y=22..31)
    for y in range(22, 32):
        half = 10 + min(3, (y - 22))
        for x in range(16 - half, 16 + half + 1):
            if x < 0 or x >= 32:
                continue
            if x == 16 - half or x == 16 + half or y == 22:
                col = (16, 18, 24)
            elif x < 11:
                col = suit_hi
            elif x > 21:
                col = suit_sh
            else:
                col = suit_main
            _set_px(px, x, y, col)
    # Center zipper & racing stripes
    for y in range(24, 32):
        _set_px(px, 16, y, (28, 30, 38))
        _set_px(px, 11, y, stripe)
        _set_px(px, 21, y, stripe)
    # Collar
    _fill_rect(px, 11, 22, 21, 24, stripe)
    _fill_rect(px, 12, 23, 20, 23, suit_sh)
    # Neck
    _fill_rect(px, 13, 19, 19, 22, skin)
    _fill_rect(px, 17, 19, 19, 22, skin_sh)


def _draw_face_base(px, skin, skin_hi, skin_sh, outline=(24, 18, 20)):
    # Oval face y=7..20, x=10..22
    for y in range(7, 21):
        if y == 7 or y == 20:
            half = 4
        elif y in (8, 19):
            half = 5
        else:
            half = 6
        for x in range(16 - half, 16 + half + 1):
            if x == 16 - half or x == 16 + half or y == 20:
                col = outline
            elif x <= 12 and y <= 14:
                col = skin_hi
            elif x >= 19 or y >= 18:
                col = skin_sh
            else:
                col = skin
            _set_px(px, x, y, col)
    # Ears
    _fill_rect(px, 9, 12, 9, 15, skin)
    _fill_rect(px, 23, 12, 23, 15, skin_sh)


def _draw_frame(px):
    # Subtle 1px dark inner border for crisp arcade HUD slot
    for i in range(32):
        _set_px(px, i, 0, (18, 22, 32))
        _set_px(px, i, 31, (18, 22, 32))
        _set_px(px, 0, i, (18, 22, 32))
        _set_px(px, 31, i, (18, 22, 32))


def _gen_rival_portrait(idx):
    if idx == 0:  # ROCKET RICO: slick black hair, red suit, sunglasses
        im = _make_portrait_canvas((120, 24, 32), (48, 10, 18), (255, 200, 60))
        px = im.load()
        skin, hi, sh = (224, 170, 132), (242, 194, 156), (178, 122, 88)
        _draw_suit_and_neck(px, (216, 32, 32), (248, 72, 62), (144, 18, 22), (248, 220, 48), skin, sh)
        _draw_face_base(px, skin, hi, sh)
        # Slick pompadour black hair
        _fill_rect(px, 9, 4, 23, 8, (22, 24, 32))
        _fill_rect(px, 11, 3, 22, 5, (32, 36, 48))
        _fill_rect(px, 12, 4, 18, 5, (68, 78, 104))  # slick highlight
        _fill_rect(px, 9, 8, 10, 12, (22, 24, 32))
        _fill_rect(px, 22, 8, 23, 12, (22, 24, 32))
        # Cool dark sunglasses with cyan glare
        _fill_rect(px, 10, 11, 22, 14, (14, 16, 22))
        _fill_rect(px, 11, 12, 14, 13, (34, 48, 72))
        _fill_rect(px, 18, 12, 21, 13, (34, 48, 72))
        _set_px(px, 12, 12, (160, 236, 255))
        _set_px(px, 19, 12, (160, 236, 255))
        # Confident smirk
        _fill_rect(px, 14, 17, 18, 17, (250, 248, 244))
        _set_px(px, 19, 16, (120, 68, 52))

    elif idx == 1:  # MAD DOG KRUGER: bald, big beard, angry, black/orange suit
        im = _make_portrait_canvas((132, 56, 16), (44, 18, 10), (255, 160, 32))
        px = im.load()
        skin, hi, sh = (232, 176, 142), (248, 200, 168), (186, 128, 96)
        _draw_suit_and_neck(px, (34, 36, 42), (62, 66, 76), (18, 20, 24), (242, 118, 20), skin, sh)
        _draw_face_base(px, skin, hi, sh)
        # Bald shiny dome
        _fill_rect(px, 11, 5, 21, 8, skin)
        _fill_rect(px, 12, 6, 15, 7, hi)
        _set_px(px, 13, 6, (255, 238, 224))
        # Heavy angry V-eyebrows
        _fill_rect(px, 11, 10, 14, 11, (72, 42, 24))
        _fill_rect(px, 18, 10, 21, 11, (72, 42, 24))
        _set_px(px, 15, 11, (72, 42, 24))
        _set_px(px, 17, 11, (72, 42, 24))
        # Intense eyes
        _fill_rect(px, 12, 12, 14, 13, (248, 248, 248))
        _fill_rect(px, 18, 12, 20, 13, (248, 248, 248))
        _set_px(px, 13, 12, (24, 20, 20))
        _set_px(px, 19, 12, (24, 20, 20))
        # Big bushy brown beard
        _fill_rect(px, 10, 15, 22, 21, (82, 48, 26))
        _fill_rect(px, 11, 21, 21, 22, (58, 32, 16))
        _fill_rect(px, 11, 16, 14, 19, (108, 66, 36))
        # Scowling mouth inside beard
        _fill_rect(px, 14, 17, 18, 18, (244, 236, 224))
        _set_px(px, 16, 18, (44, 22, 18))

    elif idx == 2:  # SAKURA HAYASHI: black bob hair, focused, pink/white suit
        im = _make_portrait_canvas((158, 42, 108), (58, 16, 52), (255, 180, 224))
        px = im.load()
        skin, hi, sh = (248, 216, 194), (255, 234, 218), (206, 166, 142)
        _draw_suit_and_neck(px, (238, 86, 154), (255, 136, 192), (176, 44, 102), (248, 248, 252), skin, sh)
        _draw_face_base(px, skin, hi, sh)
        # Sleek black bob hair framing face
        _fill_rect(px, 8, 5, 24, 9, (22, 24, 36))
        _fill_rect(px, 10, 4, 22, 6, (28, 32, 48))
        _fill_rect(px, 11, 6, 20, 6, (66, 76, 112))  # hair shine
        _fill_rect(px, 8, 9, 10, 20, (22, 24, 36))
        _fill_rect(px, 22, 9, 24, 20, (22, 24, 36))
        # Bangs
        _fill_rect(px, 11, 8, 15, 10, (22, 24, 36))
        _fill_rect(px, 18, 8, 21, 9, (22, 24, 36))
        # Focused sharp eyes
        _fill_rect(px, 11, 11, 14, 11, (22, 24, 32))
        _fill_rect(px, 18, 11, 21, 11, (22, 24, 32))
        _fill_rect(px, 12, 12, 14, 13, (250, 250, 255))
        _fill_rect(px, 18, 12, 20, 13, (250, 250, 255))
        _set_px(px, 13, 12, (28, 22, 34))
        _set_px(px, 19, 12, (28, 22, 34))
        # Determined mouth
        _fill_rect(px, 14, 17, 18, 17, (196, 86, 102))

    elif idx == 3:  # DUKE BRANNIGAN: blond, mustache, blue suit
        im = _make_portrait_canvas((24, 68, 148), (12, 28, 72), (255, 220, 80))
        px = im.load()
        skin, hi, sh = (242, 192, 154), (254, 214, 180), (196, 144, 108)
        _draw_suit_and_neck(px, (30, 96, 216), (72, 142, 248), (18, 56, 142), (248, 248, 252), skin, sh)
        _draw_face_base(px, skin, hi, sh)
        # Golden blond swept hair
        _fill_rect(px, 9, 4, 23, 8, (232, 186, 56))
        _fill_rect(px, 11, 3, 21, 5, (252, 218, 92))
        _fill_rect(px, 9, 8, 10, 11, (204, 154, 42))
        _fill_rect(px, 22, 8, 23, 11, (186, 136, 34))
        # Eyes & brows
        _fill_rect(px, 11, 10, 14, 10, (176, 128, 36))
        _fill_rect(px, 18, 10, 21, 10, (176, 128, 36))
        _fill_rect(px, 12, 12, 14, 13, (250, 250, 252))
        _fill_rect(px, 18, 12, 20, 13, (250, 250, 252))
        _set_px(px, 13, 12, (34, 88, 168))
        _set_px(px, 19, 12, (34, 88, 168))
        # Classic blond handlebar mustache
        _fill_rect(px, 12, 15, 20, 16, (226, 178, 52))
        _set_px(px, 11, 16, (196, 148, 38))
        _set_px(px, 21, 16, (196, 148, 38))
        # Grin beneath mustache
        _fill_rect(px, 14, 17, 18, 17, (250, 250, 248))

    elif idx == 4:  # ICE NOVAK: platinum buzzcut, pale, icy blue suit, scar
        im = _make_portrait_canvas((36, 98, 136), (14, 38, 62), (168, 240, 255))
        px = im.load()
        skin, hi, sh = (238, 228, 222), (250, 244, 240), (190, 184, 192)
        _draw_suit_and_neck(px, (124, 198, 238), (186, 236, 255), (68, 132, 178), (242, 248, 255), skin, sh)
        _draw_face_base(px, skin, hi, sh)
        # Platinum buzzcut
        _fill_rect(px, 10, 5, 22, 8, (226, 234, 244))
        _fill_rect(px, 11, 4, 21, 6, (244, 248, 255))
        _fill_rect(px, 10, 8, 10, 10, (196, 206, 218))
        _fill_rect(px, 22, 8, 22, 10, (180, 192, 208))
        # Cold narrow eyes
        _fill_rect(px, 11, 11, 14, 11, (132, 146, 164))
        _fill_rect(px, 18, 11, 21, 11, (132, 146, 164))
        _fill_rect(px, 12, 12, 14, 12, (248, 252, 255))
        _fill_rect(px, 18, 12, 20, 12, (248, 252, 255))
        _set_px(px, 13, 12, (48, 124, 172))
        _set_px(px, 19, 12, (48, 124, 172))
        # Diagonal scar across right cheek/eye
        for sx, sy in [(19, 10), (19, 11), (18, 13), (18, 14), (17, 15)]:
            _set_px(px, sx, sy, (176, 86, 92))
        # Stoic flat mouth
        _fill_rect(px, 14, 17, 18, 17, (138, 116, 120))

    else:  # 5: LUCKY JOE: red curly hair, freckles, big smile, green suit
        im = _make_portrait_canvas((24, 116, 52), (10, 48, 24), (255, 224, 68))
        px = im.load()
        skin, hi, sh = (248, 206, 174), (255, 226, 200), (204, 156, 122)
        _draw_suit_and_neck(px, (36, 166, 62), (76, 212, 92), (22, 108, 40), (252, 218, 36), skin, sh)
        _draw_face_base(px, skin, hi, sh)
        # Fluffy red curly hair
        for cx, cy in [(10, 6), (13, 4), (16, 4), (19, 4), (22, 6), (9, 9), (23, 9), (11, 7), (15, 6), (20, 7)]:
            _fill_rect(px, cx - 1, cy - 1, cx + 1, cy + 1, (206, 68, 28))
            _set_px(px, cx, cy - 1, (242, 112, 48))
        # Cheerful eyes
        _fill_rect(px, 12, 11, 14, 13, (252, 252, 252))
        _fill_rect(px, 18, 11, 20, 13, (252, 252, 252))
        _set_px(px, 13, 12, (36, 116, 56))
        _set_px(px, 19, 12, (36, 116, 56))
        # Freckles on cheeks
        for fx, fy in [(11, 14), (12, 15), (13, 14), (19, 14), (20, 15), (21, 14)]:
            _set_px(px, fx, fy, (186, 104, 62))
        # Big happy smile
        _fill_rect(px, 13, 16, 19, 18, (254, 254, 254))
        _set_px(px, 12, 16, (140, 68, 52))
        _set_px(px, 20, 16, (140, 68, 52))
        _fill_rect(px, 14, 18, 18, 18, (216, 186, 178))

    _draw_frame(px)
    return upscale(im, 4)


def _gen_portraits():
    sheet = Image.new("RGBA", (768, 128), (0, 0, 0, 0))
    for i in range(6):
        sheet.paste(_gen_rival_portrait(i), (i * 128, 0))
    return sheet


def _gen_portrait_player():
    """128x128 RGBA pixel-art helmeted player portrait, visor down."""
    im = _make_portrait_canvas((20, 52, 136), (10, 20, 56), (255, 212, 48))
    px = im.load()
    # Heroic red/white/blue racing suit
    _draw_suit_and_neck(px, (216, 30, 34), (248, 72, 64), (138, 18, 24), (250, 252, 255), (42, 46, 56), (26, 28, 36))

    # Full-face racing helmet dome (y=4..21, x=8..24)
    for y in range(4, 22):
        ny = (y - 12.5) / 8.8
        half = int(round(math.sqrt(max(0.0, 1.0 - ny * ny)) * 8.2))
        for x in range(16 - half, 16 + half + 1):
            if x == 16 - half or x == 16 + half or y in (4, 21):
                col = (16, 18, 26)
            elif abs(x - 16) <= 1 and y <= 10:
                col = (248, 212, 32)  # gold center racing stripe
            elif x <= 12:
                col = (244, 248, 255)  # bright white highlight
            elif x >= 20:
                col = (166, 180, 202)  # cool shadow
            else:
                col = (224, 232, 244)
            _set_px(px, x, y, col)

    # Red racing side-stripes on helmet
    _fill_rect(px, 10, 7, 13, 9, (220, 32, 36))
    _fill_rect(px, 19, 7, 22, 9, (180, 24, 28))

    # Glossy tinted visor down (y=10..16, x=10..22)
    for y in range(10, 17):
        vx0 = 10 if y <= 14 else 11
        vx1 = 22 if y <= 14 else 21
        for x in range(vx0, vx1 + 1):
            if y == 10 or y == 16 or x == vx0 or x == vx1:
                col = (14, 18, 28)
            elif (x - y) in (1, 2):
                col = (140, 236, 255)  # bright diagonal sky reflection
            elif (x - y) == 3:
                col = (240, 252, 255)
            elif y <= 12:
                col = (28, 56, 108)
            else:
                col = (18, 30, 58)
            _set_px(px, x, y, col)

    # Chin vent grill
    _fill_rect(px, 14, 18, 18, 19, (48, 54, 68))
    _set_px(px, 15, 18, (18, 20, 26))
    _set_px(px, 17, 18, (18, 20, 26))

    _draw_frame(px)
    return upscale(im, 4)


# ---------------------------------------------------------------- title logo
def _render_arcade_word(text, f, grad_stops, red_r=5, black_r=10, shadow_xy=(9, 10)):
    pad = black_r + max(shadow_xy) + 8
    m_img = text_mask(text, f, pad=pad, stroke=0)
    m = np.asarray(m_img, dtype=np.float64) / 255.0
    mh, mw = m.shape

    out_black = dilate_mask(m > 0.3, black_r)
    out_red = dilate_mask(m > 0.3, red_r)
    inner_bevel = np.clip(m - np.roll(m, (2, 0), axis=(0, 1)), 0, 1)

    rgba = np.zeros((mh, mw, 4), dtype=np.float64)
    # Heavy drop shadow
    sh = np.roll(out_black, (shadow_xy[1], shadow_xy[0]), axis=(0, 1))
    rgba[..., :3] = 0
    rgba[..., 3] = np.clip(sh * 0.78, 0, 1) * 255.0

    # Outer black outline
    mb = out_black > 0.3
    rgba[mb, :3] = hexc("#0c0e16")
    rgba[mb, 3] = 255.0

    # Inner dark-red outline
    mr = out_red > 0.3
    rgba[mr, :3] = hexc("#a81418")
    rgba[mr, 3] = 255.0

    # Gradient fill computed over tight vertical bounding box of text
    ys = np.where(m > 0.3)[0]
    y0, y1 = int(ys.min()), int(ys.max())
    ty = np.clip((np.arange(mh)[:, None] - y0) / max(1, y1 - y0), 0, 1)
    grad = gradient_stops(np.broadcast_to(ty, (mh, mw)), grad_stops)

    mf = m > 0.3
    rgba[mf, :3] = np.clip(grad[mf] + inner_bevel[mf, None] * 60.0, 0, 255)
    rgba[mf, 3] = 255.0
    return Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), "RGBA")


def _gen_title_logo():
    W, H = 1024, 320
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # Dynamic speed streaks behind logo
    streaks = [
        (36, 78, 920, 86, (255, 224, 60, 220)),
        (16, 98, 960, 108, (255, 106, 20, 210)),
        (58, 120, 990, 128, (220, 28, 32, 220)),
        (140, 220, 968, 232, (255, 212, 36, 210)),
        (210, 240, 996, 248, (72, 220, 255, 200)),
    ]
    for x0, y0, x1, y1, col in streaks:
        d.polygon([(x0 + 18, y0), (x1, y0), (x1 - 18, y1), (x0, y1)], fill=col)

    # Bold lightning bolt slicing diagonally behind the "500"
    bolt = [
        (610, 18), (520, 162), (596, 162),
        (506, 304), (664, 134), (586, 134),
    ]
    d.polygon(bolt, fill=(255, 236, 48, 255), outline=(14, 16, 24, 255), width=8)
    bolt_in = [
        (596, 46), (542, 150), (602, 150),
        (534, 266), (642, 146), (580, 146),
    ]
    d.polygon(bolt_in, fill=(255, 255, 210, 255))

    # "ARIZONA" big on top - 16-bit desert-sunset chrome/gold horizon reflection gradient
    chrome_gold = [
        (0.00, hexc("#ffffff")),
        (0.22, hexc("#ffe890")),
        (0.45, hexc("#ff8818")),
        (0.50, hexc("#5a1210")),
        (0.56, hexc("#fff298")),
        (0.76, hexc("#ff7812")),
        (0.92, hexc("#d41c14")),
        (1.00, hexc("#ffd858")),
    ]
    f_main = font("black_italic", 146)
    w_main = _render_arcade_word("ARIZONA", f_main, chrome_gold, red_r=6, black_r=12, shadow_xy=(9, 10))
    if w_main.width > 760:
        nh = int(round(w_main.height * (760 / w_main.width)))
        w_main = w_main.resize((760, nh), Image.LANCZOS)
    im = paste_rgba(im, w_main, (64, 18))

    # "500" below / right - fiery gold-cyan chrome contrast
    fire_gold = [
        (0.00, hexc("#ffffff")),
        (0.26, hexc("#b0ecff")),
        (0.48, hexc("#2474e8")),
        (0.54, hexc("#fff474")),
        (0.78, hexc("#ff9410")),
        (1.00, hexc("#e82410")),
    ]
    f_num = font("black_italic", 156)
    w_num = _render_arcade_word("500", f_num, fire_gold, red_r=6, black_r=12, shadow_xy=(9, 10))
    im = paste_rgba(im, w_num, (W - w_num.width - 54, 118))

    # Small pixel-font arcade tag on bottom-left for balance
    f_sub = font("pixel", 18)
    w_sub = _render_arcade_word("ARCADE EDITION", f_sub, [
        (0.0, hexc("#ffffff")), (1.0, hexc("#ffd848"))
    ], red_r=2, black_r=4, shadow_xy=(3, 4))
    im = paste_rgba(im, w_sub, (78, 224))

    return im


# ---------------------------------------------------------------- title bg
def _draw_stock_car(d, cx, cy, scale, body_col, accent_col, num_col):
    """Stylized 16-bit rear-3/4 / perspective stock car."""
    w = int(round(46 * scale))
    h = int(round(20 * scale))
    x0, y0 = int(cx - w // 2), int(cy - h)
    # Ground shadow
    d.ellipse([x0 - 4, cy - 3, x0 + w + 4, cy + 5], fill=(16, 18, 26))
    # Rear tires
    tw = max(4, int(round(9 * scale)))
    d.rectangle([x0 + 2, cy - int(9 * scale), x0 + 2 + tw, cy + 2], fill=(22, 24, 30))
    d.rectangle([x0 + w - 2 - tw, cy - int(9 * scale), x0 + w - 2, cy + 2], fill=(22, 24, 30))
    # Lower body
    d.polygon([
        (x0, cy - 2), (x0 + 3, cy - int(12 * scale)),
        (x0 + w - 3, cy - int(12 * scale)), (x0 + w, cy - 2),
    ], fill=body_col, outline=(18, 18, 26))
    # Racing stripe
    d.rectangle([x0 + 4, cy - int(8 * scale), x0 + w - 4, cy - int(5 * scale)], fill=accent_col)
    # Greenhouse / cabin & rear window
    d.polygon([
        (x0 + int(8 * scale), cy - int(12 * scale)),
        (x0 + int(13 * scale), cy - int(20 * scale)),
        (x0 + w - int(13 * scale), cy - int(20 * scale)),
        (x0 + w - int(8 * scale), cy - int(12 * scale)),
    ], fill=body_col, outline=(18, 18, 26))
    d.polygon([
        (x0 + int(11 * scale), cy - int(13 * scale)),
        (x0 + int(14 * scale), cy - int(18 * scale)),
        (x0 + w - int(14 * scale), cy - int(18 * scale)),
        (x0 + w - int(11 * scale), cy - int(13 * scale)),
    ], fill=(38, 64, 112))
    # Rear spoiler
    d.rectangle([x0 + 2, cy - int(14 * scale), x0 + w - 2, cy - int(12 * scale)], fill=accent_col, outline=(18, 18, 26))
    # Glowing taillights
    d.rectangle([x0 + 4, cy - int(10 * scale), x0 + int(11 * scale), cy - int(7 * scale)], fill=(255, 64, 48))
    d.rectangle([x0 + w - int(11 * scale), cy - int(10 * scale), x0 + w - 4, cy - int(7 * scale)], fill=(255, 64, 48))
    # Roof number block
    d.rectangle([cx - int(4 * scale), cy - int(19 * scale), cx + int(4 * scale), cy - int(16 * scale)], fill=num_col)


def _gen_title_bg():
    """640x360 RGB 16-bit pixel art title screen scene (drawn at 320x180, 2x nearest)."""
    W, H = 320, 180
    r = rng(2001)

    # 1. Sunset sky with 16-bit ordered dithering bands (top third kept clean for logo)
    yy, xx = np.mgrid[0:H, 0:W]
    sky_t = np.clip(yy / 104.0, 0, 1)
    sky = banded_gradient(sky_t, [
        (0.00, hexc("#161448")),
        (0.28, hexc("#3a1e6c")),
        (0.56, hexc("#9c2e64")),
        (0.78, hexc("#e86234")),
        (0.92, hexc("#ffb23c")),
        (1.00, hexc("#ffe488")),
    ], bands=14, h=H, w=W, n=4)

    # Setting sun near horizon (low enough so top third is clean sky)
    sun_d = np.sqrt((xx - 160) ** 2 + (yy - 92) ** 2)
    sun_mask = (sun_d <= 22) & (yy < 102)
    # Retro scanline slices near bottom of sun
    sun_slice = ~((yy > 88) & ((yy % 3) == 0))
    sky[sun_mask & sun_slice] = hexc("#fff29c")

    im = Image.fromarray(np.clip(sky, 0, 255).astype(np.uint8), "RGB")
    d = ImageDraw.Draw(im)

    # Subtle stars in upper twilight sky
    for _ in range(28):
        sx = int(r.integers(6, W - 6))
        sy = int(r.integers(4, 44))
        d.point((sx, sy), fill=(246, 240, 255) if r.random() < 0.5 else (184, 188, 240))

    # Fireworks bursts on left and right sides (framing the logo area)
    fw_centers = [(46, 46, (255, 224, 72)), (274, 42, (112, 244, 255)), (250, 66, (255, 112, 188))]
    for fx, fy, fcol in fw_centers:
        for k in range(14):
            ang = k * (2 * math.pi / 14.0) + 0.15
            rad = 14 if k % 2 == 0 else 9
            ex = int(round(fx + math.cos(ang) * rad))
            ey = int(round(fy + math.sin(ang) * rad))
            d.line([(fx, fy), (ex, ey)], fill=fcol, width=1)
            d.point((ex, ey), fill=(255, 255, 255))
        d.rectangle([fx - 1, fy - 1, fx + 1, fy + 1], fill=(255, 255, 255))

    # 2. Distant stadium grandstand silhouettes + light towers along horizon (y=74..104)
    # Left & right stadium grandstands
    d.polygon([(0, 102), (0, 74), (118, 86), (118, 102)], fill=(28, 22, 48))
    d.polygon([(320, 102), (320, 72), (196, 86), (196, 102)], fill=(28, 22, 48))
    # Roof canopies
    d.polygon([(0, 74), (120, 86), (120, 90), (0, 79)], fill=(48, 38, 76))
    d.polygon([(320, 72), (194, 86), (194, 90), (320, 77)], fill=(48, 38, 76))

    # Crowd dots & camera flashes inside grandstands
    crowd_cols = [(236, 68, 68), (248, 214, 62), (76, 152, 244), (248, 248, 252), (242, 134, 48)]
    for _ in range(180):
        side = r.random() < 0.5
        cx = int(r.integers(2, 114)) if side else int(r.integers(200, 318))
        top_y = int(79 + (cx / 118.0) * 11) if side else int(77 + ((320 - cx) / 124.0) * 13)
        cy = int(r.integers(top_y, 101))
        d.point((cx, cy), fill=crowd_cols[int(r.integers(len(crowd_cols)))])

    # Stadium light towers
    for lx, top_y in [(26, 46), (82, 56), (238, 56), (294, 44)]:
        d.line([(lx, 100), (lx, top_y)], fill=(22, 18, 38), width=2)
        d.rectangle([lx - 6, top_y - 3, lx + 6, top_y + 2], fill=(42, 36, 64))
        for bx in range(lx - 5, lx + 6, 3):
            d.rectangle([bx, top_y - 2, bx + 1, top_y + 1], fill=(255, 248, 196))

    # 3. Infield grass & banked speedway in perspective (y=102..180)
    d.rectangle([0, 102, W, H], fill=(28, 92, 42))

    # Perspective banked oval sweeping from center-horizon toward viewer
    for y in range(102, H):
        t = (y - 102) / float(H - 102)  # 0 at horizon -> 1 at bottom
        # Slight sweeping bank curve to the left in distance
        center_x = 160.0 + (1.0 - t) ** 1.8 * 24.0 - t * 8.0
        half_w = 24.0 + (t ** 1.25) * 185.0
        x_l = int(round(center_x - half_w))
        x_r = int(round(center_x + half_w))

        # Concrete outer wall / SAFER barrier band on left & right edges
        wall_w = max(2, int(round(2 + t * 10)))
        d.line([(x_l - wall_w, y), (x_l, y)], fill=(204, 210, 220) if (y % 4 != 0) else (42, 86, 176))
        d.line([(x_r, y), (x_r + wall_w, y)], fill=(204, 210, 220) if (y % 4 != 0) else (42, 86, 176))

        # Red/white alternating curbs
        curb_phase = int(t * 18) % 2
        curb_col = (224, 34, 34) if curb_phase == 0 else (244, 246, 250)
        cw = max(2, int(round(2 + t * 8)))
        d.line([(x_l, y), (x_l + cw, y)], fill=curb_col)
        d.line([(x_r - cw, y), (x_r, y)], fill=curb_col)

        # Asphalt with subtle speed bands
        asp = (72, 74, 84) if (int(t * 28) % 2 == 0) else (64, 66, 76)
        d.line([(x_l + cw, y), (x_r - cw, y)], fill=asp)

        # Yellow apron line + dashed white lane dividers
        d.point((x_l + cw + max(2, int(t * 8)), y), fill=(248, 214, 48))
        if int(t * 22) % 2 == 0:
            for frac in (-0.33, 0.33):
                lx = int(round(center_x + half_w * frac))
                lw = max(1, int(round(1 + t * 2)))
                d.line([(lx, y), (lx + lw, y)], fill=(238, 242, 248))

    # 4. 3 stylized stock cars racing in perspective
    _draw_stock_car(d, 198, 124, 0.52, (36, 184, 68), (250, 218, 36), (255, 255, 255))   # green #18 ahead
    _draw_stock_car(d, 114, 144, 0.78, (32, 98, 228), (248, 248, 252), (255, 216, 36))  # blue #7 mid-left
    _draw_stock_car(d, 212, 166, 1.05, (226, 32, 32), (252, 214, 28), (255, 255, 255))  # hero red/yellow #41 foreground

    return upscale(im, 2)


# ---------------------------------------------------------------- menu bg
def _gen_menu_bg():
    """320x180 RGB tileable dark blue/purple 16-bit subtle checker/diamond pattern."""
    W, H = 320, 180
    # Period = 20px divides both 320 (16x) and 180 (9x) -> exact seamless tiling!
    P = 20
    yy, xx = np.mgrid[0:H, 0:W]
    u = xx % P
    v = yy % P
    # Diamond Manhattan distance from cell center (10, 10)
    dist = np.abs(u - 9.5) + np.abs(v - 9.5)
    checker = ((xx // P) + (yy // P)) % 2

    c_base = hexc("#141838")
    c_alt = hexc("#1c1a48")
    c_dia = hexc("#262460")
    c_hi = hexc("#34347c")

    img = np.where(checker[..., None] == 0, c_base, c_alt)
    # Subtle inner diamond motif
    in_dia = dist <= 6.5
    img = np.where(in_dia[..., None], c_dia, img)
    # Crisp 1px diamond highlight rim
    rim = (dist > 6.0) & (dist <= 7.2)
    img = np.where(rim[..., None], c_hi, img)
    # Subtle 16-bit scanline every 2px
    img[::2, :] *= 0.93
    return img


# ---------------------------------------------------------------- app icon
def _gen_icon():
    """512x512 RGBA bold simple arcade app icon: A500 over waving racing checkered flag."""
    W = H = 512
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float64)

    # Diagonal waving checkered flag background (full-bleed for Android adaptive masks)
    ang = math.radians(-22.0)
    ca, sa = math.cos(ang), math.sin(ang)
    rx = (xx - 256.0) * ca - (yy - 256.0) * sa
    ry = (xx - 256.0) * sa + (yy - 256.0) * ca
    wave_y = np.sin(rx / 58.0) * 14.0
    wave_x = np.cos(ry / 64.0) * 5.0
    sq = 58.0
    chk = (np.floor((rx + wave_x) / sq) + np.floor((ry + wave_y) / sq)) % 2
    # Subtle cloth sheen across wave crests
    shade = 0.84 + 0.16 * np.cos(rx / 58.0)
    c_white = np.array([246.0, 248.0, 252.0])
    c_black = np.array([18.0, 20.0, 28.0])
    bg = np.where(chk[..., None] == 0, c_white, c_black) * shade[..., None]

    # Subtle vignette + crimson/gold diagonal racing ribbons near top & bottom edges
    dist_c = np.sqrt(((xx - 256.0) / 310.0) ** 2 + ((yy - 256.0) / 310.0) ** 2)
    bg *= (1.0 - 0.18 * np.clip(dist_c ** 1.8, 0, 1))[..., None]
    rib_top = np.abs(ry + 185.0) < 16.0
    rib_bot = np.abs(ry - 185.0) < 16.0
    rib_gold_t = (np.abs(ry + 167.0) < 5.0) | (np.abs(ry + 203.0) < 5.0)
    rib_gold_b = (np.abs(ry - 167.0) < 5.0) | (np.abs(ry - 203.0) < 5.0)
    bg[rib_top | rib_bot] = hexc("#c81618")
    bg[rib_gold_t | rib_gold_b] = hexc("#ffd424")

    im = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    # Giant centered "A500" safely inside adaptive icon safe zone (center ~340x340)
    f_a500 = font("black_italic", 168)
    w_a500 = _render_arcade_word("A500", f_a500, [
        (0.00, hexc("#ffffff")),
        (0.24, hexc("#fff090")),
        (0.47, hexc("#ff9418")),
        (0.51, hexc("#5a100c")),
        (0.56, hexc("#fff078")),
        (0.80, hexc("#f03814")),
        (1.00, hexc("#ffd848")),
    ], red_r=8, black_r=15, shadow_xy=(10, 12))
    max_w = 340
    if w_a500.width > max_w:
        nh = int(round(w_a500.height * (max_w / w_a500.width)))
        w_a500 = w_a500.resize((max_w, nh), Image.LANCZOS)
    im = paste_rgba(im, w_a500, ((W - w_a500.width) // 2, (H - w_a500.height) // 2 + 4))

    # Crisp thin gold/dark outer frame ring (subtle, keeps full-bleed inside adaptive crop)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, W - 1, H - 1], outline=(16, 18, 26, 255), width=12)
    d.rectangle([10, 10, W - 11, H - 11], outline=(255, 214, 42, 255), width=6)
    return im


# ---------------------------------------------------------------- "From the Woods" studio logos
def _draw_pine_silhouette(d, cx, base_y, h, w, col, tiers=4):
    """Smooth layered pine tree silhouette for the modern studio logo."""
    tw = max(3, int(w * 0.14))
    d.rectangle([cx - tw, base_y - int(h * 0.16), cx + tw, base_y + 12], fill=col)
    for k in range(tiers):
        t0 = k / float(tiers)
        ty = base_y - h + k * (h * 0.72 / tiers)
        th = h * (0.36 - t0 * 0.03)
        hw = w * (0.28 + 0.72 * ((k + 1) / float(tiers))) * 0.52
        d.polygon([(cx, ty), (cx + hw, ty + th), (cx - hw, ty + th)], fill=col)


def _gen_from_the_woods_normal():
    """1024x512 RGBA modern polished emblem logo for 'FROM THE WOODS' studio."""
    W, H = 1024, 512
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    cx, cy, R = 280, 256, 188

    # Outer gold crest ring drop shadow
    sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse([cx - R - 10, cy - R - 6, cx + R + 14, cy + R + 18], fill=(0, 0, 0, 130))
    im = Image.alpha_composite(im, sh)

    # Sky disc inside circular crest
    disc_mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(disc_mask).ellipse([cx - R, cy - R, cx + R, cy + R], fill=255)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float64)
    sky_t = np.clip((yy - (cy - R)) / (2.0 * R), 0, 1)
    sky = gradient_stops(sky_t, [
        (0.00, hexc("#0a1c1a")),
        (0.35, hexc("#143b30")),
        (0.62, hexc("#286446")),
        (0.78, hexc("#6c9c5e")),
        (0.92, hexc("#e0a648")),
        (1.00, hexc("#183424")),
    ])
    # Warm golden rising moon/dawn glow behind trees
    md = np.sqrt((xx - cx) ** 2 + (yy - (cy - 18)) ** 2)
    halo = np.exp(-((md / 118.0) ** 2)) * 0.55
    sky += np.array([255.0, 212.0, 118.0]) * halo[..., None]
    moon = smoothstep(66.0, 62.0, md)
    sky = lerp(sky, np.array([255.0, 240.0, 186.0]), moon)
    # Soft clouds across moon
    sky_im = Image.fromarray(np.clip(sky, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    sd = ImageDraw.Draw(sky_im)
    r = rng(5101)
    for _ in range(26):
        sx = int(r.integers(cx - R + 20, cx + R - 20))
        sy = int(r.integers(cy - R + 20, cy - 30))
        if (sx - cx) ** 2 + (sy - cy) ** 2 < (R - 22) ** 2 and (sx - cx) ** 2 + (sy - (cy - 18)) ** 2 > 76 ** 2:
            rad = 2 if r.random() > 0.45 else 1
            sd.ellipse([sx - rad, sy - rad, sx + rad, sy + rad], fill=(255, 248, 212, 235))

    # 3 layered pine forest depth planes inside crest
    for px, h, w in [(140, 150, 74), (200, 175, 86), (265, 130, 66), (345, 165, 80), (410, 145, 74)]:
        _draw_pine_silhouette(sd, px, cy + 128, h, w, (24, 64, 48, 255), tiers=4)
    for px, h, w in [(118, 178, 86), (178, 198, 94), (315, 190, 92), (382, 180, 88), (438, 160, 76)]:
        _draw_pine_silhouette(sd, px, cy + 152, h, w, (13, 38, 28, 255), tiers=5)
    # Crisp foreground valley framing the glowing moon gap
    for px, h, w in [(116, 215, 110), (168, 158, 86), (392, 162, 86), (446, 220, 112), (242, 108, 62), (318, 112, 64)]:
        _draw_pine_silhouette(sd, px, cy + 190, h, w, (6, 16, 12, 255), tiers=5)
    # Dark rolling forest floor
    sd.ellipse([cx - R - 20, cy + 116, cx + R + 20, cy + R + 60], fill=(6, 16, 12, 255))

    im.paste(sky_im, (0, 0), disc_mask)

    # Brushed double golden ring bezel
    d = ImageDraw.Draw(im)
    d.ellipse([cx - R - 4, cy - R - 4, cx + R + 4, cy + R + 4], outline=(24, 20, 14, 255), width=18)
    d.ellipse([cx - R, cy - R, cx + R, cy + R], outline=(238, 192, 92, 255), width=10)
    d.ellipse([cx - R + 11, cy - R + 11, cx + R - 11, cy + R - 11], outline=(112, 84, 34, 255), width=3)

    # Studio wordmark on right side of crest
    f_top = font("serif_bold", 42)
    f_big = font("spartan", 88)
    f_sub = font("condensed", 34)
    gold_grad = [
        (0.0, hexc("#fff7cc")),
        (0.42, hexc("#f6cb64")),
        (0.75, hexc("#c88a2c")),
        (1.0, hexc("#f2c868")),
    ]
    w1 = _render_arcade_word("FROM THE", f_top, [(0.0, hexc("#e8f2e8")), (1.0, hexc("#9ec8a6"))],
                             red_r=2, black_r=5, shadow_xy=(4, 5))
    w2 = _render_arcade_word("WOODS", f_big, gold_grad, red_r=4, black_r=8, shadow_xy=(6, 7))
    w3 = _render_arcade_word("GAMES  STUDIO", f_sub, [(0.0, hexc("#e8f6ec")), (1.0, hexc("#7eb68c"))],
                             red_r=1, black_r=4, shadow_xy=(3, 4))
    im = paste_rgba(im, w1, (510, 134))
    im = paste_rgba(im, w2, (504, 186))
    # Subtle gold divider rule
    d = ImageDraw.Draw(im)
    d.rectangle([514, 294, 932, 300], fill=(238, 192, 92, 255), outline=(14, 18, 16, 255), width=1)
    im = paste_rgba(im, w3, (518, 314))
    return im


def _gen_from_the_woods_16bit():
    """480x240 RGBA authentic 16-bit pixel-art studio boot logo (drawn at 240x120, 2x nearest)."""
    W, H = 240, 120
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float64)
    # Rounded wooden/gold pixel banner crest
    mask_im = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask_im).rounded_rectangle([14, 8, W - 14, H - 8], radius=14, fill=255)
    mask = np.asarray(mask_im) > 128

    sky_t = np.clip((yy - 8.0) / 104.0, 0, 1)
    sky = banded_gradient(sky_t, [
        (0.00, hexc("#0a0e28")),
        (0.28, hexc("#182c58")),
        (0.55, hexc("#2a5448")),
        (0.76, hexc("#b86e34")),
        (0.92, hexc("#ffd064")),
        (1.00, hexc("#142818")),
    ], bands=10, h=H, w=W, n=4)
    # Chunky 16-bit pixel moon
    md = np.sqrt((xx - 120.0) ** 2 + (yy - 38.0) ** 2)
    sky[md <= 19.0] = hexc("#fff29c")
    sky[(md > 19.0) & (md <= 23.0)] = hexc("#ffd464")
    im = Image.fromarray(np.clip(sky, 0, 255).astype(np.uint8), "RGB")
    d = ImageDraw.Draw(im)

    # Pixel stars & fireflies
    r = rng(5202)
    for _ in range(18):
        sx, sy = int(r.integers(22, W - 22)), int(r.integers(14, 48))
        if (sx - 120) ** 2 + (sy - 38) ** 2 > 26 ** 2:
            d.point((sx, sy), fill=(255, 252, 224))

    # Crisp chunky 16-bit pine trees (left & right framing)
    for tx, th, col in [(36, 52, (16, 48, 34)), (60, 44, (22, 62, 40)), (180, 46, (22, 62, 40)), (206, 56, (16, 48, 34))]:
        for k in range(3):
            ty = 96 - th + k * int(th * 0.24)
            hw = 7 + k * 5
            d.polygon([(tx, ty), (tx + hw, ty + 16), (tx - hw, ty + 16)], fill=col)
    for tx, th in [(26, 62), (48, 36), (192, 38), (214, 62)]:
        for k in range(4):
            ty = 104 - th + k * int(th * 0.22)
            hw = 6 + k * 5
            d.polygon([(tx, ty), (tx + hw, ty + 15), (tx - hw, ty + 15)], fill=(8, 22, 16))
    # Forest floor band
    d.rectangle([14, 92, W - 14, H - 8], fill=(8, 20, 14))
    # Golden firefly dots
    for fx, fy in [(66, 82), (82, 74), (156, 78), (174, 86), (122, 86)]:
        d.rectangle([fx, fy, fx + 1, fy + 1], fill=(255, 232, 92))

    rgba = np.zeros((H, W, 4), dtype=np.uint8)
    rgba[..., :3] = np.asarray(im)
    rgba[..., 3] = np.where(mask, 255, 0)
    out = Image.fromarray(rgba, "RGBA")
    od = ImageDraw.Draw(out)
    # Chunky 16-bit metallic gold frame + corner bolts
    od.rounded_rectangle([14, 8, W - 14, H - 8], radius=14, outline=(12, 14, 20, 255), width=5)
    od.rounded_rectangle([16, 10, W - 16, H - 10], radius=12, outline=(250, 206, 68, 255), width=3)

    # Pixel-font words centered inside crest
    f_px = font("pixel", 11)
    f_sm = font("pixel", 8)
    w_top = _render_arcade_word("FROM THE", f_sm, [(0.0, hexc("#e6ffea")), (1.0, hexc("#68d884"))],
                                red_r=1, black_r=2, shadow_xy=(2, 2))
    w_mid = _render_arcade_word("WOODS", font("pixel", 22), [
        (0.0, hexc("#ffffff")), (0.5, hexc("#ffe458")), (1.0, hexc("#ff8814"))
    ], red_r=2, black_r=3, shadow_xy=(3, 3))
    w_bot = _render_arcade_word("PRESENTS", f_px, [(0.0, hexc("#fff2cc")), (1.0, hexc("#ffbe3c"))],
                                red_r=1, black_r=2, shadow_xy=(2, 2))
    out = paste_rgba(out, w_top, ((W - w_top.width) // 2, 30))
    out = paste_rgba(out, w_mid, ((W - w_mid.width) // 2, 46))
    out = paste_rgba(out, w_bot, ((W - w_bot.width) // 2, 82))
    return upscale(out, 2)


def _gen_pedal_gas(pressed=False):
    """128x200 RGBA realistic narrow metallic accelerator racing pedal."""
    W, H = 128, 200
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    dy = 6 if pressed else 0
    # Metal pedal mounting arm behind top
    d.polygon([(48, 0 + dy), (80, 0 + dy), (76, 48 + dy), (52, 48 + dy)],
              fill=(54, 58, 68, 255), outline=(14, 16, 22, 255), width=3)
    # 3D side thickness / shadow
    d.polygon([(22, 28 + dy), (106, 28 + dy), (114, 188 + dy), (18, 188 + dy)],
              fill=(18, 22, 28, 210))
    # Outer metallic bezel
    rim = (48, 255, 110, 255) if pressed else (175, 186, 204, 255)
    body = [(24, 22 + dy), (100, 22 + dy), (108, 178 + dy), (20, 178 + dy)]
    # Brushed steel gradient fill clipped to pedal polygon
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon(body, fill=255)
    yy, xx = np.mgrid[0:H, 0:W]
    diag = np.clip((xx * 0.45 + yy * 0.55) / (W * 0.45 + H * 0.55), 0, 1)
    if pressed:
        grad = gradient_stops(diag, [
            (0.0, hexc("#e0ffe8")), (0.35, hexc("#88d8a2")),
            (0.7, hexc("#369a58")), (1.0, hexc("#1b5430")),
        ])
    else:
        grad = gradient_stops(diag, [
            (0.0, hexc("#f4f8ff")), (0.32, hexc("#bcc6d6")),
            (0.65, hexc("#7a8496")), (1.0, hexc("#4a5262")),
        ])
    # Brushed horizontal grain
    r = rng(3101)
    grain = r.normal(0, 5.5, (H, 1))
    grad = np.clip(grad + grain[..., None], 0, 255)
    plate = Image.fromarray(grad.astype(np.uint8), "RGB").convert("RGBA")
    im.paste(plate, (0, 0), mask)
    d = ImageDraw.Draw(im)
    d.polygon(body, outline=rim, width=4)
    # Recessed black-rubber border groove
    inner = [(32, 32 + dy), (92, 32 + dy), (99, 168 + dy), (29, 168 + dy)]
    d.polygon(inner, outline=(36, 42, 54, 255), width=2)
    # 5 rows of drilled racing grip holes with bevel shadows
    for row in range(5):
        hy = 46 + row * 24 + dy
        for col_x in (44, 64, 84):
            cx = col_x + (1 if row > 2 and col_x == 84 else 0)
            d.ellipse([cx - 8, hy - 7, cx + 8, hy + 7], fill=(16, 18, 24, 255))
            d.ellipse([cx - 6, hy - 5, cx + 6, hy + 5], fill=(32, 36, 46, 255))
            d.arc([cx - 8, hy - 7, cx + 8, hy + 7], start=10, end=155, fill=(230, 238, 250, 180), width=2)
    # Corner rivets
    for rx, ry in [(34, 34 + dy), (90, 34 + dy), (32, 165 + dy), (96, 165 + dy)]:
        d.ellipse([rx - 3, ry - 3, rx + 3, ry + 3], fill=(40, 44, 52, 255))
        d.point((rx - 1, ry - 1), fill=(255, 255, 255, 255))
    # Bold etched GAS badge at bottom
    f = font("black_italic", 24)
    tw, th, _, _ = text_size(d, "GAS", f)
    d.text(((W - tw) // 2 + 1, 152 + dy - th // 2 + 1), "GAS", font=f, fill=(10, 14, 18, 255))
    d.text(((W - tw) // 2, 152 + dy - th // 2), "GAS", font=f,
           fill=(180, 255, 196, 255) if pressed else (68, 255, 118, 255))
    # Outer crisp dark outline
    d.polygon([(23, 21 + dy), (101, 21 + dy), (109, 179 + dy), (19, 179 + dy)],
              outline=(12, 14, 20, 255), width=2)
    return im


def _gen_pedal_brake(pressed=False):
    """160x150 RGBA realistic wider trapezoid metallic brake pedal with ribbed rubber pad."""
    W, H = 160, 150
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    dy = 6 if pressed else 0
    # Heavy mounting steel arm
    d.rectangle([62, 0 + dy, 98, 36 + dy], fill=(54, 58, 68, 255), outline=(14, 16, 22, 255), width=3)
    # 3D bottom drop shadow
    d.polygon([(14, 28 + dy), (146, 28 + dy), (138, 142 + dy), (22, 142 + dy)], fill=(18, 14, 18, 210))
    # Main wide aluminum frame
    outer = [(16, 22 + dy), (144, 22 + dy), (136, 132 + dy), (24, 132 + dy)]
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon(outer, fill=255)
    yy, xx = np.mgrid[0:H, 0:W]
    diag = np.clip((xx * 0.4 + yy * 0.6) / (W * 0.4 + H * 0.6), 0, 1)
    if pressed:
        grad = gradient_stops(diag, [
            (0.0, hexc("#ffd8d8")), (0.35, hexc("#e06868")),
            (0.75, hexc("#9e1c1c")), (1.0, hexc("#540c0c")),
        ])
    else:
        grad = gradient_stops(diag, [
            (0.0, hexc("#f4f6fc")), (0.35, hexc("#b4becf")),
            (0.7, hexc("#6f7889")), (1.0, hexc("#3e4554")),
        ])
    plate = Image.fromarray(np.clip(grad, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    im.paste(plate, (0, 0), mask)
    d = ImageDraw.Draw(im)
    rim = (255, 76, 62, 255) if pressed else (188, 198, 214, 255)
    d.polygon(outer, outline=rim, width=4)
    # Dark ribbed rubber brake grip pad
    pad = [(28, 34 + dy), (132, 34 + dy), (126, 118 + dy), (34, 118 + dy)]
    d.polygon(pad, fill=(26, 28, 34, 255), outline=(12, 12, 16, 255), width=2)
    for ry in range(42 + dy, 98 + dy, 12):
        d.rectangle([36, ry, 124, ry + 5], fill=(58, 62, 72, 255))
        d.line([(36, ry), (124, ry)], fill=(96, 102, 116, 255), width=1)
        d.line([(36, ry + 6), (124, ry + 6)], fill=(12, 14, 18, 255), width=1)
    # Corner hex bolts
    for rx, ry in [(28, 34 + dy), (132, 34 + dy), (34, 118 + dy), (126, 118 + dy)]:
        d.ellipse([rx - 4, ry - 4, rx + 4, ry + 4], fill=(168, 178, 194, 255), outline=(18, 20, 26, 255), width=1)
    # Bold etched BRAKE badge
    f = font("black_italic", 22)
    tw, th, _, _ = text_size(d, "BRAKE", f)
    d.text(((W - tw) // 2 + 1, 108 + dy - th // 2 + 1), "BRAKE", font=f, fill=(10, 10, 14, 255))
    d.text(((W - tw) // 2, 108 + dy - th // 2), "BRAKE", font=f,
           fill=(255, 224, 180, 255) if pressed else (255, 82, 68, 255))
    d.polygon([(15, 21 + dy), (145, 21 + dy), (137, 133 + dy), (23, 133 + dy)],
              outline=(12, 14, 20, 255), width=2)
    return im


def _gen_wheel_icon():
    """128x128 RGBA crisp 16-bit 3-spoke racing steering wheel."""
    W = H = 128
    cx = cy = 64
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Outer dark rubber rim
    d.ellipse([10, 10, 118, 118], outline=(14, 16, 22, 255), width=20)
    d.ellipse([14, 14, 114, 114], outline=(52, 58, 70, 255), width=14)
    # Specular top rim highlight
    d.arc([15, 15, 113, 113], start=205, end=335, fill=(120, 132, 152, 220), width=4)
    # Red 12-o'clock centering stripe
    d.arc([13, 13, 115, 115], start=260, end=280, fill=(242, 42, 36, 255), width=16)
    # 3 brushed aluminum spokes
    d.polygon([(52, 64), (76, 64), (72, 110), (56, 110)], fill=(178, 188, 206, 255), outline=(22, 26, 34, 255), width=3)
    d.polygon([(18, 56), (56, 56), (56, 74), (20, 74)], fill=(178, 188, 206, 255), outline=(22, 26, 34, 255), width=3)
    d.polygon([(72, 56), (110, 56), (108, 74), (72, 74)], fill=(178, 188, 206, 255), outline=(22, 26, 34, 255), width=3)
    # Center horn hub
    d.ellipse([44, 44, 84, 84], fill=(28, 32, 42, 255), outline=(218, 226, 240, 255), width=4)
    d.ellipse([52, 52, 76, 76], fill=(228, 42, 34, 255), outline=(255, 222, 52, 255), width=3)
    return im


def run():
    save(_gen_portraits(), "portraits.png", "RGBA")
    save(_gen_portrait_player(), "portrait_player.png", "RGBA")
    save(_gen_title_logo(), "title_logo.png", "RGBA")
    save(_gen_title_bg(), "title_bg.png", "RGB")
    save(_gen_menu_bg(), "menu_bg.png", "RGB")
    save(_gen_pedal_gas(False), "pedal_gas.png", "RGBA")
    save(_gen_pedal_gas(True), "pedal_gas_pressed.png", "RGBA")
    save(_gen_pedal_brake(False), "pedal_brake.png", "RGBA")
    save(_gen_pedal_brake(True), "pedal_brake_pressed.png", "RGBA")
    save(_gen_wheel_icon(), "wheel_icon.png", "RGBA")
    save(_gen_from_the_woods_normal(), "from_the_woods_logo.png", "RGBA")
    save(_gen_from_the_woods_16bit(), "from_the_woods_16bit.png", "RGBA")

    # App icon lives at project root (/home/antigravity/thunderdrive-500/icon.png)
    icon_img = _gen_icon().convert("RGBA")
    icon_path = os.path.join(ROOT, "icon.png")
    icon_img.save(icon_path, optimize=True)
    print("wrote ../icon.png", icon_img.size, icon_img.mode)
