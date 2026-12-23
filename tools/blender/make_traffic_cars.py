"""Makes a light "traffic copy" of a car: one mesh, one material, one small picture set.

One car:   blender -b --factory-startup -P tools/blender/make_traffic_cars.py -- <body.glb> <wheel.glb or -> <out_dir> <name>
All cars:  blender -b --factory-startup -P tools/blender/make_traffic_cars.py -- --all <game folder> <out_dir>
(In the cloud, `python3 tools/blender/make_traffic_cars.py ...` does the same with the bpy package.)

It only reads the car files and writes to <out_dir>. Per car: <name>.glb, <name>_far.glb, <name>_wheel.glb,
<name>_wheel_far.glb, <name>_albedo.png, <name>_orm.png and, for cars that need it, <name>_normal.png.
All four shapes share the pictures.

Nothing is baked, so nothing smears:
 1. every face nobody can see from outside goes (seats, engine, floor). Windows become dark solid glass.
 2. the outside keeps its own shape and shading. Only small hidden detail (brakes, grille bars, badges) is cut first.
 3. each plain-coloured material becomes one square of colour in the picture, so its edges stay as sharp as the
    shape itself. Only materials with a real picture (lamps, plates, badges, tyres) take room in it.
 4. the paint is marked in the second picture's red, so the game can give each car its own colour.
 5. real makers' names go: the copy wears the same badges and plates as the full car (assets/vehicles/badges).
    With --old-names it is made as the model was.
"""
import copy
import json
import math
import os
import struct
import sys
import time

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]

NEAR_TRIS, FAR_TRIS = 20000, 5000
WHEEL_NEAR, WHEEL_FAR = 2600, 420
GRID = 8                    # one plain colour is an 8 x 8 pixel square
GLASS = ("glass", "window", "windshield", "windscreen", "vidro", "kaca", "windo_")
PAINT = ("paint", "primary", "bodycolor", "body_color")
LAMP = ("light", "lamp", "led", "lens", "signal", "blinker")
NOT_PAINT = ("disk", "wheel", "brake", "caliper")
BRAKE = ("disk_brake", "brakedisk", "caliper", "supra_disc")
# Cars whose paint isn't named: the materials that are the paint, looked up by hand.
PAINT_BY_CAR = {
    "lamborghini_countach": ("Material.012",),
    "mclaren_f1_1993": ("McLaren_F1_1993_By_Alex_Ka.002",),
    "town_bus": (),
    "gmc_motorhome": (),
}
GLASS_BY_CAR = {"lamborghini_countach": ("Material.004", "Material.008")}
LAMP_BY_CAR = {"bmw_e34": ("alum",), "toyota_celica": ("detail_glass_red", "detail_glass_clear", "textured_reflector"),
               "mercedes_maybach_2022": ("Car_Paint.001",)}
# Headlamps that share a material with other parts: material, then left-right, up and front-back limits in metres.
LAMP_BOX = {
    "porsche_911_carrera_4s": [("silver", (0.55, 0.85), (0.55, 0.74), (1.2, 9.0))],
    "audi_r8_v10": [("Clear Glass", (0.4, 1.0), (0.3, 0.80), (-9.0, -1.2)), ("Clear Glass", (0.4, 1.0), (0.3, 0.82), (1.5, 9.0))],
    "toyota_celica": [("glass", (0.3, 0.85), (0.5, 0.80), (-9.0, -1.4))],
    "town_bus": [("glass", (0.55, 1.0), (0.65, 0.95), (5.4, 9.0)), ("chrome", (0.55, 1.0), (0.65, 0.95), (5.4, 9.0)),
                 ("standard111", (0.7, 0.95), (1.0, 1.3), (-9.0, -5.0)), ("standard1111", (0.7, 0.95), (1.0, 1.3), (-9.0, -5.0))],
}
NOT_LAMP = {"audi_r8_v10": ("Headlight Chrome", "Headlight chrome", "Taillight Chrome"),
            "tesla_model_3": ("aluminium_light.0", "back_chrome_light.0", "Carpet_Light.0", "light_night")}
KEEP_LENS_Z = {"oldsmobile_cutlass_71": (-9.0, 0.0)}  # nothing worth seeing under these clear lenses
# How much of its own paint colour a car shows when something darker lies over it.
PAINT_SHADE = {"porsche_911_carrera_4s": 0.62}
# Clear shells over the paint or the lamps: what lies under them is what you see.
DROP_BY_CAR = {"porsche_911_carrera_4s": ("coat",), "bmw_e34": ("Material.001",),
               "mclaren_f1_1993": ("headlightglass.002",), "toyota_celica": ("lights_glass",),
               "tesla_model_3": ("tembus_red.0",)}  # dark glass over its lamps
DROP_NODES = {"mclaren_f1_1993": ("Object_50", "Object_51")}  # VehicleVisuals.BODY_DUPLICATE_NODES
ATLAS = {"oldsmobile_cutlass_71": (2048, 1024), "gmc_motorhome": (2048, 1024)}                  # name -> (width, height) where 1024 x 1024 isn't enough
# A side that is broken in the model is made again from the other one: from here to here along the car.
MIRROR = {"porsche_911_carrera_4s": (1.55, 9.0)}  # its left front corner has torn panels
# Rims in the car's own paint.
WHEEL_PAINT = {"audi_r8_v10": ("Car Paint.001",)}
T0 = time.time()


def log(*x):
    print("[%5.1fs]" % (time.time() - T0), *x, flush=True)


# --- reading a .glb the way the game does ------------------------------------------------------
COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        with open(path, "rb") as fh:
            d = fh.read()
        n = struct.unpack("<I", d[12:16])[0]
        self.j = json.loads(d[20:20 + n])
        self.b = d[20 + n + 8:]

    def acc(self, i):
        a = self.j["accessors"][i]
        w, dt = WIDTH[a["type"]], np.dtype(COMP[a["componentType"]])
        if "bufferView" not in a:
            return np.zeros((a["count"], w), np.float32)
        bv = self.j["bufferViews"][a["bufferView"]]
        off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        stride = bv.get("byteStride", 0) or w * dt.itemsize
        raw = np.frombuffer(self.b, np.uint8, count=stride * (a["count"] - 1) + w * dt.itemsize, offset=off)
        rows = np.lib.stride_tricks.as_strided(raw, (a["count"], w * dt.itemsize), (stride, 1))
        out = np.frombuffer(rows.tobytes(), dt).reshape(-1, w)
        if a.get("normalized") and dt.kind in "iu":
            out = out.astype(np.float32) / np.iinfo(dt).max
        return out

    def image(self, i, cache={}):
        """Rows top to bottom, 0 to 1, as stored (colour pictures still in sRGB)."""
        key = (id(self), i)
        if key not in cache:
            if isinstance(i, str):  # one of our own pictures, by its file
                with open(i, "rb") as fh:
                    data = fh.read()
            else:
                bv = self.j["bufferViews"][self.j["images"][i]["bufferView"]]
                data = self.b[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]
            tmp = os.path.join(bpy.app.tempdir or "/tmp", "tcar_img_%d_%d" % (os.getpid(), len(cache)))
            with open(tmp, "wb") as fh:
                fh.write(data)
            img = bpy.data.images.load(tmp)
            img.colorspace_settings.name = "Non-Color"
            w, h = img.size
            px = np.empty(w * h * 4, np.float32)
            img.pixels.foreach_get(px)
            has_alpha = img.channels in (2, 4)
            bpy.data.images.remove(img)
            os.remove(tmp)
            px = px.reshape(h, w, 4)[::-1].copy()
            if not has_alpha:
                px[..., 3] = 1.0
            cache[key] = px
        return cache[key]


def node_matrix(n):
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


