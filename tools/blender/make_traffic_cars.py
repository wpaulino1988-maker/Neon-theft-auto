"""Makes a light "traffic version" of a car: one mesh, one material, one 1K picture set.

One car:   blender -b --factory-startup -P tools/blender/make_traffic_cars.py -- <body.glb> <wheel.glb or -> <out_dir> <name> [near_tris] [far_tris] [tex]
All cars:  blender -b --factory-startup -P tools/blender/make_traffic_cars.py -- --all <game folder> <out_dir>
(In the cloud, `python3 tools/blender/make_traffic_cars.py ...` does the same with the bpy package.)

It only reads the car files and writes to <out_dir>. Per car: <name>.glb, <name>_far.glb, <name>_wheel.glb,
<name>_wheel_far.glb, <name>_albedo.png, <name>_orm.png. All four shapes share the two pictures.

What it does, in order:
 1. joins the whole body, drops every face nobody can see from outside (seats, engine, floor),
 2. cuts the triangles (near and far version),
 3. bakes colour, roughness, metal and lights from the old 15-57 materials into one picture set,
 4. marks the paint in the second picture's red, so the game can give each car its own colour.
Windows become dark solid glass: no see-through pass, and nobody notices the empty driver's seat.
"""
import bpy, sys, os, math, time
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
if "--all" in ARGV:
    import json, subprocess
    game, out = [x for x in ARGV if not x.startswith("--")][:2]
    with open(os.path.join(game, "assets", "vehicles", "vehicle_catalog.json"), encoding="utf-8") as fh:
        cat = json.load(fh)
    cars = cat.get("vehicles", cat)
    cars = cars if isinstance(cars, list) else [dict(v, id=k) for k, v in cars.items()]
    disk = lambda p: os.path.join(game, *p.replace("res://", "").split("/"))
    made, missing = [], []
    for car in cars:
        if car.get("vehicle_class") != "car" or car["id"] == "police_crown_vic":
            continue
        body, sock = disk(car["body_glb"]), next(iter(car.get("wheel_sockets", {}).values()), {})
        wheel = disk(sock["stock_glb"]) if sock.get("stock_glb") else "-"
        if not os.path.exists(body):
            missing.append(car["id"])
            continue
        tail = [body, wheel, out, car["id"]]
        if bpy.app.binary_path:
            cmd = [bpy.app.binary_path, "-b", "--factory-startup", "-P", os.path.abspath(__file__), "--"] + tail
        else:
            cmd = [sys.executable, os.path.abspath(__file__)] + tail
        os.makedirs(out, exist_ok=True)
        with open(os.path.join(out, car["id"] + ".log"), "w") as lf:
            ok = subprocess.call(cmd, stdout=lf, stderr=subprocess.STDOUT) == 0
        ok = ok and os.path.exists(os.path.join(out, car["id"] + "_orm.png"))
        made.append((car["id"], ok))
        print("CAR", car["id"], "ok" if ok else "FAILED, see its .log", flush=True)
    print("TRAFFIC CARS: %d made, %d failed, no file for %s" % (sum(1 for m in made if m[1]), sum(1 for m in made if not m[1]), missing or "none"))
    sys.exit(0)
a = [x for x in ARGV if not x.startswith("--")]
SRC, WHEEL, OUT, NAME = a[0], a[1], a[2], a[3]
NEAR = int(a[4]) if len(a) > 4 else 12000
FAR = int(a[5]) if len(a) > 5 else 4000
TEX = int(a[6]) if len(a) > 6 else 1024
WHEEL_NEAR, WHEEL_FAR, WHEEL_AT = 1400, 300, 50.0  # the wheel is baked 50 m to the side, then cut loose
GLASS = ("glass", "window", "windshield", "windscreen", "vidro", "kaca")
PAINT = ("paint", "primary", "bodycolor", "body_color")
NOT_PAINT = ("disk", "wheel", "brake", "caliper")
# Cars whose paint isn't named: the material that is the paint, looked up by hand.
PAINT_BY_CAR = {
    "lamborghini_countach": ("Material.012",),
    "mclaren_f1_1993": ("McLaren_F1_1993_By_Alex_Ka.002", "McLAREN_sidelogo.002"),
    "town_bus": (),
    "gmc_motorhome": (),
}
GLASS_BY_CAR = {"mclaren_f1_1993": ("windo_F.002",)}
# Clear-coat shells drawn over the paint: the game's paint already has a clear coat.
DROP_BY_CAR = {"porsche_911_carrera_4s": ("coat",)}
t0 = time.time()


