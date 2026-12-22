"""Shared helpers for THUNDERDRIVE 500 procedural textures.

All noise is generated with wrap-around filtering so it tiles seamlessly.
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "textures")
PIXEL_FONT = os.path.join(ROOT, "assets", "fonts", "PressStart2P-Regular.ttf")

# Display fonts (system). Fallbacks keep the script working without extras.
_FONT_CANDIDATES = {
    "black_italic": ["/usr/share/fonts/truetype/roboto/unhinted/RobotoTTF/Roboto-BlackItalic.ttf",
                     "/usr/share/fonts/truetype/liberation/LiberationSans-BoldItalic.ttf",
                     "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"],
    "black": ["/usr/share/fonts/truetype/roboto/unhinted/RobotoTTF/Roboto-Black.ttf",
              "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"],
    "condensed": ["/usr/share/fonts/opentype/bebas-neue/BebasNeue-Bold.otf",
                  "/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf",
                  "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"],
    "spartan": ["/usr/share/fonts/opentype/league-spartan/LeagueSpartan-Black.otf",
                "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"],
    "sans_bold": ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"],
    "serif_bold": ["/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"],
    "pixel": [PIXEL_FONT],
}


def font(kind, size):
    for p in _FONT_CANDIDATES[kind]:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def rng(seed):
    return np.random.default_rng(seed)


def save(arr_or_img, name, mode=None):
    os.makedirs(OUT, exist_ok=True)
    if isinstance(arr_or_img, Image.Image):
        img = arr_or_img
    else:
        a = np.clip(np.asarray(arr_or_img, dtype=np.float64), 0, 255).round().astype(np.uint8)
        img = Image.fromarray(a)
    if mode:
        img = img.convert(mode)
    path = os.path.join(OUT, name)
    img.save(path, optimize=True)
    print("wrote", name, img.size, img.mode)
    return path


# ---------------------------------------------------------------- noise
def pnoise(h, w, sigma, seed, aniso=None):
    """Tileable gaussian-filtered noise, zero mean / unit std.
    sigma: scalar or (sy, sx)."""
    r = rng(seed)
    n = r.standard_normal((h, w))
    s = sigma if aniso is None else aniso
    n = ndimage.gaussian_filter(n, s, mode="wrap")
    n -= n.mean()
    sd = n.std()
    return n / (sd if sd > 1e-9 else 1)


def fbm(h, w, sigmas, seed, weights=None):
    """Sum of tileable noise octaves, normalised to 0..1."""
    if weights is None:
        weights = [0.5 ** i for i in range(len(sigmas))]
    acc = np.zeros((h, w))
    for i, (s, wt) in enumerate(zip(sigmas, weights)):
        acc += wt * pnoise(h, w, s, seed + 101 * i)
    acc -= acc.min()
    return acc / max(acc.max(), 1e-9)


def pnoise1d(n, sigma, seed):
    r = rng(seed)
    v = ndimage.gaussian_filter1d(r.standard_normal(n), sigma, mode="wrap")
    v -= v.mean()
    return v / max(v.std(), 1e-9)


def fbm1d(n, sigmas, seed, weights=None):
    if weights is None:
        weights = [0.5 ** i for i in range(len(sigmas))]
    acc = np.zeros(n)
    for i, (s, wt) in enumerate(zip(sigmas, weights)):
        acc += wt * pnoise1d(n, s, seed + 37 * i)
    return acc


# ---------------------------------------------------------------- colour
def hexc(s):
    s = s.lstrip("#")
    return np.array([int(s[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float64)


def to_hex(c):
    c = np.clip(np.round(c), 0, 255).astype(int)
    return "#%02x%02x%02x" % tuple(c[:3])


def lerp(a, b, t):
    t = np.asarray(t, dtype=np.float64)
    a = np.asarray(a, dtype=np.float64)
    b = np.asarray(b, dtype=np.float64)
    if t.ndim > 0 and a.ndim > 0:
        t = t[..., None]
    return a + (b - a) * t


def gradient_stops(t, stops):
    """t: array 0..1; stops: list of (pos, rgb). Returns (...,3)."""
    t = np.asarray(t, dtype=np.float64)
    pos = np.array([p for p, _ in stops])
    cols = np.array([np.asarray(c, dtype=np.float64) for _, c in stops])
    out = np.zeros(t.shape + (3,))
    for ch in range(3):
        out[..., ch] = np.interp(t, pos, cols[:, ch])
    return out


def smoothstep(e0, e1, x):
    t = np.clip((np.asarray(x, dtype=np.float64) - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def composite(dst, src_rgb, alpha):
    """dst (h,w,3) float, src (h,w,3) or (3,), alpha (h,w)."""
    a = np.clip(alpha, 0, 1)[..., None]
    return dst * (1 - a) + np.asarray(src_rgb) * a


BAYER4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0


def bayer(n):
    m = np.array([[0]])
    while m.shape[0] < n:
        k = m.shape[0]
        m = np.block([[4 * m, 4 * m + 2], [4 * m + 3, 4 * m + 1]])
    return (m + 0.5) / (m.size)


def dither_tile(h, w, n=4):
    b = bayer(n)
    return np.tile(b, (h // n + 1, w // n + 1))[:h, :w]


def banded_gradient(t, stops, bands, h, w, n=4):
    """Quantise a 0..1 field into `bands` levels with ordered dithering,
    then map through colour stops (16-bit style banding)."""
    d = dither_tile(h, w, n)
    q = np.floor(t * bands + d - 0.5 + 0.5)
    q = np.clip(q, 0, bands) / bands
    return gradient_stops(q, stops)


def quantize(img, levels=32):
    step = 256 / levels
    return np.floor(img / step) * step + step / 2


# ---------------------------------------------------------------- shading
def normals_from_height(z, strength=1.0, wrap=False):
    mode = "wrap" if wrap else "nearest"
    gx = ndimage.sobel(z, axis=1, mode=mode) / 8.0 * strength
    gy = ndimage.sobel(z, axis=0, mode=mode) / 8.0 * strength
    n = np.stack([-gx, -gy, np.ones_like(z)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n


def lambert(n, light=(-0.5, -0.7, 0.6)):
    l = np.array(light, dtype=np.float64)
    l /= np.linalg.norm(l)
    return np.clip((n * l).sum(-1), 0, 1)


def blur(a, s, wrap=False):
    if a.ndim == 3:
        return np.stack([ndimage.gaussian_filter(a[..., c], s, mode="wrap" if wrap else "nearest")
                         for c in range(a.shape[2])], -1)
    return ndimage.gaussian_filter(a, s, mode="wrap" if wrap else "nearest")


# ---------------------------------------------------------------- images
def upscale(img, k):
    return img.resize((img.width * k, img.height * k), Image.NEAREST)


def text_size(draw, text, f, stroke=0):
    b = draw.textbbox((0, 0), text, font=f, stroke_width=stroke)
    return b[2] - b[0], b[3] - b[1], b[0], b[1]


def text_mask(text, f, pad=0, stroke=0):
    """Return an 'L' image tightly containing the text (with optional padding)."""
    tmp = Image.new("L", (10, 10))
    d = ImageDraw.Draw(tmp)
    w, h, ox, oy = text_size(d, text, f, stroke)
    im = Image.new("L", (w + 2 * pad, h + 2 * pad), 0)
    ImageDraw.Draw(im).text((pad - ox, pad - oy), text, font=f, fill=255,
                            stroke_width=stroke, stroke_fill=255)
    return im


def dilate_mask(m, r):
    """m: float/bool array; circular dilation radius r (pixels)."""
    if r <= 0:
        return m.astype(np.float64)
    y, x = np.ogrid[-r:r + 1, -r:r + 1]
    k = (x * x + y * y) <= r * r + 0.5
    return ndimage.grey_dilation(m.astype(np.float64), footprint=k)


def dilate_square(m, r):
    if r <= 0:
        return m.astype(np.float64)
    return ndimage.grey_dilation(m.astype(np.float64), size=(2 * r + 1, 2 * r + 1))


def shear_x(arr, k, fill=0):
    """Shear an (h,w[,c]) array horizontally: row y shifted by k*(h-y)."""
    h, w = arr.shape[:2]
    extra = int(abs(k) * h) + 2
    out = np.full((h, w + extra) + arr.shape[2:], fill, dtype=arr.dtype)
    for y in range(h):
        s = int(round(k * (h - 1 - y)))
        out[y, s:s + w] = arr[y]
    return out


def paste_rgba(base, overlay, xy):
    """Alpha-composite overlay (PIL RGBA) onto base (PIL RGBA) at xy."""
    tmp = Image.new("RGBA", base.size, (0, 0, 0, 0))
    tmp.paste(overlay, xy)
    return Image.alpha_composite(base, tmp)


def wrap_draw(draw_fn, W):
    """Call draw_fn(offset) for offsets -W, 0, W so shapes wrap horizontally."""
    for off in (-W, 0, W):
        draw_fn(off)
