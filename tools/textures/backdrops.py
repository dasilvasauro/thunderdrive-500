"""Panoramic backdrops (2048x512, seamless left-right, flat top row)."""
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from common import *

W, H = 2048, 512
TOP_COLORS = {}


def yy():
    return np.arange(H, dtype=np.float64)[:, None] * np.ones((1, W))


def xx():
    return np.ones((H, 1)) * np.arange(W, dtype=np.float64)[None, :]


def sky(stops, flat_rows=24):
    y = np.arange(H, dtype=np.float64)
    t = np.clip((y - flat_rows) / (H - flat_rows), 0, 1)
    col = gradient_stops(t, stops)
    img = np.repeat(col[:, None, :], W, axis=1)
    # micro noise to avoid banding (never on the flat top rows)
    n = rng(5).standard_normal((H, W)) * 0.8
    n[:flat_rows + 4] = 0
    img += n[..., None]
    return img


def puff_field(puffs, h=H, w=W, Z=None):
    """Union of hemispheres -> height field. puffs: (cx, cy, r, cut_y)."""
    if Z is None:
        Z = np.zeros((h, w))
    for cx, cy, r, cut in puffs:
        x0, x1 = int(cx - r) - 1, int(cx + r) + 2
        y0, y1 = max(0, int(cy - r) - 1), min(h, int(cy + r) + 2)
        if y1 <= y0:
            continue
        xs = np.arange(x0, x1)
        ys = np.arange(y0, y1)[:, None]
        d2 = (xs - cx) ** 2 + (ys - cy) ** 2
        z = np.sqrt(np.clip(r * r - d2, 0, None))
        if cut is not None:
            z = z * (1 - smoothstep(cut - 3, cut + 1, ys))
        xi = xs % w
        sub = Z[y0:y1, xi]
        Z[y0:y1, xi] = np.maximum(sub, z)
    return Z


def wrap_poly(draw, pts, fill, w=W):
    for off in (-w, 0, w):
        draw.polygon([(x + off, y) for x, y in pts], fill=fill)


def profile_mask(prof):
    """prof: per-column y of surface top -> bool mask of pixels below it."""
    return yy() >= prof[None, :]