class Mat:
    """What the game knows of one material."""

    def __init__(self, glb, m, car, where):
        q = m.get("pbrMetallicRoughness", {})
        self.name = m.get("name", "-")
        self.glb = glb
        self.color = np.array(q.get("baseColorFactor", [1, 1, 1, 1]), float)  # linear
        self.rough = float(q.get("roughnessFactor", 1.0))
        self.metal = float(q.get("metallicFactor", 1.0))
        self.blend = m.get("alphaMode", "OPAQUE") != "OPAQUE"
        if not self.blend:
            self.color[3] = 1.0
        self.uvmove = (0.0, 0.0, 1.0, 1.0)
        self.img = {}
        for k, t in (("col", q.get("baseColorTexture")), ("mr", q.get("metallicRoughnessTexture")), ("nrm", m.get("normalTexture"))):
            if t is not None:
                tex = glb.j["textures"][t["index"]]
                src = tex.get("source", tex.get("extensions", {}).get("EXT_texture_webp", {}).get("source"))
                if src is None:
                    continue
                self.img[k] = src
                if k == "col" or "col" not in self.img:
                    x = t.get("extensions", {}).get("KHR_texture_transform", {})
                    self.uvmove = tuple(x.get("offset", [0, 0])) + tuple(x.get("scale", [1, 1]))
        em = m.get("emissiveTexture")
        if em is not None and glb.j["textures"][em["index"]].get("source") != self.img.get("col"):
            self.img["em"] = glb.j["textures"][em["index"]].get("source")  # shows which parts of the picture are lamps
        if m.get("extensions", {}).get("KHR_materials_transmission", {}).get("transmissionFactor", 0) > 0.5 and "col" not in self.img:
            self.blend, self.color[3] = True, min(self.color[3], 0.6)
        n = self.name.lower()
        self.kind = "other"
        alpha = self.color[3]
        lamp_name = any(k in n for k in LAMP) and "interior" not in n and "black" not in n
        if self.name in DROP_BY_CAR.get(car, ()):
            self.kind = "drop"
        elif self.name in LAMP_BY_CAR.get(car, ()):
            lamp_name = True
        elif self.name in GLASS_BY_CAR.get(car, ()):
            self.kind = "glass"
        elif any(k in n for k in GLASS) and not lamp_name and "detail" not in n and "headlight" not in n:
            self.kind = "glass"
        elif self.blend and lamp_name and "col" in self.img:
            self.kind = "lens"       # its clear parts go: the lamp under them is what you see. Amber and red stay.
        elif self.blend and alpha < 0.5:
            self.kind = "drop"
        elif self.blend and alpha < 0.95 and not lamp_name and "logo" not in n and "col" not in self.img:
            self.kind = "glass"
        elif car in PAINT_BY_CAR:
            if self.name in PAINT_BY_CAR[car]:
                self.kind = "paint"
        elif any(k in n for k in PAINT) and not any(k in n for k in NOT_PAINT):
            self.kind = "paint"
        glow = np.array(m.get("emissiveFactor", [0, 0, 0]), float) * m.get("extensions", {}).get("KHR_materials_emissive_strength", {}).get("emissiveStrength", 1.0)
        if self.name in NOT_LAMP.get(car, ()):
            lamp_name = False
        if glow.max() > 0.3 and "emissiveTexture" not in m and self.kind == "other":
            lamp_name = True
            self.color[:3] = np.maximum(self.color[:3], np.clip(glow, 0, 0.9))
        self.lamp = lamp_name and self.kind in ("other", "lens")
        self.brake = any(k in n for k in BRAKE)
        self.where = where

    def average(self):
        """Colour (linear rgb), alpha, rough, metal over the whole picture."""
        c, a, r, m = self.color[:3].copy(), self.color[3], self.rough, self.metal
        if "col" in self.img:
            px = self.glb.image(self.img["col"])
            w = np.maximum(px[..., 3:4], 1e-3) if self.blend else np.ones_like(px[..., 3:4])
            c = c * ((to_linear(px[..., :3]) * w).sum((0, 1)) / w.sum())
            if self.blend:
                a *= float(px[..., 3].mean())
        if "mr" in self.img:
            px = self.glb.image(self.img["mr"])
            r *= float(px[..., 1].mean())
            m *= float(px[..., 2].mean())
        return c, a, r, m


def to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


class Soup:
    """Triangles with their own corners: P, N, U per vertex, T vertex numbers, M material per triangle."""

    def __init__(self, P, N, U, T, M):
        self.P, self.N, self.U, self.T, self.M = P, N, U, T, M

    def pick(self, mask):
        return Soup(self.P, self.N, self.U, self.T[mask], self.M[mask])


# --- our own badges and plates (tools/vehicles/make_badges.py) ----------------------------------
def badges_of(path):
    """The model's row in vehicle_badges.json, and the folder of our pictures. An empty row with --old-names."""
    folder, file = os.path.split(os.path.abspath(path).replace(os.sep, "/"))
    root, _, model = folder.partition("/assets/vehicles/")
    ours = root + "/assets/vehicles/badges/"
    if "--old-names" in ARGV or not model or not os.path.exists(ours + "vehicle_badges.json"):
        return {}, ours
    with open(ours + "vehicle_badges.json", encoding="utf-8") as fh:
        row = json.load(fh).get(model, {})
    return (row if file == "body.glb" else {k: v for k, v in row.items() if k not in ("cut", "marks")}), ours


def swap_pictures(g, mats, row, ours):
    """The same swaps as core/vehicles/vehicle_badges.gd: the picture, and what lies under it (relief and shine)."""
    count = 0
    for m in mats:
        name = g.j["images"][m.img["col"]].get("name", "") if "col" in m.img else ""
        by_file = {os.path.splitext(k)[0]: v for k, v in row.get("files", {}).items()}.get("body_" + name, "")
        new = row.get("pictures", {}).get(m.name, by_file)
        if new and "col" in m.img:
            m.img["col"] = ours + new
            count += 1
        for key, table in (("nrm", "relief"), ("mr", "shine")):
            under = row.get(table, {}).get(m.name, "" if by_file else None)
            if under is None or key not in m.img:
                continue
            if under:
                m.img[key] = ours + under
            else:
                del m.img[key]
                if key == "mr":
                    m.rough, m.metal = 0.5, 0.0
    return count


def cut_and_lay(s, g, mats, row, ours, car, where):
    """Takes the raised letters off and lays our badges on, each with a material of its own."""
    keep = np.ones(len(s.T), bool)
    corners = s.P[s.T]
    names = np.array([m.name for m in mats])[s.M]
    for c in row.get("cut", []):
        lo, hi = np.array(c["box"][:3]) - 1e-4, np.array(c["box"][3:]) + 1e-4
        keep &= ~((names == c["material"]) & (corners >= lo).all((1, 2)) & (corners <= hi).all((1, 2)))
    parts = [s.pick(keep)]
    for k, q in enumerate(row.get("marks", [])):
        tint = to_linear(np.array([int(q["tint"][i:i + 2], 16) / 255 for i in (0, 2, 4)]))
        m = Mat(g, {"name": "own_badges %d" % k, "alphaMode": "BLEND",
                    "pbrMetallicRoughness": {"baseColorFactor": tint.tolist() + [1.0], "roughnessFactor": 0.35, "metallicFactor": 0.0}}, car, where)
        m.img["col"] = ours + "vehicle_badges.png"
        mats.append(m)
        i = np.arange(q["rows"] * q["cols"]).reshape(q["rows"], q["cols"])
        a, b, c, d = i[:-1, :-1].ravel(), i[:-1, 1:].ravel(), i[1:, :-1].ravel(), i[1:, 1:].ravel()
        t = np.concatenate([np.stack([a, c, b], 1), np.stack([b, c, d], 1)])
        parts.append(Soup(np.array(q["pos"], float).reshape(-1, 3), np.array(q["nor"], float).reshape(-1, 3), np.array(q["uv"], float).reshape(-1, 2),
                          t, np.full(len(t), len(mats) - 1)))
    log("  own badges: %d faces off, %d badges on" % ((~keep).sum(), len(parts) - 1))
    return join(parts)


