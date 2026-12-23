"""Builds the game's trees, palms, shrubs and grass tufts (assets/vegetation/*.glb and *.png).

  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
      -P tools/blender/build_vegetation.py -- <repo root> [tex] [glb]

Photo sources, read only: assets/textures/foliage (leaf cluster, pine bough, beach grass) and
assets/props_env/env_lowpoly_trees_Bark_*. Palm fronds and the ringed palm bark are drawn here.
GLBs are metres, +Y up, trunk foot at the origin, one surface per part, textures shared by path.
Vertex colours: R sway, G occlusion, B tint. Normals follow the crown, not the card.
"""
import json
import math
import os
import struct
import sys

import bpy
import numpy as np

ARGS = sys.argv[sys.argv.index("--") + 1:]
ROOT = ARGS[0].replace("\\", "/").rstrip("/")
OUT = ROOT + "/assets/vegetation"
DO_TEX = len(ARGS) == 1 or "tex" in ARGS
DO_GLB = len(ARGS) == 1 or "glb" in ARGS
os.makedirs(OUT, exist_ok=True)


# ---------- images: float arrays [row from the top, column, RGBA], stored sRGB values ----------
def load(path):
    im = bpy.data.images.load(ROOT + "/" + path)
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    return a.reshape(h, w, 4)[::-1].copy()


def save(a, name):
    h, w = a.shape[:2]
    if a.shape[2] == 3:
        a = np.dstack([a, np.ones((h, w), np.float32)])
    im = bpy.data.images.new(name, w, h, alpha=True)
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(np.clip(a, 0, 1)[::-1].astype(np.float32).ravel())
    im.filepath_raw = OUT + "/" + name + ".png"
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)
    print("TEX", name, w, h)


def shrink(a, n):
    h, w = a.shape[:2]
    return a.reshape(h // n, n, w // n, n, -1).mean((1, 3))


def shrink_rgba(a, n):
    """Average colour by alpha, so gaps don't darken the edges."""
    al = shrink(a[..., 3:4], n)
    return np.dstack([shrink(a[..., :3] * a[..., 3:4], n) / np.maximum(al, 1e-4), al])


def bleed(rgb, good):
    """Fills the colour outside `good` from its nearest good pixels (coarse to fine)."""
    h, w = good.shape
    levels = [(rgb * good[..., None], good.astype(np.float32))]
    while min(levels[-1][1].shape) > 1:
        c, m = levels[-1]
        levels.append((shrink(c, 2), shrink(m[..., None], 2)[..., 0]))
    c, m = levels[-1]
    fill = c / np.maximum(m, 1e-6)[..., None]
    for c, m in reversed(levels[:-1]):
        up = np.repeat(np.repeat(fill, 2, 0), 2, 1)
        k = np.clip(m * 4.0, 0, 1)[..., None]
        fill = up * (1 - k) + c / np.maximum(m, 1e-6)[..., None] * k
    return np.where(good[..., None], rgb, fill)


def erode(m, n):
    m = m.copy()
    for _ in range(n):
        q = m.copy()
        q[1:] &= m[:-1]; q[:-1] &= m[1:]; q[:, 1:] &= m[:, :-1]; q[:, :-1] &= m[:, 1:]
        m = q
    return m


def clean(a, edge):
    """The source photos carry a pink fringe; keep only colour from inside the leaves."""
    good = erode(a[..., 3] > 0.9, edge)
    out = a.copy()
    out[..., :3] = bleed(a[..., :3], good)
    return out


def smooth_noise(h, w, cy, cx, rng):
    """Tiling value noise with cy x cx cells."""
    g = rng.random((cy, cx))
    y = np.arange(h) * cy / h
    x = np.arange(w) * cx / w
    yi, xi = y.astype(int), x.astype(int)
    fy, fx = (y - yi)[:, None], (x - xi)[None]
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    a = g[yi][:, xi]; b = g[yi][:, (xi + 1) % cx]
    c = g[(yi + 1) % cy][:, xi]; d = g[(yi + 1) % cy][:, (xi + 1) % cx]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def normal_from(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(height)])
    return n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5


# ---------- palm frond sheet ----------
FROND_W, FROND_L = 1.7, 4.5  # metres the 512 x 2048 strip covers


