"""The one shared picture of the city pieces: colour, normal and "orm" (shade, roughness, metal).

2048 wide, 2560 high, made from code, nothing downloaded. It is a trim sheet: every material is a band that
runs the full width and repeats sideways without a seam. BANDS says where each band is; the pieces in
make_city_bits.py pick their bands by name. Bands marked T are nearly white and take the building's
own colour in the game (shaders/city_bits.gdshader).
"""
import numpy as np

SIZE = 2048  # across
HIGH = 2560
#        name        pixels high   pixels per metre
_ROWS = [("iron", 64, 256), ("steel", 64, 256), ("staves", 192, 192), ("stone", 160, 192),
         ("paint", 144, 192), ("cloth", 80, 192), ("stucco", 160, 192), ("terrazzo", 64, 256),
         ("glassbrick", 192, 320), ("clay", 320, 256), ("louvre", 160, 256), ("roller", 64, 192),
         ("hedge", 128, 192), ("grille", 64, 256), ("copper", 48, 192), ("bronze", 48, 192), ("frieze", 96, 192),
         ("cement", 320, 256), ("breeze", 192, 240)]
BANDS = {}
_y = 0
for _n, _h, _d in _ROWS:
    BANDS[_n] = (_y, _h, _d)
    _y += _h
assert _y == HIGH

rng = np.random.default_rng(1935)


def noise(h, w, beta=1.6, sx=1.0, sy=1.0, seed=0):
    """Cloudy noise 0..1 that repeats in both directions. sx, sy > 1 stretch it that way."""
    r = np.random.default_rng(seed)
    f = np.fft.rfft2(r.standard_normal((h, w)))
    fy = np.fft.fftfreq(h)[:, None] * h * sy * (w / h)
    fx = np.fft.rfftfreq(w)[None, :] * w * sx
    k = np.sqrt(fx * fx + fy * fy)
    k[0, 0] = 1.0
    f = f * k ** (-beta)
    f[0, 0] = 0.0
    n = np.fft.irfft2(f, (h, w))
    n = (n - n.mean()) / (n.std() + 1e-9)
    return np.clip(n * 0.18 + 0.5, 0.0, 1.0)


def smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    if np.ndim(t) == 2 and (np.ndim(a) == 3 or np.ndim(b) == 3 or np.shape(a) == (3,) or np.shape(b) == (3,)):
        t = t[..., None]
    return a * (1.0 - t) + b * t


def rgb(r, g, b):
    return np.array([r, g, b], float) / 255.0


def flat(h, c):
    return np.ones((h, SIZE, 3)) * c


def grid(h):
    return np.meshgrid(np.arange(SIZE) + 0.5, np.arange(h) + 0.5)


# Each band returns: colour (sRGB 0..1), height in pixels, roughness, metal, shade.
def iron(h):
    n, g = noise(h, SIZE, 1.3, seed=1), noise(h, SIZE, 0.7, seed=2)
    rust = smooth(n * 0.75 + g * 0.25, 0.58, 0.72)
    c = mix(flat(h, rgb(50, 52, 54)) * (0.92 + 0.2 * g[..., None]), flat(h, rgb(104, 62, 40)) * (0.75 + 0.6 * g[..., None]), rust * 0.85)
    return c, g * 1.2 - rust * 0.8, 0.52 + 0.35 * rust, 0.55 * (1 - rust), None


def steel(h):
    n, g = noise(h, SIZE, 1.4, seed=3), noise(h, SIZE, 0.6, seed=4)
    c = flat(h, rgb(150, 153, 155)) * (0.85 + 0.22 * n[..., None] + 0.08 * g[..., None])
    c = mix(c, flat(h, rgb(118, 84, 62)), smooth(n, 0.70, 0.85) * 0.55)
    return c, g * 0.8, 0.46 + 0.25 * n, np.full((h, SIZE), 0.6), None