def load(path, car, mats, where):
    g = Glb(path)
    first = len(mats)
    for m in g.j.get("materials", []):
        mats.append(Mat(g, m, car, where))
    row, ours = badges_of(path)
    if row:
        log("  own pictures:", swap_pictures(g, mats[first:], row, ours))
    mats.append(Mat(g, {"name": "none", "pbrMetallicRoughness": {"metallicFactor": 0.0}}, car, where))
    none = len(mats) - 1
    P, N, U, T, M = [], [], [], [], []
    count = 0
    skip = DROP_NODES.get(car, ()) if where == "body" else ()

    def walk(i, parent):
        nonlocal count
        n = g.j["nodes"][i]
        if n.get("name", "").replace(".", "_") in skip:
            return
        mw = parent @ node_matrix(n)
        if "mesh" in n:
            nm = np.linalg.inv(mw[:3, :3]).T
            for q in g.j["meshes"][n["mesh"]]["primitives"]:
                at = q["attributes"]
                p = g.acc(at["POSITION"]).astype(float) @ mw[:3, :3].T + mw[:3, 3]
                t = g.acc(q["indices"]).reshape(-1, 3).astype(np.int64)
                if np.linalg.det(mw[:3, :3]) < 0:
                    t = t[:, ::-1]
                nn = g.acc(at["NORMAL"]).astype(float) @ nm.T if "NORMAL" in at else np.zeros_like(p)
                nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-9)
                mi = first + q["material"] if "material" in q else none
                key = "TEXCOORD_0"  # the game's importer reads the first set, whatever the file asks for
                u = g.acc(at[key]).astype(float) if key in at else np.zeros((len(p), 2))
                ox, oy, sx, sy = mats[mi].uvmove
                P.append(p); N.append(nn); U.append(u * (sx, sy) + (ox, oy)); T.append(t + count)
                M.append(np.full(len(t), mi))
                count += len(p)
        for c in n.get("children", []):
            walk(c, mw)

    for r in g.j["scenes"][g.j.get("scene", 0)]["nodes"]:
        walk(r, np.eye(4))
    s = Soup(np.concatenate(P), np.concatenate(N), np.concatenate(U), np.concatenate(T), np.concatenate(M))
    return cut_and_lay(s, g, mats, row, ours, car, where) if row.get("cut") or row.get("marks") else s


def without_clear_covers(s, mats, tall, long, car=""):
    """Drops the clear parts of lamp lenses, and window glass that is really a lamp cover: small, low, at an end."""
    keep = np.ones(len(s.T), bool)
    for m in np.unique(s.M):
        if mats[m].kind == "lens":
            ix = np.nonzero(s.M == m)[0]
            px = mats[m].glb.image(mats[m].img["col"])
            h, w = px.shape[:2]
            uv = np.mod(s.U[s.T[ix]].mean(1), 1.0)
            c = px[(uv[:, 1] * h).astype(int) % h, (uv[:, 0] * w).astype(int) % w]
            zmin, zmax = KEEP_LENS_Z.get(car, (9.0, 9.0))
            z = s.P[s.T[ix]].mean(1)[:, 2]
            clear = ((z < zmin) | (z > zmax)) & ((c[:, :3].max(1) - c[:, :3].min(1)) < 0.25) & (c[:, 3] * mats[m].color[3] < 0.6)
            keep[ix[clear]] = False
            mats[m].kind, mats[m].color[3] = "other", max(mats[m].color[3], 0.9)
            log("  lens", mats[m].name, "clear", int(clear.sum()), "coloured", int((~clear).sum()))
    pc = patches(s)
    mid = s.P[s.T].mean(1)
    for m in np.unique(s.M):
        if mats[m].kind != "glass" or mats[m].color[3] > 0.8 or mats[m].img:
            continue
        ix = np.nonzero(s.M == m)[0]
        for p in np.unique(pc[ix]):
            k = ix[pc[ix] == p]
            v = s.P[s.T[k].ravel()]
            c = mid[k].mean(0)
            if (v.max(0) - v.min(0)).max() < 0.95 and v[:, 1].max() < 0.72 * tall and abs(c[2]) > 0.3 * long:
                keep[k] = False
        if not keep[ix].all():
            log("  lamp covers taken off:", mats[m].name, int((~keep[ix]).sum()))
    return s.pick(keep)


def mirror(s, mats, car):
    """Swaps the left side of one stretch of the car for the right side turned over. Plates and badges stay."""
    z0, z1 = MIRROR[car]
    mid = s.P[s.T].mean(1)
    here = (mid[:, 2] > z0) & (mid[:, 2] < z1) & np.array(["col" not in m.img for m in mats])[s.M]
    keep, take = ~(here & (mid[:, 0] < 0)), here & (mid[:, 0] > 0)
    flip = np.array([-1.0, 1.0, 1.0])
    n = len(s.P)
    log("  left side made from the right:", int((~keep).sum()), "faces out,", int(take.sum()), "in")
    return Soup(np.vstack([s.P, s.P * flip]), np.vstack([s.N, s.N * flip]), np.vstack([s.U, s.U]),
                np.vstack([s.T[keep], s.T[take][:, ::-1] + n]), np.concatenate([s.M[keep], s.M[take]]))


def split_lamps(s, mats, car):
    """Gives the faces inside a LAMP_BOX their own copy of the material, marked as a lamp."""
    mid = s.P[s.T].mean(1)
    M = s.M.copy()
    for name, xs, ys, zs in LAMP_BOX.get(car, ()):
        for m in [i for i in np.unique(s.M) if mats[i].name == name]:
            inside = (s.M == m) & (np.abs(mid[:, 0]) > xs[0]) & (np.abs(mid[:, 0]) < xs[1]) & (mid[:, 1] > ys[0]) \
                & (mid[:, 1] < ys[1]) & (mid[:, 2] > zs[0]) & (mid[:, 2] < zs[1])
            c = copy.copy(mats[m])
            c.lamp, c.name, c.kind = True, name + " lamp", "other"
            mats.append(c)
            M[inside] = len(mats) - 1
            log("  lamp faces:", name, int(inside.sum()))
    return Soup(s.P, s.N, s.U, s.T, M)


def unpack(s, mats):
    """recut_car.py paints the plain colours of a car side by side in one small picture. Cut down further, a face would
    reach across two of them, so each colour is a plain material again here."""
    M = s.M.copy()
    for m in [i for i in np.unique(s.M) if mats[i].name == "Body_parts" and "col" in mats[i].img]:
        ix = np.nonzero(s.M == m)[0]
        uv = s.U[s.T[ix]]
        flat = np.ptp(uv, axis=1).max(1) < 1e-4
        px = []
        for k in ("col", "mr"):
            im = mats[m].glb.image(mats[m].img[k])
            at = np.mod(uv[flat, 0], 1.0) * (im.shape[1], im.shape[0])
            px.append(im[at[:, 1].astype(int) % im.shape[0], at[:, 0].astype(int) % im.shape[1], :3])
        for c in np.unique(np.hstack(px), axis=0):
            one = copy.copy(mats[m])
            one.img, one.color = {}, np.append(mats[m].color[:3] * to_linear(c[:3]), 1.0)
            one.rough, one.metal = mats[m].rough * float(c[4]), mats[m].metal * float(c[5])
            mats.append(one)
            M[ix[flat][(np.hstack(px) == c).all(1)]] = len(mats) - 1
        log("  one picture back to", len(np.unique(M[ix])), "materials,", int(flat.sum()), "of", len(ix), "faces")
    return Soup(s.P, s.N, s.U, s.T, M)