def log(*x):
    print("[%5.1fs]" % (time.time() - t0), *x, flush=True)


bpy.ops.wm.read_factory_settings(use_empty=True)


def load_joined(path, centre=False):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    ms = [o for o in new if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in ms:
        o.select_set(True)
    bpy.context.view_layer.objects.active = ms[0]
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    if len(ms) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    gone = [o.name for o in bpy.data.objects if o not in before and o != ob]
    for n in gone:
        bpy.data.objects.remove(bpy.data.objects[n])
    if centre:  # same rule as the game's _center_wheel_mesh: hub at the origin
        xs = [v.co.x for v in ob.data.vertices]; ys = [v.co.y for v in ob.data.vertices]; zs = [v.co.z for v in ob.data.vertices]
        mid = Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, (min(zs) + max(zs)) / 2))
        for v in ob.data.vertices:
            v.co -= mid
            v.co.x += WHEEL_AT
    return ob


hi = load_joined(SRC)
HAS_WHEEL = WHEEL != "-" and os.path.exists(WHEEL)
if HAS_WHEEL:
    wh = load_joined(WHEEL, True)
    bpy.ops.object.select_all(action="DESELECT")
    wh.select_set(True)
    hi.select_set(True)
    bpy.context.view_layer.objects.active = hi
    bpy.ops.object.join()
hi.data.calc_loop_triangles()
log("source tris", len(hi.data.loop_triangles), "materials", len(hi.data.materials))


# --- what each old material is -------------------------------------------------------------
def principled(m):
    if m is None or m.node_tree is None:
        return None
    return next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)


kind = []
area = [0.0] * max(1, len(hi.data.materials))
for p in hi.data.polygons:
    area[p.material_index] += p.area
for i, m in enumerate(hi.data.materials):
    n = (m.name if m else "").lower()
    b = principled(m)
    alpha = b.inputs["Alpha"].default_value if b else 1.0
    seethrough = b is not None and (alpha < 0.95 or len(b.inputs["Alpha"].links) > 0)
    if m is not None and m.name in DROP_BY_CAR.get(NAME, ()):
        kind.append("drop")
    elif m is not None and m.name in GLASS_BY_CAR.get(NAME, ()):
        kind.append("glass")
    elif any(k in n for k in GLASS) and "light" not in n and "detail" not in n:
        kind.append("glass")
    elif seethrough and "light" not in n and "logo" not in n and alpha < 0.95:
        kind.append("glass")
    elif m is not None and m.name in PAINT_BY_CAR.get(NAME, ()):
        kind.append("paint")
    elif NAME not in PAINT_BY_CAR and any(k in n for k in PAINT) and not any(k in n for k in NOT_PAINT):
        kind.append("paint")
    else:
        kind.append("other")
log("glass:", [m.name for m, k in zip(hi.data.materials, kind) if k == "glass"], "paint:", [m.name for m, k in zip(hi.data.materials, kind) if k == "paint"])

if "drop" in kind:
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(hi.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if kind[f.material_index] == "drop"], context="FACES")
    bm.to_mesh(hi.data)
    bm.free()

# --- drop faces nobody can see from outside -------------------------------------------------
me = hi.data
bvh = BVHTree.FromPolygons([v.co[:] for v in me.vertices], [p.vertices[:] for p in me.polygons], epsilon=0.0)
dirs = []
for i in range(48):
    z = 1.0 - 2.0 * (i + 0.5) / 48.0
    r = math.sqrt(max(0.0, 1.0 - z * z))
    th = i * 2.399963
    d = Vector((r * math.cos(th), r * math.sin(th), z))
    if d.z > -0.35:  # nobody looks from under the road
        dirs.append(d)