def draw_frond(rng, dead):
    ss = 2
    w, h = 512 * ss, 2048 * ss
    img = np.zeros((h, w, 4), np.float32)
    px, py = w / FROND_W, h / FROND_L

    def splat(x, y, col):
        ix = (w * 0.5 + x * px).astype(int)
        iy = (h - 1 - y * py).astype(int)
        ok = (ix >= 2) & (ix < w - 2) & (iy >= 2) & (iy < h - 2)
        img[iy[ok], ix[ok], :3] = col[ok]
        img[iy[ok], ix[ok], 3] = 1

    n = 58 if not dead else 46
    order = [(i, side) for i in range(n) for side in (-1, 1)]
    for i, side in order:
        if dead and rng.random() < 0.16:
            continue
        s = 0.13 + 0.855 * (i + rng.uniform(-0.25, 0.25)) / n
        prof = min(1.0, 0.45 + 2.1 * (s - 0.10)) * (1.0 - 0.62 * max(0.0, (s - 0.5) / 0.5) ** 1.7)
        length = 0.86 * prof * rng.uniform(0.9, 1.06)
        ang = math.radians(74 - 50 * s ** 1.5 + rng.uniform(-5, 5))
        bend = rng.uniform(0.15, 0.42) if not dead else rng.uniform(-0.5, 0.9)
        half = rng.uniform(0.026, 0.033) * (1.0 - 0.35 * s) * (0.75 if dead else 1.0)
        t = np.linspace(0, 1, int(length * px * 1.5))[:, None]
        k = np.linspace(-1, 1, int(half * 2 * py * 2.2) | 1)[None]
        a = ang - bend * t
        dt = length / t.shape[0]
        cx = np.cumsum(np.sin(a), 0) * dt
        cy = np.cumsum(np.cos(a), 0) * dt
        wid = half * np.minimum(1.0, 0.45 + t * 5.0) * (1.0 - t ** 3.2) ** 0.8
        x = side * (cx + 0.008 + np.cos(a) * k * wid)
        y = s * FROND_L + cy - np.sin(a) * k * wid
        shade = rng.uniform(0.82, 1.14)
        if dead:
            base = np.array([0.50, 0.38, 0.23]) * rng.uniform(0.7, 1.15) + rng.uniform(-0.03, 0.03, 3)
            tip = np.array([0.40, 0.29, 0.17])
        else:
            warm = rng.random()
            base = np.array([0.23, 0.36, 0.115]) * (1 - warm) + np.array([0.34, 0.45, 0.14]) * warm
            tip = np.array([0.36, 0.45, 0.15]) if rng.random() > 0.22 else np.array([0.52, 0.42, 0.20])
        col = base[None, None] * (1 - t[..., None] ** 2.5) + tip[None, None] * t[..., None] ** 2.5
        fold = np.where(k * side > 0, 1.10, 0.86)
        fibre = 1.0 + 0.10 * np.sin(k * 11.0 + rng.uniform(0, 6)) * (1 - np.abs(k))
        rib = np.exp(-(k * 5.5) ** 2) * (0.34 if not dead else 0.12)
        col = col * (shade * fold * fibre)[..., None]
        col = col * (1 - rib[..., None]) + np.array([0.60, 0.66, 0.32]) * rib[..., None]
        splat(np.broadcast_to(x, wid.shape[:1] + k.shape[1:]).ravel(), np.broadcast_to(y, x.shape).ravel(),
              np.broadcast_to(col, x.shape + (3,)).reshape(-1, 3))
    # Midrib (rachis) on top, thick at the foot.
    t = np.linspace(0, 1, h * 2)[:, None]
    k = np.linspace(-1, 1, 160)[None]
    wid = 0.040 * (1 - t) ** 0.7 + 0.005
    c0, c1 = (np.array([0.50, 0.53, 0.24]), np.array([0.38, 0.46, 0.17])) if not dead else (np.array([0.52, 0.41, 0.27]), np.array([0.42, 0.31, 0.19]))
    col = (c0 * (1 - t[..., None]) + c1 * t[..., None]) * (1.08 - 0.36 * np.abs(k + 0.25)[..., None])
    x = np.broadcast_to(k * wid, (t.shape[0], k.shape[1]))
    y = np.broadcast_to(t * FROND_L * 0.99, x.shape)
    splat(x.ravel(), y.ravel(), np.broadcast_to(col, x.shape + (3,)).reshape(-1, 3))
    return shrink_rgba(img, ss)


def palm_sheet():
    rng = np.random.default_rng(7)
    out = np.zeros((2048, 2048, 4), np.float32)
    out[:, 0:512] = draw_frond(rng, False)
    out[:, 512:1024] = draw_frond(rng, False)
    out[:, 1024:1536] = draw_frond(rng, True)
    # Opaque patches: top half woven crown fibre, bottom half coconut husk.
    f = smooth_noise(1024, 512, 8, 96, rng) * 0.6 + smooth_noise(1024, 512, 64, 24, rng) * 0.4
    out[:1024, 1536:, :3] = np.array([0.40, 0.30, 0.19]) * (0.45 + 0.95 * f)[..., None]
    f = smooth_noise(1024, 512, 6, 40, rng) * 0.5 + smooth_noise(1024, 512, 12, 8, rng) * 0.5
    out[1024:, 1536:, :3] = (np.array([0.33, 0.38, 0.14])[None, None] * (1 - f[..., None]) + np.array([0.50, 0.40, 0.18]) * f[..., None])
    out[:, 1536:, 3] = 1
    out[..., :3] = bleed(out[..., :3], out[..., 3] > 0.6)
    save(out, "veg_palm")