def lamps_as_before(s, mats, was, car):
    """A repaired body (recut_car.py) keeps its lamps in one material with all else: --was=<the body before the repair>
    says where they are. A face of that material is a lamp when it lies on one of the old body's lamps."""
    before = []
    old = load(was, car, before, "body")
    old = old.pick(np.array([m.lamp for m in before])[old.M])
    if not len(old.T):
        return s
    near = bvh_of(old)
    mid, M = s.P[s.T].mean(1), s.M.copy()
    for m in [i for i in np.unique(s.M) if mats[i].name == "Body_parts"]:
        ix = np.nonzero(s.M == m)[0]
        on = np.array([near.find_nearest(tuple(p), 0.008)[0] is not None for p in mid[ix]])
        c = copy.copy(mats[m])
        c.lamp, c.name, c.kind = True, c.name + " lamp", "other"
        mats.append(c)
        M[ix[on]] = len(mats) - 1
        if on.any():
            log("  lamp faces as before the repair:", int(on.sum()), "of", len(ix))
    return Soup(s.P, s.N, s.U, s.T, M)


def tri_normals(s):
    a, b, c = s.P[s.T[:, 0]], s.P[s.T[:, 1]], s.P[s.T[:, 2]]
    n = np.cross(b - a, c - a)
    ln = np.linalg.norm(n, axis=1)
    return n / np.maximum(ln, 1e-12)[:, None], ln * 0.5


def bvh_of(s):
    used, inv = np.unique(s.T, return_inverse=True)
    return BVHTree.FromPolygons([tuple(p) for p in s.P[used]], [tuple(t) for t in inv.reshape(-1, 3).tolist()])


SPOTS = np.array([(1, 1, 1), (2.4, .3, .3), (.3, 2.4, .3), (.3, .3, 2.4), (1.4, 1.4, .2), (.2, 1.4, 1.4), (1.4, .2, 1.4)]) / 3.0


def visible(s, dirs):
    """True for each triangle that some straight line from outside reaches."""
    tree = bvh_of(s)
    nrm, area = tri_normals(s)
    seen = np.zeros(len(s.T), bool)
    corners = s.P[s.T]
    for k in range(len(s.T)):
        if area[k] < 1e-10:
            continue
        n = Vector(nrm[k])
        pts = np.einsum("ij,jk->ik", SPOTS if area[k] > 1.5e-4 else SPOTS[:1], corners[k])
        for p in pts:
            p = Vector(p)
            for d in dirs:
                side = n.dot(d)
                if abs(side) < 0.05:
                    continue
                if tree.ray_cast(p + d * 0.003 + n * (0.001 if side > 0 else -0.001), d, 30.0)[0] is None:
                    seen[k] = True
                    break
            if seen[k]:
                break
    return seen


def sphere(count, keep):
    out = []
    for i in range(count):
        y = 1.0 - 2.0 * (i + 0.5) / count
        r = math.sqrt(max(0.0, 1.0 - y * y))
        d = Vector((r * math.cos(i * 2.399963), y, r * math.sin(i * 2.399963)))
        if keep(d):
            out.append(d)
    return out


# --- fewer triangles, same shading -------------------------------------------------------------
def patches(s):
    """Triangles that share corners share smooth shading and one piece of picture: number those pieces."""
    parent = np.arange(len(s.P))

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x
    for a, b, c in s.T.tolist():
        ra, rb, rc = find(a), find(b), find(c)
        parent[rb] = ra
        parent[find(rc)] = ra
    roots = np.array([find(a) for a in s.T[:, 0].tolist()])
    return np.unique(roots, return_inverse=True)[1]


def reduce(s, target):
    """Blender's edge collapse on the bare shape, then every new corner takes its shading and picture place
    from the same smooth piece of the old shape. That keeps panels flat and panel edges sharp."""
    if len(s.T) <= target or len(s.T) == 0:
        return s
    key = np.concatenate([np.round(s.P[s.T.ravel()] / 2e-5), np.repeat(s.M, 3)[:, None]], axis=1)
    uniq, where, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inv = inv.reshape(-1, 3)
    pts = s.P[s.T.ravel()][where]
    ok = (inv[:, 0] != inv[:, 1]) & (inv[:, 1] != inv[:, 2]) & (inv[:, 0] != inv[:, 2])
    me = bpy.data.meshes.new("cut")
    me.from_pydata(pts.tolist(), [], inv[ok].tolist())
    me.polygons.foreach_set("material_index", (s.M[ok] - s.M.min()).astype(np.int32))
    for _ in range(int(s.M.max() - s.M.min()) + 1):
        me.materials.append(None)
    me.validate()
    ob = bpy.data.objects.new("cut", me)
    bpy.context.collection.objects.link(ob)
    mod = ob.modifiers.new("cut", "DECIMATE")
    mod.ratio = target / len(me.polygons)
    mod.use_collapse_triangulate = True
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    out = ev.to_mesh()
    out.calc_loop_triangles()
    P = np.empty(len(out.vertices) * 3, np.float32); out.vertices.foreach_get("co", P); P = P.reshape(-1, 3).astype(float)
    T = np.empty(len(out.loop_triangles) * 3, np.int32); out.loop_triangles.foreach_get("vertices", T); T = T.reshape(-1, 3)
    M = np.empty(len(out.loop_triangles), np.int32); out.loop_triangles.foreach_get("material_index", M); M = M + s.M.min()
    ev.to_mesh_clear()
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)

    src_n, _ = tri_normals(s)
    piece = patches(s)
    by_mat = {m: np.nonzero(s.M == m)[0] for m in np.unique(s.M)}
    trees = {m: bvh_of(s.pick(ix)) for m, ix in by_mat.items()}
    by_piece = {}
    for k, p in enumerate(piece.tolist()):
        by_piece.setdefault(p, []).append(k)
    ptree = {}
    face = Soup(P, P, P, T, M)
    fn, _ = tri_normals(face)
    NP, NN, NU, NT, NM = [], [], [], [], []
    for k in range(len(T)):
        m = int(M[k])
        c = P[T[k]]
        mid = Vector(c.mean(0))
        near = trees[m].find_nearest(mid)
        if near[0] is None:
            continue
        best, score = near[2], -9.0
        for hit in trees[m].find_nearest_range(mid, max(near[3] * 1.5, 0.004))[:40]:
            v = float(src_n[by_mat[m][hit[2]]] @ fn[k]) - hit[3] * 40.0
            if v > score:
                best, score = hit[2], v
        p = int(piece[by_mat[m][best]])
        if p not in ptree:
            ix = np.array(by_piece[p])
            ptree[p] = (bvh_of(s.pick(ix)), ix)
        tree, ix = ptree[p]
        base = len(NP)
        for q in c:
            loc, _, hit, _ = tree.find_nearest(Vector(q))
            tri = s.T[ix[hit]]
            a, b, d = s.P[tri[0]], s.P[tri[1]], s.P[tri[2]]
            e0, e1, e2 = b - a, d - a, np.array(loc) - a
            d00, d01, d11, d20, d21 = e0 @ e0, e0 @ e1, e1 @ e1, e2 @ e0, e2 @ e1
            den = d00 * d11 - d01 * d01
            if abs(den) < 1e-18:
                w = np.array([1.0, 0, 0])
            else:
                y = (d11 * d20 - d01 * d21) / den
                z = (d00 * d21 - d01 * d20) / den
                w = np.clip([1 - y - z, y, z], 0, 1)
                w /= w.sum()
            nv = w @ s.N[tri]
            nl = np.linalg.norm(nv)
            NP.append(q); NN.append(nv / nl if nl > 1e-6 else fn[k]); NU.append(w @ s.U[tri])
        NT.append((base, base + 1, base + 2)); NM.append(m)
    return weld(Soup(np.array(NP), np.array(NN), np.array(NU), np.array(NT), np.array(NM)))


def weld(s):
    """Joins corners that are the same in every way."""
    c = s.T.ravel()
    key = np.concatenate([np.round(s.P[c] / 1e-5), np.round(s.N[c] / 0.004), np.round(s.U[c] / 1e-5), np.repeat(s.M, 3)[:, None]], axis=1)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    return Soup(s.P[c][first], s.N[c][first], s.U[c][first], inv.reshape(-1, 3), s.M)


