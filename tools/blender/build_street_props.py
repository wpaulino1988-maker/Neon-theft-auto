"""Builds the extra Downtown street props from the kits already in assets/props_env.

  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
      -P tools/blender/build_street_props.py -- <out dir> [prop name ...]

Outputs (metres, +Y up in the GLB, base at y = 0, one mesh each):
  street_bollard_steel  modelled, with a generated painted-steel texture
  street_pallet_stack   five of the city kit's pallet2, scaled to 1.2 x 1.0 m
  street_litter_small   street pack bottles, broken glass and coffee cups, one atlas
  street_dumpster_open  city kit dumpster, one lid swung over its hinge, bags and a box inside
Existing files are never overwritten: point it at an empty folder to rebuild.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
CITY = os.path.join(REPO, "assets", "props_env", "prop_city_collection_vol1.glb")
STREET = os.path.join(REPO, "assets", "props_env", "prop_street_asset_pack.glb")


# --- helpers ------------------------------------------------------------------

def load_kit(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    return {o.name: o for o in set(bpy.data.objects) - before if o.type == "MESH"}


def part(kit, prefix):
    """World-space copy of one kit mesh, as a free object."""
    src = next(o for n, o in sorted(kit.items()) if n.startswith(prefix))
    ob = bpy.data.objects.new(prefix, src.data.copy())
    ob.data.transform(src.matrix_world)
    if src.matrix_world.determinant() < 0:
        ob.data.flip_normals()
    bpy.context.scene.collection.objects.link(ob)
    return ob


def dup(ob):
    c = bpy.data.objects.new(ob.name, ob.data.copy())
    bpy.context.scene.collection.objects.link(c)
    return c


def bounds(*obs):
    p = np.concatenate([coords(o) for o in obs])
    return Vector(p.min(0)), Vector(p.max(0))


def coords(ob):
    a = np.empty(len(ob.data.vertices) * 3, np.float32)
    ob.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def move(ob, m):
    ob.data.transform(m)
    ob.data.update()


def centre(ob):
    lo, hi = bounds(ob)
    move(ob, Matrix.Translation(-(lo + hi) / 2))


def ground(ob, z=0.0):
    move(ob, Matrix.Translation((0, 0, z - bounds(ob)[0].z)))


def rot(deg, axis):
    return Matrix.Rotation(math.radians(deg), 4, axis)


def tex(mat, socket):
    """Image feeding a Principled input (through a normal map or channel split)."""
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    todo = [l.from_node for l in bsdf.inputs[socket].links]
    while todo:
        n = todo.pop()
        if n.type == "TEX_IMAGE":
            return n.image
        todo += [l.from_node for i in n.inputs for l in i.links]
    return None


def pixels(img, size):
    c = img.copy()
    c.scale(size, size)
    a = np.empty(size * size * 4, np.float32)
    c.pixels.foreach_get(a)
    bpy.data.images.remove(c)
    return a.reshape(size, size, 4)


def image(name, arr, data=False):
    h, w = arr.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    if data:
        img.colorspace_settings.name = "Non-Color"
    a = np.clip(arr, 0, 1).astype(np.float32).copy()
    a[..., 3] = 1
    img.pixels.foreach_set(a.ravel())
    img.pack()
    return img


def wrap_noise(rng, size, n):
    """Smooth noise of n cells that wraps in both directions."""
    g = rng.standard_normal((n, n))
    t = np.arange(size) * n / size
    i, f = t.astype(int), t % 1
    f = f * f * (3 - 2 * f)
    a = g[i % n] * (1 - f[:, None]) + g[(i + 1) % n] * f[:, None]
    return a[:, i % n] * (1 - f) + a[:, (i + 1) % n] * f


def material(name, base, normal=None, mr=None, rough=0.7, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal

    def node(img):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img
        return t
    nt.links.new(node(base).outputs["Color"], b.inputs["Base Color"])
    if normal:
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(node(normal).outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    if mr:
        s = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(node(mr).outputs["Color"], s.inputs["Color"])
        nt.links.new(s.outputs["Green"], b.inputs["Roughness"])
        nt.links.new(s.outputs["Blue"], b.inputs["Metallic"])
    m.use_backface_culling = True
    return m


def set_mat(ob, mat):
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    for p in ob.data.polygons:
        p.material_index = 0


def uvs(ob):
    layer = ob.data.uv_layers.active.data
    a = np.empty(len(layer) * 2, np.float32)
    layer.foreach_get("uv", a)
    return a.reshape(-1, 2)


def put_uvs(ob, a):
    ob.data.uv_layers.active.data.foreach_set("uv", a.astype(np.float32).ravel())


def atlas(name, sources, cell=512, rough=0.75):
    """2 x 2 atlas of up to four source materials. Returns (material, {name: cell offset})."""
    size = cell * 2
    base = np.ones((size, size, 4), np.float32) * 0.5
    nrm = np.ones((size, size, 4), np.float32) * np.array([0.5, 0.5, 1, 1], np.float32)
    mr = np.ones((size, size, 4), np.float32) * np.array([1, rough, 0, 1], np.float32)
    cells = {}
    for i, (key, mat) in enumerate(sources.items()):
        x, y = (i % 2), (i // 2)
        s = np.s_[y * cell:(y + 1) * cell, x * cell:(x + 1) * cell]
        for arr, sock in ((base, "Base Color"), (nrm, "Normal"), (mr, "Roughness")):
            img = tex(mat, sock)
            if img:
                arr[s] = pixels(img, cell)
        cells[key] = (x * 0.5, y * 0.5)
    return material(name, image(name + "_baseColor", base), image(name + "_normal", nrm, True),
                    image(name + "_metallicRoughness", mr, True)), cells


def to_cell(ob, off, mat, patch=None):
    """Move an object's UVs into its atlas cell. patch=(u, v, size) maps small bits onto one spot."""
    a = uvs(ob)
    if patch:
        lo, hi = a.min(0), a.max(0)
        a = (a - lo) / max((hi - lo).max(), 1e-6) * patch[2] + np.array(patch[:2])
    elif a.min() < -0.01 or a.max() > 1.01:
        base = np.floor(a.min(0))
        print("WARN wrapped uvs", ob.name, a.min(0), a.max(0))
        a = a - base
        a = a / max(a.max(), 1.0)
    put_uvs(ob, np.clip(a, 0.002, 0.998) * 0.5 + np.array(off))
    set_mat(ob, mat)