# ---------- leaf sheet: [0,0] leaf cluster, [1,0] dense clump, [0,1] pine bough, [1,1] beach grass ----------
def stamp(dst, src, cx, cy, scale, rot, gain):
    h, w = dst.shape[:2]
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    dx, dy = (x - cx) / scale, (y - cy) / scale
    c, s = math.cos(rot), math.sin(rot)
    u, v = c * dx + s * dy + src.shape[1] * 0.5, -s * dx + c * dy + src.shape[0] * 0.5
    ok = (u >= 0) & (u < src.shape[1] - 1) & (v >= 0) & (v < src.shape[0] - 1)
    p = np.zeros_like(dst)
    ui, vi = u[ok].astype(int), v[ok].astype(int)
    p[ok] = src[vi, ui]
    a = p[..., 3:4]
    dst[..., :3] = dst[..., :3] * (1 - a) + p[..., :3] * np.asarray(gain, np.float32) * a
    dst[..., 3:4] = np.maximum(dst[..., 3:4], a)


def leaf_sheet():
    rng = np.random.default_rng(11)
    leaf = clean(load("assets/textures/foliage/leaf_cluster_albedo.png"), 4)
    leaf[775:, 400:610, 3] = 0  # no trunk on a card
    leaf[..., :3] *= np.array([0.94, 1.03, 0.86])
    pine = clean(load("assets/textures/foliage/pine_bough_albedo.png"), 2)
    pine[..., :3] = pine[..., :3] * np.array([0.86, 1.22, 0.92])
    grass = load("assets/textures/foliage/beach_grass_albedo.png")
    grass[:205, :, 3] = 0  # loose seed heads with no stalks
    grass = clean(grass, 1)
    grass[..., :3] = grass[..., :3] * np.array([0.92, 1.08, 0.80])
    grass = np.repeat(np.repeat(grass, 2, 0), 2, 1)

    big = np.zeros((2048, 2048, 4), np.float32)
    small = shrink_rgba(leaf, 1)
    for i in range(30):
        back = i < 14
        r = 640 * math.sqrt(rng.random()) if back else 700 * math.sqrt(rng.random())
        a = rng.uniform(0, 2 * math.pi)
        g = (0.62 if back else rng.uniform(0.85, 1.12))
        stamp(big, small, 1024 + r * math.cos(a), 1024 + r * math.sin(a), rng.uniform(0.62, 0.8),
              rng.uniform(-2.6, 2.6), [g * rng.uniform(0.94, 1.08), g, g * rng.uniform(0.85, 1.0)])
    clump = shrink_rgba(big, 2)
    out = np.zeros((2048, 2048, 4), np.float32)
    out[:1024, :1024] = leaf
    out[:1024, 1024:] = clump
    out[1024:, :1024] = pine
    out[1024:, 1024:] = grass
    for y in (0, 1024):  # clear borders between the four, so mips don't mix them
        for x in (0, 1024):
            q = out[y:y + 1024, x:x + 1024]
            q[:6, :, 3] = 0; q[:, :6, 3] = 0; q[:, -6:, 3] = 0
            if (x, y) != (1024, 1024):
                q[-6:, :, 3] = 0
            q[..., :3] = bleed(q[..., :3], q[..., 3] > 0.6)
    save(out, "veg_leaves")


# ---------- barks ----------
def bark_sheets():
    b = shrink(load("assets/props_env/env_lowpoly_trees_Bark_baseColor.jpg"), 2)[..., :3]
    g = b.mean(2, keepdims=True)
    save(np.clip((b * 0.45 + g * 0.55) * np.array([2.05, 1.92, 1.75]), 0, 0.9), "veg_bark")
    n = shrink(load("assets/props_env/env_lowpoly_trees_Bark_normal.png"), 2)[..., :3] * 2 - 1
    save(n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5, "veg_bark_normal")
    # Palm: 1 m round x 1.4 m up, eleven leaf-scar rings, vertical cracks, lichen blotches.
    rng = np.random.default_rng(3)
    h, w, rings = 1024, 512, 11
    wob = (smooth_noise(h, w, 11, 6, rng) - 0.5) * 0.42 + (smooth_noise(h, w, 22, 20, rng) - 0.5) * 0.12
    y = np.arange(h)[:, None] * rings / h + wob
    f = y - np.floor(y)
    scar = np.exp(-((f - 0.5) * 9.0) ** 2)
    lip = np.exp(-((f - 0.62) * 13.0) ** 2)
    crack = smooth_noise(h, w, 24, 90, rng) * 0.6 + smooth_noise(h, w, 60, 180, rng) * 0.4
    fine = smooth_noise(h, w, 256, 170, rng)
    blotch = smooth_noise(h, w, 9, 5, rng) * 0.6 + smooth_noise(h, w, 25, 14, rng) * 0.4
    lum = 0.44 + 0.16 * (crack - 0.5) + 0.10 * (fine - 0.5) + 0.13 * lip - 0.20 * scar + 0.20 * (blotch - 0.5)
    lum -= 0.16 * np.clip(crack - 0.70, 0, 1) / 0.3
    col = lum[..., None] * np.array([1.10, 1.0, 0.86])
    lichen = np.clip((blotch - 0.56) * 5, 0, 1)[..., None] * 0.35
    col = col * (1 - lichen) + lum[..., None] * np.array([1.06, 1.10, 1.0]) * 1.12 * lichen
    save(col.astype(np.float32), "veg_palm_bark")
    save(normal_from(lip * 1.0 - scar * 1.2 + crack * 0.55 + fine * 0.2, 1.6), "veg_palm_bark_normal")