def join(parts):
    parts = [p for p in parts if len(p.T)]
    off, T = 0, []
    for p in parts:
        T.append(p.T + off)
        off += len(p.P)
    return Soup(np.concatenate([p.P for p in parts]), np.concatenate([p.N for p in parts]), np.concatenate([p.U for p in parts]),
                np.concatenate(T), np.concatenate([p.M for p in parts]))


def compact(s):
    used, inv = np.unique(s.T, return_inverse=True)
    return Soup(s.P[used], s.N[used], s.U[used], inv.reshape(-1, 3), s.M)


def drop_small(s, size):
    """Without the pieces too small to see from afar."""
    pc = patches(s)
    keep = np.ones(len(s.T), bool)
    lo = np.full((pc.max() + 1, 3), 1e9); hi = -lo
    for c in range(3):
        np.minimum.at(lo, pc, s.P[s.T[:, c]]); np.maximum.at(hi, pc, s.P[s.T[:, c]])
    return s.pick(keep & ((hi - lo).max(1)[pc] > size))


def shares(s, mats, target):
    """Triangles per material: more for what covers more of the car, so a fine mesh can't starve the grille."""
    _, ar = tri_normals(s)
    ms = np.unique(s.M)
    have = np.array([(s.M == m).sum() for m in ms], float)
    area = np.array([ar[s.M == m].sum() for m in ms])
    weight = np.sqrt(np.maximum(area, 1e-4) * have) * np.array([2.5 if mats[m].kind in ("paint", "glass") else 0.12 if mats[m].brake else 1.0 for m in ms])
    lo, hi = 0.0, 1e7
    for _ in range(60):
        d = (lo + hi) / 2
        if np.minimum(have, weight * d).sum() > target:
            hi = d
        else:
            lo = d
    return {int(m): int(max(12, x)) for m, x in zip(ms, np.minimum(have, weight * lo))}


def body_cut(s, mats, target):
    want = shares(s, mats, target)
    return join([reduce(s.pick(s.M == m), n) for m, n in want.items()])


# --- the pictures ------------------------------------------------------------------------------
def shrink(px, w, h):
    """Exact box average of an (H, W, C) picture down to h x w."""
    for axis, n in ((0, h), (1, w)):
        size = px.shape[axis]
        if n == size:
            continue
        cs = np.concatenate([np.zeros_like(np.take(px, [0], axis)), np.cumsum(px, axis=axis, dtype=np.float64)], axis=axis)
        e = np.linspace(0, size, n + 1)
        i = np.minimum(e.astype(int), size - 1)
        f = (e - i).reshape((-1, 1, 1) if axis == 0 else (1, -1, 1))
        at = np.take(cs, i, axis) * (1 - f) + np.take(cs, i + 1, axis) * f
        px = np.diff(at, axis=axis) * (n / size)
    return px


class Region:
    """A piece of one material's picture that some visible face uses."""
    PAD = 4
    shade = 1.0

    def __init__(self, mat_ids, box, density, area):
        self.mats, self.box, self.density, self.area = mat_ids, box, density, area  # box in picture units: u0 v0 u1 v1
        self.weight = 1.0

    def pixels(self, mats, under, dominant, pieces=()):
        """colour (linear 3), lamp, paint, rough, metal, normal xy for the box plus a margin."""
        m = mats[self.mats[0]]
        sizes = [m.glb.image(i).shape[:2] for i in m.img.values()]
        H, W = max(x[0] for x in sizes), max(x[1] for x in sizes)
        x0, y0 = math.floor(self.box[0] * W), math.floor(self.box[1] * H)
        x1, y1 = max(math.ceil(self.box[2] * W), x0 + 1), max(math.ceil(self.box[3] * H), y0 + 1)
        self.src = (x0, y0, x1, y1, W, H)
        mx, my = self.PAD * (x1 - x0) / self.w, self.PAD * (y1 - y0) / self.h
        # sample exactly the padded box
        W2, H2 = self.w + 2 * self.PAD, self.h + 2 * self.PAD
        cx = x0 - mx + (np.arange(W2 * 4) + 0.5) / (W2 * 4) * (x1 - x0 + 2 * mx)
        cy = y0 - my + (np.arange(H2 * 4) + 0.5) / (H2 * 4) * (y1 - y0 + 2 * my)

        def take(which):
            px = m.glb.image(m.img[which])
            h, w = px.shape[:2]
            fx, fy = cx * w / W - 0.5, cy * h / H - 0.5
            ix, iy = np.floor(fx).astype(int), np.floor(fy).astype(int)
            tx, ty = (fx - ix)[None, :, None], (fy - iy)[:, None, None]
            g = lambda yy, xx: px[np.mod(yy, h)][:, np.mod(xx, w)]
            return (g(iy, ix) * (1 - tx) + g(iy, ix + 1) * tx) * (1 - ty) + (g(iy + 1, ix) * (1 - tx) + g(iy + 1, ix + 1) * tx) * ty

        shape = (H2 * 4, W2 * 4)
        out = np.zeros(shape + (9,))
        col = np.ones(shape + (4,)) * m.color
        if "col" in m.img:
            px = take("col")
            col[..., :3] *= to_linear(px[..., :3])
            if m.blend:
                col[..., 3] *= px[..., 3]
        rough, metal = np.full(shape, m.rough), np.full(shape, m.metal)
        if "mr" in m.img:
            px = take("mr")
            rough, metal = rough * px[..., 1], metal * px[..., 2]
        paint = np.zeros(shape)
        rgb = col[..., :3]
        if any(mats[i].kind == "paint" for i in self.mats):
            dom = dominant
            lum = np.array([0.2126, 0.7152, 0.0722])
            tone = lambda c: c / np.maximum(c.sum(-1, keepdims=True), 1e-4)
            far = np.abs(tone(rgb) - tone(dom)).sum(-1)
            shade = (rgb @ lum) / max(dom @ lum, 1e-4)
            paint = np.clip((0.22 - far) / 0.08, 0, 1) * np.clip((2.2 - shade) / 0.4, 0, 1) * np.clip((shade - 0.18) / 0.15, 0, 1)
            paint *= np.clip((0.6 - metal) / 0.2, 0, 1) if metal.std() > 0.05 else 1.0
            rgb = rgb * (1 - paint[..., None]) + (0.8 * np.clip(shade, 0, 1.25))[..., None] * paint[..., None]
        if m.blend:
            a = np.clip(col[..., 3], 0, 1)[..., None]
            uc, ur, um, up = under
            low = np.ones(shape + (6,)) * np.concatenate([np.full(3, 0.8 * self.shade) if up else uc, [ur, um, float(up)]])
            for (u0, v0, u1, v1), (pc, pr, pm, pp) in pieces:
                yy = slice(*np.searchsorted(cy, (v0 * H - 1, v1 * H + 1)))
                xx = slice(*np.searchsorted(cx, (u0 * W - 1, u1 * W + 1)))
                low[yy, xx] = np.concatenate([np.full(3, 0.8 * self.shade) if pp else pc, [pr, pm, float(pp)]])
            if m.lamp:  # coloured glass colours what shines through it
                peak = rgb.max(-1, keepdims=True)
                tint = np.where(peak - rgb.min(-1, keepdims=True) > 0.25 * peak, rgb / np.maximum(peak, 1e-3), 1.0)
                low[..., :3] *= tint
            rgb = rgb * a + low[..., :3] * (1 - a)
            rough = rough * a[..., 0] + low[..., 3] * (1 - a[..., 0])
            metal = metal * a[..., 0] + low[..., 4] * (1 - a[..., 0])
            paint = paint * a[..., 0] + low[..., 5] * (1 - a[..., 0])
        out[..., :3] = rgb
        if "em" in m.img:
            out[..., 3] = np.clip(take("em")[..., :3].max(-1) * 1.6 - 0.2, 0, 1)
        out[..., 3] = out[..., 3] if "em" in m.img else 1.0 if m.lamp else 0.5 if m.kind == "glass" else 0.0
        out[..., 4], out[..., 5], out[..., 6] = paint, rough, metal
        if "nrm" in m.img:
            out[..., 7:9] = take("nrm")[..., :2] * 2 - 1
        return shrink(out, W2, H2)


