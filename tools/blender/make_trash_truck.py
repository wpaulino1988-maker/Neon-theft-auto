"""The parked trash truck: Will's own model (it stays on his PC, never in Git) with its six wheels on, in the dumpster's paint.

    blender -b --factory-startup -P tools/blender/make_trash_truck.py -- <model library> <paint.png> <out.glb>

model library: the folder with vehicles/cars/civil_garbage_truck/body.glb and vehicles/wheels/stock/civil_garbage_truck.
One of its .json lists has the entry "civil_garbage_truck", which says where the wheels go.
paint.png: garbagetruck_tex_baseColor.png, Waste Mismanagement. It only reads these and writes <out.glb>:
one mesh of at most 16,000 triangles, standing on 0, nose to +Z.
"""
import json
import os
import sys

import bpy
from mathutils import Matrix, Vector

LIBRARY, PAINT, OUT = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
MOST = 16000
up = lambda p: Vector((p[0], -p[2], p[1]))  # Godot's metres to Blender's

bpy.ops.wm.read_factory_settings(use_empty=True)
BODY = os.path.join(LIBRARY, "vehicles", "cars", "civil_garbage_truck", "body.glb")
WHEELS = os.path.join(LIBRARY, "vehicles", "wheels", "stock", "civil_garbage_truck")


def find(node):  # the truck's entry, wherever a list keeps it
    if isinstance(node, dict):
        if node.get("id") == "civil_garbage_truck" and node.get("wheel_sockets"):
            return node
        if isinstance(node.get("civil_garbage_truck"), dict) and node["civil_garbage_truck"].get("wheel_sockets"):
            return node["civil_garbage_truck"]
    for v in node.values() if isinstance(node, dict) else node if isinstance(node, list) else []:
        got = find(v)
        if got:
            return got


entry = None
for folder, _, files in os.walk(LIBRARY):
    for name in sorted(files):
        if entry is None and name.endswith(".json") and os.path.getsize(os.path.join(folder, name)) < 20e6:
            text = open(os.path.join(folder, name), encoding="utf-8", errors="replace").read()
            if "civil_garbage_truck" in text:
                try:
                    entry = find(json.loads(text))
                except ValueError:
                    pass
assert entry, "NO LIST in the library says where this truck's wheels go: nothing was made, the game does without the truck"
assert len(entry["wheel_sockets"]) == 6, "six wheels, got %d" % len(entry["wheel_sockets"])


def bring(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH" and not o.name.startswith("Icosphere")]
    assert meshes, path + " has no shape in it"
    for o in meshes:  # keep the place, lose the parents
        o.data = o.data.copy()
        o.data.transform(o.matrix_world)
        o.parent = None
        o.matrix_world = Matrix()
    for o in new:
        if o not in meshes:
            bpy.data.objects.remove(o)
    return meshes


def bounds(meshes):
    pts = [v.co for o in meshes for v in o.data.vertices]
    return [Vector(f(p[i] for p in pts) for i in range(3)) for f in (min, max)]


parts = bring(BODY)
# The model file has a plain grey box under the body: whatever hangs below the ground goes.
bpy.ops.object.select_all(action="DESELECT")
for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.0001)  # joins only what already touches, so that a box is one piece
bpy.ops.mesh.separate(type="LOOSE")
bpy.ops.object.mode_set(mode="OBJECT")
loose = [o for o in bpy.data.objects if o.type == "MESH" and o.data.vertices]
parts = [o for o in loose if bounds([o])[0].z > -0.25]
print("under the ground and taken off: %d of %d pieces" % (len(loose) - len(parts), len(loose)))
for o in loose:
    if o not in parts:
        bpy.data.objects.remove(o)
for slot, s in entry["wheel_sockets"].items():
    w = bring(os.path.join(WHEELS, "wheel_%s.glb" % slot.lower()))
    lo, hi = bounds(w)
    # a wheel file is round its own hub or still where it sat on the truck: both end up in the socket
    for o in w:
        o.data.transform(Matrix.Translation(up(s["godot_pos"]) - (lo + hi) * 0.5))
    parts += w
paint = bpy.data.images.load(PAINT)
painted = 0
for m in {s.material for o in parts for s in o.material_slots if s.material}:
    for n in (m.node_tree.nodes if m.node_tree else []):
        if n.type == "TEX_IMAGE" and n.image and "garbagetruck_tex_basecolor" in (n.image.name + n.image.filepath).lower().replace(" ", ""):
            n.image = paint
            painted += 1
assert painted, "no material wears garbagetruck_tex_baseColor, so the paint went nowhere: " + str([i.name for i in bpy.data.images])
# The same material came in seven times (once with every wheel): one is enough.
first = {}
for o in parts:
    for s in o.material_slots:
        if s.material:
            s.material = first.setdefault(s.material.name.split(".0")[0], s.material)
bpy.ops.object.select_all(action="DESELECT")
for o in parts:
    o.select_set(True)
truck = bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
truck.name = truck.data.name = "TrashTruck"
tris = lambda: sum(len(p.vertices) - 2 for p in truck.data.polygons)
if tris() > MOST:
    d = truck.modifiers.new("less", "DECIMATE")
    d.ratio = MOST / tris()
    d.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="less")
bpy.ops.object.material_slot_remove_unused()
lo, hi = bounds([truck])
truck.data.transform(Matrix.Translation((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z)))
size = hi - lo
assert 2.0 < size.x < 3.4 and 6.0 < size.y < 11.0 and 2.4 < size.z < 4.2, "not a truck's size: %.1f x %.1f x %.1f m" % tuple(size)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_image_format="JPEG", export_jpeg_quality=90, export_animations=False)
print("TRUCK %s: %d triangles, %d materials, %.2f wide, %.2f long, %.2f high, %d KB" % (OUT, tris(), len(truck.material_slots), size.x, size.y, size.z, os.path.getsize(OUT) // 1024))