def staves(h):
    """Upright cedar boards with steel hoops, closer together near the bottom. One turn of the tank."""
    x, y = grid(h)
    board = 32.0
    i = np.floor(x / board).astype(int)
    f = x / board - i
    tone = np.random.default_rng(5).random(64)[i % 64]
    grain = noise(h, SIZE, 1.1, sy=16.0, seed=6)
    old = noise(h, SIZE, 1.7, sy=3.0, seed=7)
    c = mix(flat(h, rgb(122, 96, 74)), flat(h, rgb(146, 134, 120)), smooth(old + (tone - 0.5) * 0.5, 0.35, 0.65))
    c = c * (0.72 + 0.42 * grain[..., None]) * (0.84 + 0.28 * tone[..., None])
    gap = 1.0 - smooth(np.minimum(f, 1 - f) * board, 0.4, 2.4)
    c = mix(c, flat(h, rgb(42, 34, 28)), gap * 0.85)
    c = c * (1.0 - 0.35 * smooth(y / h, 0.72, 1.0) * old)[..., None]  # damp at the foot
    height = grain * 2.0 - gap * 4.0
    metal = np.zeros((h, SIZE))
    shade = 1.0 - 0.45 * gap
    for at in (0.055, 0.20, 0.345, 0.475, 0.595, 0.70, 0.795, 0.88, 0.955):
        d = np.abs(y - at * h)
        hoop = 1.0 - smooth(d, 1.6, 2.8)
        c = mix(c, flat(h, rgb(84, 68, 58)) * (0.8 + 0.5 * noise(h, SIZE, 1.2, seed=8)[..., None]), hoop)
        height = height * (1 - hoop) + 4.5 * hoop
        shade = shade * (1.0 - 0.5 * smooth(5.0 - (y - at * h), 0.0, 5.0) * (y > at * h + 2))
        metal = np.maximum(metal, hoop * 0.4)
    return c, height, 0.86 - metal * 0.4, metal, shade


def stone(h):  # T
    n, g, p = noise(h, SIZE, 1.5, seed=9), noise(h, SIZE, 0.45, seed=10), noise(h, SIZE, 0.9, seed=11)
    c = flat(h, rgb(228, 225, 219)) * (0.86 + 0.18 * n[..., None] + 0.07 * g[..., None])
    pit = smooth(p, 0.72, 0.86)
    c = c * (1 - 0.22 * pit[..., None])
    streak = noise(h, SIZE, 1.3, sy=10.0, seed=12)
    c = c * (1 - 0.16 * smooth(streak, 0.58, 0.8)[..., None])
    return c, g * 0.6 - pit * 1.4, 0.80 + 0.12 * g, 0.0, None


def paint(h):  # T: many coats on wood and pressed tin
    n, g = noise(h, SIZE, 1.35, seed=13), noise(h, SIZE, 0.5, seed=14)
    brush = noise(h, SIZE, 0.9, sx=14.0, seed=15)
    c = flat(h, rgb(232, 230, 226)) * (0.88 + 0.14 * n[..., None] + 0.04 * brush[..., None])
    chip = smooth(noise(h, SIZE, 1.05, seed=16), 0.80, 0.83)
    c = mix(c, flat(h, rgb(120, 96, 78)), chip * 0.8)
    dirt = smooth(noise(h, SIZE, 1.4, sy=8.0, seed=17), 0.55, 0.9)
    c = c * (1 - 0.20 * dirt[..., None])
    return c, brush * 0.9 - chip * 2.0, 0.46 + 0.35 * chip + 0.12 * n, 0.0, None


def cloth(h):  # T
    x, y = grid(h)
    weave = 0.5 + 0.25 * np.sin(x * np.pi / 2.0) * np.sin(y * np.pi / 2.0)
    n = noise(h, SIZE, 1.5, seed=18)
    c = flat(h, rgb(226, 223, 214)) * (0.84 + 0.18 * n[..., None] + 0.06 * weave[..., None])
    return c, weave * 0.9 + n * 5.0, np.full((h, SIZE), 0.93), 0.0, None


def stucco(h):  # T
    n, g = noise(h, SIZE, 1.6, seed=19), noise(h, SIZE, 0.35, seed=20)
    drip = noise(h, SIZE, 1.3, sy=10.0, seed=21)
    c = flat(h, rgb(234, 232, 228)) * (0.90 + 0.12 * n[..., None]) * (1 - 0.10 * smooth(drip, 0.58, 0.85)[..., None])
    return c, g * 0.45 + n * 2.0, 0.86 + 0.06 * g, 0.0, None