def dominant_colour(s, mats, m):
    """The colour most of a painted material's faces wear."""
    mat = mats[m]
    if "col" not in mat.img:
        return mat.color[:3]
    px = mat.glb.image(mat.img["col"])
    q = s.pick(s.M == m)
    _, ar = tri_normals(q)
    uv = np.mod(q.U[q.T].mean(1), 1.0)
    h, w = px.shape[:2]
    c = to_linear(px[(uv[:, 1] * h).astype(int) % h, (uv[:, 0] * w).astype(int) % w, :3]) * mat.color[:3]
    order = np.argsort(c.sum(1))
    cum = np.cumsum(ar[order])
    vals = np.round(to_srgb(c) * 12).astype(int)
    keys, inv = np.unique(vals, axis=0, return_inverse=True)
    wts = np.bincount(inv.ravel(), ar)
    pick = inv.ravel() == wts.argmax()
    return (c[pick] * ar[pick, None]).sum(0) / ar[pick].sum()


def what_is_under(shell, mats):
    """For each see-through picture (badge, sticker, lens): colour, rough, metal and paint of what it lies on."""
    out, pieces = {}, {}
    tree = bvh_of(shell)
    nrm, area = tri_normals(shell)
    pc = patches(shell)

    def look(b):
        c, _, r, me = mats[b].average()
        return (c, r, me, mats[b].kind == "paint")
    for m in np.unique(shell.M):
        if not (mats[m].blend and mats[m].img):
            continue
        votes, piece_votes = {}, {}
        ix = np.nonzero(shell.M == m)[0]
        for k in ix[np.argsort(-area[ix])][:1500]:
            mid = Vector(shell.P[shell.T[k]].mean(0))
            for sgn in (-1, 1):
                d, start, reach = Vector(nrm[k]) * sgn, mid, 0.06
                for _ in range(6):
                    hit = tree.ray_cast(start + d * 1e-4, d, reach)
                    if hit[0] is None:
                        break
                    hm = int(shell.M[hit[2]])
                    if hm != m:
                        votes[hm] = votes.get(hm, 0.0) + area[k]
                        pv = piece_votes.setdefault(int(pc[k]), {})
                        pv[hm] = pv.get(hm, 0.0) + area[k]
                        break
                    start = hit[0]
        if mats[m].lamp:         # a lamp's glass lies on its own reflector, never on paint
            votes = {k: v for k, v in votes.items() if mats[k].kind == "other"}
        best = max(votes, key=votes.get) if votes else None
        if mats[m].lamp:  # noqa: a reflector
            out[m] = (np.full(3, 0.35), 0.25, 0.5, False)
        elif mats[m].kind == "glass" or best is None:
            out[m] = (np.array([0.012, 0.014, 0.017]), 0.08, 0.0, False)
        else:
            out[m] = look(best)
            for p, v in piece_votes.items():
                b = max(v, key=v.get)
                if b != best:
                    q = shell.U[shell.T[ix[pc[ix] == p]].ravel()]
                    pieces.setdefault(int(m), []).append((tuple(q.min(0)) + tuple(q.max(0)), look(b)))
        log("  under", mats[m].name, "->", mats[best].name if best is not None else "nothing", "paint" if out[m][3] else np.round(out[m][0], 2), "and %d pieces on something else" % len(pieces.get(int(m), [])))
    return out, pieces


def find_regions(s, mats):
    """Which materials need a picture, and which piece of it. Moves tiled pieces back into the first tile."""
    U = s.U
    pc = patches(s)
    _, area = tri_normals(s)
    regions, flat = [], set()
    for m in np.unique(s.M):
        if not mats[m].img or ("col" not in mats[m].img and "mr" not in mats[m].img and not mats[m].lamp):
            flat.add(int(m))
            continue
        if "col" in mats[m].img:
            px = mats[m].glb.image(mats[m].img["col"])
            if px[..., :3].std((0, 1)).max() < 0.02 and px[..., 3].std() < 0.02:
                flat.add(int(m))  # one plain colour stored as a picture
                continue
        elif mats[m].kind == "paint" or not mats[m].lamp:
            flat.add(int(m))      # fine speckle in the paint's gloss
            continue
        ix = np.nonzero(s.M == m)[0]
        ok = True
        lo, hi = np.full(2, 9e9), np.full(2, -9e9)
        for p in np.unique(pc[ix]):
            v = np.unique(s.T[ix[pc[ix] == p]])
            a, b = U[v].min(0), U[v].max(0)
            if (b - a).max() > 3.02:
                ok = False
                break
            shift = np.floor(a + 1e-4)
            if (b - shift).max() > 1.02 and (b - a).max() <= 1.0:
                shift = np.floor((a + b) / 2)
            U[v] -= shift
            lo, hi = np.minimum(lo, a - shift), np.maximum(hi, b - shift)
        if not ok:
            flat.add(int(m))
            log("  tiled, so plain colour:", mats[m].name)
            continue
        W = max(mats[m].glb.image(i).shape[1] for i in mats[m].img.values())
        H = max(mats[m].glb.image(i).shape[0] for i in mats[m].img.values())
        uv = U[s.T[ix]]
        e1, e2 = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
        pxa = (np.abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]) * 0.5 * W * H)
        big = area[ix] > 1e-8
        dens = math.sqrt(max(pxa[big].sum(), 1e-6) / max(area[ix][big].sum(), 1e-6))
        regions.append(Region([int(m)], (lo[0], lo[1], hi[0], hi[1]), dens, area[ix].sum()))
    # Materials that share a picture share a piece when their pieces overlap.
    done = False
    while not done:
        done = True
        for i in range(len(regions)):
            for k in range(i + 1, len(regions)):
                a, b = regions[i], regions[k]
                ma, mb = mats[a.mats[0]], mats[b.mats[0]]
                if ma.glb is not mb.glb or ma.img != mb.img or ma.blend != mb.blend or ma.lamp != mb.lamp \
                        or np.abs(ma.color - mb.color).max() > 0.01 or abs(ma.rough - mb.rough) > 0.01 or abs(ma.metal - mb.metal) > 0.01:
                    continue
                u = (min(a.box[0], b.box[0]), min(a.box[1], b.box[1]), max(a.box[2], b.box[2]), max(a.box[3], b.box[3]))
                size = lambda x: (x[2] - x[0]) * (x[3] - x[1])
                if size(u) <= 1.15 * (size(a.box) + size(b.box)):
                    regions[i] = Region(a.mats + b.mats, u, max(a.density, b.density), a.area + b.area)
                    del regions[k]
                    done = False
                    break
            if not done:
                break
    return regions, flat


def pack(sizes, W, H, top):
    """Skyline packing. Returns places, or None when it doesn't fit."""
    sky = [(0, top, W)]
    out = [None] * len(sizes)
    for i in sorted(range(len(sizes)), key=lambda k: (-sizes[k][1], -sizes[k][0])):
        w, h = sizes[i]
        best = None
        for a in range(len(sky)):
            x, y, width = sky[a][0], 0, 0
            if x + w > W:
                break
            b = a
            while width < w:
                y = max(y, sky[b][1])
                width += sky[b][2] - (0 if b > a else 0)
                b += 1
            if y + h <= H and (best is None or y + h < best[0]):
                best = (y + h, x, y)
        if best is None:
            return None
        _, x, y = best
        out[i] = (x, y)
        new = []
        for sx, sy, sw in sky:
            if sx + sw <= x or sx >= x + w:
                new.append((sx, sy, sw))
                continue
            if sx < x:
                new.append((sx, sy, x - sx))
            if sx + sw > x + w:
                new.append((x + w, sy, sx + sw - x - w))
        new.append((x, y + h, w))
        sky = sorted(new)
    return out


