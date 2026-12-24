#!/usr/bin/env python3
"""Paint on walls, one sheet: three murals, four faded adverts and two bait shop signs that Will made
with ChatGPT (on flat green, #00FF00), and one mural and eight Old Town signs drawn here from code.

    python3 tools/signs/make_wall_art.py <folder with the fonts> <out folder> <folder with Will's pictures>

Fonts (SIL Open Font License, github.com/google/fonts): Alfa Slab One, Lobster, Rye, Anton, Limelight,
Bungee, Staatliches, Pacifico, Shrikhand, Chango, Righteous, Bebas Neue.
Writes wall_art_4k.png (4096) and wall_art.png (2048). Alpha is how much paint is left on the wall,
never quite 0 (Godot repaints clear pixels). Where each one is: PLACES.
"""
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONTS, OUT = sys.argv[1], sys.argv[2]
W, H = 1024, 2048
S = 2  # drawn at twice the size


def font(name, size):
    return ImageFont.truetype(f"{FONTS}/{name}-Regular.ttf", int(size))


def bez(p, n=60):
    p = np.array(p, float)
    t = np.linspace(0, 1, n)[:, None]
    while len(p.shape) == 2 and len(p) > 1:
        pts = [np.repeat(q[None], n, 0) for q in p]
        while len(pts) > 1:
            pts = [a * (1 - t) + b * t for a, b in zip(pts, pts[1:])]
        return pts[0]


def path(*segs):
    return np.concatenate([bez(s) for s in segs])


class Art:
    def __init__(self, w, h, bg):
        self.w, self.h = w, h
        self.im = Image.new("RGB", (w * S, h * S), bg)
        self.d = ImageDraw.Draw(self.im)

    def poly(self, pts, c):
        self.d.polygon([(float(x) * S, float(y) * S) for x, y in pts], fill=c)

    def disc(self, x, y, r, c):
        self.d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=c)

    def ribbon(self, pts, w0, w1, c, mid=None):
        pts = np.asarray(pts, float)
        t = np.linspace(0, 1, len(pts))
        w = (w0 * (1 - t) + w1 * t) if mid is None else (w0 * (1 - t) ** 2 + 2 * mid * t * (1 - t) + w1 * t * t)
        g = np.gradient(pts, axis=0)
        n = np.stack([-g[:, 1], g[:, 0]], 1) / (np.hypot(g[:, 0], g[:, 1])[:, None] + 1e-6)
        self.poly(np.concatenate([pts + n * w[:, None] / 2, (pts - n * w[:, None] / 2)[::-1]]), c)

    def leaf(self, x, y, long, wide, turn, c, rib=None, veins=0, vein=None):
        t = np.linspace(0, 1, 40)
        half = wide / 2 * np.sin(np.pi * t ** 0.8)
        a = np.array([math.cos(turn), math.sin(turn)])
        b = np.array([-a[1], a[0]])
        mid = np.array([x, y]) + a * (t * long)[:, None] + b * (np.sin(t * math.pi) * wide * 0.10)[:, None]
        self.poly(np.concatenate([mid + b * half[:, None], (mid - b * half[:, None])[::-1]]), c)
        if vein:
            for i in range(1, veins + 1):
                u = i / (veins + 1)
                k = int(u * 39)
                for s in (-1, 1):
                    self.ribbon(bez([mid[k], mid[k] + a * long * 0.10 + b * s * half[k] * 0.9], 8), 5, 2, vein)
        if rib:
            self.ribbon(mid, 9, 2, rib)

    def fan(self, x, y, r, a0, a1, n, c1, c2):
        """Palmetto: narrow blades from one point."""
        for i in range(n):
            t = a0 + (a1 - a0) * (i + 0.5) / n
            self.leaf(x, y, r * (0.86 + 0.14 * math.sin(i * 2.1)), r * 0.16, t, c1 if i % 2 else c2)

    def text(self, s, x, y, name, size, c, fit=None, shadow=None, off=(5, 6), arc=0.0, track=0):
        f = font(name, size * S)
        wide = f.getlength(s) + track * S * (len(s) - 1)
        if fit and wide > fit * S:
            f = font(name, size * S * fit * S / wide)
            wide = f.getlength(s) + track * S * (len(s) - 1)
        for dx, dy, col in ([(off[0], off[1], shadow)] if shadow else []) + [(0, 0, c)]:
            px = x * S - wide / 2 + dx * S
            for ch in s:
                cw = f.getlength(ch)
                u = (px + cw / 2 - x * S) / max(wide / 2, 1)
                self.d.text((px, y * S + dy * S + arc * S * u * u), ch, font=f, fill=col, anchor="ls")
                px += cw + track * S

    def done(self):
        return self.im.resize((self.w, self.h), Image.LANCZOS)