def terrazzo(h):
    c = flat(h, rgb(206, 196, 184)) * (0.95 + 0.08 * noise(h, SIZE, 1.4, seed=22)[..., None])
    x, y = grid(h)
    r = np.random.default_rng(23)
    chips = [rgb(236, 230, 220), rgb(150, 96, 78), rgb(92, 116, 108), rgb(120, 112, 104), rgb(196, 150, 116)]
    for _ in range(5200):
        cx, cy, s, a = r.random() * SIZE, r.random() * h, r.uniform(0.8, 2.6), r.random() * 3.14
        x0, x1, y0, y1 = int(cx - 4), int(cx + 5), int(cy - 4), int(cy + 5)
        for yy in range(max(0, y0), min(h, y1)):
            for xx in range(x0, x1):
                u, v = xx + 0.5 - cx, yy + 0.5 - cy
                p, q = u * np.cos(a) + v * np.sin(a), v * np.cos(a) - u * np.sin(a)
                if abs(p) / s + abs(q) / (s * 0.6) < 1.0:
                    c[yy, xx % SIZE] = chips[int(a * 100) % 5]
    return c, np.zeros((h, SIZE)), np.full((h, SIZE), 0.30), 0.0, None


def glassbrick(h):
    """Blocks of 0.2 m: 64 pixels, three rows."""
    x, y = grid(h)
    b = 64.0
    u, v = (x % b) / b, (y % b) / b
    e = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v)) * b
    joint = 1.0 - smooth(e, 1.8, 3.4)
    rim = smooth(e, 3.0, 9.0)
    i = (np.floor(x / b) + 7 * np.floor(y / b)).astype(int) % 96
    tone = np.random.default_rng(24).random(96)[i]
    wave = 0.5 + 0.5 * np.sin((u * 3.0 + np.sin(v * 6.283) * 0.10) * 6.283 * 1.5)
    c = mix(flat(h, rgb(122, 160, 156)), flat(h, rgb(196, 222, 216)), 0.25 + 0.45 * wave * rim + 0.3 * tone)
    c = c * (0.72 + 0.28 * rim)[..., None]
    c = mix(c, flat(h, rgb(214, 210, 200)), joint)
    height = (1 - joint) * (3.0 + rim * 2.0 + wave * rim * 1.6)
    return c, height, 0.10 + 0.75 * joint, 0.0, 1 - 0.35 * joint


def clay(h):
    """Barrel tiles: 64 wide, 80 high, four courses. Rows go down the slope."""
    x, y = grid(h)
    tw, th = 64.0, 80.0
    row = np.floor(y / th).astype(int)
    u = (x % tw) / tw
    v = (y % th) / th  # 0 at the top of a course, 1 at its lower lip
    col = np.floor(x / tw).astype(int)
    r = np.random.default_rng(25).random((8, 64))
    tone = r[row % 8, col % 64]
    barrel = np.sqrt(np.clip(1.0 - (np.abs(u - 0.5) / 0.34) ** 2, 0, 1))
    trough = np.clip(np.abs(u - 0.5) - 0.34, 0, 1) / 0.16
    n, g = noise(h, SIZE, 1.3, seed=26), noise(h, SIZE, 0.6, seed=27)
    pal = np.stack([rgb(196, 106, 66), rgb(178, 88, 56), rgb(210, 134, 90), rgb(160, 82, 58), rgb(204, 120, 74)])
    c = pal[(tone * 4.999).astype(int)] * (0.80 + 0.24 * n[..., None] + 0.10 * g[..., None])
    c = mix(c, flat(h, rgb(116, 110, 92)), smooth(n, 0.62, 0.86) * 0.5)  # lichen
    lip = 1.0 - smooth((1 - v) * th, 0.0, 3.0)
    under = 1.0 - smooth(v * th, 0.0, 12.0)
    shade = (0.42 + 0.58 * smooth(barrel, 0.0, 0.55)) * (1 - 0.55 * under)
    height = barrel * 15.0 + v * 7.0 - lip * 3.0
    c = c * (0.72 + 0.28 * smooth(barrel, 0.0, 0.5))[..., None]
    return c, height, 0.80 + 0.1 * g, 0.0, shade