keep = [False] * len(me.polygons)
for p in me.polygons:
    c = p.center
    n = p.normal
    for d in dirs:
        side = 1.0 if n.dot(d) > 0 else -1.0
        if abs(n.dot(d)) < 0.05:
            continue
        hit = bvh.ray_cast(c + d * 0.004 + n * (0.002 * side), d, 30.0)
        if hit[0] is None:
            keep[p.index] = True
            break
log("seen from outside:", sum(keep), "of", len(keep))
seen = {}
for p in me.polygons:
    if keep[p.index] and p.center.x < WHEEL_AT * 0.5:
        seen[p.material_index] = seen.get(p.material_index, 0.0) + p.area
for i, v in sorted(seen.items(), key=lambda x: -x[1])[:6]:
    m = hi.data.materials[i]
    b = principled(m)
    log("  outside %5.2f m2 %-28s %-6s %s %s" % (v, m.name if m else "-", kind[i], [round(x, 2) for x in b.inputs["Base Color"].default_value[:3]] if b else "", "picture" if b and b.inputs["Base Color"].links else ""))
if "--list" in ARGV:
    sys.exit(0)

lo = hi.copy()
lo.data = hi.data.copy()
lo.name = NAME
bpy.context.collection.objects.link(lo)
import bmesh
bm = bmesh.new()
bm.from_mesh(lo.data)
bm.faces.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[bm.faces[i] for i, k in enumerate(keep) if not k], context="FACES")
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0008)
loose = [v for v in bm.verts if not v.link_faces]
bmesh.ops.delete(bm, geom=loose, context="VERTS")
bmesh.ops.triangulate(bm, faces=bm.faces)
bm.to_mesh(lo.data)
bm.free()


def tris(o):
    o.data.calc_loop_triangles()
    return len(o.data.loop_triangles)


def keep_shading(o):
    """Gives the cut mesh the smooth shading of the uncut one, so panels stay flat and curves round."""
    bpy.context.view_layer.objects.active = o
    m = o.modifiers.new("shade", "DATA_TRANSFER")
    m.object = shell
    m.use_loop_data = True
    m.data_types_loops = {"CUSTOM_NORMAL"}
    m.loop_mapping = "POLYINTERP_NEAREST"
    bpy.ops.object.modifier_apply(modifier=m.name)


def cut(o, target):
    have = tris(o)
    if have <= target:
        return
    bpy.context.view_layer.objects.active = o
    m = o.modifiers.new("cut", "DECIMATE")
    m.ratio = target / have
    m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=m.name)


bpy.ops.object.select_all(action="DESELECT")
lo.select_set(True)
bpy.context.view_layer.objects.active = lo
log("shell tris", tris(lo))
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
for m in list(lo.modifiers):
    bpy.ops.object.modifier_apply(modifier=m.name)
shell = lo.copy()
shell.data = lo.data.copy()
bpy.context.collection.objects.link(shell)
shell.hide_render = True
if "--share" in ARGV:
    print("DIM", [round(x, 2) for x in lo.dimensions], "faces by kind", {k: sum(1 for p in lo.data.polygons if kind[p.material_index] == k) for k in set(kind)})


def cut_body(o, target):
    """Paint and glass are what you see, so they keep up to 6 in 10 of the triangles."""
    halves = []
    for front in (True, False):
        c = o.copy()
        c.data = o.data.copy()
        bpy.context.collection.objects.link(c)
        b = bmesh.new()
        b.from_mesh(c.data)
        bad = [f for f in b.faces if (kind[f.material_index] in ("paint", "glass")) != front]
        bmesh.ops.delete(b, geom=bad, context="FACES")
        b.to_mesh(c.data)
        b.free()
        halves.append(c)
    front, rest = halves
    if tris(front) == 0 or tris(rest) == 0:
        for h in halves:
            bpy.data.objects.remove(h)
        cut(o, target)
        return o
    share = max(min(tris(front), int(target * 0.6)), target - tris(rest))
    cut(front, share)
    cut(rest, target - share)
    bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    rest.select_set(True)
    front.select_set(True)
    bpy.context.view_layer.objects.active = front
    bpy.ops.object.join()
    return front