def make_pictures(shell, wheel, mats, name):
    """Lays out the pictures and rewrites every corner's picture place. Returns albedo, orm, normal (or None)."""
    W, H = ATLAS.get(name, (1024, 1024))
    Region.shade = PAINT_SHADE.get(name, 1.0)
    whole = join([shell, wheel]) if wheel is not None else shell
    regions, flat = find_regions(whole, mats)
    under, pieces = what_is_under(whole, mats)
    if wheel is not None:
        n = len(shell.P)
        shell.U[:] = whole.U[:n]
        wheel.U[:] = whole.U[n:n + len(wheel.P)]
    cells = sorted(flat)
    rows = math.ceil(len(cells) / (W // GRID))
    top = max(1, rows) * GRID + GRID // 2

    for r in regions:  # nobody reads the underside
        if all(any(k in mats[m].name.lower() for k in ("interior", "engine", "bottom", "undercarriage", "suport", "seat")) for m in r.mats):
            r.weight = 0.25

    def sizes(d):
        out = []
        for r in regions:
            m = mats[r.mats[0]]
            w0 = (r.box[2] - r.box[0]) * max(m.glb.image(i).shape[1] for i in m.img.values())
            h0 = (r.box[3] - r.box[1]) * max(m.glb.image(i).shape[0] for i in m.img.values())
            # A plate is read from close by and a door isn't: small things get more picture for their size.
            s = min(1.0, d * max(r.area, 0.01) ** -0.25 * r.weight / max(r.density, 1e-3))
            r.w, r.h = min(W - 2 * Region.PAD, max(4, round(w0 * s))), min(H - top - 2 * Region.PAD, max(4, round(h0 * s)))
            out.append((r.w + 2 * Region.PAD, r.h + 2 * Region.PAD))
        return out
    lo, hi = 5.0, 6000.0
    if regions:
        if pack(sizes(hi), W, H, top) is not None:
            lo = hi
        for _ in range(18):
            mid = math.sqrt(lo * hi)
            if pack(sizes(mid), W, H, top) is not None:
                lo = mid
            else:
                hi = mid
        spots = pack(sizes(lo), W, H, top)
        log("pictures: %d pieces in %dx%d: %s" % (len(regions), W, H, ", ".join("%s %dx%d" % (mats[r.mats[0]].name, r.w, r.h) for r in regions)))
    alb = np.zeros((H, W, 4)); alb[..., 3] = 1.0
    orm = np.zeros((H, W, 3)); orm[..., 1] = 0.6
    nor = np.zeros((H, W, 2))
    bumpy = False
    place = {}
    for i, m in enumerate(cells):
        c, a, r, me = mats[m].average()
        k = mats[m].kind
        lum = 0.8 * PAINT_SHADE.get(name, 1.0) if k == "paint" else None
        if k == "glass":
            c, r, me = np.minimum(c * a, 0.012) + np.array([0.003, 0.0035, 0.0045]), min(max(r, 0.04), 0.25), 0.0
        elif mats[m].blend and a < 0.95:
            c = c * a + 0.05 * (1 - a)
        x, y = (i % (W // GRID)) * GRID, (i // (W // GRID)) * GRID
        alb[y:y + GRID, x:x + GRID, :3] = to_srgb(np.full(3, lum) if lum else c)
        alb[y:y + GRID, x:x + GRID, 3] = 0.5 if mats[m].lamp else 0.75 if k == "glass" else 1.0
        orm[y:y + GRID, x:x + GRID] = (1.0 if k == "paint" else 0.0, r, me)
        place[m] = ((x + GRID / 2) / W, (y + GRID / 2) / H)
    moves = {}
    for r, spot in zip(regions, spots if regions else []):
        paints = [m for m in r.mats if mats[m].kind == "paint"]
        dom = dominant_colour(whole, mats, paints[0]) if paints else None
        px = r.pixels(mats, under.get(r.mats[0], (np.zeros(3) + 0.02, 0.5, 0.0, False)), dom, pieces.get(r.mats[0], ()))
        x, y = spot
        h, w = px.shape[:2]
        alb[y:y + h, x:x + w, :3] = to_srgb(px[..., :3])
        alb[y:y + h, x:x + w, 3] = 1.0 - 0.5 * px[..., 3]
        orm[y:y + h, x:x + w] = px[..., 4:7]
        nor[y:y + h, x:x + w] = px[..., 7:9]
        bumpy = bumpy or np.abs(px[..., 7:9]).max() > 0.12
        x0, y0, x1, y1, sw, sh = r.src
        for m in r.mats:
            moves[m] = (x + Region.PAD, y + Region.PAD, r.w / (x1 - x0), r.h / (y1 - y0), x0, y0, sw, sh)
    for s in [q for q in (shell, wheel) if q is not None]:
        vm = np.zeros(len(s.P), int)
        vm[s.T.ravel()] = np.repeat(s.M, 3)
        for m in np.unique(s.M):
            v = vm == m
            if m in place:
                s.U[v] = place[m]
            else:
                px, py, kx, ky, x0, y0, sw, sh = moves[m]
                s.U[v] = np.stack([(px + (s.U[v, 0] * sw - x0) * kx) / W, (py + (s.U[v, 1] * sh - y0) * ky) / H], 1)
    return alb, orm, (nor if bumpy else None)


def save_png(path, px, srgb):
    h, w = px.shape[:2]
    full = np.ones((h, w, 4), np.float32)
    full[..., :px.shape[2]] = np.clip(px, 0, 1)
    img = bpy.data.images.new("out", w, h, alpha=True)
    img.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
    img.alpha_mode = "CHANNEL_PACKED"
    img.pixels.foreach_set(full[::-1].ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def tangents(s):
    """For the normal picture. Plain colours get any direction along the surface, never an empty one."""
    a, b, c = s.T[:, 0], s.T[:, 1], s.T[:, 2]
    e1, e2 = s.P[b] - s.P[a], s.P[c] - s.P[a]
    d1, d2 = s.U[b] - s.U[a], s.U[c] - s.U[a]
    det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    r = np.where(np.abs(det) > 1e-14, 1.0 / np.where(np.abs(det) > 1e-14, det, 1), 0.0)[:, None]
    tu, tv = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * r, (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) * r
    tu /= np.maximum(np.linalg.norm(tu, axis=1, keepdims=True), 1e-9)
    tv /= np.maximum(np.linalg.norm(tv, axis=1, keepdims=True), 1e-9)
    A, B = np.zeros_like(s.P), np.zeros_like(s.P)
    for v in (a, b, c):
        np.add.at(A, v, tu); np.add.at(B, v, tv)
    A -= s.N * (A * s.N).sum(1, keepdims=True)
    ln = np.linalg.norm(A, axis=1, keepdims=True)
    any_dir = np.cross(s.N, np.where(np.abs(s.N[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]]))
    any_dir /= np.maximum(np.linalg.norm(any_dir, axis=1, keepdims=True), 1e-9)
    A = np.where(ln > 1e-6, A / np.maximum(ln, 1e-9), any_dir)
    w = np.where((np.cross(s.N, A) * B).sum(1) < 0, -1.0, 1.0)
    return np.concatenate([A, w[:, None]], 1)


def write_glb(path, s):
    s = compact(s)
    blobs, views, accs = [], [], []

    def add(arr, kind, target, comp):
        raw = arr.tobytes()
        raw += b"\0" * (-len(raw) % 4)
        views.append({"buffer": 0, "byteOffset": sum(len(b) for b in blobs), "byteLength": len(raw), "target": target})
        blobs.append(raw)
        a = {"bufferView": len(views) - 1, "componentType": comp, "count": len(arr) if kind != "SCALAR" else arr.size, "type": kind}
        if kind == "VEC3" and len(accs) == 0:
            a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
        accs.append(a)
        return len(accs) - 1
    at = {"POSITION": add(s.P.astype("<f4"), "VEC3", 34962, 5126), "NORMAL": add(s.N.astype("<f4"), "VEC3", 34962, 5126)}
    at["TANGENT"] = add(tangents(s).astype("<f4"), "VEC4", 34962, 5126)
    at["TEXCOORD_0"] = add(s.U.astype("<f4"), "VEC2", 34962, 5126)
    ix = add(s.T.astype("<u4").reshape(-1), "SCALAR", 34963, 5125)
    name = os.path.splitext(os.path.basename(path))[0]
    j = {"asset": {"version": "2.0", "generator": "make_traffic_cars.py"}, "scene": 0, "scenes": [{"nodes": [0]}],
         "nodes": [{"name": name, "mesh": 0}], "meshes": [{"name": name, "primitives": [{"attributes": at, "indices": ix}]}],
         "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": sum(len(b) for b in blobs)}]}
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    body = b"".join(blobs)
    with open(path, "wb") as fh:
        fh.write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(body)) + struct.pack("<I4s", len(js), b"JSON") + js
                 + struct.pack("<I4s", len(body), b"BIN\0") + body)
    log(os.path.basename(path), "%d triangles, %d corners" % (len(s.T), len(s.P)))


# --- one car -----------------------------------------------------------------------------------
def make(src, wheel_src, out, name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(out, exist_ok=True)
    mats = []
    body = load(src, name, mats, "body")
    body = body.pick(np.array([m.kind != "drop" for m in mats])[body.M])
    log(name, "today:", len(body.T), "triangles,", len(np.unique(body.M)), "materials")
    body = unpack(body, mats)
    for x in ARGV:
        if x.startswith("--was="):
            body = lamps_as_before(body, mats, x[6:], name)
    if name in MIRROR:
        body = mirror(body, mats, name)
    size = body.P[np.unique(body.T)]
    body = without_clear_covers(body, mats, size[:, 1].max(), size[:, 2].max() - size[:, 2].min(), name)
    body = split_lamps(body, mats, name)
    seen = visible(body, sphere(56, lambda d: d.y > -0.35))
    shell = weld(body.pick(seen))
    log("seen from outside:", len(shell.T))
    if "--list" in ARGV:
        _, ar = tri_normals(shell)
        for m in sorted(np.unique(shell.M), key=lambda k: -ar[shell.M == k].sum()):
            c, a, r, me = mats[m].average()
            print("  %6.2f m2 %6d t  %-30s %-6s%s colour %s a%.2f r%.2f m%.2f %s" % (ar[shell.M == m].sum(), (shell.M == m).sum(), mats[m].name[:30],
                  mats[m].kind, " LAMP" if mats[m].lamp else "", np.round(to_srgb(c), 2), a, r, me, "+".join(mats[m].img)))
        return
    wheel = None
    if wheel_src != "-" and os.path.exists(wheel_src):
        wheel = load(wheel_src, name, mats, "wheel")
        wheel = wheel.pick(np.array([m.kind != "drop" for m in mats])[wheel.M])
        used = np.unique(wheel.T)
        wheel.P = wheel.P - (wheel.P[used].min(0) + wheel.P[used].max(0)) / 2  # hub at the origin, like the game
        # Its face points away from the car: which side that is comes from the side with more relief seen.
        wheel = weld(wheel.pick(visible(wheel, sphere(56, lambda d: True))))
        log("wheel:", len(wheel.T), "triangles seen")
        for m in mats:
            if m.where == "wheel":
                m.kind, m.lamp = ("paint" if m.name in WHEEL_PAINT.get(name, ()) else "other"), False
    painted = [(ar, m) for m in np.unique(shell.M) if mats[m].kind == "paint" for ar in [tri_normals(shell.pick(shell.M == m))[1].sum()]]
    if painted:
        c = to_srgb(dominant_colour(shell, mats, max(painted)[1]))
        log("FACTORY PAINT 0x%02x%02x%02x" % tuple(int(round(x * 255)) for x in c), "materials", [mats[m].name for _, m in sorted(painted)[::-1]])
    near = body_cut(shell, mats, NEAR_TRIS)
    far = body_cut(drop_small(shell, 0.05), mats, FAR_TRIS)
    log("body cut to", len(near.T), "and", len(far.T))
    wn = body_cut(wheel, mats, WHEEL_NEAR) if wheel is not None else None
    wf = body_cut(drop_small(wheel, 0.05), mats, WHEEL_FAR) if wheel is not None else None
    # One layout for all four shapes: it is worked out on the near ones, the far ones follow.
    b2, w2 = join([near, far]), (join([wn, wf]) if wheel is not None else None)
    alb, orm, nor = make_pictures(b2, w2, mats, name)
    split = lambda s, a: (Soup(s.P, s.N, s.U, s.T[:len(a.T)], s.M[:len(a.T)]), Soup(s.P, s.N, s.U, s.T[len(a.T):], s.M[len(a.T):]))
    near, far = split(b2, near)
    write_glb(os.path.join(out, name + ".glb"), near)
    write_glb(os.path.join(out, name + "_far.glb"), far)
    if w2 is not None:
        wn, wf = split(w2, wn)
        write_glb(os.path.join(out, name + "_wheel.glb"), wn)
        write_glb(os.path.join(out, name + "_wheel_far.glb"), wf)
    save_png(os.path.join(out, name + "_albedo.png"), alb, True)
    save_png(os.path.join(out, name + "_orm.png"), orm, False)
    npath = os.path.join(out, name + "_normal.png")
    if nor is not None:
        z = np.sqrt(np.clip(1 - (nor ** 2).sum(-1), 0, 1))
        save_png(npath, np.dstack([nor * 0.5 + 0.5, z * 0.5 + 0.5]), False)
    elif os.path.exists(npath):
        os.remove(npath)
    log("CAR DONE", name)


def make_all(game, out):
    import subprocess
    with open(os.path.join(game, "assets", "vehicles", "vehicle_catalog.json"), encoding="utf-8") as fh:
        cat = json.load(fh)
    cars = cat.get("vehicles", cat)
    cars = cars if isinstance(cars, list) else [dict(v, id=k) for k, v in cars.items()]
    disk = lambda p: os.path.join(game, *p.replace("res://", "").split("/"))
    made, missing = [], []
    os.makedirs(out, exist_ok=True)
    for car in cars:
        if car.get("vehicle_class") != "car" or car["id"] == "police_crown_vic":
            continue
        # A back wheel: some front ones are kept turned as if steering, and would wobble.
        socks = car.get("wheel_sockets", {})
        body, sock = disk(car["body_glb"]), socks.get("RL") or next(iter(socks.values()), {})
        wheel = disk(sock["stock_glb"]) if sock.get("stock_glb") else "-"
        if not os.path.exists(body):
            missing.append(car["id"])
            continue
        tail = [body, wheel, out, car["id"]] + [a for a in ARGV if a == "--old-names"]
        cmd = ([bpy.app.binary_path, "-b", "--factory-startup", "-P", os.path.abspath(__file__), "--"] if bpy.app.binary_path
               else [sys.executable, os.path.abspath(__file__)]) + tail
        with open(os.path.join(out, car["id"] + ".log"), "w") as lf:
            ok = subprocess.call(cmd, stdout=lf, stderr=subprocess.STDOUT) == 0
        with open(os.path.join(out, car["id"] + ".log")) as lf:
            ok = ok and "CAR DONE" in lf.read()
        made.append((car["id"], ok))
        print("CAR", car["id"], "ok" if ok else "FAILED, see its .log", flush=True)
    print("TRAFFIC CARS: %d made, %d failed, no file for %s" % (sum(1 for m in made if m[1]), sum(1 for m in made if not m[1]), missing or "none"))


if __name__ == "__main__":
    args = [x for x in ARGV if not x.startswith("--")]
    if "--all" in ARGV:
        make_all(args[0], args[1])
    else:
        make(*args[:4])
