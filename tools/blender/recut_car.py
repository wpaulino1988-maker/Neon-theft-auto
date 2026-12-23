"""Cuts a car to a triangle goal and keeps it whole.

blender -b --factory-startup -P recut_car.py -- <original.glb> <out.glb> [goal, 60000] [--paint=name,name]
        [--glow=material=strength] [--glass=material=alpha] [--pictures=1024, the widest a picture may be]
(or python3 recut_car.py ... with the bpy package)

Why the old step tore cars: a .glb file stores a point once for every hard edge and picture seam, so a door is hundreds of
loose patches. Cutting patches one by one pulls them apart, and each piece got the same share whether it was a flat door or
a round lamp. Here the patches are joined again first, the whole car is cut as one piece, and the cut goes where the shape
loses least: flat panels give, edges, lamps, letters and the lines between two materials stay.
"""
import bpy, bmesh, sys, os, re, math, time
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import car_materials

WELD = 0.0002      # two points closer than 0.2 mm are the same point
SMALL_M = 0.15     # a loose piece shorter than this (a letter, a badge) ...
THIN_M = 0.05      # ... or this thin (a grille bar, a lamp strip) counts LOOK times its size in the cut
LOOK = float(os.environ.get("LOOK", "4"))
CREASE = 32.0      # degrees: sharper than this is an edge you should see
GLASS = re.compile(r"glass|window|windshield|windscreen|vidro|kaca", re.I)
SMALL = re.compile(r"light|lamp|led|plate|badge|logo|emblem|letter|grill|headl|taill|signal|refl", re.I)
T0 = time.time()


def log(*x):
    print("[%5.1fs]" % (time.time() - T0), *x, flush=True)


def tris(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


def one_mesh():
    """Everything as one mesh in world space, materials kept."""
    obs = [o for o in bpy.data.objects if o.type == "MESH" and len(o.data.polygons)]
    for o in obs:
        if o.data.users > 1:
            o.data = o.data.copy()
        mw = o.matrix_world.copy(); o.parent = None; o.matrix_world.identity(); o.data.transform(mw)
        if mw.determinant() < 0:
            o.data.flip_normals()
        # one name for the picture layer, or a join keeps several
        for k, uv in enumerate(list(o.data.uv_layers)):
            uv.name = "UVMap" if k == 0 else "UVMap%d" % k
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    for x in list(bpy.data.objects):
        if x is not o:
            bpy.data.objects.remove(x, do_unlink=True)
    return o


def weld(o):
    me = o.data
    if me.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bm = bmesh.new(); bm.from_mesh(me); n = len(bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    log("welded %d points to %d" % (n, len(bm.verts)))
    bm.to_mesh(me); bm.free(); me.update()


def seen_from_outside(o, rays=(0.03,)):
    """How often a ray from around the car, or from its seats, meets each face; glass lets rays through."""
    me = o.data; me.calc_loop_triangles()
    glass = [bool(m and GLASS.search(m.name)) or bool(m and getattr(m, "surface_render_method", "") == "BLENDED") for m in me.materials] or [False]
    bvh = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons])
    hits = np.zeros(len(me.polygons), int); first = np.zeros(len(me.polygons), int)
    co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    mid = Vector((co.min(0) + co.max(0)) / 2); size = float(np.linalg.norm(co.max(0) - co.min(0)))
    for el in (-35, 5, 25, 50, 89):
        for az in range(0, 360, 30 if el < 80 else 360):
            e, a = math.radians(el), math.radians(az)
            d = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)))
            up = Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((0, 1, 0)); x = up.cross(d).normalized(); y = d.cross(x)
            w = int(size / rays[0])
            for j in range(w):
                for i in range(w):
                    p = mid + d * size + x * ((i - w / 2) * rays[0]) + y * ((j - w / 2) * rays[0])
                    for k in range(4):
                        loc, _n, f, _d = bvh.ray_cast(p, -d)
                        if f is None:
                            break
                        hits[f] += 1; first[f] += k == 0 and el > 0
                        if not glass[min(me.polygons[f].material_index, len(glass) - 1)]:
                            break
                        p = loc - d * 1e-4
    # and from the seats, all round: the game has a first-person view
    h = co[:, 2].max() - co[:, 2].min(); wide = co[:, 0].max() - co[:, 0].min(); long_ = co[:, 1].max() - co[:, 1].min()
    n = 2600; gold = math.pi * (3 - math.sqrt(5))
    for sx in (-.2, .2):
        for sy in (-.12, 0.0, .12):
            eye = Vector((mid.x + sx * wide, mid.y + sy * long_, co[:, 2].min() + .74 * h))
            for k in range(n):
                z = 1 - 2 * (k + .5) / n; r = math.sqrt(1 - z * z); p = eye; d = Vector((math.cos(gold * k) * r, math.sin(gold * k) * r, z))
                for _ in range(3):
                    loc, _n, f, _d = bvh.ray_cast(p, d)
                    if f is None:
                        break
                    hits[f] += 1
                    if not glass[min(me.polygons[f].material_index, len(glass) - 1)]:
                        break
                    p = loc + d * 1e-4
    return hits, first