def join(name, obs):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in obs:
        o.data.uv_layers.active.name = "UVMap"
        for extra in [l.name for l in o.data.uv_layers if l.name != "UVMap"]:
            o.data.uv_layers.remove(o.data.uv_layers[extra])
        while o.data.color_attributes:
            o.data.color_attributes.remove(o.data.color_attributes[0])
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = ob.data.name = name
    return ob


def export(ob, out):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    path = os.path.join(out, ob.name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_animations=False, export_image_format="AUTO")
    lo, hi = bounds(ob)
    ob.data.calc_loop_triangles()
    print("BUILT %s x %.3f..%.3f z %.3f..%.3f h %.3f..%.3f tris %d mats %d" % (
        ob.name, lo.x, hi.x, -hi.y, -lo.y, lo.z, hi.z, len(ob.data.loop_triangles), len(ob.data.materials)))


# --- props --------------------------------------------------------------------

def bollard(out):
    """Fixed steel bollard: 0.168 m tube, welded domed cap, bolted flange, two reflective bands."""
    size = 512
    rng = np.random.default_rng(1001)
    paint = sum(wrap_noise(rng, size, n) * a for n, a in ((8, 0.5), (32, 0.3), (128, 0.35)))
    paint = (paint - paint.mean()) / paint.std()
    chips = wrap_noise(rng, size, 40) + 0.6 * wrap_noise(rng, size, 128)
    # Charcoal paint, mottled, with sparse chips down to grey primer, more of them at bumper height.
    base = np.ones((size, size, 4), np.float32)
    base[..., :3] = np.array([0.235, 0.245, 0.255]) + paint[..., None] * 0.012
    h = ((np.arange(size) + 0.5) / size)[:, None]
    chip = chips > np.quantile(chips, 0.992) - 0.05 * np.exp(-((h - 0.45) / 0.12) ** 2)
    base[chip, :3] = [0.42, 0.40, 0.38]
    mr = np.ones((size, size, 4), np.float32)
    mr[..., 1] = np.clip(0.52 + paint * 0.04, 0.35, 0.8)
    mr[..., 2] = 0.0
    v = (np.arange(size) + 0.5) / size      # V = height / 1.0 m
    for lo, hi in ((0.735, 0.785), (0.835, 0.885)):
        rows = (v > lo) & (v < hi)
        base[rows, :, :3] = np.array([0.80, 0.80, 0.77]) + np.clip(paint[rows], -3, 1)[..., None] * 0.025
        mr[rows, :, 1] = 0.38
    dirt = np.clip(1 - v / 0.16, 0, 1)[:, None, None]    # splashed grime at the foot
    base[..., :3] = base[..., :3] * (1 - 0.45 * dirt) + np.array([0.16, 0.14, 0.12]) * 0.45 * dirt
    mr[..., 1:2] = np.clip(mr[..., 1:2] + 0.3 * dirt, 0, 0.95)
    mat = material("bollard_steel", image("bollard_steel_baseColor", base), None,
                   image("bollard_steel_metallicRoughness", mr, True))
    r = 0.084
    prof = [(0.140, 0.0), (0.140, 0.012), (0.136, 0.016), (0.094, 0.016), (r, 0.026), (r, 0.945), (r * 0.985, 0.958)]
    prof += [(r * 0.985 * math.cos(a), 0.958 + 0.042 * math.sin(a)) for a in (0.35, 0.7, 1.05, 1.32)]
    seg = 24
    verts, faces, uv = [], [], []
    for pr, pz in prof:
        for i in range(seg):
            t = 2 * math.pi * i / seg
            verts.append((pr * math.cos(t), pr * math.sin(t), pz))
    top = len(verts)
    verts.append((0, 0, 1.0))

    def vv(z):
        return min(max(z, 0.004), 0.996)
    for k in range(len(prof) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((k * seg + i, k * seg + j, (k + 1) * seg + j, (k + 1) * seg + i))
            u0, u1 = i / seg, (i + 1) / seg
            uv += [(u0, vv(prof[k][1])), (u1, vv(prof[k][1])), (u1, vv(prof[k + 1][1])), (u0, vv(prof[k + 1][1]))]
    k = len(prof) - 1
    for i in range(seg):
        faces.append((k * seg + i, k * seg + (i + 1) % seg, top))
        uv += [(i / seg, 0.99), ((i + 1) / seg, 0.99), ((i + 0.5) / seg, 0.996)]
    # Four hex anchor nuts on the flange.
    for b in range(4):
        a0 = math.pi / 4 + b * math.pi / 2
        cx, cy, s = 0.114 * math.cos(a0), 0.114 * math.sin(a0), len(verts)
        for z in (0.016, 0.030):
            for i in range(6):
                verts.append((cx + 0.013 * math.cos(i * math.pi / 3), cy + 0.013 * math.sin(i * math.pi / 3), z))
        for i in range(6):
            j = (i + 1) % 6
            faces.append((s + i, s + j, s + 6 + j, s + 6 + i))
            uv += [(0.1, 0.3), (0.12, 0.3), (0.12, 0.32), (0.1, 0.32)]
        faces.append(tuple(s + 6 + i for i in range(6)))
        uv += [(0.1 + 0.01 * i, 0.3) for i in range(6)]
    me = bpy.data.meshes.new("b")
    me.from_pydata(verts, [], faces)
    me.uv_layers.new(name="UVMap")
    ob = bpy.data.objects.new("b", me)
    bpy.context.scene.collection.objects.link(ob)
    put_uvs(ob, np.array(uv))
    me.materials.append(mat)
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.set_sharp_from_angle(angle=math.radians(38))
    export(join("street_bollard_steel", [ob]), out)


def pallets(out):
    kit = load_kit(CITY)
    src = part(kit, "pallet2")
    # The kit lays it at an angle: square it up from its longest straight edge direction.
    co = coords(src)[:, :2]
    best = min(np.arange(0, 90, 0.25), key=lambda d: np.prod(np.ptp(co @ np.array(
        [[math.cos(math.radians(d)), -math.sin(math.radians(d))], [math.sin(math.radians(d)), math.cos(math.radians(d))]]), axis=0)))
    move(src, rot(-best, "Z"))
    if np.ptp(coords(src)[:, 0]) < np.ptp(coords(src)[:, 1]):
        move(src, rot(90, "Z"))
    lo, hi = bounds(src)
    print("PALLET native", tuple(round(x, 3) for x in hi - lo), "turned", best)
    centre(src)
    move(src, Matrix.Diagonal((1.2 / (hi.x - lo.x), 1.0 / (hi.y - lo.y), 0.144 / (hi.z - lo.z), 1)))
    old = src.data.materials[0]
    px = pixels(tex(old, "Base Color"), 1024)
    grey = px[..., :3].mean(-1, keepdims=True)
    # Weathered: outdoor pine greys and darkens from the kit's fresh orange.
    px[..., :3] = (px[..., :3] * 0.42 + grey * 0.58) * np.array([0.92, 0.87, 0.80])
    nimg = tex(old, "Normal")
    mat = material("pallet_wood", image("pallet_wood_baseColor", px),
                   image("pallet_wood_normal", pixels(nimg, 1024), True) if nimg else None, None, 0.88)
    set_mat(src, mat)
    obs = []
    for i, (dx, dy, yaw) in enumerate([(0, 0, 0), (0.012, -0.014, 180.9), (-0.016, 0.01, -1.3), (0.02, 0.016, 181.8), (-0.035, 0.03, 4.0)]):
        p = dup(src)
        move(p, rot(yaw, "Z"))
        ground(p, 0.1445 * i)
        move(p, Matrix.Translation((dx, dy, 0)))
        obs.append(p)
    bpy.data.objects.remove(src)
    export(join("street_pallet_stack", obs), out)


def litter(out):
    kit = load_kit(STREET)
    s = Matrix.Scale(0.42, 4)      # bottle 0.315 m, cup about 0.10 m
    g = {k: part(kit, p) for k, p in (("bottle", "Bottle_"), ("broken", "Bottle2_"), ("cup1", "cup1"), ("cup2", "cup2"))}
    mat, cells = atlas("litter", {k: o.data.materials[0] for k, o in g.items()})
    for k, o in g.items():
        to_cell(o, cells[k], mat)
        centre(o)
        move(o, s)
    obs = []

    def place(src, m, x, y, sink=0.0):
        o = dup(src)
        move(o, m)
        ground(o, -sink)
        move(o, Matrix.Translation((x, y, 0)))
        obs.append(o)
    place(g["bottle"], rot(38, "Z") @ rot(90, "X"), -0.17, 0.16)
    place(g["broken"], rot(-20, "Z"), 0.20, 0.10)
    place(g["cup1"], rot(115, "Z") @ rot(88, "X"), 0.03, -0.20)
    place(g["cup1"], rot(10, "Z"), -0.29, -0.12)
    place(g["cup2"], rot(-50, "Z"), 0.27, -0.25)
    for i, (p, x, y, yaw) in enumerate([("shard_", 0.08, -0.02, 20), ("shard2", 0.30, -0.06, 80), ("shard3", 0.14, -0.07, 200), ("shard4", 0.02, 0.05, 130)]):
        o = part(kit, p)
        centre(o)
        to_cell(o, cells["bottle"], mat, SHARD_PATCH)
        place(o, rot(yaw, "Z") @ s, x, y)
        bpy.data.objects.remove(o)
    for o in g.values():
        bpy.data.objects.remove(o)
    export(join("street_litter_small", obs), out)


SHARD_PATCH = (0.45, 0.45, 0.08)
LID_OPEN_DEG = 277.0


def dumpster(out):
    city = load_kit(CITY)
    body = part(city, "Dumpster_")
    lids = [part(city, "LidLeft_"), part(city, "LidRight_")]
    lo, hi = bounds(body, *lids)
    off = Matrix.Translation((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z))
    for o in [body] + lids:
        move(o, off)
    street = load_kit(STREET)
    bags = [part(street, "trashbag_"), part(street, "trashbag2")]
    box = part(street, "Cardboard_Box")
    for o in bags + [box]:
        centre(o)
        move(o, Matrix.Scale(0.5, 4))
    mat, cells = atlas("dumpster_top", {"lid": lids[0].data.materials[0], "bag1": bags[0].data.materials[0],
                                        "bag2": bags[1].data.materials[0], "box": box.data.materials[0]})
    for l in lids:
        to_cell(l, cells["lid"], mat)
    to_cell(bags[0], cells["bag1"], mat)
    to_cell(bags[1], cells["bag2"], mat)
    to_cell(box, cells["box"], mat)
    old = body.data.materials[0]
    n = tex(old, "Normal")
    bmr = tex(old, "Roughness")
    set_mat(body, material("dumpster_body", image("dumpster_body_baseColor", pixels(tex(old, "Base Color"), 1024)),
                           image("dumpster_body_normal", pixels(n, 1024), True) if n else None,
                           image("dumpster_body_metallicRoughness", pixels(bmr, 1024), True) if bmr else None, 0.65))
    # Hinge: the lids' high rear edge (+X). Swing one right over so it hangs down the back.
    lid = max(lids, key=lambda o: bounds(o)[0].y)
    c = coords(lid)
    edge = c[c[:, 0] > c[:, 0].max() - 0.05]
    hinge = Vector((edge[:, 0].max() + 0.012, 0, edge[:, 2].mean()))
    print("HINGE", tuple(round(x, 3) for x in hinge), "lid x/z", c.min(0).round(3), c.max(0).round(3))
    move(lid, Matrix.Translation(hinge) @ rot(LID_OPEN_DEG, "Y") @ Matrix.Translation(-hinge))
    obs = [body] + lids
    y0 = 0.5
    for src, x, y, z, m in [
            (bags[0], -0.14, y0 + 0.12, 0.91, rot(30, "Z")), (bags[1], 0.30, y0 + 0.02, 0.80, rot(100, "Z") @ rot(10, "X")),
            (bags[1], -0.10, y0 - 0.40, 0.80, rot(200, "Z") @ rot(-14, "X")), (box, 0.28, y0 - 0.06, 1.22, rot(78, "Z") @ rot(12, "Y"))]:
        o = dup(src)
        move(o, Matrix.Translation((x, y, z)) @ m)
        obs.append(o)
    for o in bags + [box]:
        bpy.data.objects.remove(o)
    export(join("street_dumpster_open", obs), out)


PROPS = {"street_bollard_steel": bollard, "street_pallet_stack": pallets,
         "street_litter_small": litter, "street_dumpster_open": dumpster}

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    out_dir = os.path.abspath(args[0])
    for prop in args[1:] or PROPS:
        if os.path.exists(os.path.join(out_dir, prop + ".glb")):
            print("SKIP %s: already exists in %s" % (prop, out_dir))
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        PROPS[prop](out_dir)