def cement(h):
    """The same tiles in white cement, as South Florida's houses of the 1960s have them, grey with age."""
    c, height, rough, metal, shade = clay(h)
    lum = c.mean(2, keepdims=True)
    n = noise(h, SIZE, 1.3, seed=41)
    c = np.clip(lum * 1.62, 0, 0.93) * rgb(246, 240, 226)
    c = mix(c, c * rgb(150, 146, 132) * 1.25, smooth(n, 0.50, 0.80) * 0.75)
    return c, height, rough, metal, shade


def breeze(h):  # T: pierced blocks of 0.4 m, two rows: a ring with a leaf in each corner
    x, y = grid(h)
    b = 96.0
    u, v = np.abs((x % b) - b / 2) / (b / 2), np.abs((y % b) - b / 2) / (b / 2)
    d = np.hypot(u, v)
    ring = (d > 0.46) & (d < 0.70)
    rim = np.maximum(u, v) > 0.85
    bars = np.minimum(u, v) < 0.10
    solid = ring | rim | (bars & (d >= 0.60))
    joint = np.maximum(u, v) > 0.975
    n = noise(h, SIZE, 1.3, seed=42)
    c = flat(h, rgb(232, 230, 222)) * (0.86 + 0.16 * n[..., None])
    c = np.where(solid[..., None], c, rgb(112, 106, 94) * (0.7 + 0.8 * v[..., None]))
    c = np.where(joint[..., None], c * 0.72, c)
    return c, np.where(solid, 3.5, 0.0) - joint * 2.0, np.full((h, SIZE), 0.85), 0.0, np.where(solid, 1.0, 0.75)


def louvre(h):  # T: one shutter leaf per 128 pixels
    x, y = grid(h)
    w = 128.0
    u = x % w
    stile = np.minimum(u, w - u)
    frame = (stile < 13) | (y < 12) | (y > h - 14) | (np.abs(y - h * 0.52) < 6)
    s = (y % 9.0) / 9.0
    c = flat(h, rgb(228, 226, 220)) * (0.90 + 0.12 * noise(h, SIZE, 1.3, seed=28)[..., None])
    height = np.where(frame, 7.0, s * 5.0)
    shade = np.where(frame, 1.0, 0.45 + 0.55 * s)
    gap = stile < 1.6
    shade = np.where(gap, 0.3, shade)
    height = np.where(gap, 0.0, height)
    return c * np.where(frame, 1.0, 0.80 + 0.2 * s)[..., None], height, np.full((h, SIZE), 0.5), 0.0, shade


def roller(h):  # T
    x, y = grid(h)
    s = np.cos(y / 8.0 * 2 * np.pi)
    n = noise(h, SIZE, 1.4, seed=29)
    c = flat(h, rgb(206, 208, 208)) * (0.82 + 0.10 * s[..., None] + 0.20 * n[..., None])
    c = mix(c, flat(h, rgb(128, 92, 66)), smooth(noise(h, SIZE, 1.2, sy=5.0, seed=30), 0.66, 0.85) * 0.55)
    return c, s * 1.6, np.full((h, SIZE), 0.5), 0.35, 0.85 + 0.15 * s


def hedge(h):
    """Small clipped leaves, in layers from dark to light."""
    c = flat(h, rgb(28, 40, 20))
    height = np.zeros((h, SIZE))
    shade = np.full((h, SIZE), 0.35)
    r = np.random.default_rng(31)
    for layer in range(4):
        for _ in range(2600):
            cx, cy, s, a = r.random() * SIZE, r.random() * h, r.uniform(3.2, 5.6), r.random() * 6.283
            R = int(s + 2)
            xs = np.arange(int(cx) - R, int(cx) + R + 1)
            ys = np.arange(int(cy) - R, int(cy) + R + 1)
            U, V = np.meshgrid(xs + 0.5 - cx, ys + 0.5 - cy)
            p, q = U * np.cos(a) + V * np.sin(a), V * np.cos(a) - U * np.sin(a)
            m = (p / s) ** 2 + (q / (s * 0.5)) ** 2 < 1.0
            col = mix(rgb(52, 78, 32), rgb(112, 142, 62), np.clip(layer / 3.0 * 0.8 + r.uniform(-0.15, 0.25), 0, 1))
            yy, xx = np.nonzero(m)
            Y, X = ys[yy] % h, xs[xx] % SIZE
            c[Y, X] = col * (0.86 + 0.28 * (np.abs(q[yy, xx]) > 0.4))[:, None]
            height[Y, X] = layer * 2.2 + q[yy, xx] * 0.5
            shade[Y, X] = 0.45 + layer * 0.18
    return c, height, np.full((h, SIZE), 0.62), 0.0, np.clip(shade, 0, 1)