# ------------------------------------------------------------------ murals, bottom part first in view

def garden():
    a = Art(W, H, "#141a3a")
    rnd = random.Random(8)
    for i in range(70):
        x, y = rnd.uniform(-60, 1080), rnd.uniform(-60, 2100)
        c = rnd.choice(["#1c3f5e", "#174d57", "#1f2d63", "#25636a"])
        a.leaf(x, y, rnd.uniform(260, 430), rnd.uniform(90, 150), rnd.uniform(0, 6.28), c, rib="#2f7f86", veins=6, vein="#2a6d78")
    for x, y, long, wide, t, c in ((90, 1980, 620, 250, -1.15, "#15917a"), (930, 2010, 700, 270, -2.0, "#1aa088"), (60, 1230, 520, 210, -0.7, "#0f7b6b"), (980, 1180, 560, 230, 3.6, "#15917a"), (520, 640, 520, 210, -1.9, "#1aa088"), (180, 520, 430, 190, -1.0, "#0f7b6b"), (900, 420, 480, 200, -2.4, "#15917a")):
        a.leaf(x + 12, y + 14, long, wide, t, "#0b1028")
        a.leaf(x, y, long, wide, t, c, rib="#c8f0cf", veins=8, vein="#5fd0ab")

    def hibiscus(x, y, r, c, light, deep):
        for k, (rr, col) in enumerate(((1.05, "#0b1028"), (1.0, c))):
            for i in range(5):
                t = i * 1.2566 + 0.3
                cx, cy = x + math.cos(t) * r * 0.55 + (12 if k == 0 else 0), y + math.sin(t) * r * 0.55 + (14 if k == 0 else 0)
                q = [(cx + math.cos(u) * r * 0.52 * rr * (1 + 0.05 * math.sin(u * 9 + i)), cy + math.sin(u) * r * 0.50 * rr * (1 + 0.05 * math.sin(u * 9 + i))) for u in np.linspace(0, 6.283, 70)]
                a.poly(q, col if k == 0 or i % 2 else light)
        for i in range(5):
            t = i * 1.2566 + 0.3
            for s in (-0.32, -0.12, 0.10, 0.30):
                a.ribbon(bez([(x, y), (x + math.cos(t + s) * r * 0.45, y + math.sin(t + s) * r * 0.45), (x + math.cos(t + s * 1.3) * r * 0.92, y + math.sin(t + s * 1.3) * r * 0.92)], 14), 13, 2, deep)
        a.disc(x, y, r * 0.20, deep)
        tip = (x + r * 0.72, y - r * 0.55)
        a.ribbon(bez([(x, y), (x + r * 0.30, y - r * 0.40), tip], 20), 24, 15, "#ffe08a")
        for i in range(9):
            a.disc(tip[0] - r * 0.03 * i + rnd.uniform(-18, 18), tip[1] + r * 0.022 * i + rnd.uniform(-18, 18), 10, "#ffb52e")

    hibiscus(420, 1420, 380, "#e8315b", "#f4577a", "#8e123f")
    hibiscus(770, 1830, 250, "#f7892f", "#ffa94d", "#b6421a")
    hibiscus(190, 1850, 200, "#f25a9a", "#ff86b6", "#98205f")
    hibiscus(770, 880, 270, "#f9c74f", "#ffdc80", "#d9622b")
    hibiscus(250, 830, 180, "#e8315b", "#f4577a", "#8e123f")
    hibiscus(480, 230, 260, "#f25a9a", "#ff86b6", "#98205f")
    return a.done()


# ------------------------------------------------------------------ boards, 1024 x 512

BW, BH = 1024, 512


