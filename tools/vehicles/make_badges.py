"""Our own badges, words and number plates on the vehicle models, in place of real makers' names.

    python3 tools/vehicles/make_badges.py [id ...]      (needs Pillow and numpy; reads the models, never writes to them)

It reads assets/vehicles/badges/vehicle_badges.png (the sheet the Signs helper draws) and the models, and writes
  assets/vehicles/badges/<name>.png        a new picture for each picture with a real name on it, same layout
  assets/vehicles/badges/vehicle_badges.json   what core/vehicles/vehicle_badges.gd and make_traffic_cars.py do with
                                           each model: pictures to swap, small pieces to take off, badges to lay on.
Pictures are painted the right way up (UP) and turned back when saved. Pixels are the original picture's own.
"""
import io
import json
import math
import os
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CARS = os.path.join(ROOT, "assets/vehicles/")
OUT = os.path.join(CARS, "badges/")
FONTS = os.path.join(ROOT, "core/ui/theme/fonts/")
SHEET = Image.open(OUT + "vehicle_badges.png").convert("RGBA")
S = SHEET.width / 2048.0


# --- the sheet ---------------------------------------------------------------------------------
def cell(name):
    """B0..B15 badges, W0..W11 words, P0..P7 short plates, L0 L1 long plates: box in sheet pixels, trimmed."""
    k, i = name[0], int(name[1:])
    x, y, w, h = {"B": (i % 8 * 256, i // 8 * 256, 256, 256), "W": (i % 2 * 1024, 512 + i // 2 * 128, 1024, 128),
                  "P": (i % 4 * 512, 1280 + i // 4 * 256, 512, 256), "L": (i * 1024, 1792, 1024, 256)}[k]
    b = [int(v * S) for v in (x, y, x + w, y + h)]
    if k in "WL":
        t = SHEET.crop(b).getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox()
        b = [b[0] + t[0], b[1] + t[1], b[0] + t[2], b[1] + t[3]]
    return b


def art(name, tint=None):
    im = SHEET.crop(cell(name))
    if tint:
        solid = Image.new("RGBA", im.size, tuple(tint) + (255,))
        solid.putalpha(im.getchannel("A"))
        im = solid
    return im


# --- reading a model ---------------------------------------------------------------------------
COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        with open(path, "rb") as fh:
            d = fh.read()
        n = struct.unpack("<I", d[12:16])[0]
        self.j, self.b = json.loads(d[20:20 + n]), d[28 + n:]

    def raw(self, view):
        v = self.j["bufferViews"][view]
        return self.b[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]

    def acc(self, i):
        a = self.j["accessors"][i]
        w, dt = WIDTH[a["type"]], np.dtype(COMP[a["componentType"]])
        v = self.j["bufferViews"][a["bufferView"]]
        step = v.get("byteStride", 0) or w * dt.itemsize
        raw = np.frombuffer(self.b, np.uint8, count=step * (a["count"] - 1) + w * dt.itemsize,
                            offset=v.get("byteOffset", 0) + a.get("byteOffset", 0))
        out = np.frombuffer(np.lib.stride_tricks.as_strided(raw, (a["count"], w * dt.itemsize), (step, 1)).tobytes(), dt)
        out = out.reshape(-1, w)
        return out.astype(np.float32) / np.iinfo(dt).max if a.get("normalized") and dt.kind in "iu" else out

    def pictures(self):
        """picture number -> the names of the materials that wear it"""
        use = {}
        for m in self.j.get("materials", []):
            t = m.get("pbrMetallicRoughness", {}).get("baseColorTexture")
            if t is not None:
                x = self.j["textures"][t["index"]]
                s = x["source"] if "source" in x else list(x["extensions"].values())[0]["source"]
                use.setdefault(s, []).append(m.get("name", ""))
        return use

    def under(self, kind, material):
        """The number of the picture of a material's relief or shine."""
        for m in self.j.get("materials", []):
            t = m.get("normalTexture") if kind == "relief" else m.get("pbrMetallicRoughness", {}).get("metallicRoughnessTexture")
            if m.get("name", "") == material and t is not None:
                x = self.j["textures"][t["index"]]
                return x["source"] if "source" in x else list(x["extensions"].values())[0]["source"]
        return None

    def image(self, i):
        return Image.open(io.BytesIO(self.raw(self.j["images"][i]["bufferView"])))

    def matrices(self):
        out = {}

        def own(n):
            if "matrix" in n:
                return np.array(n["matrix"], float).reshape(4, 4).T
            m = np.eye(4)
            x, y, z, w = n.get("rotation", [0, 0, 0, 1])
            r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                          [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                          [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
            m[:3, :3] = r * np.array(n.get("scale", [1, 1, 1]))
            m[:3, 3] = n.get("translation", [0, 0, 0])
            return m

        def go(i, p):
            out[i] = p @ own(self.j["nodes"][i])
            for c in self.j["nodes"][i].get("children", []):
                go(c, out[i])
        for r in self.j["scenes"][self.j.get("scene", 0)]["nodes"]:
            go(r, np.eye(4))
        return out

    def triangles(self):
        mats = self.matrices()
        names, tris = [], []
        for i, n in enumerate(self.j["nodes"]):
            if "mesh" in n and i in mats:
                for p in self.j["meshes"][n["mesh"]]["primitives"]:
                    v = self.acc(p["attributes"]["POSITION"]).astype(float) @ mats[i][:3, :3].T + mats[i][:3, 3]
                    t = v[self.acc(p["indices"]).reshape(-1, 3).astype(int)]
                    tris.append(t)
                    names += [self.j["materials"][p["material"]].get("name", "") if "material" in p else ""] * len(t)
        return np.array(names), np.concatenate(tris)


# --- laying a badge on the body ----------------------------------------------------------------
SIDE = {"+z": ((1, 0, 0), (0, 0, 1)), "-z": ((-1, 0, 0), (0, 0, -1)), "+x": ((0, 0, -1), (1, 0, 0)), "-x": ((0, 0, 1), (-1, 0, 0))}


def lay(tris, name, side, at, height=0.0, width=0.0, tint=(255, 255, 255), up=0.004, flat=False):
    """A grid of points dropped on the body from the outside. at = across (as seen from that side), up. Follows a soft
    curve through the points, so a gap or a groove in the body doesn't bend it, and stands `up` metres off it."""
    right, out = (np.array(v, float) for v in SIDE[side])
    b = cell(name)
    aspect = (b[2] - b[0]) / (b[3] - b[1])
    w, h = (width, width / aspect) if width else (height * aspect, height)
    nx, ny = (3, 3) if flat else (max(3, min(9, int(w / 0.06) + 2)), 3)
    xs, ys = np.linspace(-w / 2, w / 2, nx), np.linspace(h / 2, -h / 2, ny)
    a, e1, e2 = tris[:, 0], tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]
    d = -out
    q = np.cross(d, e2)
    det = (e1 * q).sum(1)
    ok = np.abs(det) > 1e-12
    inv = np.where(ok, 1 / np.where(ok, det, 1), 0)
    pts = []
    for y in ys:
        for x in xs:
            o = right * (at[0] + x) + np.array([0, at[1] + y, 0]) + out * 10
            s = o - a
            u = (s * q).sum(1) * inv
            c = np.cross(s, e1)
            v = (c @ d) * inv
            t = (e2 * c).sum(1) * inv
            hit = t[ok & (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6) & (t > 0)]
            pts.append((x, y, 10 - hit.min() if len(hit) else np.nan))
    pts = np.array(pts)
    good = ~np.isnan(pts[:, 2])
    if good.sum() < 4:
        raise SystemExit("%s on side %s at %s: no body there" % (name, side, at))
    med = pts[good, 2].max() if flat else np.sort(pts[good, 2])[good.sum() // 2]
    good &= np.abs(np.nan_to_num(pts[:, 2], nan=1e9) - med) < 0.05 + 0.5 * h
    basis = lambda p: np.stack([np.ones(len(p)), p[:, 0], p[:, 1]] + ([] if flat else [p[:, 0] ** 2]), 1)
    if flat and good.sum() < 4:  # it sticks out in places: lay the badge upright on the foremost point
        k = np.array([med, 0.0, 0.0])
    else:
        k = np.linalg.lstsq(basis(pts[good]), pts[good, 2], rcond=None)[0]
    fit = basis(pts) @ k
    fit += max(0.0, (pts[good, 2] - fit[good]).max()) + up
    slope = np.array([-(k[1] + (0 if flat else 2 * k[3] * p[0])) for p in pts])
    pos = [right * (at[0] + p[0]) + np.array([0, at[1] + p[1], 0]) + out * f for p, f in zip(pts, fit)]
    nor = [(lambda v: v / np.linalg.norm(v))(right * sl + np.array([0, -k[2], 0]) + out) for sl in slope]
    uv = [((b[0] + (x + w / 2) / w * (b[2] - b[0])) / SHEET.width, (b[1] + (h / 2 - y) / h * (b[3] - b[1])) / SHEET.height) for x, y, _ in pts]
    r = lambda rows, n: [round(float(v), n) for row in rows for v in row]
    return {"art": name, "cols": nx, "rows": ny, "pos": r(pos, 4), "nor": r(nor, 3), "uv": r(uv, 5),
            "tint": "%02x%02x%02x" % tuple(tint)}


# --- painting ----------------------------------------------------------------------------------
class Paint:
    def __init__(self, im, up=True):
        self.up = up
        im = im.convert("RGBA")
        self.im = im.transpose(Image.FLIP_TOP_BOTTOM) if up else im

    def fill(self, box, colour):
        """colour: (r, g, b[, a]) or a point (x, y) to take it from"""
        c = self.im.getpixel(colour) if len(colour) == 2 else tuple(colour) + (255,) * (4 - len(colour))
        ImageDraw.Draw(self.im).rectangle([box[0], box[1], box[2] - 1, box[3] - 1], fill=c)
        return self

    def disc(self, x, y, r, colour):
        big = Image.new("L", (int(r * 8), int(r * 8)), 0)
        ImageDraw.Draw(big).ellipse([4, 4, big.width - 5, big.height - 5], fill=255)
        m = big.resize((int(2 * r), int(2 * r)), Image.LANCZOS)
        self.im.paste(Image.new("RGBA", m.size, tuple(colour) + (255,)), (int(x - r), int(y - r)), m)
        return self

    def put(self, what, box, tint=None, turn=0, fit=False, clear=False):
        """what: a cell of the sheet or a picture. fit keeps its shape inside the box; clear also replaces see-through."""
        im = art(what, tint) if isinstance(what, str) else what
        if turn:
            im = im.rotate(turn, expand=True)
        w, h = box[2] - box[0], box[3] - box[1]
        if fit:
            k = min(w / im.width, h / im.height)
            nw, nh = max(1, round(im.width * k)), max(1, round(im.height * k))
            box = (box[0] + (w - nw) // 2, box[1] + (h - nh) // 2)
            w, h = nw, nh
        im = im.resize((w, h), Image.LANCZOS)
        if clear:
            self.im.paste(im, (box[0], box[1]))
        else:
            self.im.alpha_composite(im, (box[0], box[1]))
        return self

    def text(self, words, box, colour, turn=0, font="TiltWarp.ttf", slant=0.0):
        return self.put(letters(words, colour, font, slant), box, turn=turn, fit=True)

    def smooth(self, x, y, r0, r1, size=15, darker=True):
        """Takes thin writing off a ring (a tyre's side) and leaves the rubber."""
        rgb = self.im.convert("RGB")
        soft = rgb.filter(ImageFilter.MedianFilter(size))
        yy, xx = np.mgrid[0:rgb.height, 0:rgb.width]
        d = np.hypot(xx - x, yy - y)
        m = Image.fromarray(((d > r0) & (d < r1)).astype(np.uint8) * 255)
        a = self.im.getchannel("A")
        rgb.paste(soft, (0, 0), m)
        self.im = rgb.convert("RGBA")
        self.im.putalpha(a)
        return self

    def ring(self, x, y, r0, r1, colour):
        yy, xx = np.mgrid[0:self.im.height, 0:self.im.width]
        d = np.hypot(xx - x, yy - y)
        m = Image.fromarray(((d > r0) & (d < r1)).astype(np.uint8) * 255)
        self.im.paste(Image.new("RGBA", self.im.size, tuple(colour) + (255,)), (0, 0), m)
        return self

    def round_off(self, x, y, r0, r1, reach=34, steps=35):
        """Takes raised writing off a ring: each point becomes the middle value of its neighbours along the ring."""
        px = np.array(self.im)
        yy, xx = np.mgrid[0:px.shape[0], 0:px.shape[1]]
        d = np.hypot(xx - x, yy - y)
        on = (d > r0) & (d < r1)
        a = np.arctan2(yy[on] - y, xx[on] - x)[:, None] + np.radians(np.linspace(-reach, reach, steps))
        qx = np.clip(np.rint(x + d[on][:, None] * np.cos(a)), 0, px.shape[1] - 1).astype(int)
        qy = np.clip(np.rint(y + d[on][:, None] * np.sin(a)), 0, px.shape[0] - 1).astype(int)
        px[on] = np.median(px[qy, qx], axis=1).astype(np.uint8)
        self.im = Image.fromarray(px, "RGBA")
        return self

    def plain_rows(self, *bands):
        """Takes writing off a tyre's side that is laid out as a strip: every row becomes its own middle value."""
        px = np.array(self.im)
        for y0, y1 in bands:
            px[y0:y1] = np.median(px[y0:y1], axis=1, keepdims=True).astype(np.uint8)
        self.im = Image.fromarray(px, "RGBA")
        return self

    def arc(self, words, x, y, r, middle, size, colour, font="TiltWarp.ttf"):
        """Words round a tyre, their middle at `middle` degrees (0 = top, clockwise)."""
        f = ImageFont.truetype(FONTS + font, size * 4)
        wide = [f.getlength(c) / 4 for c in words]
        a = middle - math.degrees(sum(wide) / r) / 2
        for c, w in zip(words, wide):
            m = a + math.degrees(w / r) / 2
            g = Image.new("RGBA", (size * 8, size * 8), tuple(colour) + (0,))
            ImageDraw.Draw(g).text((size * 4, size * 4), c, font=f, fill=tuple(colour) + (255,), anchor="mm")
            g = g.rotate(-m, resample=Image.BICUBIC).resize((size * 2, size * 2), Image.LANCZOS)
            px, py = x + r * math.sin(math.radians(m)), y - r * math.cos(math.radians(m))
            self.im.alpha_composite(g, (max(0, int(px - size)), max(0, int(py - size))))
            a += math.degrees(w / r)
        return self

    def only(self, box, near, far, colour, reach=60):
        """Inside the box: every pixel that is neither like `near` nor like `far` becomes `colour` (letters on a flat field)."""
        x0, y0, x1, y1 = box
        px = np.array(self.im)
        part = px[y0:y1, x0:x1].astype(int)
        lost = np.abs(part[..., :3] - np.array(near)).sum(2) > reach
        if far is not None:
            lost &= np.abs(part[..., :3] - np.array(far)).sum(2) > 30
        part[lost] = tuple(colour) + (255,)
        px[y0:y1, x0:x1] = part
        self.im = Image.fromarray(px.astype(np.uint8), "RGBA")
        return self

    def save(self, name, size, alpha):
        im = self.im.transpose(Image.FLIP_TOP_BOTTOM) if self.up else self.im
        im = im.resize(size, Image.LANCZOS) if size and size != im.size else im
        (im if alpha else im.convert("RGB")).save(OUT + name + ".png", optimize=True)


def letters(words, colour, font="TiltWarp.ttf", slant=0.0):
    f = ImageFont.truetype(FONTS + font, 200)
    x0, y0, x1, y1 = f.getbbox(words)
    im = Image.new("RGBA", (x1 - x0 + 8 + int(slant * (y1 - y0)), y1 - y0 + 8), tuple(colour) + (0,))
    ImageDraw.Draw(im).text((4 - x0, 4 - y0), words, font=f, fill=tuple(colour) + (255,))
    return im.transform(im.size, Image.AFFINE, (1, slant, -slant * im.height, 0, 1, 0), Image.BICUBIC) if slant else im


# --- what is on each model ---------------------------------------------------------------------
CREAM, WHITE, CHROME, DARK = (236, 220, 166), (255, 255, 255), (205, 209, 214), (24, 24, 26)
RUBBER = (12, 12, 13)
# folder -> [(picture number, new name, size or None, painter)]; a painter gets a Paint.
PICTURES = {
    "cars/bmw_e34": [
        (3, "e34_badge", (256, 256), lambda p: p.fill((0, 0, 2048, 2048), (8, 8, 9)).put("B3", (180, 200, 1868, 1888))),
        (5, "e34_plate_frame", (512, 512), lambda p: p.fill((425, 596, 645, 646), (700, 622))),
        (7, "e34_plate", (1024, 512), lambda p: p.fill((60, 230, 1960, 710), (20, 20, 22)).put("L0", (96, 262, 1912, 680))),
        (0, "e34_tree", None, lambda p: p.fill((44, 222, 212, 322), (128, 200)).fill((58, 430, 202, 482), (240, 240, 235))
            .text("SMELLS", (62, 226, 196, 262), WHITE).text("EXPENSIVE", (48, 270, 210, 304), WHITE).text("Old Sock", (72, 436, 188, 474), (40, 110, 80))),
    ],
    "wheels/stock/bmw_e34": [(0, "e34_cap", (256, 256), lambda p: p.fill((20, 170, 490, 340), (0, 0, 0)).text("DENT", (70, 190, 442, 320), WHITE, slant=0.2))],
    "cars/bmw_e36_m3": [
        (2, "e36_plates", None, lambda p: p.put("P1", (39, 32, 283, 148), clear=True).put("P1", (37, 202, 284, 321), clear=True)
            .fill((330, 0, 512, 360), (6, 6, 7)).put("B3", (337, 20, 485, 168), turn=180).put("B3", (337, 187, 485, 335))),
        (4, "e36_tyre", None, lambda p: p.smooth(355, 680, 226, 356)),
    ],
    "wheels/stock/bmw_e36_m3": [
        (0, "e36_tyre", None, lambda p: p.smooth(355, 680, 226, 356)),
        (1, "e36_cap", None, lambda p: p.fill((40, 755, 385, 890), (60, 42, 26)).text("DENT", (66, 772, 352, 868), (255, 190, 140), slant=0.2)),
    ],
    "cars/lamborghini_countach": [
        (5, "countach_badge", (256, 256), lambda p: p.fill((0, 0, 1024, 1024), (10, 10, 11)).put("B1", (30, 30, 994, 994))),
        (6, "countach_tyre", (512, 512), lambda p: countach_tyre(p)),
        (7, "countach_plate", None, lambda p: p.put("L1", (0, 0, 1024, 256), clear=True)),
        (8, "countach_word", (512, 256), lambda p: p.fill((0, 0, 1024, 512), (170, 170, 175, 0)).put("W1", (150, 190, 876, 320), tint=(170, 170, 175), fit=True)),
    ],
    "wheels/stock/lamborghini_countach": [
        (0, "countach_tyre", (512, 512), lambda p: countach_tyre(p)),
        (1, "countach_badge", (256, 256), lambda p: p.fill((0, 0, 1024, 1024), (10, 10, 11)).put("B1", (30, 30, 994, 994))),
    ],
    "cars/mclaren_f1_1993": [
        (1, "mclaren_trim", None, lambda p: p.disc(170, 145, 122, (10, 10, 11)).put("B5", (85, 60, 255, 230)).fill((470, 130, 865, 200), (0, 0, 0))),
        (2, "mclaren_lamps", None, lambda p: p.fill((305, 325, 445, 412), (14, 15, 14)).fill((415, 718, 660, 828), (0, 0, 0))
            .fill((342, 850, 594, 896), (12, 12, 12)).put("W6", (352, 854, 584, 892), tint=(225, 225, 225), fit=True)),
        (3, "mclaren_side", (1024, 512), lambda p: p.fill((290, 100, 860, 350), (0, 0, 0)).fill((130, 620, 1920, 830), (0, 0, 0)).put("W6", (150, 625, 1880, 825), fit=True)),
        (4, "mclaren_word", (512, 256), lambda p: p.fill((0, 0, 1024, 512), (255, 255, 255, 0)).put("W6", (75, 180, 945, 316), fit=True)),
        (7, "mclaren_engine", None, lambda p: p.fill((60, 26, 486, 64), (40, 41, 42)).fill((120, 92, 250, 116), (40, 41, 42))),
        (11, "mclaren_plate_front", None, lambda p: p.put("L1", (0, 0, 1024, 256), clear=True)),
        (12, "mclaren_plate_back", None, lambda p: p.put("L1", (0, 0, 1024, 256), clear=True)),
        (13, "mclaren_wheel", None, lambda p: mclaren_wheel(p)),
        (14, "mclaren_windows", (1024, 512), lambda p: p.fill((320, 20, 1760, 135), (560, 60)).put("W6", (640, 34, 1400, 124), fit=True)),
    ],
    "wheels/stock/mclaren_f1_1993": [(1, "mclaren_wheel", None, lambda p: mclaren_wheel(p)), (3, "mclaren_wheel", None, lambda p: mclaren_wheel(p))],
    "cars/porsche_911_carrera_4s": [
        (4, "porsche_lamps", None, lambda p: p.fill((96, 404, 948, 608), (255, 255, 255, 0)).put("W4", (190, 446, 846, 492), fit=True)
            .put("W5", (320, 504, 716, 544), fit=True).fill((410, 675, 640, 965), (0, 0, 0)).put("B4", (400, 690, 650, 940))),
        (5, "porsche_badge", None, lambda p: p.fill((0, 0, 512, 512), (30, 30, 32, 0)).put("B4", (85, 60, 425, 400)).put("W4", (15, 402, 497, 466), tint=DARK, fit=True)),
        (7, "porsche_plate", None, lambda p: p.put("L0", (0, 0, 1024, 256), clear=True)),
    ],
    "cars/oldsmobile_cutlass_71": [
        (5, "cutlass_plate", (512, 512), lambda p: p.put("P7", (0, 0, 1024, 1024), clear=True)),
        (7, "cutlass_badges", None, lambda p: p.fill((0, 0, 232, 1024), (150, 20, 20, 0)).put("B7", (2, 388, 230, 616))
            .fill((232, 0, 476, 1024), (200, 206, 210, 0)).put("W7", (262, 10, 446, 1014), tint=(200, 206, 210), turn=90, fit=True)
            .fill((476, 580, 656, 1024), (200, 206, 210, 0)).put(first_word("W7", 0.43), (505, 590, 640, 1014), turn=90, fit=True)),
    ],
    "wheels/stock/oldsmobile_cutlass_71": [(2, "cutlass_wheel", None, lambda p: p.ring(330, 330, 128, 168, RUBBER)
            .arc("GUTLESS", 330, 330, 143, -60, 24, (215, 215, 210)).arc("SNAKE OIL", 330, 330, 143, 118, 24, (215, 215, 210)))],
    "cars/gmc_motorhome": [
        (2, "motorhome", None, lambda p: p.fill((866, 222, 904, 322), CREAM).text("REST IN PLACE", (869, 226, 901, 318), (196, 120, 30), turn=90)
            .fill((206, 206, 240, 270), (24, 25, 27)).put("P3", (402, 802, 476, 852), clear=True)),
        (7, "motorhome_windows", None, lambda p: p.fill((48, 28, 112, 78), (11, 11, 10)).fill((38, 178, 106, 264), (11, 11, 10)).fill((634, 676, 698, 754), (11, 11, 10))
            .fill((968, 740, 1016, 788), (11, 11, 10)).fill((416, 966, 476, 1018), (11, 11, 10)).put("B12", (54, 26, 106, 78)).put("B9", (44, 212, 100, 268))
            .put("P5", (42, 180, 102, 210)).put("B15", (640, 698, 692, 750)).put("B10", (420, 968, 470, 1018)).put("B8", (970, 742, 1012, 784))),
    ],
    "aircraft/merc_hovercar": [(2, "hovercar", None, lambda p: p.disc(313, 125, 14, (222, 176, 66)).disc(311, 901, 8, (205, 150, 40)))],
    "bikes/jawa_custom_bike": [
        (0, "java_word", (512, 512), lambda p: p.fill((0, 0, 1024, 1024), (255, 255, 255, 0)).put("W11", (236, 430, 790, 556), fit=True)),
        (2, "java_badge", (512, 512), lambda p: p.fill((0, 0, 1024, 1024), (255, 255, 255, 0)).put("B10", (262, 262, 762, 762))),
    ],
    "bikes/spy_hypersport": [(23, "hyperspill", None, lambda p: p.fill((288, 448, 354, 508), (270, 520)))],
    "cars/bmw_m3_e30": [(2, "e30_badge", (512, 512), lambda p: p.disc(364, 660, 296, (8, 8, 9)).put("B3", (44, 340, 684, 980), turn=-128))],
    "wheels/stock/toyota_hilux": [(3, "hilux_tyre", None, lambda p: round_tyre(p, "MISCHIEFLIN")),
                                  (4, "hilux_tyre_front", (512, 512), lambda p: round_tyre(p, "MISCHIEFLIN"))],
    "wheels/stock/bmw_m3_e30": [(2, "e30_rim", None, lambda p: p.disc(211, 224, 74, (8, 8, 9)).put("B3", (149, 162, 273, 286)))],
    "wheels/stock/tesla_model_3": [(1, "tesla_brake", None, lambda p: p.fill((14, 14, 246, 44), (255, 255, 255)).text("TESTLA", (22, 18, 238, 40), (12, 12, 12))),
                                   (4, "tesla_tyre", (512, 512), lambda p: round_tyre(p, "MISCHIEFLIN"))],
    "aircraft/global_6000_jet": [(0, "global_jet", None, lambda p: jet(p))],
    "aircraft/prop_plane": [
        (1, "tax_plane", None, lambda p: p.fill((40, 150, 178, 182), (228, 228, 228)).fill((474, 374, 630, 404), (228, 228, 228))),
        (2, "tax_plane_board", None, lambda p: p.fill((856, 42, 960, 64), (850, 70))),
    ],
}
# The two models that are too big to fetch in the cloud: told by the name of their picture file beside the model.
BY_FILE = {
    "cars/porsche_911_930": [
        ("body_plate_baseColor.png", "930_plate", None, lambda p: p.put("L1", (0, 0, 512, 128), clear=True)),
        ("body_930_stickers_baseColor.png", "930_stickers", None, lambda p: p.fill((0, 0, 1024, 1024), (255, 255, 255, 0))
            .put("B4", (14, 440, 284, 710)).put("B15", (22, 70, 262, 310)).fill((302, 334, 986, 530), (14, 14, 15)).put("W4", (330, 400, 958, 500), fit=True)
            .fill((284, 178, 996, 314), (236, 236, 232)).text("MY OTHER CAR IS A PAYMENT", (300, 200, 980, 292), DARK)
            .fill((284, 20, 996, 158), (236, 236, 232)).text("25 YEARS LEFT TO PAY", (300, 40, 980, 138), (190, 30, 26))),
        ("body_930_wunderbaum_baseColor.png", "930_tree", None, lambda p: p.fill((150, 220, 366, 360), (120, 200)).fill((176, 444, 336, 488), (225, 222, 205))
            .text("SMELLS", (178, 292, 330, 340), (225, 222, 205)).text("POORER", (178, 236, 330, 282), (225, 222, 205)).text("Lift-off lemon", (182, 450, 330, 482), (20, 120, 70))),
    ],
    "cars/toyota_ae86": [("body_LicensePlate_baseColor.jpg", "ae86_plate", None, lambda p: p.put("P5", (0, 0, 1024, 512), clear=True))],
}
# Small pieces of a model to take off: material, and the box (metres, in the model's own space) they lie in.
# The artists' own small signatures stay: Lexyc16 on the E34's window, Alex Ka under the McLaren's windscreen
# (assets/vehicles/CREDITS.md).
CUT = {
    "cars/audi_r8_v10": [("Audi Logo", (-0.10, 0.565, -2.20, 0.10, 0.645, -2.07)), ("Audi Logo", (-0.10, 0.785, 2.07, 0.10, 0.86, 2.13)),
                         ("Audi Logo", (-0.33, 0.78, 2.07, -0.24, 0.82, 2.12)), ("Red Audi Logo", (-0.34, 0.77, 2.07, -0.29, 0.82, 2.12)),
                         ("Number Plate", (-0.3, 0.3, -2.3, 0.3, 0.5, -2.1))],
    "cars/toyota_celica": [("badges", (-1, 0, -3, 1, 2, 3)), ("emblem_chrome", (0.33, 0.89, 2.02, 0.50, 0.935, 2.09))],
    "cars/lamborghini_countach": [("Material.003", (-0.46, 0.318, 2.33, -0.195, 0.348, 2.39)), ("Material.003", (-0.23, 0.76, -2.42, -0.01, 0.82, -2.39))],
    "cars/mclaren_f1_1993": [("McLAREN_sidelogo.002", (-0.34, 0.575, -1.48, -0.14, 0.632, -1.32)), ("F1_red_R.002", (0.2, 0.6, 2, 0.5, 0.8, 2.2)),
                             ("chrome2.002", (0.27, 0.665, 2.08, 0.39, 0.70, 2.10))],
    "cars/toyota_hilux": [("Body_parts", b) for b in ((-0.10, 0.93, -2.64, 0.10, 1.062, -2.60), (-0.49, 0.815, 2.56, 0.49, 0.99, 2.61), (-0.665, 1.10, 2.57, -0.50, 1.146, 2.60),
                          (0.445, 1.10, 2.57, 0.67, 1.146, 2.60), (0.855, 1.048, -1.17, 0.875, 1.092, -0.94), (-0.875, 1.048, -1.17, -0.855, 1.093, -0.94),
                          (-0.18, 0.578, -2.662, 0.18, 0.695, -2.656), (-0.256, 0.530, 2.485, 0.256, 0.693, 2.491))],
    "cars/bmw_m3_e30": [("BMW_E30_M3_EMBLEMS", (-0.705, 0.745, -2.075, -0.545, 0.792, -2.04)), ("BMW_E30_M3_EMBLEMS", (0.19, 0.565, 2.03, 0.305, 0.602, 2.065))],
    "cars/tesla_model_3": [("Body_parts", (-0.135, 0.638, 2.14, -0.03, 0.69, 2.23)), ("Body_parts", (0.10, 0.862, -2.28, 0.20, 0.958, -2.25)), ("Body_parts", (-0.12, 0.670, -2.30, 0.42, 0.780, -2.23))],
    "cars/mercedes_maybach_2022": [("Body_parts", b) for b in ((-0.11, 0.843, 2.495, -0.02, 0.956, 2.56), (0.06, 0.965, -2.64, 0.17, 1.066, -2.59),
                                   (0.452, 0.975, -2.58, 0.69, 1.01, -2.47), (0.82, 1.11, -1.655, 0.875, 1.172, -1.555), (-0.715, 1.11, -1.71, -0.66, 1.173, -1.61))],
    "cars/oldsmobile_cutlass_71": [("M_Badge", (-0.50, 0.77, 2.44, 0.50, 0.83, 2.53))],
}
# Badges laid on the body: art, side of the model, (across as seen from there, up), and how big.
LAY = {
    "cars/toyota_hilux": [("B2", "-z", (0, 0.995), dict(height=0.135, flat=True)), ("W2", "+z", (0, 0.903), dict(width=0.86)), ("W10", "+z", (0.555, 1.125), dict(height=0.036, tint=CHROME)),
                          ("W10", "+x", (1.055, 1.07), dict(height=0.036, tint=CHROME)), ("W10", "-x", (-1.055, 1.07), dict(height=0.036, tint=CHROME)),
                          ("P3", "-z", (0, 0.630), dict(width=0.29, flat=True, up=0.012)), ("P3", "+z", (0, 0.612), dict(width=0.31, flat=True))],
    "cars/bmw_m3_e30": [("P2", "-z", (0.058, 0.618), dict(width=0.30))],
    "cars/tesla_model_3": [("B8", "+z", (-0.081, 0.664), dict(height=0.075)), ("B8", "-z", (-0.150, 0.908), dict(height=0.095)), ("P6", "-z", (-0.1505, 0.722), dict(width=0.29))],
    "cars/mercedes_maybach_2022": [("B6", "+z", (-0.060, 0.800), dict(height=0.070)), ("B6", "-z", (-0.115, 1.018), dict(height=0.095))],
    "cars/audi_r8_v10": [("B0", "-z", (0, 0.612), dict(height=0.095)), ("B0", "+z", (0, 0.82), dict(height=0.095)),
                         ("W0", "+z", (-0.205, 0.80), dict(height=0.030, tint=CHROME)), ("L0", "-z", (0, 0.422), dict(width=0.49, flat=True))],
    "cars/toyota_celica": [("B2", "-z", (-0.03, 0.675), dict(height=0.075)), ("B2", "+z", (-0.042, 0.926), dict(height=0.075)),
                           ("W9", "+z", (0.40, 0.913), dict(height=0.034, tint=DARK)), ("W2", "+z", (-0.42, 0.913), dict(height=0.030, tint=DARK))],
    "cars/lamborghini_countach": [("W3", "+z", (-0.327, 0.333), dict(height=0.034, tint=(190, 190, 194))), ("W1", "-z", (0.119, 0.788), dict(height=0.040, tint=(190, 190, 194)))],
    "cars/mclaren_f1_1993": [("B5", "+z", (0.331, 0.684), dict(height=0.044))],
    "cars/oldsmobile_cutlass_71": [("W8", "+z", (0, 0.798), dict(height=0.040, tint=CHROME))],
    "aircraft/merc_hovercar": [("B6", "+z", (0, 0.510), dict(height=0.20, flat=True)), ("B6", "+z", (0, 0.722), dict(height=0.075, flat=True)),
                               ("B6", "-z", (0, 0.812), dict(height=0.125, flat=True))],
}


def round_tyre(p, words):
    """The side of a tyre as a ring in a square picture."""
    k = p.im.width / 1024
    p.round_off(p.im.width / 2, p.im.width / 2, 372 * k if k == 1 else 330 * k, 500 * k)
    for m in (0, 180):
        p.arc(words, p.im.width / 2, p.im.width / 2, 426 * k, m, int(44 * k), (84, 86, 84))
    return p


def first_word(name, part):
    im = art(name, (200, 206, 210))
    return im.crop((0, 0, int(im.width * part), im.height))


def countach_tyre(p):
    p.ring(512, 512, 0, 462, (38, 36, 34))
    return p.arc("PIRATELLI", 512, 512, 418, -65, 46, (190, 190, 190)).arc("P HERO", 512, 512, 418, 50, 46, (190, 190, 190)).arc("WRONG WAY ROUND", 512, 512, 418, 180, 34, (120, 120, 120))


def mclaren_wheel(p):
    p.smooth(256, 256, 186, 244, 31)
    p.arc("MISCHIEFLIN", 256, 256, 216, 0, 22, (92, 92, 94)).arc("MISCHIEFLIN", 256, 256, 216, 180, 22, (92, 92, 94))
    return p.fill((0, 494, 90, 512), (0, 0, 0)).disc(256, 256, 118, (16, 16, 17)).put("B5", (156, 156, 356, 356))


def cutlass_words(p, emblem, script):
    """The part of the badge picture with the emblem and the scripts; the chrome strips beside it stay."""
    p.fill((0, 0, 234, 1024), emblem).fill((234, 0, 461, 1024), script)
    return p.fill((461, 334, 604, 1024), script).fill((604, 458, 657, 1024), script)


def jet(p):
    gold, sky = (139, 97, 4), (200, 202, 207)
    p.only((76, 640, 236, 766), gold, sky, gold).only((338, 640, 506, 766), gold, sky, gold)
    p.fill((138, 662, 230, 682), gold).fill((350, 662, 442, 682), gold).fill((86, 692, 214, 736), gold).fill((366, 692, 494, 736), gold)
    p.text("WARMER", (92, 700, 208, 736), WHITE, slant=0.2).text("WARMER", (372, 700, 488, 736), WHITE, slant=0.2)
    p.fill((900, 655, 990, 688), (895, 640)).text("N0 FLY", (906, 660, 984, 682), (110, 112, 118), slant=0.2)
    p.fill((684, 698, 768, 734), (680, 740)).text("N0 FLY", (690, 704, 762, 727), (110, 112, 118), turn=180, slant=0.2)
    return p.fill((730, 86, 806, 110), (720, 80)).fill((730, 230, 806, 256), (720, 262))


# The old names are also pressed into some surfaces ("relief") and lie in where they shine ("shine").
E30_SIDES = ((20, 60), (198, 240), (272, 312), (452, 490))
# folder -> [(relief or shine, material, new name or None to drop it, painter)]
UNDER = {
    "cars/bmw_e34": [("relief", ".001", None, None), ("relief", "material_47", None, None)],
    "cars/bmw_e36_m3": [("shine", "LicencePlate", None, None)],
    "cars/porsche_911_carrera_4s": [("relief", "license", None, None)],
    "cars/oldsmobile_cutlass_71": [
        ("relief", "M_License", None, None), ("shine", "M_License", None, None),
        ("relief", "M_Badge", "cutlass_badge_relief", lambda p: cutlass_words(p, (128, 128, 255), (128, 128, 255))),
        ("shine", "M_Badge", "cutlass_badge_shine", lambda p: cutlass_words(p, (255, 90, 0), (255, 60, 110)))],
    "cars/gmc_motorhome": [("shine", "clay", "motorhome_shine", lambda p: p.fill((206, 206, 238, 274), (222, 290)).fill((404, 810, 478, 854), (380, 780)))],
    "wheels/stock/bmw_e36_m3": [("shine", "Textures.001", "e36_cap_shine", lambda p: p.fill((40, 755, 385, 890), (200, 740)))],
    "wheels/stock/oldsmobile_cutlass_71": [("relief", "M_Wheel", "cutlass_wheel_relief", lambda p: p.round_off(322, 324, 130, 165)),
                                           ("shine", "M_Wheel", "cutlass_wheel_shine", lambda p: p.round_off(322, 324, 130, 165))],
    "cars/bmw_m3_e30": [("shine", "BMW_E30_M3_EMBLEMS", "e30_badge_shine", lambda p: p.disc(364, 660, 290, (255, 90, 0)))],
    "wheels/stock/bmw_m3_e30": [
        ("relief", "BMW_E30_M3_RIM", "e30_rim_relief", lambda p: p.disc(211, 224, 70, (128, 128, 255))), ("shine", "BMW_E30_M3_RIM", "e30_rim_shine", lambda p: p.disc(211, 224, 70, (255, 90, 0))),
        ("relief", "BMW_E30_M3_TIRE", "e30_tyre_relief", lambda p: p.plain_rows(*E30_SIDES)), ("shine", "BMW_E30_M3_TIRE", "e30_tyre_shine", lambda p: p.plain_rows(*E30_SIDES))],
    "bikes/spy_hypersport": [("shine", "bike_lowblinn6SG", "spy_shine", lambda p: p.fill((286, 456, 352, 508), (280, 440)))],
    "aircraft/global_6000_jet": [("shine", "Matte_Black", "jet_shine", lambda p: p.fill((78, 686, 218, 738), (150, 676)).fill((358, 686, 502, 738), (420, 676))
                                  .fill((896, 658, 970, 686), (890, 700)).fill((684, 700, 762, 728), (680, 740)))],
}


# Models whose pictures are numbered differently from copy to copy: here the materials say which picture is meant.
WEARS = {
    "cars/porsche_911_carrera_4s": {"porsche_lamps": ("tex_shiny",), "porsche_badge": ("logo",), "porsche_plate": ("license",)},
    "bikes/spy_hypersport": {"hyperspill": ("bike_lowblinn6SG",)},
    "wheels/stock/lamborghini_countach": {"countach_badge": ("Material.013", "Material.030"),
                                          "countach_tyre": ("Material.019", "Material.024", "Material.025", "Material.031")},
    "wheels/stock/mclaren_f1_1993": {"mclaren_wheel": ("material_48", "rimbolt", "rimlogo", "tire_side")},
}


def worn(folder, name, number, use):
    """The numbers of the pictures a rule means in this model. "rimlogo" also stands for "rimlogo.001"."""
    names = WEARS.get(folder, {}).get(name)
    if names is None:
        return [number] if number in use else []
    return [n for n, ms in sorted(use.items()) if any(m in names or m.rsplit(".", 1)[0] in names for m in ms)]


# --- all of it ---------------------------------------------------------------------------------
def main(only):
    table = {}
    done = {}
    for folder in list(PICTURES) + [f for f in list(BY_FILE) + list(CUT) + list(LAY)]:
        if folder in table or (only and folder.split("/")[-1] not in only):
            continue
        row = {"pictures": {}, "files": {}, "cut": [], "marks": []}
        here = CARS + folder + "/"
        models = [here + f for f in sorted(os.listdir(here)) if f.endswith(".glb")]
        for number, name, size, paint in PICTURES.get(folder, []):
            for path in models:
                g = Glb(path)
                use = g.pictures()
                for at in worn(folder, name, number, use):
                    for m in use[at]:
                        row["pictures"][m] = name + ".png"
                    if name not in done:
                        im = g.image(at)
                        paint(q := Paint(im)).save(name, size, im.mode in ("RGBA", "LA"))
                        done[name] = True
        for file, name, size, paint in BY_FILE.get(folder, []):
            row["files"][file] = name + ".png"
            if os.path.exists(here + file):
                im = Image.open(here + file)
                paint(Paint(im)).save(name, size, im.mode in ("RGBA", "LA"))
        for kind, material, name, paint in UNDER.get(folder, []):
            row.setdefault(kind, {})[material] = name + ".png" if name else ""
            for path in models:
                g = Glb(path)
                number = g.under(kind, material)
                if name and number is not None and name not in done:
                    paint(Paint(g.image(number))).save(name, None, False)
                    done[name] = True
        body = Glb(here + "body.glb") if os.path.exists(here + "body.glb") else None
        if body is not None and (folder in CUT or folder in LAY):
            names, tris = body.triangles()
            keep = np.ones(len(tris), bool)
            for m, b in CUT.get(folder, []):
                inside = ((tris >= np.array(b[:3])) & (tris <= np.array(b[3:]))).all((1, 2)) & (names == m)
                if not inside.any():
                    raise SystemExit("%s: nothing of %s in %s" % (folder, m, b))
                keep &= ~inside
                row["cut"].append({"material": m, "box": list(b), "faces": int(inside.sum())})
            for what, side, at, how in LAY.get(folder, []):
                row["marks"].append(lay(tris[keep], what, side, at, **how))
        table[folder] = {k: v for k, v in row.items() if v}
        print(folder, {k: len(v) for k, v in table[folder].items()})
    path = OUT + "vehicle_badges.json"
    if only and os.path.exists(path):
        table = {**json.load(open(path)), **table}
    with open(path, "w") as fh:
        json.dump(table, fh, separators=(",", ":"), sort_keys=True)
        fh.write("\n")


if __name__ == "__main__":
    main(sys.argv[1:])
