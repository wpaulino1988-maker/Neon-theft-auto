"""The light traffic copies wear our own badges and plates too, never a real maker's name.

    python3 tools/blender/test_traffic_badges.py        (needs the bpy package, or run it with blender -b -P)

Builds a small stand-in car with an old plate, an old sticker found by its file and raised letters, reads it the way
make_traffic_cars.py does and looks at what comes out. Ends with "PASS" or "FAIL" and exit code 1.
"""
import json
import os
import struct
import sys
import tempfile

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_traffic_cars as mtc  # noqa: E402

bad = []


def check(ok, what):
    print(("ok    " if ok else "WRONG ") + what)
    if not ok:
        bad.append(what)


def picture(path, colour):
    mtc.save_png(path, np.ones((8, 8, 4)) * np.array(colour), True)


def stand_in(root):
    """assets/vehicles/cars/test_car/body.glb: four quads, each with its own material."""
    here = os.path.join(root, "assets", "vehicles", "cars", "test_car")
    ours = os.path.join(root, "assets", "vehicles", "badges")
    os.makedirs(here), os.makedirs(ours)
    old = os.path.join(root, "old.png")
    picture(old, (1, 0, 0, 1))
    with open(old, "rb") as fh:
        png = fh.read()
    png += b"\0" * (-len(png) % 4)
    blobs, views, accs, prims = [png], [{"buffer": 0, "byteOffset": 0, "byteLength": len(png)}], [], []

    def add(arr, kind, comp):
        views.append({"buffer": 0, "byteOffset": sum(map(len, blobs)), "byteLength": arr.nbytes})
        blobs.append(arr.tobytes())
        accs.append({"bufferView": len(views) - 1, "componentType": comp, "count": len(arr) if kind != "SCALAR" else arr.size, "type": kind})
        return len(accs) - 1
    for i, x in enumerate((-1.0, 0.0, 1.0, 2.0)):
        p = np.array([(x, 0, 2), (x + .4, 0, 2), (x + .4, .4, 2), (x, .4, 2)], "<f4")
        prims.append({"material": i, "attributes": {"POSITION": add(p, "VEC3", 5126), "TEXCOORD_0": add(np.array([(0, 1), (1, 1), (1, 0), (0, 0)], "<f4"), "VEC2", 5126)},
                      "indices": add(np.array([0, 1, 2, 0, 2, 3], "<u4"), "SCALAR", 5125)})
    tex = {"index": 0}
    look = {"baseColorTexture": tex, "metallicRoughnessTexture": tex}
    j = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}], "meshes": [{"primitives": prims}],
         "materials": [{"name": "body_paint"}, {"name": "plate", "pbrMetallicRoughness": look, "normalTexture": tex},
                       {"name": "letters"}, {"name": "sticker", "pbrMetallicRoughness": {"baseColorTexture": {"index": 1}}, "normalTexture": tex}],
         "textures": [{"source": 0}, {"source": 1}], "images": [{"bufferView": 0, "mimeType": "image/png", "name": "a"}, {"bufferView": 0, "mimeType": "image/png", "name": "old_sticker"}],
         "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": sum(map(len, blobs))}]}
    js = json.dumps(j).encode()
    js += b" " * (-len(js) % 4)
    body = b"".join(blobs)
    with open(os.path.join(here, "body.glb"), "wb") as fh:
        fh.write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(body)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(body), b"BIN\0") + body)
    picture(os.path.join(ours, "new_plate.png"), (0, 1, 0, 1))
    picture(os.path.join(ours, "new_sticker.png"), (0, 0, 1, 1))
    picture(os.path.join(ours, "vehicle_badges.png"), (1, 1, 1, 1))
    row = {"pictures": {"plate": "new_plate.png"}, "files": {"body_old_sticker.jpg": "new_sticker.png"}, "relief": {"plate": ""}, "shine": {"plate": ""},
           "cut": [{"material": "letters", "box": [.9, -.1, 1.9, 1.5, .5, 2.1], "faces": 2}],
           "marks": [{"art": "W0", "cols": 2, "rows": 2, "tint": "ff0000", "pos": [-1, .4, 2.01, -.6, .4, 2.01, -1, .2, 2.01, -.6, .2, 2.01],
                      "nor": [0, 0, 1] * 4, "uv": [0, 0, 1, 0, 0, 1, 1, 1]}]}
    with open(os.path.join(ours, "vehicle_badges.json"), "w") as fh:
        json.dump({"cars/test_car": row}, fh)
    return os.path.join(here, "body.glb")


def colour(mats, name):
    m = [m for m in mats if m.name == name][0]
    return m, m.glb.image(m.img["col"])[4, 4, :3].round(2).tolist()


with tempfile.TemporaryDirectory() as root:
    car = stand_in(root)
    mats = []
    s = mtc.load(car, "test_car", mats, "body")
    names = [mats[m].name for m in s.M]
    plate, c = colour(mats, "plate")
    check(c == [0, 1, 0], "the plate wears the new picture: %s" % c)
    check("nrm" not in plate.img and "mr" not in plate.img and plate.metal == 0.0, "and the old one is gone from its relief and its shine")
    sticker, c = colour(mats, "sticker")
    check(c == [0, 0, 1] and "nrm" not in sticker.img, "a picture is also found by the name of its old file: %s" % c)
    check(names.count("letters") == 0, "raised letters in the box are gone")
    check(names.count("body_paint") == 2, "the paint is still there")
    ours = [m for m in set(s.M.tolist()) if mats[m].name.startswith("own_badges")]
    check(len(ours) == 1, "our badge is on")
    if ours:
        q, m = s.pick(s.M == ours[0]), mats[ours[0]]
        n, _ = mtc.tri_normals(q)
        check(len(q.T) == 2 and (n[:, 2] > 0.9).all(), "facing out")
        check(np.allclose(m.color, (1, 0, 0, 1)) and m.blend and m.kind == "other", "in its own colour, cut out of the sheet")
        check(np.allclose(q.P[q.T].max((0, 1)), (-.6, .4, 2.01), atol=1e-4), "where the table says")
    mtc.ARGV.append("--old-names")
    mats = []
    s = mtc.load(car, "test_car", mats, "body")
    check(colour(mats, "plate")[1] == [1, 0, 0] and len(s.T) == 8, "--old-names makes the copy as the model was")
    mtc.ARGV.remove("--old-names")
print("FAIL" if bad else "PASS", "test_traffic_badges:", len(bad), "wrong")
sys.exit(1 if bad else 0)
