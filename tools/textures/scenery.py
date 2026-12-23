"""Scenery, track surface, prop, and particle textures for THUNDERDRIVE 500."""
import math
import numpy as np
from PIL import Image, ImageDraw
from common import (
    rng, save, pnoise, fbm, hexc, lerp, gradient_stops, smoothstep,
    composite, banded_gradient, quantize, normals_from_height, lambert,
    blur, upscale, font, text_size, text_mask, dilate_mask, wrap_draw,
)


# ---------------------------------------------------------------- crowd
def _gen_crowd(night=False, seed=101):
    """128x64 pixel-art grandstand crowd (4 rows), upscaled 4x -> 512x256 RGB."""
    W, H = 128, 64
    r = rng(seed)
    img = Image.new("RGB", (W, H), (24, 30, 48) if night else (76, 82, 92))
    px = img.load()

    skins = [
        (246, 208, 178), (232, 184, 146), (204, 148, 108),
        (158, 106, 72), (108, 68, 46), (242, 198, 170),
    ]
    hairs = [
        (28, 22, 20), (74, 46, 26), (146, 98, 48), (218, 182, 86),
        (178, 64, 34), (186, 190, 198), (44, 34, 48),
    ]
    shirts = [
        (228, 42, 42), (38, 108, 232), (244, 204, 36), (42, 188, 76),
        (242, 118, 32), (236, 238, 244), (168, 56, 212), (36, 204, 216),
        (238, 78, 148), (48, 54, 72), (188, 34, 62), (246, 246, 210),
    ]
    caps = [
        (228, 36, 36), (32, 88, 212), (244, 204, 32), (240, 242, 246),
        (28, 32, 40), (38, 178, 78), (238, 112, 24),
    ]

    def tint(c, shade=1.0):
        if night:
            return (
                int(np.clip(c[0] * 0.42 * shade + 8, 0, 255)),
                int(np.clip(c[1] * 0.48 * shade + 12, 0, 255)),
                int(np.clip(c[2] * 0.72 * shade + 24, 0, 255)),
            )
        return (
            int(np.clip(c[0] * shade, 0, 255)),
            int(np.clip(c[1] * shade, 0, 255)),
            int(np.clip(c[2] * shade, 0, 255)),
        )

    def put(x, y, col):
        px[x % W, y % H] = col

    # 4 grandstand rows, each 16px tall
    for row in range(4):
        y0 = row * 16
        # Concrete riser & bench behind spectators
        riser_col = (20, 26, 44) if night else (68, 74, 84)
        bench_col = (34, 44, 72) if night else (104, 112, 124)
        shadow_col = (12, 16, 28) if night else (42, 46, 54)
        for y in range(y0, y0 + 16):
            for x in range(W):
                if y == y0:
                    put(x, y, shadow_col)
                elif y < y0 + 3:
                    put(x, y, bench_col)
                elif y >= y0 + 14:
                    put(x, y, shadow_col)
                else:
                    put(x, y, riser_col)

        # Occasional small horizontal team banner on the bench rail
        if r.random() < 0.75:
            bx = int(r.integers(0, W))
            bw = int(r.integers(10, 20))
            bcol = tint(shirts[int(r.integers(len(shirts)))], 0.95)
            btrim = tint((248, 248, 248), 0.95)
            for dx in range(bw):
                put(bx + dx, y0 + 1, bcol)
                put(bx + dx, y0 + 2, btrim if dx % 3 == 1 else bcol)

        # Spectators across row (about 20-22 per row, evenly spaced + jitter)
        n_people = 21
        step = W / n_people
        for i in range(n_people):
            cx = int(round(i * step + r.uniform(-1.2, 1.2))) % W
            dy = int(r.integers(-1, 2))
            hy = y0 + 4 + dy  # head top
            skin = tint(skins[int(r.integers(len(skins)))])
            skin_sh = tint(skins[int(r.integers(len(skins)))], 0.78)
            hair = tint(hairs[int(r.integers(len(hairs)))])
            shirt_base = shirts[int(r.integers(len(shirts)))]
            shirt = tint(shirt_base, 1.0)
            shirt_sh = tint(shirt_base, 0.72)
            shirt_hi = tint(shirt_base, 1.18)

            # Shoulders & torso (5px wide, 6-7px tall)
            for ty in range(hy + 4, y0 + 15):
                half = 2 if ty < hy + 6 else 2
                for dx in range(-half, half + 1):
                    col = shirt
                    if dx == 2 or ty >= y0 + 13:
                        col = shirt_sh
                    elif dx == -2 and ty == hy + 4:
                        col = shirt_hi
                    put(cx + dx, ty, col)

            # Raised arm(s) cheering
            cheer = r.random()
            if cheer < 0.28:
                side = -1 if r.random() < 0.5 else 1
                ax = cx + side * 3
                for ay in range(hy - 1, hy + 5):
                    put(ax, ay, skin if ay <= hy else shirt)
                if cheer < 0.10:
                    # Small waving flag on stick
                    fcol = tint(shirts[int(r.integers(len(shirts)))], 1.1)
                    for fy in range(hy - 4, hy):
                        put(ax, fy, tint((220, 220, 220)))
                    for fx in range(1, 5):
                        for fy in range(hy - 4, hy - 1):
                            put(ax + side * fx, fy, fcol)
            elif cheer < 0.38:
                # Both arms up!
                for side in (-1, 1):
                    ax = cx + side * 3
                    for ay in range(hy, hy + 5):
                        put(ax, ay, skin if ay == hy else shirt)

            # Head (3x4)
            for ty in range(hy, hy + 4):
                for dx in range(-1, 2):
                    put(cx + dx, ty, skin if dx < 1 else skin_sh)

            # Eyes (subtle dark dots)
            put(cx - 1, hy + 2, tint((24, 24, 30)))
            put(cx + 1, hy + 2, tint((24, 24, 30)))

            # Hair or baseball cap
            if r.random() < 0.36:
                cap = tint(caps[int(r.integers(len(caps)))], 1.05)
                cap_sh = tint(caps[int(r.integers(len(caps)))], 0.72)
                for dx in range(-1, 2):
                    put(cx + dx, hy, cap)
                    put(cx + dx, hy - 1, cap)
                vis_dir = -1 if r.random() < 0.5 else 1
                put(cx + vis_dir * 2, hy, cap_sh)
            else:
                for dx in range(-1, 2):
                    put(cx + dx, hy, hair)
                put(cx - 1, hy + 1, hair)
                put(cx + 1, hy + 1, hair)

    # Glow sticks (night only)
    if night:
        neon = [(80, 255, 255), (120, 255, 100), (255, 90, 220), (255, 230, 80), (255, 110, 70)]
        for _ in range(38):
            gx = int(r.integers(0, W))
            gy = int(r.integers(0, H))
            nc = neon[int(r.integers(len(neon)))]
            # Soft 1px dim halo
            for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
                cur = px[(gx + dx) % W, (gy + dy) % H]
                px[(gx + dx) % W, (gy + dy) % H] = tuple(
                    int(np.clip(cur[c] * 0.65 + nc[c] * 0.35, 0, 255)) for c in range(3)
                )
            put(gx, gy, nc)
            put(gx, gy - 1, (245, 252, 255))

    # Camera flashes (bright star bursts)
    n_flashes = 18 if night else 7
    for _ in range(n_flashes):
        fx = int(r.integers(0, W))
        fy = int(r.integers(0, H))
        halo = (150, 210, 255) if night else (235, 245, 255)
        for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
            put(fx + dx, fy + dy, halo)
        if night:
            for dx, dy in [(-2, 0), (2, 0), (0, -2), (0, 2), (-1, -1), (1, 1), (-1, 1), (1, -1)]:
                cur = px[(fx + dx) % W, (fy + dy) % H]
                px[(fx + dx) % W, (fy + dy) % H] = tuple(
                    int(np.clip(cur[c] * 0.5 + halo[c] * 0.5, 0, 255)) for c in range(3)
                )
        put(fx, fy, (255, 255, 255))

    return upscale(img, 4)


