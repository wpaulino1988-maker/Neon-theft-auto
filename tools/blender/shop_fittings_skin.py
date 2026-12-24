"""The picture on everything inside the garages and the pawn shop: bands that repeat sideways, made here.
Bands marked T are nearly white and are tinted by the colour in the model's corners."""
import numpy as np

import city_bits_skin as base
from city_bits_skin import mix, rgb, smooth

SIZE = 1024
HIGH = SIZE  # make_city_bits asks for it since its own picture is not square
#        name       pixels high  pixels per metre
_ROWS = [("rubber", 64, 200), ("tread", 96, 400), ("metal", 128, 128), ("steel", 96, 128), ("wood", 160, 200),
         ("card", 96, 200), ("label", 192, 400), ("plastic", 64, 128), ("peg", 96, 200), ("dark", 32, 128)]
BANDS = {}
_y = 0
for _n, _h, _d in _ROWS:
    BANDS[_n] = (_y, _h, _d)
    _y += _h
assert _y == SIZE


def noise(h, beta=1.6, sx=1.0, sy=1.0, seed=0):
    return base.noise(h, SIZE, beta, sx, sy, seed)


def flat(h, c):
    return np.broadcast_to(np.asarray(c, float), (h, SIZE, 3)).copy()


def grid(h):
    return np.meshgrid(np.arange(SIZE), np.arange(h))


def rubber(h):
    x, y = grid(h)
    g = noise(h, 0.8, seed=41)
    line = 0.5 + 0.5 * np.cos(y * 0.9)
    dust = smooth(noise(h, 1.5, seed=42), 0.52, 0.8)
    return mix(flat(h, rgb(30, 30, 31)) * (0.85 + 0.3 * g[..., None]), flat(h, rgb(92, 86, 78)), dust * 0.35), line * 0.35 + g * 0.3, 0.80, 0.0