def shells(me):
    """Loose shell number of every face."""
    up = list(range(len(me.vertices)))

    def root(a):
        while up[a] != a:
            up[a] = up[up[a]]; a = up[a]
        return a
    for p in me.polygons:
        r = root(p.vertices[0])
        for v in p.vertices[1:]:
            up[root(v)] = r
    return np.array([root(p.vertices[0]) for p in me.polygons])


def shiny(m):
    """Chrome: a mirror shows every flat spot."""
    b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if m and m.node_tree else None
    return bool(b) and not b.inputs["Metallic"].is_linked and not b.inputs["Roughness"].is_linked and b.inputs["Metallic"].default_value > .85 and b.inputs["Roughness"].default_value < .3


def lift_stickers(me):
    """A word painted on a door is a loose sheet a hair above it; the cut moves the door by a millimetre or two and the paint
    comes through. Lift every such small one-sided sheet 3 mm."""
    sh = shells(me); a = {}; n = 0
    for p, s in zip(me.polygons, sh):
        x = a.setdefault(s, [Vector(), 0.0, set()]); x[0] += p.normal * p.area; x[1] += p.area; x[2].update(p.vertices)
    for s, (nor, area, v) in a.items():
        c = np.array([me.vertices[i].co for i in v])
        if area > 1e-6 and nor.length > .93 * area and len(v) > 5 and np.ptp(c, axis=0).max() < .5:
            d = nor.normalized() * .003; n += 1
            for i in v:
                me.vertices[i].co += d
    # chrome strips sit in the bumper the same way: 2.5 mm fatter, all round
    ch = [shiny(m) for m in me.materials]; v = {i for p in me.polygons if ch[p.material_index] for i in p.vertices}; me.update()
    d = {i: me.vertices[i].normal * .0025 for i in v}
    for i in v:
        me.vertices[i].co += d[i]
    me.update(); log("%d stickers lifted, %d points of chrome" % (n, len(v)))


def grow(me, first):
    """Letters, grille bars and lamp strips are loose pieces a cut eats first, since they are small. Blow each up around its
    own middle for the cut, so a millimetre there weighs as much as LOOK millimetres on a door; shrink() undoes it."""
    sh = shells(me); co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    mid = co.copy(); by = np.ones(len(co)); n = t = 0; vs = {}; seen = {}; tr = {}; mat = {}; chrome = [shiny(m) for m in me.materials] or [False]
    for p, s, f in zip(me.polygons, sh, first):
        mat[s] = min(p.material_index, len(chrome) - 1)
        vs.setdefault(s, set()).update(p.vertices); seen[s] = seen.get(s, 0) + int(f); tr[s] = tr.get(s, 0) + 1
    for s, v in vs.items():
        v = np.fromiter(v, int); lo, hi = co[v].min(0), co[v].max(0)
        if seen[s] == 0:
            continue
        # its own long, middle and short side, whichever way it lies
        q = co[v] - co[v].mean(0); ax = np.linalg.svd(q, full_matrices=False)[2] if len(v) < 60000 else np.eye(3); d = np.sort(np.ptp(q @ ax.T, axis=0))
        if d[2] < SMALL_M or d[1] < THIN_M or chrome[mat[s]]:
            mid[v] = (lo + hi) / 2; by[v] = LOOK; n += 1; t += tr[s]
    me.attributes.new("grow_mid", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", mid.ravel()); me.attributes.new("grow_by", "FLOAT", "POINT").data.foreach_set("value", by)
    me.vertices.foreach_set("co", (mid + (co - mid) * by[:, None]).ravel()); me.update()
    log("%d small pieces outside, %d triangles, count %g times" % (n, t, LOOK))


def shrink(me):
    n = len(me.vertices); co = np.empty(n * 3); me.vertices.foreach_get("co", co); mid = np.empty(n * 3); by = np.empty(n)
    me.attributes["grow_mid"].data.foreach_get("vector", mid); me.attributes["grow_by"].data.foreach_get("value", by)
    co, mid = co.reshape(-1, 3), mid.reshape(-1, 3); me.vertices.foreach_set("co", (mid + (co - mid) / by[:, None]).ravel())
    for k in ("grow_mid", "grow_by"):
        me.attributes.remove(me.attributes[k])
    me.update()


def cut(o, goal):
    me = o.data
    hits, first = seen_from_outside(o); sh = shells(me)
    seen = {}
    for s, h in zip(sh, hits):
        seen[s] = seen.get(s, 0) + int(h)
    hidden = [i for i, s in enumerate(sh) if seen[s] == 0]
    if hidden:
        t = sum(len(me.polygons[i].vertices) - 2 for i in hidden)
        bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i in hidden], context="FACES")
        bm.to_mesh(me); bm.free(); me.update()
        keep = np.ones(len(hits), bool); keep[hidden] = False; first = first[keep]
        log("nobody can see %d triangles, dropped" % t)
    have = tris(me)
    if have <= goal:
        log("%d triangles, under the goal already" % have); return
    # how much a point matters: lines between materials, hard edges and small things most, what is only behind glass least
    bm = bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
    imp = np.full(len(bm.verts), .35); names = [m.name if m else "" for m in me.materials] or [""]
    small = [bool(SMALL.search(n)) for n in names]; bm.faces.ensure_lookup_table()
    for e in bm.edges:
        f = e.link_faces
        w = 0
        if len(f) != 2:
            w = 1.0
        elif f[0].material_index != f[1].material_index:
            w = 1.0
        elif f[0].normal.length and f[1].normal.length and f[0].normal.angle(f[1].normal, 0) > math.radians(CREASE):
            w = .7
        if w:
            for v in e.verts:
                imp[v.index] = max(imp[v.index], w)
    for f in bm.faces:
        if small[min(f.material_index, len(small) - 1)]:
            for v in f.verts:
                imp[v.index] = max(imp[v.index], .8)
    bm.free()
    g = o.vertex_groups.new(name="keep")
    for w in np.unique(np.round(imp, 2)):
        g.add([int(i) for i in np.nonzero(np.round(imp, 2) == w)[0]], float(w), "REPLACE")
    grow(me, first)
    m = o.modifiers.new("cut", "DECIMATE"); m.ratio = goal / have; m.vertex_group = "keep"; m.vertex_group_factor = float(os.environ.get("VF", "0.005")); m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="cut")
    shrink(o.data); o.vertex_groups.clear()
    log("%d triangles -> %d" % (have, tris(o.data)))