# ---------------------------------------------------------------- terrain
def _gen_asphalt():
    H = W = 512
    base = np.full((H, W, 3), hexc("#5a5a5e"))
    # Multi-scale aggregate
    coarse = pnoise(H, W, 14.0, 201)
    med = pnoise(H, W, 3.0, 202)
    fine = pnoise(H, W, 0.9, 203)
    # Fine pebble speckles (wrap-tileable)
    r = rng(204)
    speck = r.standard_normal((H, W))
    light_peb = (speck > 1.75).astype(np.float64) * 18.0
    dark_peb = (speck < -1.75).astype(np.float64) * -16.0

    # Vertical tire-rubber streaks along V (axis 0)
    streaks_broad = pnoise(H, W, (48.0, 4.5), 205)
    streaks_fine = pnoise(H, W, (28.0, 1.6), 206)
    rubber = np.clip(-0.55 * streaks_broad - 0.35 * streaks_fine, 0, 2.5)

    # Subtle twin worn wheel tracks along U
    u = np.linspace(0, 1, W, endpoint=False)[None, :]
    track_groove = (
        np.exp(-((u - 0.28) / 0.085) ** 2) + np.exp(-((u - 0.72) / 0.085) ** 2)
    )
    val = (
        coarse * 4.5
        + med * 5.0
        + fine * 7.0
        + light_peb
        + dark_peb
        - rubber * 7.0
        - track_groove * 8.5
    )
    img = base + val[..., None]
    # Slight warm/cool mineral variation in aggregate
    img[..., 0] += fine * 1.2
    img[..., 2] += med * 1.4
    return img


def _gen_grass():
    H = W = 256
    n_broad = fbm(H, W, [18, 8, 3], 301)
    n_fine = pnoise(H, W, 0.9, 302)
    blades = pnoise(H, W, (2.2, 0.7), 303)
    # Subtle turf stripes
    u = np.linspace(0, 2 * np.pi, W, endpoint=False)[None, :]
    stripe = 0.5 + 0.5 * np.sin(u * 2.0)

    c_dark = hexc("#266a22")
    c_mid = hexc("#3e8f2c")
    c_bright = hexc("#66b836")
    img = lerp(c_dark, c_mid, np.clip(n_broad * 1.1, 0, 1))
    img = lerp(img, c_bright, np.clip((blades * 0.25 + n_fine * 0.22 + 0.35), 0, 1) * 0.55)
    img += (stripe[..., None] - 0.5) * np.array([6.0, 10.0, 4.0])
    # Tiny dry/yellowish grass flecks
    r = rng(304)
    fleck = (r.random((H, W)) > 0.975).astype(np.float64)
    img = composite(img, hexc("#9ec442"), fleck * 0.55)
    return img


def _gen_sand():
    H = W = 256
    y = np.linspace(0, 2 * np.pi, H, endpoint=False)[:, None]
    x = np.linspace(0, 2 * np.pi, W, endpoint=False)[None, :]
    warp = fbm(H, W, [16, 6], 401)
    ripple = 0.5 + 0.5 * np.sin(y * 6.0 + x * 1.0 + warp * 4.2)
    grain = pnoise(H, W, 0.75, 402)
    broad = fbm(H, W, [20, 8], 403)

    img = lerp(hexc("#c8a165"), hexc("#e5c78e"), np.clip(ripple * 0.55 + broad * 0.45, 0, 1))
    img += grain[..., None] * 9.0
    # Occasional darker/lighter sand grains
    r = rng(404)
    g = r.standard_normal((H, W))
    img += (g > 2.0)[..., None] * 18.0 - (g < -2.0)[..., None] * 18.0
    return img


def _gen_concrete():
    H = W = 256
    base = np.full((H, W, 3), hexc("#b6b8bc"))
    broad = fbm(H, W, [18, 7, 2.5], 501)
    fine = pnoise(H, W, 0.85, 502)
    img = base + (broad - 0.5)[..., None] * 18.0 + fine[..., None] * 6.5

    # 2x2 slab grid with subtle per-slab tint & expansion seams
    slab_tint = np.array([[4.0, -3.0], [-2.5, 3.5]])
    for sy in range(2):
        for sx in range(2):
            img[sy * 128:(sy + 1) * 128, sx * 128:(sx + 1) * 128] += slab_tint[sy, sx]

    # Seams at 0 and 128 (wrapping seamlessly)
    for pos in (0, 128):
        # Horizontal seam
        img[pos % H, :] -= 38
        img[(pos + 1) % H, :] -= 26
        img[(pos + 2) % H, :] += 14
        img[(pos - 1) % H, :] -= 10
        # Vertical seam
        img[:, pos % W] -= 38
        img[:, (pos + 1) % W] -= 26
        img[:, (pos + 2) % W] += 14
        img[:, (pos - 1) % W] -= 10

    return img


def _gen_rock():
    H = W = 512
    y = np.linspace(0, 1, H, endpoint=False)[:, None]
    warp = fbm(H, W, [36, 14, 5], 601)
    # Periodic warped strata
    phase = (y * 7.0 + warp * 0.85) % 1.0
    strata_hi = 0.5 + 0.5 * np.sin(phase * 2 * np.pi)
    strata_fine = 0.5 + 0.5 * np.sin((y * 23.0 + warp * 1.4) * 2 * np.pi)
    cracks = np.abs(pnoise(H, W, (3.0, 12.0), 602))
    crack_mask = smoothstep(0.0, 0.16, cracks)

    z = (
        strata_hi * 0.45
        + strata_fine * 0.22
        + fbm(H, W, [24, 8, 2.5], 603) * 0.33
    ) * (0.65 + 0.35 * crack_mask)
    n = normals_from_height(z, strength=6.5, wrap=True)
    lit = lambert(n, (-0.45, -0.75, 0.55))

    stops = [
        (0.00, hexc("#5a2518")),
        (0.28, hexc("#8e3b24")),
        (0.55, hexc("#b85832")),
        (0.80, hexc("#cf7c48")),
        (1.00, hexc("#9c492a")),
    ]
    albedo = gradient_stops(np.clip(strata_hi * 0.65 + strata_fine * 0.2 + warp * 0.15, 0, 1), stops)
    img = albedo * (0.48 + 0.72 * lit[..., None])
    img *= (0.72 + 0.28 * crack_mask[..., None])
    img += pnoise(H, W, 0.9, 604)[..., None] * 6.0
    return img