def part(o, wheel):
    """Copy of o holding only the wheel, or only the body."""
    c = o.copy()
    c.data = o.data.copy()
    bpy.context.collection.objects.link(c)
    b = bmesh.new()
    b.from_mesh(c.data)
    bad = [v for v in b.verts if (v.co.x > WHEEL_AT * 0.5) != wheel]
    bmesh.ops.delete(b, geom=bad, context="VERTS")
    b.to_mesh(c.data)
    b.free()
    return c


if HAS_WHEEL:
    body, wheel = part(lo, False), part(lo, True)
    bpy.data.objects.remove(lo)
    body = cut_body(body, NEAR)
    cut(wheel, WHEEL_NEAR)
    log("near tris: body", tris(body), "wheel", tris(wheel))
    bpy.ops.object.select_all(action="DESELECT")
    wheel.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    lo = body
    lo.name = NAME
else:
    lo = cut_body(lo, NEAR)
    lo.name = NAME
    log("near tris", tris(lo))

# --- one unwrap --------------------------------------------------------------------------
while lo.data.uv_layers:
    lo.data.uv_layers.remove(lo.data.uv_layers[0])
lo.data.uv_layers.new(name="UVMap")
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.004, area_weight=0.2)
bpy.ops.object.mode_set(mode="OBJECT")
log("unwrapped")

# --- bake ----------------------------------------------------------------------------------
scn = bpy.context.scene
scn.render.engine = "CYCLES"
scn.cycles.device = "CPU"
scn.cycles.samples = 4
scn.cycles.use_denoising = False
scn.render.bake.use_selected_to_active = True
scn.render.bake.cage_extrusion = 0.02
scn.render.bake.max_ray_distance = 0.05
scn.render.bake.margin = 16

saved = {}