def shade(o):
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(CREASE))
    m = o.modifiers.new("w", "WEIGHTED_NORMAL"); m.keep_sharp = True; m.weight = 50
    bpy.ops.object.modifier_apply(modifier="w")


def set_up(name, strength=None, alpha=None):
    """A lamp that burned white day and night: how much it glows, and how thick its coloured glass is."""
    m = bpy.data.materials.get(name)
    if m is None:
        log("no material", name); return
    for n in m.node_tree.nodes:
        if n.type == "BSDF_PRINCIPLED" and strength is not None:
            n.inputs["Emission Strength"].default_value = strength
        if alpha is not None:
            for i in ([n.inputs["Alpha"]] if n.type == "BSDF_PRINCIPLED" else n.inputs if n.type == "MATH" else []):
                if not i.is_linked and 0 < i.default_value < 1:
                    i.default_value = alpha


def recut(src, dst, goal=60000, paint=(), glow=(), glass=(), widest=0):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    for n, v in glow:
        set_up(n, strength=v)
    for n, v in glass:
        set_up(n, alpha=v)
    o = one_mesh(); log("%s: %d triangles, %d materials" % (os.path.basename(src), tris(o.data), len(o.data.materials)))
    weld(o); cut(o, goal); lift_stickers(o.data)
    c = {}
    for f in o.data.polygons:
        k = o.data.materials[f.material_index].name; c[k] = c.get(k, 0) + 1
    log('most triangles:', ', '.join('%s %d' % (k, n) for n, k in sorted(((n, k) for k, n in c.items()), reverse=True)[:9]))
    for i in bpy.data.images:
        if widest and max(i.size) > widest:
            k = widest / max(i.size); i.scale(max(1, int(i.size[0] * k)), max(1, int(i.size[1] * k))); i.pack()
    if paint:
        car_materials.merge(o, paint)
    shade(o)
    o.name = "Body"
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_yup=True, export_apply=True, export_cameras=False, export_lights=False, export_image_format="AUTO")
    log("wrote", dst, os.path.getsize(dst))


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    paint = [n for x in a if x.startswith("--paint=") for n in x[8:].split(",")]
    pair = lambda key: [(x.split("=")[1], float(x.split("=")[2])) for x in a if x.startswith("--%s=" % key)]
    glow, glass = pair("glow"), pair("glass"); widest = max([int(x[11:]) for x in a if x.startswith("--pictures=")] or [0])
    a = [x for x in a if not x.startswith("--")]
    recut(a[0], a[1], int(a[2]) if len(a) > 2 else 60000, paint, glow, glass, widest)