def adverts():
    out = []

    def new(bg, edge=None):
        a = Art(BW, BH, bg)
        if edge:
            a.d.rectangle([20 * S, 20 * S, (BW - 20) * S, (BH - 20) * S], outline=edge, width=9 * S)
        return a
    # Old Town: brush and enamel on plaster, brighter and younger
    teal, rose, sun, sky, blue = "#0f6e70", "#c23b4b", "#f2b134", "#8fcfd0", "#1d4e8f"
    a = new(sun, rose)
    a.text("Café Busted", 512, 260, "Lobster", 210, rose, fit=880, shadow="#7a1f2a")
    a.text("CON LECHE, SIN DINERO", 512, 400, "BebasNeue", 104, blue, fit=860, track=4)
    out.append(a)
    a = new("#5b2415", sun)
    a.text("CUBA-ISH CIGARS", 512, 250, "Rye", 150, sun, fit=880)
    a.text("Hand rolled. By hands.", 512, 400, "Lobster", 104, "#f3e2bd", fit=820)
    out.append(a)
    a = new(teal)
    for i in range(5):  # a run of dominoes
        x = 110 + i * 175
        a.d.rounded_rectangle([x * S, 300 * S, (x + 105) * S, 480 * S], 14 * S, fill="#f8f0dc")
        a.d.rectangle([(x + 10) * S, 386 * S, (x + 95) * S, 392 * S], fill="#1c1c22")
        for q, n in ((343, i + 1), (435, 6 - i)):
            for k in range(n):
                a.disc(x + 52 + (k % 3 - 1) * 27 * (n > 1), q + ((k // 3) * 2 - 1) * 18 * (n > 3), 9, "#1c1c22")
    a.text("DOMINOES PARK", 512, 170, "Chango", 110, sun, fit=920)
    a.text("NO PIZZA. STOP ASKING.", 512, 258, "BebasNeue", 78, "#f8f0dc", track=4)
    out.append(a)
    a = new(rose)
    a.text("HAVANA BAD TIME", 512, 240, "Limelight", 150, "#fbe6bd", fit=920, shadow="#6d1626")
    a.text("SOCIAL CLUB", 512, 350, "Righteous", 96, sun, track=10)
    a.text("Ron · Música · Excusas", 512, 450, "Lobster", 80, "#fbe6bd")
    out.append(a)
    a = new("#f4ead2", blue)
    for i in range(9):
        a.poly([(40 + i * 110, 34), (95 + i * 110, 34), (65 + i * 110, 92), (10 + i * 110, 92)], rose if i % 2 else blue)
    a.text("BARBERÍA EL TÍO", 512, 280, "AlfaSlabOne", 140, blue, fit=880)
    a.text("One haircut. His.", 512, 410, "Lobster", 110, rose)
    out.append(a)
    a = new("#3d8a3f", sun)
    a.text("GUARAPO FRÍO", 512, 260, "Bungee", 150, sun, fit=880, shadow="#1b4a21")
    a.text("Sugar, but angrier", 512, 400, "Lobster", 110, "#f8f0dc")
    out.append(a)
    a = new(sky, teal)
    a.text("Frutas y Chismes", 512, 260, "Pacifico", 170, rose, fit=880)
    a.text("FRESH GOSSIP DAILY", 512, 410, "BebasNeue", 110, teal, fit=820, track=5)
    out.append(a)
    a = new(blue)
    a.disc(810, 200, 130, sun)
    a.poly([(560, 300), (930, 90), (965, 110), (800, 250), (905, 350), (870, 360), (730, 300), (610, 350)], "#f8f0dc")
    a.text("PAN AMNESIA", 400, 210, "Righteous", 130, "#f8f0dc", fit=700)
    a.text("Fly somewhere. We forget.", 512, 440, "Lobster", 92, sun, fit=900)
    out.append(a)
    return [x.done() for x in out]


def his(name):
    for end in (".png", ".jpg", ".webp"):
        if len(sys.argv) > 3 and os.path.exists(os.path.join(sys.argv[3], name + end)):
            return Image.open(os.path.join(sys.argv[3], name + end)).convert("RGB")
    return None


def cut(im):
    """A sign without its green: RGBA, 0..1. The edge takes the sign's own colour, so nothing glows green."""
    c = np.asarray(im.convert("RGB"), float) / 255
    green = np.clip((c[..., 1] - np.maximum(c[..., 0], c[..., 2]) - 0.12) * 2.6, 0, 1)
    seen = 1 - green
    c[..., 1] = np.where(green > 0.02, np.minimum(c[..., 1], (c[..., 0] + c[..., 2]) * 0.5), c[..., 1])
    k = Image.fromarray((np.dstack([c * seen[..., None], seen]) * 255).astype(np.uint8), "RGBA").filter(ImageFilter.GaussianBlur(9))
    k = np.asarray(k, float) / 255
    c = np.where((seen < 0.98)[..., None], k[..., :3] / np.maximum(k[..., 3:], 0.02), c)
    return np.dstack([np.clip(c, 0, 1), seen])


def off_green(im, w, h):
    a = cut(im)
    ys, xs = np.nonzero(a[..., 3] > 0.5)
    im = Image.fromarray((a * 255).astype(np.uint8), "RGBA").crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
    a = np.asarray(im.resize((w, h), Image.LANCZOS), float) / 255
    return a[..., :3], a[..., 3]


def noise(h, w, cell, seed):
    r = np.random.default_rng(seed)
    out = np.zeros((h, w))
    amp = 1.0
    tot = 0
    for o in range(4):
        n = max(2, int(max(h, w) / cell * 2 ** o))
        g = Image.fromarray((r.random((n, n)) * 255).astype(np.uint8)).resize((max(h, w),) * 2, Image.BICUBIC)
        out += amp * np.asarray(g, float)[:h, :w] / 255
        tot += amp
        amp *= 0.55
    return out / tot


# name: (x, y, wide, high) on the 4096 sheet; the same numbers are ART in shaders/facade_rest.gdshaderinc
PLACES = {
    "mural_octopus": (0, 0, 1024, 1536), "garden": (1024, 0, 1024, 1536), "mural_flamingo": (2048, 0, 1536, 1024), "mural_gator": (2048, 1024, 1536, 1024),
    "advert_rope": (0, 3072, 1024, 683), "advert_sardines": (1024, 3072, 1024, 683), "advert_shipping": (2048, 3072, 1024, 683), "advert_soap": (3584, 0, 512, 768),
    "bait_worms": (0, 1536, 768, 512), "bait_cooler": (768, 1536, 768, 512),
}


def main():
    sheet = np.zeros((4096, 4096, 4))
    sheet[..., :3] = (0.42, 0.38, 0.33)
    ours = adverts()
    boards = {"old_town_%d" % i: ours[i] for i in range(8)}
    places = dict(PLACES, **{"old_town_%d" % i: ((i % 4) * 1024, 2048 + (i // 4) * 512, 1024, 512) for i in range(8)})
    for k, (name, (x, y, w, h)) in enumerate(places.items()):
        if name == "garden":
            c, al = np.asarray(garden().crop((0, 512, 1024, 2048)), float) / 255, np.ones((h, w))
        elif name in boards:
            c, al = np.asarray(boards[name], float) / 255, np.ones((h, w))
        else:
            im = his(name)
            assert im is not None, name
            if name.startswith("mural"):
                c, al = np.asarray(im.resize((w, h), Image.LANCZOS), float) / 255, np.ones((h, w))
            else:
                c, al = off_green(im, w, h)
        t = np.clip((noise(h, w, 260, 20 + k) - 0.36) * 3.0, 0, 1)
        fine = np.clip((noise(h, w, 26, 40 + k) - 0.30) * 3.4, 0, 1)
        if name.startswith("advert"):  # ninety summers old: the brick comes through
            c = c * 0.80 + c.mean(2, keepdims=True) * 0.20
            al = al * (0.55 + 0.45 * t) * (0.60 + 0.40 * fine)
        elif name in boards:
            al = al * (0.98 - 0.45 * (1 - t) * (1 - fine))
        elif not name.startswith("bait"):
            al = al * np.clip(1.04 - 2.4 * np.clip(noise(h, w, 90, 9 + k) - 0.68, 0, 1), 0.35, 1)
        sheet[y:y + h, x:x + w, :3] = c
        sheet[y:y + h, x:x + w, 3] = al
    sheet[..., 3] = np.clip(sheet[..., 3], 0.04, 1)
    im = Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    im.save(f"{OUT}/wall_art_4k.png")
    im.resize((2048, 2048), Image.LANCZOS).save(f"{OUT}/wall_art.png")


main()
