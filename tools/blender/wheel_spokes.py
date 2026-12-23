"""Puts the spokes into the wheels where they belong.

    python3 tools/blender/wheel_spokes.py <body.glb> <folder with wheel_fl.glb ...> <catalog id> [--body=<out.glb>] [--wheels=<out folder>]

The Maybach came with its spokes, rims and brake rings in the body: the tyres turned round standing spokes. This takes
every piece that lies round a wheel's axle out of the body and adds it to that wheel's file, in the wheel material that
looks most like it, so a wheel takes no draw more. Without --body and --wheels it writes over the files it read.
Nothing left to move is not an error, so it can run twice. Needs numpy and Pillow, no Blender.
"""
import io
import json
import os
import struct
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools", "vehicles"))
from make_badges import Glb  # noqa: E402  (the same reader)

RING = 0.35        # a piece this tall and long round the axle is a rim, a tyre or a brake ring
OFF_AXLE = 0.03    # a big piece further off the axle than this is a brake caliper: it stays in the body
BIG = 60           # faces
ROOM = 0.01         # the car stands a little crooked in its file, so the rings of a wheel lie up to 5 mm off each other


def pieces(tris):
    """A number per triangle: those that touch each other have the same one."""
    _, f = np.unique(np.round(tris.reshape(-1, 3) / 2e-4).astype(np.int64), axis=0, return_inverse=True)
    f = f.reshape(-1, 3)
    lab = np.arange(f.max() + 1)
    while True:
        low, new = lab[f].min(1), lab.copy()
        for q in range(3):
            np.minimum.at(new, f[:, q], low)
        new = new[new]
        if (new == lab).all():
            return lab[f[:, 0]]
        lab = new


def on_the_wheel(tris, piece, socket, radius):
    """Which triangles turn with this wheel, and where its middle is."""
    ids = np.unique(piece)
    lo = np.array([tris[piece == i].min((0, 1)) for i in ids])
    hi = np.array([tris[piece == i].max((0, 1)) for i in ids])
    count = np.array([(piece == i).sum() for i in ids])
    mid, size = (lo + hi) / 2, hi - lo
    near = (np.abs(mid - socket) < (0.2, 0.08, 0.08)).all(1) & (size[:, 1:] > RING).all(1) & (size[:, 1:] < 2 * radius + 0.05).all(1) & (size[:, 0] < 0.35)
    if not near.any():
        return np.zeros(len(tris), bool), None
    axle = np.median(mid[near], axis=0)
    axle[0] = (lo[near, 0].min() + hi[near, 0].max()) / 2
    reach = np.array([np.hypot(*(tris[piece == i].reshape(-1, 3)[:, 1:] - axle[1:]).T).max() for i in ids])
    ok = (reach < size[near, 1:].max() / 2 + ROOM) & (np.abs(mid[:, 0] - axle[0]) < 0.17) & ~((count > BIG) & (np.hypot(*(mid[:, 1:] - axle[1:]).T) > OFF_AXLE))
    return np.isin(piece, ids[ok]), axle


def look(g, mat, uv):
    """Colour, metal and roughness of each triangle."""
    q = g.j["materials"][mat].get("pbrMetallicRoughness", {})
    out = np.tile(np.array(q.get("baseColorFactor", [1, 1, 1, 1])[:3] + [q.get("metallicFactor", 1.0), q.get("roughnessFactor", 1.0)], float), (len(uv), 1))
    for key, at in (("baseColorTexture", (0, 1, 2)), ("metallicRoughnessTexture", (None, 4, 3))):
        if key in q:
            x = g.j["textures"][q[key]["index"]]
            im = np.asarray(g.image(x["source"]).convert("RGB"), float) / 255
            px = im[(np.mod(uv[:, 1], 1) * im.shape[0]).astype(int) % im.shape[0], (np.mod(uv[:, 0], 1) * im.shape[1]).astype(int) % im.shape[1]]
            for k, col in enumerate(at):
                if col is not None:
                    out[:, col] *= px[:, k]
    return out


def save(path, j, blob):
    j["buffers"] = [{"byteLength": len(blob)}]
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    with open(path, "wb") as fh:
        fh.write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(blob)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def add(j, blob, arr, kind, comp, target):
    blob += b"\0" * (-len(blob) % 4)
    j["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": arr.nbytes, "target": target})
    blob += arr.tobytes()
    a = {"bufferView": len(j["bufferViews"]) - 1, "componentType": comp, "count": len(arr) if kind != "SCALAR" else arr.size, "type": kind}
    if kind == "VEC3":
        a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
    j["accessors"].append(a)
    return len(j["accessors"]) - 1