def _gen_dirt():
    H = W = 256
    broad = fbm(H, W, [16, 6, 2], 701)
    fine = pnoise(H, W, 0.85, 702)
    z = broad * 0.7 + fine * 0.12
    n = normals_from_height(z, strength=3.5, wrap=True)
    lit = lambert(n, (-0.4, -0.6, 0.7))

    albedo = lerp(hexc("#5e3e26"), hexc("#946640"), broad)
    img = albedo * (0.65 + 0.55 * lit[..., None]) + fine[..., None] * 7.0

    # Small pebbles
    r = rng(703)
    for _ in range(90):
        px = int(r.integers(0, W))
        py = int(r.integers(0, H))
        pr = int(r.integers(1, 3))
        pcol = hexc("#b09a82") if r.random() < 0.5 else hexc("#4a3220")
        for dy in range(-pr, pr + 1):
            for dx in range(-pr, pr + 1):
                if dx * dx + dy * dy <= pr * pr:
                    img[(py + dy) % H, (px + dx) % W] = lerp(
                        img[(py + dy) % H, (px + dx) % W], pcol, 0.65
                    )
    return img


# ---------------------------------------------------------------- track hardware
def _gen_curb(col_a, col_b, seed):
    W, H = 128, 32
    img = np.zeros((H, W, 3), dtype=np.float64)
    img[:, :64] = hexc(col_a)
    img[:, 64:] = hexc(col_b)

    # Bevel shading top/bottom + block seam at 0 and 64
    y = np.linspace(0, 1, H)[:, None]
    bevel = np.ones((H, W))
    bevel[:4, :] = np.linspace(1.18, 1.0, 4)[:, None]
    bevel[-5:, :] = np.linspace(1.0, 0.68, 5)[:, None]
    for sx in (0, 64):
        bevel[:, sx % W] *= 0.68
        bevel[:, (sx + 1) % W] *= 0.84
        bevel[:, (sx - 1) % W] *= 0.88
        bevel[:, (sx + 2) % W] *= 1.08

    grain = pnoise(H, W, 1.0, seed) * 6.0
    scuff = np.clip(pnoise(H, W, (2.5, 5.0), seed + 1) - 0.8, 0, 2.0) * 18.0
    img = img * bevel[..., None] + grain[..., None] - scuff[..., None]
    return img


def _gen_wall():
    W, H = 256, 64
    img = np.full((H, W, 3), hexc("#c8ccd2"))
    grain = pnoise(H, W, 1.1, 801) * 5.0 + fbm(H, W, [12, 4], 802) * 10.0 - 5.0
    img += grain[..., None]

    # Top highlight & bottom kick bevel
    img[:4, :] += np.linspace(26, 6, 4)[:, None, None]
    img[4:7, :] -= 10
    img[50:, :] -= np.linspace(6, 36, 14)[:, None, None]

    # Darker racing blue SAFER band across middle-upper section
    band_col = hexc("#1b4a8e")
    band_hi = hexc("#2b64b8")
    band_lo = hexc("#103064")
    img[14:34, :] = band_col + grain[14:34, :, None] * 0.4
    img[14:16, :] = band_hi
    img[32:34, :] = band_lo
    # Crisp white pinstripe borders
    img[12:14, :] = hexc("#e8ecf2")
    img[34:36, :] = hexc("#e8ecf2")

    # Vertical panel joints (every 64px, wraps at 0)
    for x in (0, 64, 128, 192):
        img[:, x % W] *= 0.62
        img[:, (x + 1) % W] *= 0.82
        img[:, (x + 2) % W] *= 1.08
        # Steel connector plate + bolts
        for bx in ((x - 5) % W, (x + 5) % W):
            for by in (20, 28, 44):
                img[by - 1:by + 2, bx - 1:bx + 2] = hexc("#5a6270")
                img[by, bx] = hexc("#d4dae4")

    # Subtle rubber tire scuffs near lower wall
    scuff = np.clip(pnoise(H, W, (2.0, 9.0), 803) - 0.9, 0, 2.0)
    y_mask = smoothstep(34, 52, np.arange(H))[:, None]
    img -= (scuff * y_mask * 30.0)[..., None]
    return img


def _gen_fence():
    W, H = 128, 128
    arr = np.zeros((H, W, 4), dtype=np.float64)
    yy, xx = np.mgrid[0:H, 0:W]

    # Chain-link diamond wire mesh (16px period -> exact tileability)
    period = 16.0
    d1 = np.abs(((xx + yy) % period) - period * 0.5)
    d2 = np.abs(((xx - yy) % period) - period * 0.5)
    wire = np.maximum(
        np.clip(1.35 - d1, 0, 1),
        np.clip(1.35 - d2, 0, 1),
    )
    # Metallic highlight on upper-left of wire
    hi = np.clip(1.0 - np.abs(((xx + yy + 0.7) % period) - period * 0.5), 0, 1)
    wire_rgb = lerp(hexc("#828a94"), hexc("#dde4ec"), hi * 0.65)

    # Apply wire below top pipe
    below = (yy >= 8).astype(np.float64)
    arr[..., :3] = wire_rgb
    arr[..., 3] = wire * below * 230.0

    # Horizontal galvanized steel top pipe (y = 0..9)
    pipe_y = np.arange(10)
    cyl = np.sin(np.linspace(0.15, np.pi - 0.15, 10))
    spec = np.exp(-((pipe_y - 2.6) / 1.5) ** 2)
    for y in range(10):
        col = hexc("#7a8490") * (0.55 + 0.6 * cyl[y]) + np.array([95, 100, 108]) * spec[y]
        arr[y, :, :3] = col
        arr[y, :, 3] = 255.0

    # Wire tie clips along pipe every 16px
    for x in range(8, W, 16):
        arr[2:11, x - 1:x + 2, :3] = hexc("#5a626c")
        arr[2:11, x, :3] = hexc("#c8d0da")
        arr[2:11, x - 1:x + 2, 3] = 255.0

    return arr