# ---------- meshes ----------
class Part:
    def __init__(self):
        self.p, self.n, self.uv, self.c, self.i = [], [], [], [], []

    def grid(self, pts, nrm, uv, col):
        """A sheet of rows x columns points, two triangles a cell, front face along +row x +col."""
        rows, cols = pts.shape[:2]
        b = sum(len(x) for x in self.p)
        for src, dst in ((pts, self.p), (nrm, self.n), (uv, self.uv), (col, self.c)):
            dst.append(np.asarray(src, np.float32).reshape(rows * cols, -1))
        r, c = np.mgrid[0:rows - 1, 0:cols - 1]
        a = b + (r * cols + c).ravel()
        self.i.append(np.stack([a, a + 1, a + cols, a + 1, a + cols + 1, a + cols], 1).ravel())

    def arrays(self):
        n = np.concatenate(self.n)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
        return np.concatenate(self.p), n, np.concatenate(self.uv), np.clip(np.concatenate(self.c), 0, 1), np.concatenate(self.i)


def unit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-9)


def tube(part, path, radii, sides, u_tiles, v_per_m, col, shear=0.0, bumps=0.0, rng=None):
    path = np.asarray(path, float)
    rows = len(path)
    ang = np.linspace(0, 2 * math.pi, sides + 1)
    pts, nrm = np.zeros((rows, sides + 1, 3)), np.zeros((rows, sides + 1, 3))
    uv, c = np.zeros((rows, sides + 1, 2)), np.zeros((rows, sides + 1, 4))
    lobes = rng.uniform(-1, 1, sides) if rng is not None else np.zeros(sides)
    lobes = np.append(lobes, lobes[0])
    v = 0.0
    side = unit(np.cross([0.013, 0.02, 1.0], unit(path[1] - path[0])))
    for r in range(rows):
        d = unit(path[min(r + 1, rows - 1)] - path[max(r - 1, 0)])
        side = unit(side - d * side.dot(d))
        up = np.cross(d, side)
        if r:
            v += np.linalg.norm(path[r] - path[r - 1]) * v_per_m
        ring = np.cos(ang)[:, None] * side + np.sin(ang)[:, None] * up
        k = radii[r] * (1 + bumps * lobes * max(0.0, 1 - r / 4.0))
        pts[r] = path[r] + ring * np.asarray(k)[:, None]
        nrm[r] = ring
        uv[r] = np.stack([-np.linspace(0, u_tiles, sides + 1) + v * shear, np.full(sides + 1, -v)], 1)
        c[r] = col(r / (rows - 1))
    part.grid(pts, nrm, uv, c)


def card(part, centre, x_ax, y_ax, w, h, rect, normal_at, colour_at, bulge=0.12, seg=2):
    """A leaf card, domed when seg is 2. rect is u0, v0 (top), u1, v1 (bottom) in the sheet."""
    s = np.linspace(-0.5, 0.5, seg + 1)
    z_ax = np.cross(x_ax, y_ax)
    pts = np.zeros((seg + 1, seg + 1, 3)); uv = np.zeros((seg + 1, seg + 1, 2))
    for r, b in enumerate(s):
        for q, a in enumerate(s):
            lift = bulge * (1 - 2 * (a * a + b * b)) * min(w, h) if seg > 1 else 0.0
            pts[r, q] = centre + x_ax * a * w + y_ax * b * h + z_ax * lift
            uv[r, q] = (rect[0] + (a + 0.5) * (rect[2] - rect[0]), rect[3] + (b + 0.5) * (rect[1] - rect[3]))
    nrm = np.array([[normal_at(p) for p in row] for row in pts])
    col = np.array([[colour_at(p) for p in row] for row in pts])
    part.grid(pts, nrm, uv, col)