def set_emit(mode):
    """Rewires every old material so it shines the value we want to keep."""
    for i, m in enumerate(hi.data.materials):
        if m is None:
            continue
        nt = m.node_tree
        b = principled(m)
        out = next((n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"), None) or nt.nodes.new("ShaderNodeOutputMaterial")
        e = nt.nodes.get("BakeEmit") or nt.nodes.new("ShaderNodeEmission")
        e.name = "BakeEmit"
        for l in list(e.inputs["Color"].links):
            nt.links.remove(l)
        k = kind[i]
        n = m.name.lower()
        if mode == "color":
            if k == "glass":
                e.inputs["Color"].default_value = (0.012, 0.014, 0.017, 1)
            elif k == "paint":
                e.inputs["Color"].default_value = (0.8, 0.8, 0.8, 1)
            elif b is not None:
                s = b.inputs["Base Color"]
                e.inputs["Color"].default_value = s.default_value
                if s.links:
                    nt.links.new(s.links[0].from_socket, e.inputs["Color"])
        elif mode == "orm":  # r = paint, g = roughness, b = metal
            if k == "glass":
                e.inputs["Color"].default_value = (0.0, 0.06, 0.0, 1)
            elif k == "paint":
                e.inputs["Color"].default_value = (1.0, 0.28, 0.0, 1)
            elif b is None:
                e.inputs["Color"].default_value = (0.0, 0.6, 0.0, 1)
            else:
                cc = nt.nodes.get("BakeOrm") or nt.nodes.new("ShaderNodeCombineColor")
                cc.name = "BakeOrm"
                cc.inputs[0].default_value = 0.0
                for slot, name in ((1, "Roughness"), (2, "Metallic")):
                    src = b.inputs[name]
                    cc.inputs[slot].default_value = src.default_value
                    if src.links:
                        nt.links.new(src.links[0].from_socket, cc.inputs[slot])
                nt.links.new(cc.outputs[0], e.inputs["Color"])
        else:  # lights
            v = 1.0 if k == "other" and any(w in n for w in ("light", "lamp", "led", "lens")) and "interior" not in n else 0.0
            e.inputs["Color"].default_value = (v, v, v, 1)
        nt.links.new(e.outputs[0], out.inputs["Surface"])


bakemat = bpy.data.materials.new(NAME + "_car")
if "--share" in ARGV:
    print("AFTER", {k: sum(1 for p in lo.data.polygons if kind[p.material_index] == k) for k in set(kind)}, [round(x, 2) for x in lo.dimensions])
lo.data.materials.clear()
lo.data.materials.append(bakemat)
attr = lo.data.attributes.new("kind", "INT", "FACE")
for p in lo.data.polygons:
    attr.data[p.index].value = p.material_index
    p.material_index = 0
imgs = {}


def bake(mode, srgb):
    img = bpy.data.images.new(NAME + "_" + mode, TEX, TEX, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
    nt = bakemat.node_tree
    node = nt.nodes.new("ShaderNodeTexImage")
    node.image = img
    nt.nodes.active = node
    set_emit(mode)
    bpy.ops.object.select_all(action="DESELECT")
    hi.select_set(True)
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    bpy.ops.object.bake(type="EMIT")
    imgs[mode] = img
    log("baked", mode)


bake("color", True)
bake("orm", False)
bake("lights", False)
import numpy as np
col = np.empty(TEX * TEX * 4, dtype=np.float32)
msk = np.empty(TEX * TEX * 4, dtype=np.float32)
imgs["color"].pixels.foreach_get(col)
imgs["lights"].pixels.foreach_get(msk)
os.makedirs(OUT, exist_ok=True)
final = bpy.data.images.new(NAME + "_albedo", TEX, TEX, alpha=True)
final.colorspace_settings.name = "sRGB"
c = col.reshape(-1, 4)
# Half see-through marks a light. Never 0: Godot's import repaints the colour of fully clear pixels.
c[:, 3] = 1.0 - 0.5 * np.clip(msk.reshape(-1, 4)[:, 0], 0.0, 1.0)
final.alpha_mode = "CHANNEL_PACKED"
final.pixels.foreach_set(c.ravel())
final.filepath_raw = os.path.join(OUT, NAME + "_albedo.png")
final.file_format = "PNG"
final.save()
imgs["orm"].filepath_raw = os.path.join(OUT, NAME + "_orm.png")
imgs["orm"].file_format = "PNG"
imgs["orm"].save()

# --- far version shares the pictures --------------------------------------------------------
def finish(o, fname, move=0.0):
    o.data.materials.clear()
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    for p in o.data.polygons:
        p.use_smooth = True
    keep_shading(o)
    if move:
        for v in o.data.vertices:
            v.co.x -= move
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, fname), use_selection=True, export_materials="NONE", export_yup=True, export_tangents=False)
    log(fname, "tris", tris(o))


body = part(lo, False)
body.name = NAME
fb = body.copy()
fb.data = body.data.copy()
fb.name = NAME + "_far"
bpy.context.collection.objects.link(fb)
for p in fb.data.polygons:  # cut_body goes by the old material numbers
    p.material_index = 0
fb.data.materials.clear()
for m in hi.data.materials:
    fb.data.materials.append(m)
for p in fb.data.polygons:
    p.material_index = fb.data.attributes["kind"].data[p.index].value
fb = cut_body(fb, FAR)
fb.name = NAME + "_far"
finish(body, NAME + ".glb")
finish(fb, NAME + "_far.glb")
if HAS_WHEEL:
    w = part(lo, True)
    w.name = NAME + "_wheel"
    fw = w.copy()
    fw.data = w.data.copy()
    fw.name = NAME + "_wheel_far"
    bpy.context.collection.objects.link(fw)
    cut(fw, WHEEL_FAR)
    finish(w, NAME + "_wheel.glb", WHEEL_AT)
    finish(fw, NAME + "_wheel_far.glb", WHEEL_AT)
log("done")