def main(body, wheels, car, body_out, wheels_out):
    with open(os.path.join(ROOT, "assets/vehicles/vehicle_catalog.json"), encoding="utf-8") as fh:
        cat = json.load(fh)
    cat = cat.get("vehicles", cat)
    sockets = next(v for v in (cat if isinstance(cat, list) else [dict(v, id=k) for k, v in cat.items()]) if v["id"] == car)["wheel_sockets"]
    g = Glb(body)
    at = g.matrices()
    parts = []  # node, primitive, points, normals, uv, triangles
    for i, n in enumerate(g.j["nodes"]):
        for p in g.j["meshes"][n["mesh"]]["primitives"] if "mesh" in n and i in at else []:
            m = at[i]
            nor = g.acc(p["attributes"]["NORMAL"]).astype(float) @ np.linalg.inv(m[:3, :3])
            parts.append((p, g.acc(p["attributes"]["POSITION"]).astype(float) @ m[:3, :3].T + m[:3, 3], nor / np.linalg.norm(nor, axis=1, keepdims=True),
                          g.acc(p["attributes"]["TEXCOORD_0"]).astype(float), g.acc(p["indices"]).reshape(-1, 3).astype(int)))
    tris = np.concatenate([q[1][q[4]] for q in parts])
    owner = np.concatenate([np.full(len(q[4]), k) for k, q in enumerate(parts)])
    row = np.concatenate([np.arange(len(q[4])) for q in parts])
    close = np.zeros(len(tris), bool)
    for s in sockets.values():
        close |= (np.abs(tris - np.array(s["godot_pos"])) < (0.25, 0.5, 0.5)).all((1, 2))
    gone = np.zeros(len(tris), bool)
    ix = np.nonzero(close)[0]
    piece = pieces(tris[ix])
    for slot, s in sockets.items():
        mine, axle = on_the_wheel(tris[ix], piece, np.array(s["godot_pos"]), s["radius_m"])
        file = os.path.basename(s["stock_glb"])
        w = Glb(os.path.join(wheels, file))
        blob = bytearray(w.b[:w.j["buffers"][0]["byteLength"]])
        if axle is not None:
            box = np.concatenate([w.acc(p["attributes"]["POSITION"]) for m in w.j["meshes"] for p in m["primitives"]])
            to = (box.min(0) + box.max(0)) / 2 - axle
            take = ix[mine]
            gone[take] = True
            looks = np.array([look(w, p["material"], np.zeros((1, 2)))[0] for m in w.j["meshes"] for p in m["primitives"]])
            prims = [p for m in w.j["meshes"] for p in m["primitives"]]
            goes = {}
            for k in np.unique(owner[take]):
                p, pts, nor, uv, t = parts[k]
                f = t[row[take[owner[take] == k]]]
                like = np.abs(look(g, p["material"], uv[f].mean(1))[:, None] - looks[None]).sum(2).argmin(1)
                for m in np.unique(like):
                    c = f[like == m].ravel()
                    goes.setdefault(int(m), []).append((pts[c] + to, nor[c]))
            for m, more in goes.items():
                p = prims[m]
                pos, nor, uv = (w.acc(p["attributes"][k]) for k in ("POSITION", "NORMAL", "TEXCOORD_0"))
                idx, n = w.acc(p["indices"]).ravel().astype("<u4"), len(pos)
                extra = sum(len(q[0]) for q in more)
                p["attributes"] = {"POSITION": add(w.j, blob, np.concatenate([pos] + [q[0] for q in more]).astype("<f4"), "VEC3", 5126, 34962),
                                   "NORMAL": add(w.j, blob, np.concatenate([nor] + [q[1] for q in more]).astype("<f4"), "VEC3", 5126, 34962),
                                   "TEXCOORD_0": add(w.j, blob, np.concatenate([uv, np.zeros((extra, 2))]).astype("<f4"), "VEC2", 5126, 34962)}
                p["indices"] = add(w.j, blob, np.concatenate([idx, np.arange(n, n + extra, dtype="<u4")]), "SCALAR", 5125, 34963)
            print("%s: %d triangles into %s, now %d" % (slot, len(take), file, sum(w.j["accessors"][p["indices"]]["count"] for p in prims) // 3))
        else:
            print("%s: nothing round this axle in the body" % slot)
        blob += b"\0" * (-len(blob) % 4)
        os.makedirs(wheels_out, exist_ok=True)
        save(os.path.join(wheels_out, file), w.j, bytes(blob))
    blob = bytearray(g.b[:g.j["buffers"][0]["byteLength"]])
    for k, (p, _, _, _, t) in enumerate(parts):
        lost = gone[owner == k]
        if lost.any():
            p["indices"] = add(g.j, blob, t[~lost].astype("<u4").ravel(), "SCALAR", 5125, 34963)
    blob += b"\0" * (-len(blob) % 4)
    save(body_out, g.j, bytes(blob))
    print("%s: %d triangles left in the body, %d moved" % (car, (~gone).sum(), gone.sum()))


if __name__ == "__main__":
    a = [x for x in sys.argv[1:] if not x.startswith("--")]
    opt = dict(x[2:].split("=", 1) for x in sys.argv[1:] if x.startswith("--"))
    main(a[0], a[1], a[2], opt.get("body", a[0]), opt.get("wheels", a[1]))