def tread(h):
    x, y = grid(h)
    row = (y // 16).astype(int)
    u = (x + row * 13) % 32
    v = y % 16
    groove = np.maximum(smooth(4.0 - u, 0, 3), smooth(3.0 - v, 0, 2))
    zig = smooth(2.0 - np.abs((u - 16) + 4 * np.sin(v * 0.4)), 0, 2)
    cut = np.clip(np.maximum(groove, zig * 0.7), 0, 1)
    g = noise(h, 0.8, seed=43)
    return flat(h, rgb(34, 34, 35)) * (0.75 + 0.4 * g[..., None]) * (1 - 0.65 * cut[..., None]), (1 - cut) * 2.2, 0.86, 0.0


def metal(h):  # T: tool paint with chips and grease
    g, n = noise(h, 0.7, seed=44), noise(h, 1.4, seed=45)
    chip = smooth(noise(h, 1.0, seed=46), 0.72, 0.78)
    scratch = smooth(noise(h, 0.4, sx=0.05, sy=3.0, seed=47), 0.74, 0.80)
    grease = smooth(n, 0.60, 0.85)
    c = flat(h, (0.86, 0.86, 0.86)) * (0.94 + 0.1 * g[..., None])
    c = mix(c, flat(h, (0.30, 0.29, 0.28)), np.clip(chip + scratch * 0.5, 0, 1) * 0.8)
    c = mix(c, c * 0.42, grease * 0.6)
    return c, g * 0.2 - chip * 0.8, 0.38 + 0.30 * grease + 0.2 * chip, 0.15 + 0.5 * chip


def steel(h):
    g = noise(h, 0.5, sx=0.04, sy=2.5, seed=48)
    n = noise(h, 1.5, seed=49)
    return flat(h, rgb(168, 170, 172)) * (0.70 + 0.45 * g[..., None]) * (0.80 + 0.35 * n[..., None]), g * 0.5, 0.34 + 0.2 * n, 0.9


def wood(h):  # T: an old bench top
    x, y = grid(h)
    grain = noise(h, 1.1, sx=0.05, sy=2.5, seed=50)
    ring = 0.5 + 0.5 * np.cos((y + 26 * noise(h, 1.8, sx=0.15, seed=51)) * 0.55)
    gap = smooth(2.0 - (y % 53), 0, 2)
    oil = smooth(noise(h, 1.5, seed=52), 0.55, 0.78)
    c = flat(h, (0.80, 0.70, 0.56)) * (0.70 + 0.32 * grain[..., None] + 0.16 * ring[..., None])
    c = mix(c, c * 0.35, np.clip(gap + oil * 0.65, 0, 1))
    return c, grain * 0.6 - gap * 2.0, 0.66 - 0.25 * oil, 0.0


def card(h):
    x, y = grid(h)
    n = noise(h, 1.2, seed=53)
    flute = 0.5 + 0.5 * np.cos(x * 2 * np.pi / 8)
    tape = smooth(9.0 - np.abs(y - h * 0.5), 0, 1.5)
    c = flat(h, rgb(176, 134, 88)) * (0.82 + 0.25 * n[..., None] + 0.03 * flute[..., None])
    return mix(c, flat(h, rgb(196, 164, 118)), tape * 0.75), flute * 0.15 + tape * 0.3, 0.85 - 0.4 * tape, 0.0


_INKS = [((168, 30, 26), (238, 226, 200)), ((22, 62, 120), (240, 196, 40)), ((24, 92, 58), (238, 236, 226)), ((226, 150, 30), (40, 30, 26)),
         ((34, 34, 38), (214, 60, 40)), ((210, 206, 196), (30, 90, 130)), ((96, 40, 110), (244, 210, 90)), ((14, 120, 130), (246, 240, 226))]


def label(h):  # eight makes nobody has heard of, 0.32 m each at true size
    x, y = grid(h)
    c = np.zeros((h, SIZE, 3))
    v = y / h
    for i, (a, b) in enumerate(_INKS):
        u = (x - i * 128) / 128.0
        on = (u >= 0) & (u < 1)
        ink = np.zeros((h, SIZE))
        if i % 4 == 0:
            ink = smooth(0.30 - np.hypot((u - 0.5), (v - 0.36) * 1.5), 0, 0.02) - smooth(0.20 - np.hypot(u - 0.5, (v - 0.36) * 1.5), 0, 0.02)
        elif i % 4 == 1:
            ink = smooth(0.12 - np.abs(v - 0.34 - 0.35 * (u - 0.5)), 0, 0.01)
        elif i % 4 == 2:
            ink = smooth(0.30 - np.abs(u - 0.5) - np.abs(v - 0.36) * 1.5, 0, 0.02)
        else:
            ink = ((v > 0.16) & (v < 0.54) & (((u * 8).astype(int) % 2) == 0)).astype(float)
        for k, (w0, w1) in enumerate(((0.16, 0.84), (0.24, 0.70), (0.20, 0.62))):  # lines of small print
            ink = np.maximum(ink, ((np.abs(v - (0.70 + 0.08 * k)) < 0.022) & (u > w0) & (u < w1) & (((x * (5 + k)) // 11) % 4 != 0)).astype(float))
        edge = np.maximum(smooth(0.03 - v, 0, 0.01), smooth(v - 0.965, 0, 0.01))
        col = mix(flat(h, rgb(*a)), flat(h, rgb(*b)), np.clip(ink + edge, 0, 1))
        c[on] = col[on]
    return c * (0.88 + 0.2 * noise(h, 1.2, seed=54)[..., None]), noise(h, 1.0, seed=55) * 0.1, 0.42, 0.0


def plastic(h):  # T
    g = noise(h, 0.9, seed=56)
    return flat(h, (0.88, 0.88, 0.88)) * (0.92 + 0.14 * g[..., None]), g * 0.15, 0.45, 0.0


def peg(h):
    x, y = grid(h)
    d = np.hypot((x % 8) - 3.5, (y % 8) - 3.5)
    hole = smooth(2.2 - d, 0, 1.0)
    return flat(h, rgb(142, 112, 80)) * (0.85 + 0.25 * noise(h, 1.3, seed=57)[..., None]) * (1 - 0.8 * hole[..., None]), -hole, 0.75, 0.0


def dark(h):
    return flat(h, rgb(16, 16, 18)), np.zeros((h, SIZE)), 0.7, 0.0


def build():
    alb, nor, orm = np.zeros((SIZE, SIZE, 3)), np.zeros((SIZE, SIZE, 3)), np.zeros((SIZE, SIZE, 3))
    for name, h, _ in _ROWS:
        y0 = BANDS[name][0]
        c, bump, rough, met = globals()[name](h)
        gy, gx = np.gradient(np.pad(np.asarray(bump, float), ((0, 0), (2, 2)), "wrap"))
        gx, gy = gx[:, 2:-2], gy[:, 2:-2]
        n = np.stack([-gx * 0.9, gy * 0.9, np.ones_like(gx)], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        alb[y0:y0 + h] = np.clip(c, 0, 1)
        nor[y0:y0 + h] = n * 0.5 + 0.5
        orm[y0:y0 + h, :, 0] = 1.0
        orm[y0:y0 + h, :, 1] = np.clip(rough, 0.05, 1)
        orm[y0:y0 + h, :, 2] = np.clip(met, 0, 1)
    return alb, nor, orm
