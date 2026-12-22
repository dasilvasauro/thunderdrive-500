"""UI, portraits, title screen, logo, menu background, and app icon for THUNDERDRIVE 500."""
import os
import math
import numpy as np
from PIL import Image, ImageDraw
from common import (
    ROOT, rng, save, hexc, lerp, gradient_stops, banded_gradient,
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

    # "THUNDERDRIVE" big on top - 16-bit chrome/gold horizon reflection gradient
    chrome_gold = [
        (0.00, hexc("#ffffff")),
        (0.24, hexc("#a8e4ff")),
        (0.46, hexc("#2868c8")),
        (0.50, hexc("#142458")),
        (0.55, hexc("#fff08a")),
        (0.76, hexc("#ff9818")),
        (0.92, hexc("#e83810")),
        (1.00, hexc("#ffe478")),
    ]
    f_main = font("black_italic", 118)
    w_main = _render_arcade_word("THUNDERDRIVE", f_main, chrome_gold, red_r=5, black_r=10, shadow_xy=(8, 9))
    if w_main.width > 980:
        nh = int(round(w_main.height * (980 / w_main.width)))
        w_main = w_main.resize((980, nh), Image.LANCZOS)
    im = paste_rgba(im, w_main, ((W - w_main.width) // 2, 16))

    # "500" below / right - fiery gold-orange chrome
    fire_gold = [
        (0.00, hexc("#ffffff")),
        (0.30, hexc("#fff264")),
        (0.58, hexc("#ffa814")),
        (0.84, hexc("#e83010")),
        (1.00, hexc("#ffd848")),
    ]
    f_num = font("black_italic", 142)
    w_num = _render_arcade_word("500", f_num, fire_gold, red_r=6, black_r=11, shadow_xy=(9, 10))
    im = paste_rgba(im, w_num, (W - w_num.width - 76, 136))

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
    """512x512 RGBA bold arcade app icon at project root."""
    W = H = 512
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # Rounded square arcade badge with deep racing-blue-to-crimson gradient
    yy, xx = np.mgrid[0:H, 0:W]
    grad = gradient_stops(np.broadcast_to(np.linspace(0, 1, H)[:, None], (H, W)), [
        (0.0, hexc("#143498")),
        (0.55, hexc("#201864")),
        (1.0, hexc("#981422")),
    ])
    bg_im = Image.fromarray(np.clip(grad, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    # Rounded mask
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).rounded_rectangle([14, 14, W - 15, H - 15], radius=92, fill=255)
    im.paste(bg_im, (0, 0), mask)

    # Checkered racing flag diagonal band across upper half
    chk = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    cd = ImageDraw.Draw(chk)
    sq = 32
    for cy in range(0, 256, sq):
        for cx in range(0, W, sq):
            if ((cx // sq) + (cy // sq)) % 2 == 0:
                cd.rectangle([cx, cy, cx + sq - 1, cy + sq - 1], fill=(246, 248, 252, 225))
            else:
                cd.rectangle([cx, cy, cx + sq - 1, cy + sq - 1], fill=(20, 22, 30, 225))
    # Clip checkered flag to top curved wave
    flag_mask = Image.new("L", (W, H), 0)
    fd = ImageDraw.Draw(flag_mask)
    fd.polygon([(0, 0), (W, 0), (W, 178), (280, 148), (0, 210)], fill=255)
    # Intersect with rounded icon mask
    comb = Image.fromarray(np.minimum(np.asarray(mask), np.asarray(flag_mask)))
    im.paste(chk, (0, 0), comb)

    # Giant yellow lightning bolt behind car
    d = ImageDraw.Draw(im)
    bolt = [(306, 44), (178, 246), (266, 246), (174, 466), (376, 206), (284, 206)]
    d.polygon(bolt, fill=(255, 224, 32, 255), outline=(14, 16, 24, 255), width=12)

    # Stylized bold red/yellow stock racing car silhouette (front-3/4 arcade look)
    # Shadow
    d.ellipse([66, 294, 446, 366], fill=(10, 12, 20, 200))
    # Tires
    d.rounded_rectangle([84, 276, 152, 342], radius=14, fill=(22, 24, 30, 255), outline=(10, 12, 16, 255), width=6)
    d.rounded_rectangle([360, 276, 428, 342], radius=14, fill=(22, 24, 30, 255), outline=(10, 12, 16, 255), width=6)
    # Main wide body
    d.polygon([
        (68, 296), (92, 214), (420, 214), (444, 296), (424, 322), (88, 322),
    ], fill=(230, 26, 30, 255), outline=(14, 16, 22, 255), width=10)
    # Yellow racing hood/nose stripe
    d.polygon([(192, 214), (320, 214), (344, 318), (168, 318)], fill=(255, 214, 24, 255))
    # Cabin / roof
    d.polygon([(126, 218), (164, 154), (348, 154), (386, 218)],
              fill=(230, 26, 30, 255), outline=(14, 16, 22, 255), width=9)
    # Windshield
    d.polygon([(148, 212), (176, 166), (336, 166), (364, 212)], fill=(38, 66, 128, 255), outline=(14, 16, 22, 255), width=5)
    d.polygon([(176, 208), (196, 170), (226, 170), (206, 208)], fill=(140, 232, 255, 220))
    # Headlights
    d.polygon([(92, 244), (156, 252), (148, 278), (84, 272)], fill=(255, 248, 180, 255), outline=(14, 16, 22, 255), width=5)
    d.polygon([(420, 244), (356, 252), (364, 278), (428, 272)], fill=(255, 248, 180, 255), outline=(14, 16, 22, 255), width=5)
    # Grill
    d.rounded_rectangle([188, 268, 324, 302], radius=8, fill=(22, 24, 30, 255), outline=(255, 255, 255, 255), width=4)

    # Bold "500" badge at bottom
    f_500 = font("black_italic", 128)
    w_500 = _render_arcade_word("500", f_500, [
        (0.0, hexc("#ffffff")),
        (0.4, hexc("#ffe858")),
        (0.75, hexc("#ff9414")),
        (1.0, hexc("#e82c10")),
    ], red_r=5, black_r=9, shadow_xy=(6, 7))
    im = paste_rgba(im, w_500, ((W - w_500.width) // 2, 324))

    # Crisp gold/dark outer frame ring
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([14, 14, W - 15, H - 15], radius=92, outline=(255, 214, 36, 255), width=12)
    d.rounded_rectangle([10, 10, W - 11, H - 11], radius=95, outline=(14, 16, 24, 255), width=6)
    return im


def run():
    save(_gen_portraits(), "portraits.png", "RGBA")
    save(_gen_portrait_player(), "portrait_player.png", "RGBA")
    save(_gen_title_logo(), "title_logo.png", "RGBA")
    save(_gen_title_bg(), "title_bg.png", "RGB")
    save(_gen_menu_bg(), "menu_bg.png", "RGB")

    # App icon lives at project root (/home/antigravity/thunderdrive-500/icon.png)
    icon_img = _gen_icon().convert("RGBA")
    icon_path = os.path.join(ROOT, "icon.png")
    icon_img.save(icon_path, optimize=True)
    print("wrote ../icon.png", icon_img.size, icon_img.mode)