def grille(h):
    x, y = grid(h)
    s = (y % 8.0) / 8.0
    edge = (x % 160.0 < 6) | (y < 5) | (y > h - 5)
    c = flat(h, rgb(188, 188, 180)) * np.where(edge, 1.0, 0.42 + 0.55 * s)[..., None] * (0.86 + 0.2 * noise(h, SIZE, 1.4, seed=32)[..., None])
    return c, np.where(edge, 4.0, s * 3.5), np.full((h, SIZE), 0.55), 0.2, np.where(edge, 1.0, 0.4 + 0.6 * s)


def copper(h):
    n, g = noise(h, SIZE, 1.3, seed=33), noise(h, SIZE, 0.7, seed=34)
    c = mix(flat(h, rgb(94, 146, 128)), flat(h, rgb(126, 176, 156)), n) * (0.85 + 0.2 * g[..., None])
    c = mix(c, flat(h, rgb(96, 76, 58)), smooth(n, 0.66, 0.82) * 0.6)
    return c, g, 0.72, 0.1, None


def bronze(h):
    n = noise(h, SIZE, 1.2, sx=5.0, seed=35)
    c = mix(flat(h, rgb(108, 84, 54)), flat(h, rgb(166, 130, 82)), n)
    return c, n, 0.34 + 0.2 * n, 0.85, None


def frieze(h):  # T: pressed panels with a round boss, one every 0.6 m
    x, y = grid(h)
    w = SIZE / 18.0
    u, v = (x % w) - w / 2, y - h / 2
    e = np.minimum(w / 2 - np.abs(u), h / 2 - np.abs(v))
    groove = smooth(e, 7, 10) * (1 - smooth(e, 13, 16))
    d = np.sqrt(u * u + v * v)
    boss = np.sqrt(np.clip(1 - (d / 19.0) ** 2, 0, 1))
    petal = 0.5 + 0.5 * np.cos(np.arctan2(v, u) * 8)
    ring = smooth(d, 21, 24) * (1 - smooth(d, 27, 30))
    height = 3.0 - groove * 5.0 + boss * (6.0 + 3.0 * petal) + ring * 4.0
    c = flat(h, rgb(232, 230, 226)) * (0.88 + 0.14 * noise(h, SIZE, 1.35, seed=36)[..., None])
    return c, height, np.full((h, SIZE), 0.52), 0.0, 1.0 - 0.45 * groove - 0.25 * (smooth(d, 18, 21) * (1 - smooth(d, 21, 24)))


def build():
    """colour, normal (OpenGL, green up), orm: float arrays 0..1, row 0 at the top."""
    colour, normal, orm = (np.zeros((HIGH, SIZE, 3)) for _ in range(3))
    for name, (y0, h, _) in BANDS.items():
        c, z, rough, metal, shade = globals()[name](h)
        z = np.asarray(z, float)
        dx = (np.roll(z, -1, 1) - np.roll(z, 1, 1)) * 0.5
        dy = np.gradient(z, axis=0)
        n = np.dstack([-dx * 0.5, dy * 0.5, np.ones_like(z)])
        n /= np.linalg.norm(n, axis=2, keepdims=True)
        s = slice(y0, y0 + h)
        colour[s] = np.clip(c, 0.0, 0.96)
        normal[s] = n * 0.5 + 0.5
        orm[s, :, 0] = 1.0 if shade is None else shade
        orm[s, :, 1] = rough
        orm[s, :, 2] = metal
    return colour, normal, np.clip(orm, 0.0, 1.0)


if __name__ == "__main__":
    import sys
    from PIL import Image
    for part, a in zip(("albedo", "normal", "orm"), build()):
        Image.fromarray((a * 255 + 0.5).astype("uint8")).save("%s/%s.png" % (sys.argv[1], part))