# =================================================================== DAY
def cumulus_layer(img, seed, n_clouds, y_range, w_range, shadow, light_col, alpha_mul=1.0,
                  h_scale=0.55):
    r = rng(seed)
    puffs = []
    for _ in range(n_clouds):
        cx = r.uniform(0, W)
        base = r.uniform(*y_range)
        width = r.uniform(*w_range)
        hmax = width * h_scale * r.uniform(0.35, 0.6)
        k = int(width / 14) + 4
        for _ in range(k):
            u = r.uniform(-1, 1)
            rr = (0.25 + 0.75 * (1 - u * u)) * hmax * r.uniform(0.45, 0.95)
            rr = max(rr, 5)
            px = cx + u * width / 2
            py = base - rr * r.uniform(0.35, 0.9)
            puffs.append((px, py, rr, base))
        # small top cauliflower puffs
        for _ in range(k // 2):
            u = r.uniform(-0.6, 0.6)
            rr = hmax * r.uniform(0.25, 0.45)
            puffs.append((cx + u * width / 2, base - hmax * (1 - u * u) * r.uniform(0.7, 1.1), rr, base))
    Z = puff_field(puffs)
    det = pnoise(H, W, 3.0, seed + 1) * 0.9 + pnoise(H, W, 7, seed + 2) * 2.2
    Zd = Z + det * smoothstep(0, 6, Z)
    n = normals_from_height(Zd, 0.7)
    lam = lambert(n, (-0.35, -0.85, 0.55))
    # self shadow / ambient occlusion: lower parts of clouds are darker
    ao = np.clip((ndimage.gaussian_filter(Z, 10) - Z * 0.6) / 30.0, 0, 1)
    shade = np.clip(0.18 + 0.95 * lam - 0.35 * ao, 0, 1)
    col = gradient_stops(shade, [(0, shadow), (0.55, lerp(shadow, light_col, 0.65)), (1, light_col)])
    edge_noise = pnoise(H, W, 1.5, seed + 3)
    alpha = smoothstep(0.3, 5.0, Zd + edge_noise * 1.5) * smoothstep(0.0, 2.0, Z) * alpha_mul
    return composite(img, col, alpha)


def stratus(img, seed, y0, y1, color, amount=0.5):
    n = pnoise(H, W, None, seed, aniso=(2.5, 60)) * 0.7 + pnoise(H, W, None, seed + 1, aniso=(1.2, 18)) * 0.3
    y = yy()
    band = smoothstep(y0, y0 + 20, y) * (1 - smoothstep(y1 - 20, y1, y))
    a = smoothstep(0.6, 1.8, n) * band * amount
    return composite(img, color, a)


def city_skyline(img, seed, x_ranges, base, hmin, hmax, col, light, haze, haze_amt):
    r = rng(seed)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cA = tuple(int(v) for v in lerp(col, haze, haze_amt)) + (255,)
    cL = tuple(int(v) for v in lerp(light, haze, haze_amt)) + (255,)
    cW = tuple(int(v) for v in lerp(lerp(light, (255, 255, 255), 0.3), haze, haze_amt)) + (255,)
    for xa, xb in x_ranges:
        x = xa
        while x < xb:
            bw = int(r.integers(10, 34))
            centre = 1 - abs((x - (xa + xb) / 2) / ((xb - xa) / 2 + 1))
            bh = int(hmin + (hmax - hmin) * r.uniform(0.2, 1.0) * (0.35 + 0.65 * centre))
            top = base - bh
            d.rectangle([x, top, x + bw, base + 20], fill=cA)
            lit = max(2, bw // 3)
            d.rectangle([x, top, x + lit, base + 20], fill=cL)
            # crowns / antennas
            k = r.random()
            if k < 0.25:
                d.rectangle([x + bw // 4, top - 6, x + bw - bw // 4, top], fill=cA)
            elif k < 0.4:
                d.line([x + bw // 2, top, x + bw // 2, top - r.integers(8, 20)], fill=cA, width=1)
            elif k < 0.5:
                d.polygon([(x, top), (x + bw, top), (x + bw // 2, top - bw // 2)], fill=cA)
            # window rows
            for wy in range(top + 3, base, 4):
                for wx in range(x + 2, x + bw - 1, 3):
                    if r.random() < 0.45:
                        d.point((wx, wy), fill=cW)
            x += bw + int(r.integers(-4, 3))
    a = np.asarray(layer).astype(np.float64)
    return composite(img, a[..., :3], a[..., 3] / 255.0)


def tree_band(img, seed, prof, rmin, rmax, dark, light, density=1.0, light_dir=(-0.5, -0.8, 0.5)):
    r = rng(seed)
    puffs = []
    x = 0.0
    while x < W:
        rr = r.uniform(rmin, rmax)
        cy = prof[int(x) % W] + r.uniform(-0.3, 0.6) * rr
        puffs.append((x, cy, rr, None))
        puffs.append((x, cy + rr, rr * 1.1, None))
        x += rr * r.uniform(0.6, 1.1) / density
    Z = puff_field(puffs)
    Z += pnoise(H, W, 1.2, seed + 1) * 1.2 * smoothstep(0, 3, Z)
    n = normals_from_height(Z, 0.9)
    lam = lambert(n, light_dir)
    col = gradient_stops(lam, [(0, dark * 0.6), (0.5, dark), (1, light)])
    # dither speckle for foliage texture
    sp = rng(seed + 2).random((H, W))
    col = col * (0.9 + 0.2 * sp[..., None])
    a = smoothstep(0.2, 1.5, Z)
    # fill everything below the band too
    below = yy() > (prof[None, :] + rmax * 1.5)
    a = np.maximum(a, below)
    col[below] = dark * 0.55
    return composite(img, col, a)


def blimp(img, cx, cy, L=64, Hh=18):
    S = 4
    w, h = L * S + 40 * S, Hh * S + 30 * S
    lay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    ox, oy = 10 * S, 8 * S
    # fins
    d.polygon([(ox + 4 * S, oy + Hh * S // 2), (ox - 4 * S, oy - 3 * S), (ox + 10 * S, oy + 2 * S)], fill=(150, 30, 30, 255))
    d.polygon([(ox + 4 * S, oy + Hh * S // 2), (ox - 4 * S, oy + Hh * S + 3 * S), (ox + 10 * S, oy + Hh * S - 2 * S)], fill=(120, 20, 20, 255))
    # gondola
    d.rounded_rectangle([ox + L * S * 0.45, oy + Hh * S - 2 * S, ox + L * S * 0.62, oy + Hh * S + 4 * S], radius=2 * S, fill=(60, 60, 70, 255))
    # envelope with vertical shading
    env = Image.new("L", (w, h), 0)
    ImageDraw.Draw(env).ellipse([ox, oy, ox + L * S, oy + Hh * S], fill=255)
    m = np.asarray(env) / 255.0
    yv = (np.arange(h)[:, None] - oy) / (Hh * S)
    shade = gradient_stops(np.clip(yv, 0, 1) * np.ones((1, w)),
                           [(0, (250, 250, 252)), (0.25, (225, 228, 235)), (0.7, (150, 155, 170)), (1, (95, 100, 115))])
    stripe = (np.abs(yv - 0.55) < 0.09) * np.ones((1, w))
    shade = np.where(stripe[..., None] > 0, shade * np.array([1.0, 0.25, 0.2]), shade)
    rgba = np.dstack([shade, m * 255])
    lay = Image.alpha_composite(lay, Image.fromarray(rgba.astype(np.uint8), "RGBA"))
    lay = lay.resize((w // S, h // S), Image.LANCZOS)
    a = np.asarray(lay).astype(np.float64)
    x0, y0 = int(cx - 10), int(cy - 8)
    hh, ww = a.shape[:2]
    img[y0:y0 + hh, x0:x0 + ww] = composite(img[y0:y0 + hh, x0:x0 + ww], a[..., :3], a[..., 3] / 255.0)
    return img


def detailed_clouds(img, seed, y0, y1, light_col, mid_col, shadow_col, coverage=0.46, amount=0.92):
    """Domain-warped multi-octave billowing cumulus clouds with sunlit crests & cool undersides."""
    y = yy()
    x = xx()
    # Gentle horizontal domain warp to break up regularity (tileable!)
    wx = pnoise(H, W, (28.0, 56.0), seed) * 32.0 + pnoise(H, W, (10.0, 22.0), seed + 1) * 14.0
    wy = pnoise(H, W, (18.0, 42.0), seed + 2) * 14.0
    base_n = fbm(H, W, [(44, 110), (22, 54), (10, 24), (4.5, 9), (1.8, 3.2)], seed + 10,
                 weights=[1.0, 0.62, 0.36, 0.22, 0.12])
    # Sample warped height density via nearest-index wrap
    yi = np.clip(np.round(y + wy).astype(int), 0, H - 1)
    xi = np.round(x + wx).astype(int) % W
    n = base_n[yi, xi]
    # Vertical envelope (flat-ish soft base around y1, soaring wispy tops toward y0)
    env_top = smoothstep(y0, y0 + (y1 - y0) * 0.42, y)
    env_bot = 1.0 - smoothstep(y1 - 28.0, y1 + 14.0, y)
    field = n * env_top * env_bot
    thresh = 1.0 - coverage
    density = smoothstep(thresh - 0.12, thresh + 0.18, field)
    # Crisp cauliflower edge erosion
    detail = pnoise(H, W, (2.2, 3.6), seed + 30) * 0.08 + pnoise(H, W, (0.9, 1.4), seed + 31) * 0.04
    density = smoothstep(0.08, 0.72, density + detail * smoothstep(0.05, 0.4, density))

    # Directional sunlight shading: vertical sample shift + height gradient
    up_sample = np.roll(field, -10, axis=0)
    dn_sample = np.roll(field, 14, axis=0)
    rim_top = np.clip((field - up_sample) * 3.8, 0.0, 1.0)
    under_sh = np.clip((dn_sample - field) * 3.2, 0.0, 1.0)
    vert_lit = 1.0 - smoothstep(y0 + 10.0, y1, y)
    shade = np.clip(0.32 + 0.52 * vert_lit + 0.38 * rim_top - 0.36 * under_sh, 0.0, 1.0)
    col = gradient_stops(shade, [(0.0, shadow_col), (0.48, mid_col), (0.82, light_col), (1.0, (255, 255, 255))])
    return composite(img, col, density * amount)


def cirrus_streaks(img, seed, y0, y1, color, amount=0.38):
    """High-altitude delicate windswept wispy cirrus streaks."""
    y = yy()
    n1 = pnoise(H, W, (2.4, 92.0), seed)
    n2 = pnoise(H, W, (1.2, 28.0), seed + 1)
    warp = pnoise(H, W, (14.0, 120.0), seed + 2) * 18.0
    xi = (np.round(xx() + warp).astype(int)) % W
    wisp = (n1 * 0.65 + n2 * 0.35)[np.arange(H)[:, None], xi]
    band = smoothstep(y0, y0 + 26, y) * (1.0 - smoothstep(y1 - 26, y1, y))
    a = smoothstep(0.45, 1.85, wisp) * band * amount
    return composite(img, color, a)


def sun_corona(img, cx, cy, disc_r=22.0, col=(255, 246, 200), ray_col=(255, 232, 168), strength=1.0):
    """Paint a crisp bright sun disc, soft atmospheric halo, and subtle diagonal crepuscular rays."""
    y, x = yy(), xx()
    dx = (x - cx + W * 0.5) % W - W * 0.5
    dy = y - cy
    dist = np.sqrt(dx * dx + dy * dy)
    ang = np.arctan2(dy, dx)
    top_fade = smoothstep(10.0, 68.0, y)
    # Soft wide atmospheric scattering halo faded smoothly before zenith rows
    halo_wide = np.exp(-((dist / 240.0) ** 1.7)) * 0.32 * strength * top_fade
    halo_mid = np.exp(-((dist / 78.0) ** 1.6)) * 0.55 * strength * top_fade
    rays = (0.5 + 0.5 * np.sin(ang * 14.0 + 0.4)) ** 3 * np.exp(-dist / 195.0) * 0.24 * strength * top_fade
    rays += (0.5 + 0.5 * np.sin(ang * 9.0 - 1.1)) ** 4 * np.exp(-dist / 280.0) * 0.16 * strength * top_fade
    img = img + np.asarray(ray_col) * (halo_wide + rays)[..., None]
    img = lerp(img, col, np.clip(halo_mid, 0, 0.85))
    disc = smoothstep(disc_r + 3.0, disc_r - 2.0, dist)
    img = lerp(img, (255, 255, 245), disc)
    return img


def backdrop_day():
    top = hexc("#0d3b9e")
    img = sky([
        (0.00, top),
        (0.18, hexc("#1a5ec8")),
        (0.38, hexc("#3488e6")),
        (0.60, hexc("#6ab8f8")),
        (0.82, hexc("#a8dcff")),
        (1.00, hexc("#ddf2ff")),
    ], flat_rows=18)
    # Subtle golden solar corona matching sun azimuth
    img = sun_corona(img, 1550, 140, disc_r=20.0, col=(255, 250, 214), ray_col=(255, 236, 178), strength=0.95)
    # Delicate high-altitude wispy cirrus streaks
    img = cirrus_streaks(img, 14, 34, 185, (238, 248, 255), 0.34)
    # Far sunlit cumulus deck
    img = detailed_clouds(img, 24, 245, 425,
                          (255, 255, 255), (218, 232, 248), (112, 144, 192),
                          coverage=0.58, amount=0.78)
    # Closer towering sculpted cumulus banks (no bubble spheres!)
    img = detailed_clouds(img, 37, 130, 345,
                          (255, 253, 246), (222, 234, 248), (78, 110, 162),
                          coverage=0.48, amount=0.92)
    # far bluish hills
    pf = 452 + fbm1d(W, [90, 30, 8], 31) * 9
    m = profile_mask(pf)
    far = gradient_stops(np.clip((yy() - 430) / 80, 0, 1), [(0, (108, 148, 178)), (1, (82, 128, 142))])
    img = composite(img, far, m.astype(float))
    # city skyline
    img = city_skyline(img, 41, [(260, 820), (1480, 1720)], 482, 18, 92,
                       np.array((102, 122, 160)), np.array((162, 184, 214)), np.array((185, 214, 240)), 0.32)
    # near green hills
    pn = 470 + fbm1d(W, [120, 40, 10], 51) * 10
    m = profile_mask(pn)
    g = fbm(H, W, [3, 12], 52)
    hill = gradient_stops(np.clip((yy() - 460) / 52, 0, 1), [(0, (92, 160, 70)), (1, (50, 110, 40))])
    hill *= (0.88 + 0.24 * g)[..., None]
    img = composite(img, hill, m.astype(float))
    # treeline along a lower profile
    pt = 488 + fbm1d(W, [70, 20], 61) * 6
    img = tree_band(img, 62, pt, 3, 8, np.array((38, 92, 40)), np.array((120, 180, 80)))
    top_blend = 1.0 - smoothstep(4.0, 34.0, yy())
    img = lerp(img, top, top_blend)
    return img, top


# ================================================================ CANYON
def mesa_profile(mesas, base):
    x = np.arange(W, dtype=np.float64)
    prof = np.full(W, float(base))
    side = np.zeros(W)
    owner = np.full(W, -1)
    for i, (c, hw, h, s) in enumerate(mesas):
        dx = (x - c + W / 2) % W - W / 2
        a = np.abs(dx)
        cliff = h * np.clip((hw - a) / s, 0, 1) ** 0.6
        skirt = 0.32 * h * np.clip((hw + 4 * s - a) / (5 * s), 0, 1) ** 1.6
        v = np.maximum(cliff, skirt)
        top = base - v
        upd = top < prof
        prof = np.where(upd, top, prof)
        side = np.where(upd, dx / hw, side)
        owner = np.where(upd, i, owner)
    return prof, side, owner


def rock_layer(img, prof, side, base, seed, palette, haze, haze_amt, strata_scale=9.0):
    y = yy()
    m = profile_mask(prof) & (y <= base + 40)
    warp = pnoise(H, W, None, seed, aniso=(8, 40)) * 4
    s = (y + warp) / strata_scale
    band = (np.sin(s) * 0.5 + 0.5) * 0.6 + (np.sin(s * 2.7 + 1.3) * 0.5 + 0.5) * 0.4
    col = gradient_stops(band, palette)
    # vertical erosion streaks
    streak = pnoise(H, W, None, seed + 1, aniso=(30, 1.4))
    col *= (0.9 + 0.08 * streak)[..., None]
    grain = pnoise(H, W, 0.8, seed + 2) * 0.5 + pnoise(H, W, 2.5, seed + 3) * 0.5
    col *= (1 + 0.05 * grain)[..., None]
    # lighting: left faces (side<0) lit by the low western sun
    sd = side[None, :] * np.ones((H, 1))
    light = 1.0 - 0.38 * smoothstep(-0.1, 0.65, sd) + 0.18 * smoothstep(-0.4, -0.85, sd)
    col *= light[..., None]
    # caprock highlight just below the top edge
    depth = y - prof[None, :]
    cap = smoothstep(0, 2, depth) * (1 - smoothstep(4, 9, depth))
    col = lerp(col, palette[-1][1], cap * 0.45)
    # darker base (shadow / talus)
    col *= (1 - 0.25 * smoothstep(base - 40, base, y))[..., None]
    col = lerp(col, haze, haze_amt)
    return composite(img, col, m.astype(float))


def pine_band(img, seed, base, hmin, hmax, dark, mid, light, step=(5, 11)):
    r = rng(seed)
    lay = Image.new("RGB", (W, H), (0, 0, 0))
    lm = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(lay)
    dm = ImageDraw.Draw(lm)
    x = 0
    trees = []
    while x < W:
        h = r.uniform(hmin, hmax)
        w = h * r.uniform(0.35, 0.5)
        by = base + r.uniform(-6, 10)
        trees.append((x, by, w, h))
        x += r.uniform(*step)
    trees.sort(key=lambda t: t[1])
    for x, by, w, h in trees:
        sh = r.uniform(0.85, 1.1)
        dk = tuple(int(c * sh) for c in dark)
        md = tuple(int(c * sh) for c in mid)
        lt = tuple(int(c * sh) for c in light)
        tiers = 4
        for k in range(tiers):
            ty = by - h + k * h / tiers * 0.85
            tw = w * (0.35 + 0.65 * (k + 1) / tiers)
            pts = [(x, ty), (x + tw / 2, ty + h / tiers * 1.25), (x - tw / 2, ty + h / tiers * 1.25)]
            wrap_poly(d, pts, dk)
            wrap_poly(dm, pts, 255)
            # lit left half
            pts2 = [(x, ty), (x, ty + h / tiers * 1.1), (x - tw / 2, ty + h / tiers * 1.25)]
            wrap_poly(d, pts2, md)
            pts3 = [(x, ty), (x - tw * 0.12, ty + h / tiers * 0.6), (x - tw / 2 + 1, ty + h / tiers * 1.2)]
            for off in (-W, 0, W):
                d.line([(p[0] + off, p[1]) for p in pts3], fill=lt, width=1)
    dm.rectangle([0, base + 4, W, H], fill=255)
    d.rectangle([0, base + 4, W, H], fill=tuple(int(c * 0.6) for c in dark))
    a = np.asarray(lm) / 255.0
    col = np.asarray(lay).astype(np.float64)
    col *= (0.92 + 0.12 * rng(seed + 3).random((H, W)))[..., None]
    return composite(img, col, a)


def backdrop_canyon():
    top = hexc("#164ca8")
    img = sky([
        (0.00, top),
        (0.22, hexc("#2e74d4")),
        (0.45, hexc("#68a8e8")),
        (0.68, hexc("#c8d0dc")),
        (0.84, hexc("#e6c4a0")),
        (1.00, hexc("#f8c688")),
    ], flat_rows=18)
    img = sun_corona(img, 1480, 195, disc_r=22.0, col=(255, 240, 192), ray_col=(255, 210, 142), strength=1.05)
    img = cirrus_streaks(img, 70, 32, 165, (255, 244, 224), 0.36)
    img = detailed_clouds(img, 71, 140, 305,
                          (255, 248, 232), (235, 218, 200), (138, 128, 146),
                          coverage=0.42, amount=0.82)
    # distant snowy mountains (lit heightfield)
    y = yy()
    ridge = 318 + fbm1d(W, [140, 50, 18, 6], 72, [1, 0.6, 0.3, 0.1]) * 28
    m = profile_mask(ridge)
    rs = ndimage.gaussian_filter1d(ridge, 6, mode="wrap")
    rid = np.zeros((H, W))
    for i, (s, wt) in enumerate([(16, 1.0), (7, 0.5), (3, 0.25)]):
        rid += wt * (1 - np.abs(pnoise(H, W, None, 73 + i, aniso=(s * 1.3, s * 0.8))))
    depth = y - ridge[None, :]
    hm = -rs[None, :] * 1.2 + 14 * rid - 0.35 * depth
    nrm = normals_from_height(hm, 1.0, wrap=True)
    lit = lambert(nrm, (-0.75, -0.35, 0.45))
    lit = np.clip(lit * 1.25, 0, 1)
    snowline = 34 + 12 * pnoise(H, W, None, 76, aniso=(4, 12)) + 22 * (rid - 1.1)
    snow = 1 - smoothstep(snowline - 3, snowline + 3, depth)
    rockc = gradient_stops(lit, [(0, (80, 78, 125)), (0.6, (130, 120, 160)), (1, (175, 155, 175))])
    snowc = gradient_stops(lit, [(0, (150, 165, 210)), (0.5, (215, 222, 240)), (1, (255, 252, 248))])
    mc = lerp(rockc, snowc, snow)
    mc = lerp(mc, (220, 196, 186), 0.22 + 0.4 * smoothstep(330, 440, y))
    img = composite(img, mc, m.astype(float))
    # far mesas
    r = rng(76)
    far = [(r.uniform(0, W), r.uniform(50, 150), r.uniform(50, 110), r.uniform(6, 12)) for _ in range(9)]
    prof, side, _ = mesa_profile(far, 470)
    prof += fbm1d(W, [3, 1], 77) * 1.2
    pal_far = [(0, (190, 105, 80)), (0.5, (215, 140, 100)), (1, (235, 180, 130))]
    img = rock_layer(img, prof, side, 470, 78, pal_far, np.array((230, 180, 160)), 0.42, 7)
    # near buttes
    near = [(150, 120, 170, 14), (640, 70, 215, 12), (1010, 160, 140, 18), (1480, 95, 235, 13), (1830, 60, 120, 10)]
    prof, side, _ = mesa_profile(near, 495)
    prof += fbm1d(W, [4, 1.5], 79) * 2.0
    pal = [(0, (130, 45, 30)), (0.3, (175, 70, 40)), (0.6, (210, 105, 55)), (0.85, (225, 140, 80)), (1, (240, 185, 120))]
    img = rock_layer(img, prof, side, 495, 80, pal, np.array((230, 170, 140)), 0.08, 11)
    # pine forest band
    img = pine_band(img, 81, 492, 22, 46, (22, 60, 38), (40, 92, 52), (90, 140, 70))
    top_blend = 1.0 - smoothstep(4.0, 34.0, yy())
    img = lerp(img, top, top_blend)
    return img, top


# ============================================================== TWILIGHT
def light_tower(img, glow, x, base, height, lamp_w=16, lamp_h=10, col=(18, 12, 30)):
    lay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    top = base - height
    for off in (-W, 0, W):
        X = x + off
        d.polygon([(X - 3, base), (X + 3, base), (X + 1, top), (X - 1, top)], fill=col + (255,))
        for yy_ in range(int(top) + 8, int(base), 10):
            d.line([(X - 2, yy_), (X + 2, yy_ + 6)], fill=col + (255,))
        d.rectangle([X - lamp_w // 2 - 1, top - lamp_h - 1, X + lamp_w // 2 + 1, top + 1], fill=col + (255,))
        for ly in range(lamp_h // 3):
            for lx in range(lamp_w // 3):
                px, py = X - lamp_w // 2 + 1 + lx * 3, top - lamp_h + ly * 3
                d.rectangle([px, py, px + 1, py + 1], fill=(255, 250, 215, 255))
                glow[max(0, py):py + 2, (px + np.arange(2)) % W] += 1.0
    a = np.asarray(lay).astype(np.float64)
    return composite(img, a[..., :3], a[..., 3] / 255.0)


def backdrop_twilight():
    top = hexc("#0d1236")
    img = sky([(0, top), (0.2, (36, 30, 92)), (0.42, (98, 42, 128)), (0.6, (190, 60, 120)),
               (0.76, (240, 105, 80)), (0.9, (255, 165, 75)), (1, (255, 205, 120))], flat_rows=20)
    y, x = yy(), xx()
    # sun glow + radiant low horizon rays (wraps)
    img = sun_corona(img, 760, 482, disc_r=26.0, col=(255, 238, 178), ray_col=(255, 152, 76), strength=0.9)
    dx = (x - 760 + W / 2) % W - W / 2
    g = np.exp(-((dx / 380) ** 2 + ((y - 500) / 150) ** 2))
    # crisp wispy sunset clouds lit from below
    img = cirrus_streaks(img, 90, 110, 260, (255, 175, 130), 0.34)
    img = detailed_clouds(img, 91, 210, 420,
                          (255, 176, 116), (178, 70, 108), (62, 26, 78),
                          coverage=0.45, amount=0.84)
    # stars (avoid top flat rows)
    r = rng(93)
    for _ in range(420):
        sy = int(r.uniform(22, 230) ** 1.0)
        if r.random() < (sy - 22) / 260:
            continue
        sx_ = int(r.integers(0, W))
        b = r.uniform(0.35, 1.0) * (1 - sy / 260)
        img[sy, sx_] = lerp(img[sy, sx_], (255, 250, 235), b)
        if b > 0.75 and r.random() < 0.3:
            for ddx, ddy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                img[sy + ddy, (sx_ + ddx) % W] = lerp(img[sy + ddy, (sx_ + ddx) % W], (255, 240, 220), b * 0.45)
    # far hills (purple)
    pf = 448 + fbm1d(W, [110, 35, 9], 94, [1, 0.5, 0.2]) * 14
    img = composite(img, lerp((120, 50, 100), (200, 90, 100), 0.25), profile_mask(pf).astype(float))
    # stadium silhouette + towers
    glow = np.zeros((H, W))
    lay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    for cx in (520, 1500):
        wrap_poly(d, [(cx - 230, 480), (cx - 200, 446), (cx + 200, 446), (cx + 230, 480), (cx + 230, 512), (cx - 230, 512)], (30, 18, 42, 255))
        wrap_poly(d, [(cx - 120, 446), (cx - 110, 436), (cx + 110, 436), (cx + 120, 446)], (30, 18, 42, 255))
        # crowd/roof lights
        rr = rng(cx)
        for i in range(70):
            px = int(cx - 195 + rr.uniform(0, 390))
            py = int(rr.uniform(449, 470))
            d.point((px % W, py), fill=(255, 210, 150, 255))
            glow[py, px % W] += 0.3
    a = np.asarray(lay).astype(np.float64)
    img = composite(img, a[..., :3], a[..., 3] / 255.0)
    for cx in (520, 1500):
        for tx in (-260, -150, 150, 260):
            img = light_tower(img, glow, cx + tx, 470, 105 if abs(tx) > 200 else 90)
    for tx in (1000, 1060, 1900):
        img = light_tower(img, glow, tx, 478, 70, 12, 7)
    # near hills (almost black)
    pn = 478 + fbm1d(W, [140, 40, 12, 4], 95, [1, 0.5, 0.2, 0.08]) * 10
    img = composite(img, (24, 14, 36), profile_mask(pn).astype(float))
    pt = 494 + fbm1d(W, [60, 15], 96) * 5
    img = tree_band(img, 97, pt, 3, 7, np.array((22, 13, 33)), np.array((60, 30, 60)), light_dir=(0.6, -0.5, 0.6))
    # distant town lights at hill base
    for _ in range(160):
        px = int(r.integers(0, W))
        py = int(r.uniform(500, 510))
        c = [(255, 200, 120), (255, 240, 200), (255, 150, 90)][int(r.integers(0, 3))]
        img[py, px] = c
        glow[py, px] += 0.25
    # bloom from lamps
    gl = ndimage.gaussian_filter(glow, 2, mode="wrap") * 3 + ndimage.gaussian_filter(glow, 7, mode="wrap") * 9
    img = img + np.array([255, 230, 170]) * np.clip(gl, 0, 1.5)[..., None] * 0.5
    top_blend = 1.0 - smoothstep(4.0, 34.0, yy())
    img = lerp(img, top, top_blend)
    return img, top


# ================================================================= NIGHT
def backdrop_night():
    src = Image.open(os.path.join(OUT, "backdrop_night_src.jpg")).convert("RGB")
    sw, sh = src.size  # 1344x768
    crop_bottom = 646  # waterline ~605, keep a thin strip of reflections
    src = src.crop((0, 0, sw, crop_bottom))
    scale = H / crop_bottom
    nw = int(round(sw * scale))
    a = np.asarray(src.resize((nw, H), Image.LANCZOS)).astype(np.float64)
    # Build a seamless 1024-wide period from the ~1075-wide strip: the extra
    # columns on the right are cross-faded into the left edge. Repeat twice.
    # (Repetition instead of mirroring: a mirror axis is very visible in view.)
    L = W // 2
    o = nw - L
    tile = a[:, :L].copy()
    t = np.linspace(0, 1, o)[None, :, None]
    tile[:, :o] = a[:, L:L + o] * (1 - t) + a[:, :o] * t
    img = np.concatenate([tile, tile], axis=1)
    # top fade to flat colour
    top = np.median(img[:6].reshape(-1, 3), axis=0) * 0.85
    top = np.round(top)
    y = np.arange(H, dtype=np.float64)
    f = 1 - smoothstep(12, 150, y)
    img = lerp(img, top, f[:, None] * np.ones((1, W)))
    top_blend = 1.0 - smoothstep(4.0, 34.0, yy())
    img = lerp(img, top, top_blend)
    return img, top


def _alpine_ridge_profile(seed, base, peak_h, n_peaks):
    r = rng(seed)
    x = np.arange(W, dtype=np.float64)
    prof = np.full(W, float(base))
    side = np.zeros(W)
    for _ in range(n_peaks):
        c = r.uniform(0, W)
        hw = r.uniform(70.0, 175.0)
        h = peak_h * r.uniform(0.55, 1.08)
        dx = (x - c + W / 2) % W - W / 2
        a = np.abs(dx)
        ridge = h * np.clip(1.0 - a / hw, 0.0, 1.0) ** 1.18
        top = base - ridge
        upd = top < prof
        prof = np.where(upd, top, prof)
        side = np.where(upd, dx / max(hw, 1.0), side)
    prof += fbm1d(W, [42, 16, 6], seed + 7) * 14.0
    return prof, side


def backdrop_daytona():
    top = hexc("#0a3288")
    img = sky([
        (0.00, top),
        (0.18, hexc("#1a5ec8")),
        (0.38, hexc("#3c8ee8")),
        (0.60, hexc("#76befa")),
        (0.82, hexc("#b6e0ff")),
        (1.00, hexc("#e4f5ff")),
    ], flat_rows=18)
    img = sun_corona(img, 1520, 138, disc_r=20.0, col=(255, 250, 222), ray_col=(255, 238, 188), strength=0.95)
    img = cirrus_streaks(img, 81, 30, 175, (240, 248, 255), 0.35)
    img = detailed_clouds(img, 82, 235, 405,
                          (255, 255, 255), (218, 232, 248), (118, 148, 192),
                          coverage=0.56, amount=0.76)
    img = detailed_clouds(img, 83, 128, 325,
                          (255, 254, 248), (224, 236, 249), (86, 118, 168),
                          coverage=0.44, amount=0.88)

    # 3 layered jagged gray rocky alpine mountain ranges (NO city skyline!)
    p1, s1 = _alpine_ridge_profile(84, 466, 118.0, 18)
    img = rock_layer(img, p1, s1, 492, 85,
                     [(0.0, hexc("#6f8096")), (0.5, hexc("#8ea0b5")), (1.0, hexc("#b6c6d8"))],
                     hexc("#a8ceee"), 0.42, strata_scale=11.0)
    p2, s2 = _alpine_ridge_profile(86, 476, 98.0, 20)
    img = rock_layer(img, p2, s2, 500, 87,
                     [(0.0, hexc("#464f5c")), (0.45, hexc("#6a7482")), (0.8, hexc("#939ead")), (1.0, hexc("#c8d1dc"))],
                     hexc("#98bfe0"), 0.24, strata_scale=9.5)
    p3, s3 = _alpine_ridge_profile(88, 488, 64.0, 24)
    img = rock_layer(img, p3, s3, 510, 89,
                     [(0.0, hexc("#2b313a")), (0.5, hexc("#47505c")), (0.85, hexc("#6e7886")), (1.0, hexc("#8c96a4"))],
                     hexc("#7fa2be"), 0.10, strata_scale=7.5)

    # Dense dark pine treeline framing the mountain base
    img = pine_band(img, 90, 496, 20, 46, (18, 46, 24), (28, 72, 34), (58, 112, 52), step=(5, 10))
    img = pine_band(img, 91, 506, 16, 36, (14, 38, 20), (24, 62, 30), (50, 96, 44), step=(4, 9))
    top_blend = 1.0 - smoothstep(4.0, 34.0, yy())
    img = lerp(img, top, top_blend)
    return img, top


def run():
    jobs = [
        ("backdrop_day.png", backdrop_day),
        ("backdrop_daytona.png", backdrop_daytona),
        ("backdrop_canyon.png", backdrop_canyon),
        ("backdrop_twilight.png", backdrop_twilight),
    ]
    if os.path.exists(os.path.join(OUT, "backdrop_night_src.jpg")):
        jobs.append(("backdrop_night.png", backdrop_night))
    for name, fn in jobs:
        img, top = fn()
        img = np.clip(img, 0, 255)
        img[0] = top
        TOP_COLORS[name] = to_hex(img[0, 0])
        save(img, name, "RGB")
    return TOP_COLORS