def _gen_checker():
    W = H = 64
    yy, xx = np.mgrid[0:H, 0:W]
    c = ((xx // 8) + (yy // 8)) % 2
    img = np.where(c[..., None] == 0, hexc("#f4f6fa"), hexc("#16181e"))
    return img


def _gen_garage():
    W = H = 256
    im = Image.new("RGB", (W, H), (192, 196, 202))
    d = ImageDraw.Draw(im)

    # Outer concrete surround with subtle vertical panel seams
    d.rectangle([0, 0, W - 1, 56], fill=(204, 208, 214))
    d.rectangle([0, 56, W - 1, 64], fill=(42, 76, 146))   # racing blue stripe
    d.rectangle([0, 64, W - 1, 68], fill=(214, 42, 42))   # red accent stripe

    # Blank white/light-grey number plate area on top-left (per readme)
    d.rectangle([16, 12, 92, 48], fill=(242, 244, 248), outline=(72, 78, 88), width=2)

    # Small utility light fixture centered above door
    d.rectangle([112, 18, 144, 34], fill=(58, 64, 74), outline=(30, 34, 40), width=2)
    d.rectangle([116, 22, 140, 30], fill=(255, 244, 184))

    # Door frame (dark steel)
    d.rectangle([20, 74, 236, 255], fill=(44, 48, 56))
    d.rectangle([28, 82, 228, 255], fill=(138, 144, 152))

    # Roll-up corrugated metal door ribs
    for y in range(84, 255, 10):
        d.rectangle([30, y, 226, y + 1], fill=(176, 182, 190))      # top highlight
        d.rectangle([30, y + 2, 226, y + 6], fill=(144, 150, 158))  # face
        d.rectangle([30, y + 7, 226, y + 8], fill=(96, 102, 112))   # rib shadow
        d.rectangle([30, y + 9, 226, y + 9], fill=(64, 68, 76))     # deep crease

    # Bottom rubber seal & door handle
    d.rectangle([28, 248, 228, 255], fill=(32, 34, 38))
    d.rectangle([112, 226, 144, 238], fill=(62, 66, 74), outline=(36, 38, 44), width=2)
    d.rectangle([118, 230, 138, 234], fill=(180, 186, 194))

    # Add subtle grain + warm light spill below lamp
    arr = np.asarray(im, dtype=np.float64)
    arr += pnoise(H, W, 1.0, 901)[..., None] * 4.0
    yy, xx = np.mgrid[0:H, 0:W]
    glow = np.exp(-(((xx - 128) / 36.0) ** 2 + ((yy - 36) / 28.0) ** 2))
    arr += glow[..., None] * np.array([32.0, 28.0, 14.0])
    return arr


# ---------------------------------------------------------------- buildings
def _gen_building(night=False, seed=1001):
    W = H = 256
    r = rng(seed)
    cols, rows = 8, 8
    cw, ch = W // cols, H // rows

    spandrel = hexc("#1c2230") if night else hexc("#6c7686")
    mullion = hexc("#121620") if night else hexc("#4a5260")
    img = np.full((H, W, 3), spandrel)

    # Diagonal sky/cloud reflection field for day
    yy, xx = np.mgrid[0:H, 0:W]
    refl = fbm(H, W, [22, 8], seed + 10)
    diag = 0.5 + 0.5 * np.sin((xx * 0.045 + yy * 0.035) + refl * 2.5)

    for gy in range(rows):
        y0 = gy * ch
        # Horizontal spandrel bevel
        img[y0:y0 + 3, :] = mullion
        img[y0 + 3:y0 + 5, :] = spandrel + (6 if night else 18)
        for gx in range(cols):
            x0 = gx * cw
            # Window pane interior
            wx0, wx1 = x0 + 3, x0 + cw - 3
            wy0, wy1 = y0 + 6, y0 + ch - 3
            img[y0:y0 + ch, x0:x0 + 2] = mullion

            if not night:
                base_g = lerp(hexc("#4a7ab0"), hexc("#8ec2eb"), diag[wy0:wy1, wx0:wx1])
                # Vertical gradient inside each pane
                vg = np.linspace(1.12, 0.84, wy1 - wy0)[:, None, None]
                pane = base_g * vg
                # Subtle interior blinds on some windows
                if r.random() < 0.25:
                    bh = int(r.integers(4, 10))
                    pane[:bh, :] = lerp(pane[:bh, :], hexc("#dce8f4"), 0.45)
                img[wy0:wy1, wx0:wx1] = pane
            else:
                lit_roll = r.random()
                if lit_roll < 0.34:
                    # Lit office window
                    lit_cols = [hexc("#ffe28a"), hexc("#fff2c6"), hexc("#ffd066"), hexc("#d8ecff")]
                    lc = lit_cols[int(r.integers(len(lit_cols)))]
                    pane = np.full((wy1 - wy0, wx1 - wx0, 3), lc)
                    # Ceiling bright, lower slightly dimmer
                    vg = np.linspace(1.06, 0.78, wy1 - wy0)[:, None, None]
                    pane *= vg
                    # Occasional silhouette / blinds
                    if r.random() < 0.45:
                        pane[-5:, 4:10] *= 0.45
                    if r.random() < 0.3:
                        pane[:4, :] *= 0.65
                    img[wy0:wy1, wx0:wx1] = pane
                else:
                    # Dark night glass with faint blue reflection
                    pane = lerp(hexc("#182438"), hexc("#2a3e5e"), diag[wy0:wy1, wx0:wx1] * 0.6)
                    img[wy0:wy1, wx0:wx1] = pane

    img += pnoise(H, W, 0.9, seed + 20)[..., None] * 3.0
    return img


# ---------------------------------------------------------------- trees
def _gen_tree_pine():
    # Draw at 64x128 for crisp 16-bit shading, upscale 2x -> 128x256 RGBA
    W, H = 64, 128
    r = rng(1101)
    arr = np.zeros((H, W, 4), dtype=np.float64)
    yy, xx = np.mgrid[0:H, 0:W]

    # Trunk
    trunk = (np.abs(xx - 32) <= 4) & (yy >= 98) & (yy <= 125)
    t_sh = np.clip((36 - xx) / 8.0, 0, 1)
    arr[trunk, :3] = lerp(hexc("#3e2414"), hexc("#7a4a2a"), t_sh[trunk])
    arr[trunk, 3] = 255.0

    # Layered pine bough tiers (bottom to top)
    tiers = [
        (106, 26, 22), (90, 24, 21), (75, 21, 20), (60, 18, 19),
        (46, 15, 18), (33, 12, 16), (21, 9, 14), (11, 5, 11),
    ]
    noise = fbm(H, W, [6, 2.5], 1102)
    for y_base, half_w, th in tiers:
        y_top = y_base - th
        ty = (yy - y_top) / max(th, 1)
        # Jittered drooping branches
        scallop = np.sin(xx * 0.95 + y_base) * 2.2 + (noise - 0.5) * 4.5
        width_at_y = half_w * np.clip(ty, 0, 1.05) + scallop * np.clip(ty, 0, 1)
        mask = (yy >= y_top) & (yy <= y_base + scallop * 0.5) & (np.abs(xx - 32) <= np.maximum(width_at_y, 1.0))

        # 16-bit quantized shading (light from upper-left)
        shade = (
            0.55
            - (xx - 32) / max(half_w * 2.0, 1) * 0.45
            + (1.0 - np.clip(ty, 0, 1)) * 0.35
            + (noise - 0.5) * 0.25
        )
        shade = np.floor(np.clip(shade, 0, 1) * 4.5) / 4.5
        col = gradient_stops(shade, [
            (0.0, hexc("#102c1c")),
            (0.35, hexc("#1c522c")),
            (0.70, hexc("#2f7e38")),
            (1.0, hexc("#62b046")),
        ])
        arr[mask, :3] = col[mask]
        arr[mask, 3] = 255.0

    # Subtle 1px dark outline around silhouette
    alpha_dil = dilate_mask(arr[..., 3] > 128, 1)
    edge = (alpha_dil > 0.5) & (arr[..., 3] <= 128)
    arr[edge, :3] = hexc("#0c1c14")
    arr[edge, 3] = 255.0

    img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")
    return upscale(img, 2)


def _gen_tree_round():
    # Draw at 64x64, upscale 2x -> 128x128 RGBA
    W = H = 64
    r = rng(1201)
    arr = np.zeros((H, W, 4), dtype=np.float64)
    yy, xx = np.mgrid[0:H, 0:W]

    # Trunk with flared roots and two upper branches
    trunk_w = 3.5 + np.clip((yy - 48) * 0.25, 0, 3.5)
    trunk = (np.abs(xx - 32) <= trunk_w) & (yy >= 34) & (yy <= 62)
    t_sh = np.clip((36 - xx) / 8.0, 0, 1)
    arr[trunk, :3] = lerp(hexc("#3e2414"), hexc("#7c4e2c"), t_sh[trunk])
    arr[trunk, 3] = 255.0

    # Leafy canopy clusters
    blobs = [
        (32, 26, 18), (20, 30, 13), (44, 30, 13),
        (24, 18, 13), (40, 18, 12), (32, 13, 11),
        (17, 23, 10), (47, 23, 10), (32, 34, 12),
    ]
    noise = fbm(H, W, [5, 2], 1202)
    canopy = np.zeros((H, W), dtype=bool)
    depth = np.zeros((H, W))
    for bx, by, br in blobs:
        d = np.sqrt((xx - bx) ** 2 + (yy - by) ** 2)
        m = d <= br + (noise - 0.5) * 4.5
        canopy |= m
        depth = np.maximum(depth, np.clip(1.0 - d / (br + 2.0), 0, 1))

    shade = (
        0.45
        - (xx - 28) / 42.0 * 0.45
        - (yy - 24) / 38.0 * 0.35
        + depth * 0.35
        + (noise - 0.5) * 0.28
    )
    shade = np.floor(np.clip(shade, 0, 1) * 5.0) / 5.0
    col = gradient_stops(shade, [
        (0.0, hexc("#143818")),
        (0.35, hexc("#266824")),
        (0.70, hexc("#46a22e")),
        (1.0, hexc("#86d444")),
    ])
    arr[canopy, :3] = col[canopy]
    arr[canopy, 3] = 255.0

    alpha_dil = dilate_mask(arr[..., 3] > 128, 1)
    edge = (alpha_dil > 0.5) & (arr[..., 3] <= 128)
    arr[edge, :3] = hexc("#0f2412")
    arr[edge, 3] = 255.0

    img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")
    return upscale(img, 2)


def _gen_palm():
    # Draw at 64x128, upscale 2x -> 128x256 RGBA
    W, H = 64, 128
    arr = np.zeros((H, W, 4), dtype=np.float64)
    yy, xx = np.mgrid[0:H, 0:W]

    # Slightly curved segmented trunk from y=125 up to crown (34, 34)
    t = np.clip((125 - yy) / 92.0, 0, 1)
    cx = 30.0 + 6.0 * np.sin(t * np.pi * 0.85)
    tw = 4.2 - 1.6 * t
    trunk = (yy >= 32) & (yy <= 125) & (np.abs(xx - cx) <= tw)
    seg = ((yy % 5) == 0).astype(np.float64)
    t_sh = np.clip((cx + tw - xx) / (2 * tw + 1e-6), 0, 1)
    t_col = lerp(hexc("#4a2e1a"), hexc("#9c6d42"), np.floor(t_sh * 3.5) / 3.5)
    t_col *= (1.0 - 0.22 * seg[..., None])
    arr[trunk, :3] = t_col[trunk]
    arr[trunk, 3] = 255.0

    # Coconuts at crown
    crown_x, crown_y = 35, 34
    for ox, oy in [(-2, 2), (2, 2), (0, 4)]:
        cm = ((xx - (crown_x + ox)) ** 2 + (yy - (crown_y + oy)) ** 2) <= 6.5
        arr[cm, :3] = hexc("#5a3418")
        arr[cm, 3] = 255.0

    # Arching palm fronds radiating from crown
    fronds = [
        (-1.0, -0.55, 29, 0.018),
        (-0.95, -0.10, 31, 0.024),
        (-0.75, 0.35, 25, 0.022),
        (-0.40, -0.95, 24, 0.015),
        (0.35, -0.95, 23, 0.015),
        (0.95, -0.50, 28, 0.018),
        (1.0, -0.05, 27, 0.024),
        (0.75, 0.38, 23, 0.022),
    ]
    for dx, dy, length, droop in fronds:
        mag = math.hypot(dx, dy)
        ux, uy = dx / mag, dy / mag
        for s in np.linspace(0, length, 80):
            fx = crown_x + ux * s
            fy = crown_y + uy * s + droop * s * s
            # Spine
            ix, iy = int(round(fx)), int(round(fy))
            if 1 <= ix < W - 1 and 1 <= iy < H - 1:
                arr[iy, ix, :3] = hexc("#80c83c")
                arr[iy, ix, 3] = 255.0
                # Leaflets hanging down/out
                l_len = int(round(2.5 + 5.5 * math.sin((s / length) * math.pi)))
                for k in range(1, l_len + 1):
                    lx = int(round(fx + (0.25 if ux >= 0 else -0.25) * k))
                    ly = int(round(fy + k))
                    if 0 <= lx < W and 0 <= ly < H:
                        sh = 1.0 - (k / (l_len + 1)) * 0.55
                        col = hexc("#5eb432") if sh > 0.72 else (hexc("#368428") if sh > 0.48 else hexc("#1c541c"))
                        arr[ly, lx, :3] = col
                        arr[ly, lx, 3] = 255.0

    alpha_dil = dilate_mask(arr[..., 3] > 128, 1)
    edge = (alpha_dil > 0.5) & (arr[..., 3] <= 128)
    arr[edge, :3] = hexc("#102812")
    arr[edge, 3] = 255.0

    img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")
    return upscale(img, 2)


# ---------------------------------------------------------------- particles
def _gen_flare():
    N = 64
    y, x = np.mgrid[0:N, 0:N]
    r = np.sqrt(((x - 31.5) / 31.5) ** 2 + ((y - 31.5) / 31.5) ** 2)
    core = np.exp(-((r / 0.18) ** 2))
    halo = np.exp(-((r / 0.45) ** 2)) * 0.65
    outer = np.clip(1.0 - r, 0, 1) ** 2.2
    a = np.clip((core + halo) * smoothstep(1.0, 0.72, r) + outer * 0.15, 0, 1)
    arr = np.zeros((N, N, 4), dtype=np.float64)
    arr[..., :3] = 255.0
    arr[..., 3] = a * 255.0
    return arr


def _gen_flash_star():
    N = 64
    y, x = np.mgrid[0:N, 0:N]
    dx = (x - 31.5) / 31.5
    dy = (y - 31.5) / 31.5
    r = np.sqrt(dx * dx + dy * dy)
    core = np.exp(-((r / 0.15) ** 2))
    halo = np.exp(-((r / 0.36) ** 2)) * 0.42
    # Crisp horizontal and vertical camera glare spikes
    h_ray = np.exp(-((dy / 0.048) ** 2)) * np.exp(-((np.abs(dx) / 0.72) ** 1.4))
    v_ray = np.exp(-((dx / 0.048) ** 2)) * np.exp(-((np.abs(dy) / 0.72) ** 1.4))
    # Faint 45-degree secondary rays
    d1 = (dx + dy) * 0.7071
    d2 = (dx - dy) * 0.7071
    x1 = np.exp(-((d1 / 0.042) ** 2)) * np.exp(-((np.abs(d2) / 0.48) ** 1.5)) * 0.48
    x2 = np.exp(-((d2 / 0.042) ** 2)) * np.exp(-((np.abs(d1) / 0.48) ** 1.5)) * 0.48
    a = np.clip((core + halo + (h_ray + v_ray) * 0.88 + x1 + x2) * smoothstep(1.0, 0.84, r), 0, 1)
    arr = np.zeros((N, N, 4), dtype=np.float64)
    arr[..., 0] = 255.0
    arr[..., 1] = np.clip(248.0 + core * 7.0, 0, 255.0)
    arr[..., 2] = np.clip(232.0 + core * 23.0, 0, 255.0)
    arr[..., 3] = a * 255.0
    return arr


def _gen_rock_gray():
    H = W = 512
    warp = fbm(H, W, [28, 12, 4.5], 621)
    ridges = np.abs(fbm(H, W, [18, 8, 3], 622) - 0.5) * 2.0
    fine = fbm(H, W, [6, 2.5, 1.1], 623)
    cracks = np.abs(pnoise(H, W, (5.5, 11.0), 624))
    crack_mask = smoothstep(0.0, 0.14, cracks)
    z = (ridges * 0.46 + warp * 0.32 + fine * 0.22) * (0.55 + 0.45 * crack_mask)
    n = normals_from_height(z, strength=8.0, wrap=True)
    lit = lambert(n, (-0.42, -0.78, 0.52))
    stops = [
        (0.00, hexc("#383e48")),
        (0.28, hexc("#58606d")),
        (0.55, hexc("#7b8492")),
        (0.80, hexc("#9fa8b5")),
        (1.00, hexc("#68707d")),
    ]
    albedo = gradient_stops(np.clip(ridges * 0.52 + warp * 0.33 + fine * 0.15, 0, 1), stops)
    img = albedo * (0.44 + 0.78 * lit[..., None])
    img *= (0.64 + 0.36 * crack_mask[..., None])
    img += pnoise(H, W, 0.85, 625)[..., None] * 5.0
    return img


def _gen_lake_water():
    H = W = 256
    y, x = np.mgrid[0:H, 0:W]
    u = x / float(W)
    v = y / float(H)
    wave_a = 0.5 + 0.5 * np.sin((v * 10.0 + fbm(H, W, [18, 6], 641) * 1.4) * 2.0 * np.pi)
    wave_b = 0.5 + 0.5 * np.sin(((u * 6.0 - v * 14.0) + fbm(H, W, [12, 4], 642) * 1.1) * 2.0 * np.pi)
    broad = fbm(H, W, [16, 6, 2], 643)
    h = wave_a * 0.44 + wave_b * 0.32 + broad * 0.24
    stops = [
        (0.00, hexc("#0b4d8c")),
        (0.45, hexc("#147ec2")),
        (0.82, hexc("#2ca2dc")),
        (1.00, hexc("#52b8ec")),
    ]
    img = gradient_stops(np.clip(h, 0, 1), stops)
    # Crisp sparkling white/cyan arcade wave glints
    glint_mask = smoothstep(0.76, 0.94, wave_a * wave_b + 0.22 * pnoise(H, W, 1.8, 644))
    img = lerp(img, (215, 246, 255), glint_mask * 0.85)
    return img


def _gen_smoke():
    N = 64
    y, x = np.mgrid[0:N, 0:N]
    r = np.sqrt(((x - 31.5) / 30.0) ** 2 + ((y - 31.5) / 30.0) ** 2)
    n = fbm(N, N, [10, 4, 2], 1301)
    # Multi-lobe fluffy cloud shape
    density = np.clip(1.0 - r * (0.85 + 0.35 * (1.0 - n)), 0, 1)
    density = smoothstep(0.0, 0.85, density) * smoothstep(1.0, 0.72, r)
    shade = np.clip(0.75 + 0.25 * n - (y - 24) / 80.0, 0.45, 1.0)
    arr = np.zeros((N, N, 4), dtype=np.float64)
    arr[..., :3] = (shade * 225.0)[..., None]
    arr[..., 3] = density * 230.0
    return arr


def _gen_spark():
    N = 32
    y, x = np.mgrid[0:N, 0:N]
    dx = (x - 15.5) / 14.5
    dy = (y - 15.5) / 4.2
    core = np.exp(-(dx ** 2 * 1.4 + dy ** 2 * 2.4))
    halo = np.exp(-(dx ** 2 * 0.9 + ((y - 15.5) / 8.5) ** 2)) * 0.7
    edge = smoothstep(1.0, 0.7, np.abs(dx)) * smoothstep(1.0, 0.7, np.abs((y - 15.5) / 14.5))
    intensity = np.clip((core + halo * 0.65) * edge, 0, 1)

    arr = np.zeros((N, N, 4), dtype=np.float64)
    arr[..., :3] = gradient_stops(np.clip(core * 1.15, 0, 1), [
        (0.0, hexc("#ff8c1a")),
        (0.45, hexc("#ffe44d")),
        (0.85, hexc("#ffffff")),
        (1.0, hexc("#ffffff")),
    ])
    arr[..., 3] = intensity * 255.0
    return arr


# ---------------------------------------------------------------- carving
def _gen_carving():
    """512x512 RGB Mount Rushmore stone relief of original racing-helmet mascot."""
    W = H = 512
    yy, xx = np.mgrid[0:H, 0:W]
    nx = (xx - 256.0) / 200.0
    ny = (yy - 260.0) / 200.0

    # Background mountain rock face
    rock_h = fbm(H, W, [42, 16, 6, 2], 1401) * 0.22

    # Helmet dome (spherical relief)
    dome_r = np.sqrt((nx / 0.88) ** 2 + ((ny + 0.08) / 0.88) ** 2)
    dome = np.sqrt(np.clip(1.0 - dome_r ** 2, 0, 1)) * 0.62

    # Cheek / jaw chin-guard extending down-forward
    jaw_r = np.sqrt((nx / 0.76) ** 2 + ((ny - 0.38) / 0.48) ** 2)
    jaw = np.sqrt(np.clip(1.0 - jaw_r ** 2, 0, 1)) * 0.56
    # Flatten bottom of chin slightly
    jaw *= smoothstep(0.88, 0.65, ny)

    # Combine helmet silhouette
    helmet = np.maximum(dome, jaw)

    # Raised center racing crest ridge running top-to-forehead
    crest = np.exp(-((nx / 0.13) ** 2)) * smoothstep(-0.98, -0.72, ny) * smoothstep(-0.08, -0.25, ny) * 0.16

    # Visor / goggles recess (dark carved cavity)
    goggle_box = (
        smoothstep(0.68, 0.54, np.abs(nx))
        * smoothstep(-0.36, -0.22, ny)
        * smoothstep(0.20, 0.06, ny)
    )

    # Twin bold goggles frames + bulging lenses
    l_dist = np.sqrt(((nx + 0.27) / 0.25) ** 2 + ((ny + 0.07) / 0.19) ** 2)
    r_dist = np.sqrt(((nx - 0.27) / 0.25) ** 2 + ((ny + 0.07) / 0.19) ** 2)
    g_dist = np.minimum(l_dist, r_dist)
    goggle_rim = np.exp(-((g_dist - 0.92) / 0.14) ** 2) * 0.22
    goggle_lens = np.sqrt(np.clip(1.0 - (g_dist / 0.82) ** 2, 0, 1)) * 0.18
    # Bridge between goggles
    bridge = smoothstep(0.12, 0.05, np.abs(nx)) * smoothstep(0.08, 0.02, np.abs(ny + 0.07)) * 0.15

    # Determined cartoon grin / vent grill on chin guard
    mouth_mask = (
        smoothstep(0.38, 0.30, np.abs(nx))
        * smoothstep(0.30, 0.35, ny)
        * smoothstep(0.56, 0.48, ny)
    )
    teeth_bars = (0.5 + 0.5 * np.cos(nx * 36.0)) * mouth_mask * 0.05

    # Carved lightning bolt emblem on forehead
    bolt_im = Image.new("L", (W, H), 0)
    bd = ImageDraw.Draw(bolt_im)
    bd.polygon([
        (264, 96), (232, 148), (256, 148),
        (240, 194), (284, 138), (260, 138),
    ], fill=255)
    bolt = blur(np.asarray(bolt_im, dtype=np.float64) / 255.0, 2.2) * 0.16

    # Side ear-pods on helmet
    ear_l = np.exp(-(((nx + 0.82) / 0.14) ** 2 + ((ny - 0.05) / 0.22) ** 2)) * 0.24
    ear_r = np.exp(-(((nx - 0.82) / 0.14) ** 2 + ((ny - 0.05) / 0.22) ** 2)) * 0.24

    # Assemble total heightfield
    z = rock_h + helmet + crest + ear_l + ear_r - goggle_box * 0.16 + goggle_rim + goggle_lens + bridge - mouth_mask * 0.10 + teeth_bars + bolt

    # Add granite chisel texture & rock strata fissures
    chisel = pnoise(H, W, 1.4, 1402) * 0.014
    fissure = np.abs(pnoise(H, W, (3.5, 18.0), 1403))
    z += chisel - (1.0 - smoothstep(0.0, 0.12, fissure)) * 0.035

    n = normals_from_height(z, strength=10.5, wrap=False)
    lit = lambert(n, (-0.52, -0.68, 0.52))
    rim = lambert(n, (0.6, 0.2, 0.3)) * 0.22

    # Granite stone palette (cool grey highlights, warm-grey crevices)
    stone_var = fbm(H, W, [28, 10, 3], 1404)
    albedo = lerp(hexc("#6e6c68"), hexc("#a8a6a0"), stone_var)
    # Darken recessed rock slightly
    ao = smoothstep(0.08, 0.45, helmet)
    albedo = lerp(albedo * 0.82, albedo, ao)

    img = albedo * (0.34 + 0.82 * lit[..., None] + rim[..., None])
    img += pnoise(H, W, 0.85, 1405)[..., None] * 5.0
    return img


# ---------------------------------------------------------------- props & gantry
def _gen_light_tower():
    W = H = 64
    arr = np.zeros((H, W, 4), dtype=np.float64)
    # Dark metallic housing frame with slight border margin
    arr[4:60, 4:60, :3] = hexc("#262c36")
    arr[4:60, 4:60, 3] = 255.0
    # Outer metallic rim
    arr[4:6, 4:60, :3] = hexc("#5a6472")
    arr[58:60, 4:60, :3] = hexc("#141820")
    arr[4:60, 4:6, :3] = hexc("#4a5260")
    arr[4:60, 58:60, :3] = hexc("#141820")

    yy, xx = np.mgrid[0:H, 0:W]
    # 4x3 grid of bright floodlight lamps
    for row in range(3):
        cy = 14 + row * 18
        for col in range(4):
            cx = 12 + col * 13
            # Reflector housing
            arr[cy - 5:cy + 6, cx - 5:cx + 6, :3] = hexc("#48505c")
            # Bright floodlight glow
            d = np.sqrt(((xx - cx) / 5.2) ** 2 + ((yy - cy) / 5.2) ** 2)
            glow = np.exp(-(d ** 2) * 1.6)
            lamp_col = gradient_stops(np.clip(glow, 0, 1), [
                (0.0, hexc("#262c36")),
                (0.35, hexc("#ffdc78")),
                (0.75, hexc("#fff6cc")),
                (1.0, hexc("#ffffff")),
            ])
            mask = d <= 1.25
            arr[mask, :3] = np.maximum(arr[mask, :3], lamp_col[mask])
            arr[mask, 3] = 255.0
    return arr


def _gen_tire_stack():
    W = H = 64
    img = np.zeros((H, W, 3), dtype=np.float64)
    yy, xx = np.mgrid[0:H, 0:W]

    # 4 stacked tires (16px tall each), tileable horizontally
    # Two half-tires / one full tire side-by-side pattern across 64px
    for row in range(4):
        y0 = row * 16
        # Alternating white/black painted tire wall bands
        is_white = (row % 2 == 1)
        for dy in range(16):
            y = y0 + dy
            # Rounded sidewall profile
            ny = (dy - 7.5) / 7.5
            cyl = math.sqrt(max(0.0, 1.0 - ny * ny * 0.88))
            # Horizontal tread ridges
            tread = 0.88 + 0.12 * np.sin(xx[0] * (2 * np.pi / 8.0) + row * 1.5)
            # Subtle vertical tire-column gap at x=0 and x=32
            col_gap = np.minimum(
                np.abs(((xx[0] + 16) % 32) - 16),
                16,
            )
            col_curve = np.sqrt(np.clip(1.0 - ((16 - col_gap) / 18.0) ** 2, 0.15, 1.0))

            base = hexc("#e2e6ec") if is_white else hexc("#22252b")
            shade = (0.35 + 0.72 * cyl) * tread * (0.55 + 0.45 * col_curve)
            img[y, :] = base * shade[:, None]
            # Deep crease between stacked tires
            if dy in (0, 15):
                img[y, :] *= 0.35

    img += pnoise(H, W, 0.9, 1501)[..., None] * 5.0
    return img


def _gen_startgantry():
    W, H = 512, 128
    # Racing blue-to-navy gradient banner with checkered top/bottom/side edges
    y = np.linspace(0, 1, H)[:, None]
    bg = gradient_stops(np.broadcast_to(y, (H, W)), [
        (0.0, hexc("#102868")),
        (0.45, hexc("#1c4cc0")),
        (0.55, hexc("#143696")),
        (1.0, hexc("#0a1844")),
    ])
    # Subtle horizontal speed lines
    yy, xx = np.mgrid[0:H, 0:W]
    stripe = ((yy % 6) < 2).astype(np.float64) * 10.0
    bg += stripe[..., None]

    # Checkered borders top & bottom (16px tall, 8px squares)
    chk = (((xx // 8) + (yy // 8)) % 2 == 0)
    chk_rgb = np.where(chk[..., None], hexc("#f6f8fc"), hexc("#14161c"))
    border = (yy < 16) | (yy >= H - 16) | (xx < 24) | (xx >= W - 24)
    bg = np.where(border[..., None], chk_rgb, bg)

    # Gold/red trim bars inside checkerboard
    bg[16:20, 24:W - 24] = hexc("#ffd426")
    bg[H - 20:H - 16, 24:W - 24] = hexc("#ffd426")
    bg[20:23, 24:W - 24] = hexc("#e02424")
    bg[H - 23:H - 20, 24:W - 24] = hexc("#e02424")

    im = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8), "RGB")

    # Bold "ARIZONA 500" arcade text with gold/white gradient + thick dark outline
    f = font("black_italic", 46)
    text = "ARIZONA 500"
    m_img = text_mask(text, f, pad=12, stroke=0)
    m = np.asarray(m_img, dtype=np.float64) / 255.0
    mh, mw = m.shape

    out_black = dilate_mask(m > 0.3, 5)
    out_red = dilate_mask(m > 0.3, 3)

    # Vertical chrome/gold gradient across text
    ty = np.linspace(0, 1, mh)[:, None]
    grad = gradient_stops(np.broadcast_to(ty, (mh, mw)), [
        (0.0, hexc("#ffffff")),
        (0.35, hexc("#fff078")),
        (0.55, hexc("#ffaa18")),
        (0.85, hexc("#ff5410")),
        (1.0, hexc("#ffe268")),
    ])

    rgba = np.zeros((mh, mw, 4), dtype=np.float64)
    # Drop shadow
    sh = np.roll(out_black, (4, 4), axis=(0, 1))
    rgba[..., :3] = 0
    rgba[..., 3] = np.clip(sh * 0.75, 0, 1) * 255.0
    # Black outline
    mask_b = out_black > 0.3
    rgba[mask_b, :3] = hexc("#0a0c14")
    rgba[mask_b, 3] = 255.0
    # Red inner outline
    mask_r = out_red > 0.3
    rgba[mask_r, :3] = hexc("#c81818")
    rgba[mask_r, 3] = 255.0
    # Gradient fill
    mask_f = m > 0.3
    rgba[mask_f, :3] = grad[mask_f]
    rgba[mask_f, 3] = 255.0

    txt_im = Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), "RGBA")
    # Scale down slightly if wider than banner interior
    max_w = W - 64
    if txt_im.width > max_w:
        nh = int(round(txt_im.height * (max_w / txt_im.width)))
        txt_im = txt_im.resize((max_w, nh), Image.LANCZOS)

    tx = (W - txt_im.width) // 2
    ty_pos = (H - txt_im.height) // 2
    im = im.convert("RGBA")
    im.alpha_composite(txt_im, (tx, ty_pos))
    return im.convert("RGB")


def _gen_pit_sign():
    """512x128 RGB high-visibility overhead PIT IN banner with hazard chevrons."""
    W, H = 512, 128
    yy, xx = np.mgrid[0:H, 0:W]
    # Dark asphalt-navy background with diagonal yellow/black hazard border
    bg = np.full((H, W, 3), hexc("#141820"), dtype=np.float64)
    stripe = (((xx + yy) // 18) % 2 == 0)
    haz = np.where(stripe[..., None], hexc("#ffd418"), hexc("#181a22"))
    border = (yy < 18) | (yy >= H - 18) | (xx < 22) | (xx >= W - 22)
    bg = np.where(border[..., None], haz, bg)
    bg[18:22, 22:W - 22] = hexc("#ff2818")
    bg[H - 22:H - 18, 22:W - 22] = hexc("#ff2818")

    im = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    d = ImageDraw.Draw(im)
    # Bold left-pointing neon amber chevrons on both sides
    for ox in (44, 72, 412, 440):
        d.polygon([(ox + 22, 34), (ox + 6, 64), (ox + 22, 94), (ox + 8, 94), (ox - 8, 64), (ox + 8, 34)],
                  fill=(255, 224, 32, 255), outline=(14, 16, 22, 255), width=2)

    # Big glowing "PIT IN" arcade wordmark
    f = font("black_italic", 68)
    m_img = text_mask("PIT IN", f, pad=10, stroke=0)
    m = np.asarray(m_img, dtype=np.float64) / 255.0
    mh, mw = m.shape
    out_b = dilate_mask(m > 0.3, 5)
    out_r = dilate_mask(m > 0.3, 2)
    ty = np.linspace(0, 1, mh)[:, None]
    grad = gradient_stops(np.broadcast_to(ty, (mh, mw)), [
        (0.0, hexc("#ffffff")), (0.45, hexc("#ffe450")), (1.0, hexc("#ff3814"))
    ])
    rgba = np.zeros((mh, mw, 4), dtype=np.float64)
    rgba[out_b > 0.3, :3] = hexc("#080a0e"); rgba[out_b > 0.3, 3] = 255.0
    rgba[out_r > 0.3, :3] = hexc("#a81010"); rgba[out_r > 0.3, 3] = 255.0
    rgba[m > 0.3, :3] = grad[m > 0.3]; rgba[m > 0.3, 3] = 255.0
    txt = Image.fromarray(rgba.astype(np.uint8), "RGBA")
    im.alpha_composite(txt, ((W - txt.width) // 2, (H - txt.height) // 2))
    return im.convert("RGB")


def _gen_pit_arrows():
    """256x256 RGBA road stencil with bright yellow/white entry chevrons pointing into pit lane."""
    W = H = 256
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # 3 crisp painted forward-angled yellow chevrons with dark outline
    for cy in (42, 118, 194):
        pts = [(28, cy + 36), (128, cy - 22), (228, cy + 36), (228, cy + 12), (128, cy - 46), (28, cy + 12)]
        d.polygon(pts, fill=(255, 224, 24, 240), outline=(24, 24, 30, 220), width=4)
    # Painted white guide stripes along both edges
    d.rectangle([6, 0, 18, H], fill=(250, 250, 245, 225))
    d.rectangle([W - 18, 0, W - 6, H], fill=(255, 212, 24, 225))
    return im


def run():
    save(_gen_crowd(night=False, seed=101), "crowd.png", "RGB")
    save(_gen_crowd(night=True, seed=102), "crowd_night.png", "RGB")
    save(_gen_asphalt(), "asphalt.png", "RGB")
    save(_gen_grass(), "grass.png", "RGB")
    save(_gen_sand(), "sand.png", "RGB")
    save(_gen_concrete(), "concrete.png", "RGB")
    save(_gen_rock(), "rock.png", "RGB")
    save(_gen_rock_gray(), "rock_gray.png", "RGB")
    save(_gen_lake_water(), "lake_water.png", "RGB")
    save(_gen_dirt(), "dirt.png", "RGB")
    save(_gen_curb("#d82424", "#f0f2f6", 751), "curb.png", "RGB")
    save(_gen_curb("#1c5ad8", "#f6d020", 752), "curb_blue.png", "RGB")
    save(_gen_wall(), "wall.png", "RGB")
    save(_gen_fence(), "fence.png", "RGBA")
    save(_gen_checker(), "checker.png", "RGB")
    save(_gen_garage(), "garage.png", "RGB")
    save(_gen_building(night=False, seed=1001), "building_day.png", "RGB")
    save(_gen_building(night=True, seed=1002), "building_night.png", "RGB")
    save(_gen_tree_pine(), "tree_pine.png", "RGBA")
    save(_gen_tree_round(), "tree_round.png", "RGBA")
    save(_gen_palm(), "palm.png", "RGBA")
    save(_gen_flare(), "flare.png", "RGBA")
    save(_gen_flash_star(), "flash_star.png", "RGBA")
    save(_gen_smoke(), "smoke.png", "RGBA")
    save(_gen_spark(), "spark.png", "RGBA")
    save(_gen_carving(), "carving.png", "RGB")
    save(_gen_light_tower(), "light_tower.png", "RGBA")
    save(_gen_tire_stack(), "tire_stack.png", "RGB")
    save(_gen_startgantry(), "startgantry.png", "RGB")
    save(_gen_pit_sign(), "pit_sign.png", "RGB")
    save(_gen_pit_arrows(), "pit_arrows.png", "RGBA")