def write_glb(name, parts):
    """parts: [(node name, Part, material dict, [texture files])]"""
    blob = bytearray()
    g = {"asset": {"version": "2.0", "generator": "build_vegetation.py"}, "scene": 0, "scenes": [{"nodes": []}],
         "nodes": [], "meshes": [], "materials": [], "textures": [], "images": [], "samplers": [{"wrapS": 10497, "wrapT": 10497}],
         "accessors": [], "bufferViews": [], "buffers": []}

    def tex(path):
        g["images"].append({"uri": path, "name": path.rsplit(".", 1)[0]})
        g["textures"].append({"source": len(g["images"]) - 1, "sampler": 0})
        return {"index": len(g["textures"]) - 1}

    def acc(arr, ctype, kind, target, bounds=False):
        while len(blob) % 4:
            blob.append(0)
        g["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": arr.nbytes, "target": target})
        blob.extend(arr.tobytes())
        a = {"bufferView": len(g["bufferViews"]) - 1, "componentType": ctype, "count": len(arr), "type": kind}
        if bounds:
            a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
        g["accessors"].append(a)
        return len(g["accessors"]) - 1

    total = 0
    for node, part, mat, albedo, normal in parts:
        p, n, uv, c, i = part.arrays()
        total += len(i) // 3
        m = {"name": node, "doubleSided": bool(mat.get("double")), "pbrMetallicRoughness":
             {"baseColorTexture": tex(albedo), "metallicFactor": 0.0, "roughnessFactor": mat.get("rough", 0.8)}}
        if mat.get("double"):
            m["alphaMode"], m["alphaCutoff"] = "MASK", 0.4
        if normal:
            m["normalTexture"] = tex(normal)
        g["materials"].append(m)
        at = {"POSITION": acc(p.astype("<f4"), 5126, "VEC3", 34962, True), "NORMAL": acc(n.astype("<f4"), 5126, "VEC3", 34962),
              "TEXCOORD_0": acc(uv.astype("<f4"), 5126, "VEC2", 34962)}
        if mat.get("double"):
            at["COLOR_0"] = acc(c.astype("<f4"), 5126, "VEC4", 34962)
        prim = {"attributes": at, "indices": acc(i.astype("<u4"), 5125, "SCALAR", 34963), "material": len(g["materials"]) - 1}
        g["meshes"].append({"name": node, "primitives": [prim]})
        g["nodes"].append({"name": node, "mesh": len(g["meshes"]) - 1})
        g["scenes"][0]["nodes"].append(len(g["nodes"]) - 1)
        print("GLB", name, node, "tris", len(i) // 3, "min", p.min(0).round(2), "max", p.max(0).round(2))
    g["buffers"].append({"byteLength": len(blob)})
    js = json.dumps(g).encode()
    js += b" " * (-len(js) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    with open(OUT + "/" + name + ".glb", "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(blob)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


BARK = {"rough": 0.92}
LEAF = {"double": True, "rough": 0.6}
Q = 0.5
LEAF_RECT, CLUMP_RECT = (0.03, 0.045, 0.47, 0.42), (0.505, 0.005, 0.995, 0.495)
PINE_RECT, GRASS_RECT = (0.005, 0.505, 0.495, 0.985), (0.62, 0.68, 0.9, 1.0)


def frond(part, foot, az, elev, droop, length, width, sheet, tone, rows, wide, crown, tip_droop, twist=0.0):
    """One drooping frond: a curved strip whose leaflet halves hang from the midrib."""
    out = np.array([math.cos(az), 0, math.sin(az)])
    across = np.array([-math.sin(az), 0, math.cos(az)])
    cols = 5 if wide else 3
    k = np.linspace(-1, 1, cols)
    pts, nrm = np.zeros((rows + 1, cols, 3)), np.zeros((rows + 1, cols, 3))
    uv, col = np.zeros((rows + 1, cols, 2)), np.zeros((rows + 1, cols, 4))
    p = np.asarray(foot, float).copy()
    for r in range(rows + 1):
        s = r / rows
        e = elev - droop * s ** 1.25
        d = out * math.cos(e) + np.array([0, math.sin(e), 0])
        up = -out * math.sin(e) + np.array([0, math.cos(e), 0])
        a = across * math.cos(twist * s) + up * math.sin(twist * s)
        up = up * math.cos(twist * s) - across * math.sin(twist * s)
        if r:
            p = p + d * length / rows
        hang = tip_droop * (0.35 + 0.65 * s)
        for q in range(cols):
            x = abs(k[q])
            pts[r, q] = p + a * k[q] * width * 0.5 * math.cos(hang * x) - up * width * 0.5 * math.sin(hang) * x ** 1.6
            face = up + a * k[q] * 0.55
            nrm[r, q] = unit(face) * 0.62 + unit(pts[r, q] - crown) * 0.38
            uv[r, q] = (sheet + (k[q] * 0.485 + 0.5) * 0.25, 0.998 - s * 0.996)
            ao = min(1.0, 0.42 + 0.62 * s) * (1.0 if elev > -0.2 else 0.86)
            col[r, q] = (min(1.0, (0.10 + 0.9 * s ** 1.4) * (0.75 + 0.25 * x)), ao, tone, 1)
    part.grid(pts, nrm, uv, col)


def blob_ball(part, c, r, rect, n=6, m=4, ao=0.6):
    th = np.linspace(0, math.pi, m + 1)[:, None]
    ph = np.linspace(0, 2 * math.pi, n + 1)[None]
    d = np.stack([np.sin(th) * np.cos(ph), np.cos(th) * np.ones_like(ph), np.sin(th) * np.sin(ph)], 2)
    uv = np.stack([rect[0] + ph / (2 * math.pi) * (rect[2] - rect[0]) * np.ones_like(th), rect[1] + th / math.pi * (rect[3] - rect[1]) * np.ones_like(ph)], 2)
    col = np.zeros(d.shape[:2] + (4,)); col[:] = (0.05, ao, 0.5, 1)
    part.grid(c + d * r * np.array([1, 1.25, 1]), d, uv, col)


def palm(name, coef, top_y, seed):
    a, b, c, z0 = coef
    def at(y):
        return np.array([a + b * y + c * y * y, y, z0])
    for far in (False, True):
        rng = np.random.default_rng(seed)
        trunk, leaf = Part(), Part()
        ys = [-0.35, 0.0, 0.18, 0.45, 0.9, 1.5] + list(np.linspace(2.4, top_y, 5 if far else 10))
        rad = [0.50, 0.44, 0.37, 0.305, 0.27, 0.25] + list(np.linspace(0.235, 0.165, len(ys) - 6))
        tube(trunk, [at(y) for y in ys], rad, 7 if far else 14, 2.0, 0.72, lambda t: (0, 1, 1, 1), 0.0, 0.10, rng)
        top = at(top_y)
        lean = unit(at(top_y) - at(top_y - 0.5))
        crown = top + np.array([0, -0.55, 0])
        # Fibrous boot where the fronds leave the trunk.
        tube(leaf, [top - lean * 0.75, top - lean * 0.35, top + lean * 0.1, top + lean * 0.55], [0.17, 0.27, 0.25, 0.08],
             6 if far else 10, 0.22, 0.2, lambda t: (0.0, 0.62, 0.4, 1))
        b_uv = leaf.uv[-1]
        b_uv[:, 0] = 0.765 + np.abs(b_uv[:, 0]); b_uv[:, 1] = 0.05 + np.abs(b_uv[:, 1])
        n = 17 if far else 27
        for i in range(n):
            t = i / (n - 1)  # 0 young and upright, 1 old and hanging
            az = i * 2.39996 + rng.uniform(-0.2, 0.2)
            elev = math.radians(78 - 92 * t ** 0.85 + rng.uniform(-6, 6))
            droop = math.radians(48 + 40 * math.sin(math.pi * min(1, t + 0.15)) + rng.uniform(-8, 14))
            ln = (3.0 + 1.5 * min(1.0, t * 2.4)) * rng.uniform(0.92, 1.07)
            foot = top + lean * (0.42 - 0.45 * t) + np.array([math.cos(az), 0, math.sin(az)]) * 0.10
            frond(leaf, foot, az, elev, droop, ln, 1.62 * (1.12 if far else 1.0), 0.0 if i % 2 else 0.25, rng.uniform(0.2, 1.0) * (1 - 0.35 * t) + 0.1,
                  5 if far else 9, not far, crown, math.radians(26 + 30 * t), rng.uniform(-0.5, 0.5))
        n = 5 if far else 9
        for i in range(n):  # dead skirt
            az = i * 2.39996 * 1.3 + 0.6 + rng.uniform(-0.3, 0.3)
            foot = top - lean * rng.uniform(0.12, 0.4) + np.array([math.cos(az), 0, math.sin(az)]) * 0.13
            frond(leaf, foot, az, math.radians(rng.uniform(-48, -18)), math.radians(rng.uniform(34, 52)), rng.uniform(1.9, 3.0), 1.05,
                  0.5, rng.uniform(0.3, 0.8), 3 if far else 6, False, crown + np.array([0, -1.5, 0]), math.radians(55), rng.uniform(-0.8, 0.8))
        for i in range(3 if far else 8):  # coconuts
            az = i * 2 * math.pi / (3 if far else 8) + rng.uniform(-0.3, 0.3)
            blob_ball(leaf, top - lean * rng.uniform(0.22, 0.45) + np.array([math.cos(az), 0, math.sin(az)]) * 0.32, 0.125,
                      (0.77, 0.52, 0.98, 0.98), 5 if far else 8, 3 if far else 5)
        write_glb(name + ("-far" if far else ""), [(name + "Trunk", trunk, BARK, "veg_palm_bark.png", "veg_palm_bark_normal.png"),
                                                   (name + "Foliage", leaf, LEAF, "veg_palm.png", None)])


def crown_points(rng, n, centre, radii, inner):
    """Clump centres spread evenly through the outer part of an egg shape."""
    got = []
    while len(got) < n:
        best, score = None, -1
        for _ in range(24):
            d = unit(rng.normal(size=3))
            d[1] = d[1] if d[1] > -0.55 else -d[1]
            q = centre + d * radii * rng.uniform(inner, 1.0) ** 0.6
            s = min([np.linalg.norm(q - g) for g in got] + [9])
            if s > score:
                best, score = q, s
        got.append(best)
    return got


def broadleaf():
    name = "Broadleaf-oak"
    centre, radii = np.array([0.0, 5.0, 0.0]), np.array([2.75, 2.15, 2.75])
    for far in (False, True):
        rng = np.random.default_rng(21)
        clumps = crown_points(rng, 30, centre, radii, 0.35)
        rng = np.random.default_rng(22)
        trunk, leaf = Part(), Part()
        fork = np.array([0.05, 2.35, 0.03])
        sides = 6 if far else 11
        tube(trunk, [(0, -0.3, 0), (0, 0.0, 0), (0, 0.25, 0), (0.0, 0.7, 0.0), (0.02, 1.5, 0.02), fork, fork + [0.05, 0.6, -0.04]],
             [0.46, 0.37, 0.30, 0.255, 0.235, 0.215, 0.13], sides, 2.0, 0.55, lambda t: (0, 1, 1, 1), 0.55, 0.16, rng)
        limbs = []
        for i in range(6):
            az = i * 2 * math.pi / 6 + rng.uniform(-0.3, 0.3)
            tip = centre + np.array([math.cos(az) * 1.55, rng.uniform(-0.6, 0.9), math.sin(az) * 1.55])
            mid = fork * 0.5 + tip * 0.5 + np.array([math.cos(az) * 0.22, -0.18, math.sin(az) * 0.22])
            limbs.append((mid, tip))
            tube(trunk, [fork - [0, 0.12, 0], fork * 0.72 + mid * 0.28, mid, tip], [0.14, 0.115, 0.085, 0.035], 4 if far else 7, 1.0, 0.55, lambda t: (0, 1, 1, 1), 0.55)
        if not far:
            for q in clumps:
                mid, tip = min(limbs, key=lambda l: np.linalg.norm((l[0] + l[1]) * 0.5 - q))
                st = mid * 0.45 + tip * 0.55
                tube(trunk, [st, st * 0.5 + q * 0.5 + [0, -0.12, 0], q], [0.042, 0.028, 0.010], 4, 1.0, 0.55, lambda t: (0, 1, 1, 1), 0.55)

        def shade(q, tone):
            def f(p):
                rel = (p - centre) / radii
                depth = min(1.0, np.linalg.norm(rel))
                low = min(1.0, max(0.0, (rel[1] + 1.1) / 1.7))
                return (min(1.0, 0.25 + 0.6 * depth), 0.30 + 0.34 * depth ** 1.5 + 0.36 * low, tone, 1)
            return f

        for q in clumps:
            tone = rng.uniform(0, 1)
            lobe = unit((q - centre) / radii)
            nrm = lambda p: unit((p - centre + [0, 0.9, 0]) / radii) * 0.62 + unit(p - q + lobe * 0.35) * 0.38
            for _ in range(2 if far else 5):
                z = unit(lobe * 0.75 + rng.normal(size=3) * 0.55)
                x = unit(np.cross(z, unit(rng.normal(size=3))))
                size = rng.uniform(1.95, 2.3) if far else rng.uniform(1.35, 1.75)
                pos = q + rng.normal(size=3) * (0.14 if far else 0.26)
                card(leaf, pos, x, np.cross(z, x), size, size, CLUMP_RECT, nrm, shade(q, tone), 0.16, 1 if far else 2)
        write_glb(name + ("-far" if far else ""), [(name + "Trunk", trunk, BARK, "veg_bark.png", "veg_bark_normal.png"),
                                                   (name + "Foliage", leaf, LEAF, "veg_leaves.png", None)])


def pine():
    name = "Alpine-pine"
    top = 13.2
    for far in (False, True):
        rng = np.random.default_rng(31)
        trunk, leaf = Part(), Part()
        ys = [-0.4, 0.0, 0.3, 1.0, 4.0, 8.0, top - 0.3]
        tube(trunk, [(0.04 * math.sin(y), y, 0.03 * math.cos(y * 0.7)) for y in ys], [0.42, 0.36, 0.31, 0.27, 0.20, 0.11, 0.02],
             6 if far else 10, 2.0, 0.55, lambda t: (0, 1, 1, 1), 0.55, 0.12, rng)
        levels = 11 if far else 19
        for l in range(levels):
            t = l / (levels - 1)
            y = 1.5 + (top - 2.0) * t ** 0.92
            reach = (3.3 * (1 - t) ** 0.8 + 0.42) * rng.uniform(0.88, 1.08)
            n = (5 if far else 7) if t < 0.75 else 5
            for i in range(n):
                az = i * 2 * math.pi / n + l * 1.1 + rng.uniform(-0.22, 0.22)
                e = math.radians(-22 + 50 * t + rng.uniform(-8, 8))
                out = np.array([math.cos(az), 0, math.sin(az)])
                d = out * math.cos(e) + np.array([0, math.sin(e), 0])
                x = np.array([-math.sin(az), 0, math.cos(az)])
                r = reach * rng.uniform(0.85, 1.12)
                roll = rng.uniform(-0.35, 0.35)
                x = x * math.cos(roll) + np.cross(d, x) * math.sin(roll)
                tone = rng.uniform(0, 1)
                nrm = lambda p: unit(np.array([p[0], 0.9 + 0.35 * abs(p[0]) , p[2]]))
                colr = lambda p: (min(1.0, 0.15 + 0.22 * math.hypot(p[0], p[2]) + 0.25 * t), 0.36 + 0.64 * min(1.0, math.hypot(p[0], p[2]) / max(r, 0.4)), tone, 1)
                card(leaf, np.array([0, y, 0]) + d * r * 0.5, x, d, r * (1.22 if far else 1.02), r * 1.04, PINE_RECT, nrm, colr, -0.10 if x.dot([0, 0, 1]) > 2 else 0.10, 1 if far else 2)
        for i in range(3):  # leader
            az = i * math.pi / 3
            card(leaf, np.array([0, top - 0.55, 0]), np.array([math.cos(az), 0, math.sin(az)]), np.array([0, 1.0, 0]), 0.9, 1.5, PINE_RECT,
                 lambda p: unit([p[0], 0.6, p[2]]), lambda p: (0.5, 0.95, 0.6, 1), 0.0, 1)
        write_glb(name + ("-far" if far else ""), [(name + "Trunk", trunk, BARK, "veg_bark.png", "veg_bark_normal.png"),
                                                   (name + "Foliage", leaf, LEAF, "veg_leaves.png", None)])


def bush():
    name = "Coastal-shrub"
    for far in (False, True):
        rng = np.random.default_rng(41)
        leaf = Part()
        n = 9 if far else 20
        c0 = np.array([0, 0.15, 0])
        for i in range(n):
            t = i / (n - 1)
            az = i * 2.39996
            r = 0.80 * math.sqrt(1 - t * 0.98)
            q = np.array([math.cos(az) * r, 0.24 + 0.50 * t + rng.uniform(-0.05, 0.05), math.sin(az) * r])
            z = unit(q - c0 + rng.normal(size=3) * 0.28)
            x = unit(np.cross([0, 1, 0.01], z))
            y = np.cross(z, x)
            roll = rng.uniform(-0.6, 0.6)
            x, y = x * math.cos(roll) + y * math.sin(roll), y * math.cos(roll) - x * math.sin(roll)
            s = rng.uniform(1.15, 1.35) if far else rng.uniform(0.86, 1.10)
            tone = rng.uniform(0, 1)
            card(leaf, q, x, y, s, s * 0.88, LEAF_RECT if i % 3 else CLUMP_RECT, lambda p: unit(p - c0 + [0, 0.25, 0]),
                 lambda p: (min(1.0, max(0.0, p[1]) * 0.75), 0.34 + 0.66 * min(1.0, max(0.0, p[1]) / 0.75), tone, 1), 0.18, 1 if far else 2)
        write_glb(name + ("-far" if far else ""), [(name + "Foliage", leaf, LEAF, "veg_leaves.png", None)])


def grass_tuft():
    name = "Grass-tuft"
    for far in (False, True):
        rng = np.random.default_rng(51)
        leaf = Part()
        for i in range(3 if far else 7):
            az = i * math.pi / (3 if far else 7) * (1 if far else 2) + rng.uniform(-0.2, 0.2)
            x = np.array([math.cos(az), 0, math.sin(az)])
            out = np.array([-x[2], 0, x[0]])
            y = unit([0, 1, 0] + out * (0 if far else rng.uniform(0.1, 0.42)))
            s = rng.uniform(0.78, 1.08)
            tone = rng.uniform(0, 1)
            pos = out * (0 if far else rng.uniform(0.02, 0.22)) + y * (0.45 * s - 0.05)
            card(leaf, pos, x, y, 0.95 * s, 0.95 * s, GRASS_RECT, lambda p: unit([p[0] * 0.5, 1.0, p[2] * 0.5]),
                 lambda p: (min(1.0, max(0.0, p[1]) ** 1.4), 0.38 + 0.62 * min(1.0, max(0.0, p[1]) / 0.6), tone, 1), 0.06, 1 if far else 2)
        write_glb(name + ("-far" if far else ""), [(name + "Foliage", leaf, LEAF, "veg_leaves.png", None)])


if DO_TEX:
    palm_sheet()
    leaf_sheet()
    bark_sheets()
if DO_GLB:
    palm("Tall-palm", (-0.14, 0.0245, 0.00513, -0.03), 11.1, 61)
    palm("Curved-palm", (-0.10, 0.0202, 0.0337, -0.02), 8.9, 62)
    broadleaf()
    pine()
    bush()
    grass_tuft()
print("DONE build_vegetation")
