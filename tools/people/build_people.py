"""Builds the game's street people and cops from Microsoft Rocketbox (MIT licence).

Run: blender -b --factory-startup -P build_people.py -- <Rocketbox folder> <recipes.json> <out folder> [name ...]
Each person becomes one .glb: "Body" (one material, casts the shadow), "Hair" (cut-out cards, only when the
person has them) and "Far" (about a sixth of the triangles, one material) on one skeleton of 44 bones.
A person is a body and a head, which may come from two Rocketbox people: every body shares one skeleton,
so a head sits on another body, and the arms and hands are then toned to match that head's own hands.
Only Blender's own numpy is used, so it runs in any Blender 5.3.
"""
import bpy, bmesh, sys, os, glob, json, math
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cop_uniform
try:
    import swimwear # beach people, with the walkers' patch
except ImportError:
    swimwear = None
import shopkeeper

FAR_TRIS = 1300
SIDES = {"L": "l", "R": "r"}
FINGERS = {"Finger0": "thumb", "Finger1": "index", "Finger2": "middle", "Finger3": "ring", "Finger4": "pinky"}
LIMBS = {"Clavicle": "clavicle", "UpperArm": "upperarm", "Forearm": "lowerarm", "Hand": "hand", "Thigh": "thigh", "Calf": "calf", "Foot": "foot", "Toe0": "ball"}
SPINE = {"Pelvis": "pelvis", "Spine": "spine_01", "Spine1": "spine_02", "Spine2": "spine_03", "Neck": "neck_01", "Head": "head"}


def game_bone(name):
    """The game's name for a Rocketbox bone, or the bone that takes its weights over."""
    b = name.replace("Bip01 ", "")
    if b in SPINE:
        return SPINE[b]
    side, _, part = b.partition(" ")
    if side in SIDES and part:
        if part in LIMBS:
            return "%s_%s" % (LIMBS[part], SIDES[side])
        for f, g in FINGERS.items():
            if part == f:
                return "%s_01_%s" % (g, SIDES[side])
            if part.startswith(f) and part[len(f):] in ("1", "2"):
                return "%s_02_%s" % (g, SIDES[side])
    return "head" # face bones


def kept(name):
    b = name.replace("Bip01 ", "")
    part = b.partition(" ")[2]
    return game_bone(name) != "head" and not (part[:-1] in FINGERS and part.endswith("2")) or b == "Head"


def pixels(path, w, h, color):
    im = bpy.data.images.load(path, check_existing=False)
    if im.size[0] != w or im.size[1] != h:
        im.scale(w, h)
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    return a.reshape(h, w, 4)


def texture(folder, kind, channel):
    for k in ([kind] + (["equipment", "equpiment"] if kind.startswith("equ") else [])):
        f = sorted(glob.glob(os.path.join(folder, "Textures", "*_%s_%s*.tga" % (k, channel))))
        if f:
            return f[0]
    return ""


class Avatar:
    def __init__(self, root, name):
        self.name = name
        self.dir = glob.glob(os.path.join(root, "Assets", "Avatars", "*", name))[0]
        before = set(bpy.data.objects)
        bpy.ops.import_scene.fbx(filepath=os.path.join(self.dir, "Export", name + ".fbx"), automatic_bone_orientation=False)
        new = [o for o in bpy.data.objects if o not in before]
        self.arm = next(o for o in new if o.type == "ARMATURE")
        self.mesh = next(o for o in new if o.type == "MESH")
        for o in new:
            o.animation_data_clear()
            if o.type == "EMPTY":
                bpy.data.objects.remove(o)
        bpy.ops.object.select_all(action="DESELECT")
        for o in (self.arm, self.mesh):
            o.select_set(True)
        bpy.context.view_layer.objects.active = self.arm
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        self.kinds = [m.name.split(".")[0].split("_", 1)[1] for m in self.mesh.data.materials]

    def bone(self, name):
        return self.arm.matrix_world @ self.arm.data.bones["Bip01 " + name].head_local

    def keep(self, kinds, drop=None):
        """Keeps only these materials' faces; drop(face centre, uv centre) removes loose parts."""
        me = self.mesh.data
        bm = bmesh.new(); bm.from_mesh(me)
        uv = bm.loops.layers.uv[0]
        gone = []
        for f in bm.faces:
            kind = self.kinds[f.material_index]
            c = f.calc_center_median()
            u = sum((l[uv].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
            if kind not in kinds or (drop and drop(kind, c, u)):
                gone.append(f)
        bmesh.ops.delete(bm, geom=gone, context="FACES")
        loose = [v for v in bm.verts if not v.link_faces]
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bm.to_mesh(me); bm.free()


def mouth_inside(kind, c, u):
    # Teeth, tongue and the mouth's inside sit in the head picture's lower left corner. Nobody sees them.
    return kind == "head" and u.x < 0.165 and u.y < 0.40


def neck_skin(av):
    """The surface of this body's own neck and chest skin, which its clothes were cut around."""
    h = av.kinds.index("head"); w = weight_of(av.mesh, lambda n: n != "Head" and torso(n) or n == "Neck")
    on = [p.material_index == h and min(w[v] for v in p.vertices) > .5 for p in av.mesh.data.polygons]
    if not any(on):
        return None
    zs = [av.mesh.data.vertices[v].co.z for p in av.mesh.data.polygons if on[p.index] for v in p.vertices]
    return bvh_of(av.mesh, on), min(zs)


def open_neck(root, body, head, atlas, lender=None, bare_nape=False, reach=1, tone=None):
    """For wide necklines: the body's own neck and chest skin (or a lender's, where long hair lay on it), toned to the new head."""
    a = Avatar(root, lender or body.name); f = texture(a.dir, "head", "color")
    img = pixels(f, 1024, 1024, True)
    bare = lin(img[..., :3]).mean(2)
    has = neck_tone(a, img); want = neck_tone(head, pixels(texture(head.dir, "head", "color"), 1024, 1024, True)) if tone is None else tone
    m = blur(skin_mask(img, has, .13), 2)[..., None]; lit = lin(img[..., :3])
    img[..., :3] = srgb(lit * (1 - m) + lit * (want / has) * m)
    n = pixels(texture(a.dir, "head", "normal"), 512, 512, False)
    r = atlas.put(0, 1024, 1024, 512, img[64:576], n[32:288])
    top = body.bone("Neck").z + (.045 if lender or bare_nape else .012)
    for v in a.mesh.data.vertices:
        v.co += body.bone("Neck") - a.bone("Neck")
    h = a.kinds.index("head")
    a.keep(["head"], lambda k, c, u: c.z > top or abs(c.x) > reach or not .0625 < u.y < .5625 or bare[int(u.y * 1023), int(u.x * 1023)] < .08) # no hair
    uv = a.mesh.data.uv_layers[0].data
    for l in uv:
        l.uv = (r[0] + l.uv.x * r[2], r[1] + (l.uv.y - .0625) / .5 * r[3])
    for v in a.mesh.data.vertices: # just under the new head's skin where the two overlap
        k = min(1, max(0, (v.co.z - (top - .05)) / .03))
        v.co = v.co - Vector((v.normal.x, v.normal.y, 0)) * .0025 * k
    return a.mesh


def mend_back(av):
    """The source's long hair hid a gap in the shirt below the nape: closed here with the same cloth."""
    bm = bmesh.new(); bm.from_mesh(av.mesh.data); uv = bm.loops.layers.uv[0]; b = av.kinds.index("body"); n = av.bone("Neck")
    back = lambda c: c.y > n.y - .01 and n.z - .22 < c.z < n.z + .03 and abs(c.x) < .14
    rim = [e for e in bm.edges if len(e.link_faces) == 1 and e.link_faces[0].material_index == b and all(back(v.co) for v in e.verts)]
    if not rim:
        bm.free(); return 0
    vs = list({v for e in rim for v in e.verts}); low = min(v.co.z for v in vs)
    below = [(l[uv].uv.x, l[uv].uv.y, l.vert.co.x, l.vert.co.z) for f in bm.faces if f.material_index == b for l in f.loops if l.vert.co.y > n.y and low - .14 < l.vert.co.z < low + .005 and abs(l.vert.co.x) < .10]
    q = np.array(below); A = np.c_[q[:, 2], q[:, 3], np.ones(len(q))]; mu = np.linalg.lstsq(A, q[:, 0], rcond=None)[0]; mv = np.linalg.lstsq(A, q[:, 1], rcond=None)[0]
    vs.sort(key=lambda v: v.co.x); side = lambda k: max((v for v in vs if v.co.x * k > 0), key=lambda v: v.co.z)
    L, R = side(-1), side(1); path = sorted(vs, key=lambda v: math.atan2(v.co.x, -(v.co.z - (L.co.z + R.co.z) / 2 - .001)))
    top = [bm.verts.new(L.co.lerp(R.co, k / 6) + Vector((0, .012 * math.sin(math.pi * k / 6), 0))) for k in range(1, 6)]; ring = [L] + top + [R]; made = 0
    skin = bm.verts.layers.deform.verify()
    for i, v in enumerate(top): # they move with the rim's two upper corners
        v.normal = Vector((0, 1, 0)); k = (i + 1) / 6
        for g, w in L[skin].items():
            v[skin][g] = w * (1 - k)
        for g, w in R[skin].items():
            v[skin][g] = v[skin].get(g, 0) + w * k
    m = [v for v in path if v not in (L, R)]
    for a, c in zip(ring, ring[1:]): # each piece of the new upper edge to the nearest point of the rim
        near = min(m, key=lambda v: (v.co - (a.co + c.co) / 2).length); f = bm.faces.new((a, c, near)); made += 1; f.material_index = b
        a.tag = c.tag = False
    fans = [min(m, key=lambda v: (v.co - (a.co + c.co) / 2).length) for a, c in zip(ring, ring[1:])]
    order = [L] + m + [R]
    for i, t in enumerate(top): # between two pieces: the rim's points in between
        i0, i1 = order.index(fans[i]), order.index(fans[i + 1])
        for j in range(min(i0, i1), max(i0, i1)):
            f = bm.faces.new((t, order[j], order[j + 1])); f.material_index = b; made += 1
    for t, i0, i1 in ((L, 0, order.index(fans[0])), (R, order.index(fans[-1]), len(order) - 1)):
        for j in range(min(i0, i1), max(i0, i1)):
            tri = (t, order[j], order[j + 1])
            if len(set(tri)) == 3:
                f = bm.faces.new(tri); f.material_index = b; made += 1
    bm.faces.ensure_lookup_table(); new = bm.faces[-made:]
    for f in new:
        f.normal_update()
        if f.normal.y < 0:
            f.normal_flip()
        f.smooth = True
        for l in f.loops:
            c = l.vert.co; z = low - abs(c.z - low) * .8; l[uv].uv = (mu @ [c.x, z, 1], mv @ [c.x, z, 1])
    bm.to_mesh(av.mesh.data); bm.free(); return made


def seat_neck(head, own, neck_z):
    """Lets another head's neck and chest take the place and the depth of the body's own skin."""
    tree, low = own; mix = 0.05
    h = head.kinds.index("head")
    ids = {v for p in head.mesh.data.polygons if p.material_index == h for v in p.vertices}
    vs = head.mesh.data.vertices
    was = min(vs[i].co.z for i in ids); top = neck_z + .01
    for i in ids:
        c = vs[i].co
        if c.z >= top:
            continue
        t = (top - c.z) / (top - was)
        q = Vector((c.x, c.y, top - t * (top - low)))
        hit = tree.find_nearest(q, .08)
        if hit[0] is not None:
            k = min(1, (top - c.z) / mix)
            vs[i].co = q.lerp(hit[0], k)
        else:
            vs[i].co = q


def take_cap_off(av):
    """Police_Male_01's cap is a loose piece with its own corner of the head picture; there's a full head underneath."""
    bm = bmesh.new(); bm.from_mesh(av.mesh.data); uv = bm.loops.layers.uv[0]; seen = set(); gone = []
    for f in bm.faces:
        if f.index in seen or av.kinds[f.material_index] != "head":
            continue
        stack, piece = [f], []; seen.add(f.index)
        while stack:
            g = stack.pop(); piece.append(g)
            for v in g.verts:
                for h in v.link_faces:
                    if h.index not in seen:
                        seen.add(h.index); stack.append(h)
        if len(piece) > 200 and max(l[uv].uv.y for g in piece for l in g.loops) < .5:
            gone += piece
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(av.mesh.data); bm.free()


def lin(a):
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - 0.055)


def skin_faces(av, kind="body"):
    """Faces of the bare lower arms and hands, by bone, as uv triangles."""
    me = av.mesh.data
    names = {g.index: g.name for g in av.mesh.vertex_groups}
    hand = np.zeros(len(me.vertices)); fore = np.zeros(len(me.vertices))
    for v in me.vertices:
        for g in v.groups:
            n = names[g.group]
            if "Hand" in n or "Finger" in n:
                hand[v.index] += g.weight
            elif "Forearm" in n:
                fore[v.index] += g.weight
    return hand, fore


def raster(tris, size):
    """Mask of uv triangles."""
    m = np.zeros((size, size), bool)
    for t in tris:
        p = np.array(t) * size
        x0, y0 = np.floor(p.min(0)).astype(int); x1, y1 = np.ceil(p.max(0)).astype(int)
        x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, size), min(y1, size)
        if x1 <= x0 or y1 <= y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5)
        a, b, c = p
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-9:
            continue
        l1 = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / d
        l2 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / d
        m[y0:y1, x0:x1] |= (l1 > -.05) & (l2 > -.05) & (1 - l1 - l2 > -.05)
    return m


def uv_tris(av, pick):
    me = av.mesh.data; uv = me.uv_layers[0].data; me.calc_loop_triangles()
    return [[tuple(uv[l].uv) for l in t.loops] for t in me.loop_triangles if pick(t)]


def hand_tone(av, img):
    """Mean linear colour of the back of the hands in this person's own picture."""
    hand, _ = skin_faces(av)
    b = av.kinds.index("body")
    m = raster(uv_tris(av, lambda t: t.material_index == b and min(hand[v] for v in t.vertices) > .6), img.shape[0])
    px = lin(img[m][:, :3])
    lum = px.mean(1)
    px = px[(lum > np.percentile(lum, 25)) & (lum < np.percentile(lum, 90))]
    return px.mean(0)


def neck_tone(av, img):
    """Mean linear colour of the front of the neck, from the head's own picture."""
    w = weight_of(av.mesh, lambda n: n == "Neck"); h = av.kinds.index("head"); vs = av.mesh.data.vertices
    y = av.bone("Neck").y
    m = raster(uv_tris(av, lambda t: t.material_index == h and min(w[v] for v in t.vertices) > .5 and max(vs[v].co.y for v in t.vertices) < y), img.shape[0])
    if m.sum() < 400:
        m = raster(uv_tris(av, lambda t: t.material_index == h and min(w[v] for v in t.vertices) > .25), img.shape[0])
    px = lin(img[m][:, :3]); lum = px.mean(1)
    return px[(lum > np.percentile(lum, 55)) & (lum < np.percentile(lum, 92))].mean(0)


def skin_mask(img, tone, tol):
    """1 where a pixel has the skin's hue (any brightness), soft at the edge."""
    p = lin(img[..., :3]) + 1e-4
    chroma = p / p.sum(2, keepdims=True)
    t = tone / tone.sum()
    d = np.sqrt(((chroma - t) ** 2).sum(2))
    return np.clip((tol - d) / (tol * .35), 0, 1) * np.clip((p.max(2) - .02) / .03, 0, 1)


def recolor(img, skin, how):
    """Other colours for the same clothes: {"from": [r,g,b], "to": [r,g,b], "reach": .2, "dark": 90}, 0 to 255."""
    lit = lin(img[..., :3])
    for h in how:
        a, b = (lin(np.array(h[k], np.float32) / 255) for k in ("from", "to"))
        ca = a / a.sum(); p = lit + 1e-4; c = p / p.sum(2, keepdims=True); r = h.get("reach", .2)
        near = np.clip((r - np.sqrt(((c - ca) ** 2).sum(2))) / (r * .4), 0, 1) * np.clip(1 - skin * 1.5, 0, 1)
        if h.get("dark"): # only what is darker than this (0 to 255): brown wool has the hue of skin
            near = np.where(blur(img[..., :3].mean(2), 2) < h["dark"] / 255, np.clip((r - np.sqrt(((c - ca) ** 2).sum(2))) / (r * .4), 0, 1), 0)
        if h.get("on") is not None:
            near = near * h["on"]
        m = blur(near, 1)[..., None]; k = (lit.mean(2) / a.mean())[..., None]
        lit = lit * (1 - m) + b * k * m
    img[..., :3] = srgb(lit)
    return img


def blur_wide(m, r=12):
    for ax in (0, 1):
        c = np.cumsum(np.pad(m, [(r + 1, r) if i == ax else (0, 0) for i in (0, 1)], mode="edge"), ax); m = (np.take(c, range(2 * r + 1, c.shape[ax]), ax) - np.take(c, range(0, c.shape[ax] - 2 * r - 1), ax)) / (2 * r + 1)
    return m


def blur(m, n):
    for _ in range(n):
        m = (m + np.roll(m, 1, 0) + np.roll(m, -1, 0) + np.roll(m, 1, 1) + np.roll(m, -1, 1)) / 5
    return m


def new_image(name, px, folder, alpha=False, data=False):
    h, w = px.shape[:2]
    im = bpy.data.images.new(name, w, h, alpha=alpha, is_data=data)
    out = np.ones((h, w, 4), np.float32); out[..., :px.shape[2]] = px
    im.pixels.foreach_set(out.ravel()); im.update()
    im.pack()
    return im


def material(name, color, normal, cutout):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    o = nt.nodes.new("ShaderNodeOutputMaterial"); b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs[0], o.inputs[0])
    b.inputs["Roughness"].default_value = 0.78; b.inputs["Metallic"].default_value = 0
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = color; nt.links.new(t.outputs[0], b.inputs["Base Color"])
    if normal:
        n = nt.nodes.new("ShaderNodeTexImage"); n.image = normal; k = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(n.outputs[0], k.inputs[1]); nt.links.new(k.outputs[0], b.inputs["Normal"])
    if cutout:
        g = nt.nodes.new("ShaderNodeMath"); g.operation = "GREATER_THAN"; g.inputs[1].default_value = 0.45
        nt.links.new(t.outputs[1], g.inputs[0]); nt.links.new(g.outputs[0], b.inputs["Alpha"])
        m.use_backface_culling = False
    else:
        m.use_backface_culling = True
    return m


def tris(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


def place_uv(me, rects):
    """Moves every face's uv into its material's rectangle (x, y, w, h) of the shared picture."""
    uv = me.uv_layers[0].data
    for p in me.polygons:
        r = rects.get(p.material_index)
        if r is None:
            continue
        for l in p.loop_indices:
            u = uv[l].uv
            uv[l].uv = (r[0] + min(max(u.x, 0), 1) * r[2], r[1] + min(max(u.y, 0), 1) * r[3])


def weight_of(ob, pick):
    names = {g.index: g.name.replace("Bip01 ", "") for g in ob.vertex_groups}
    w = np.zeros(len(ob.data.vertices))
    for v in ob.data.vertices:
        w[v.index] = sum(g.weight for g in v.groups if pick(names[g.group]))
    return w


def torso(n):
    return n in ("Pelvis", "Spine", "Spine1", "Spine2") or n.endswith("Clavicle")


def bvh_of(ob, faces=None):
    vs = [v.co.copy() for v in ob.data.vertices]
    ps = [tuple(p.vertices) for p in ob.data.polygons if faces is None or faces[p.index]]
    return BVHTree.FromPolygons(vs, ps)


def profile(ob, zs, pick):
    """Half width, front and back of a body's trunk at each height."""
    w = weight_of(ob, pick)
    co = np.array([v.co for v in ob.data.vertices]); on = w > .5
    r = []
    for z in zs:
        s = co[on & (abs(co[:, 2] - z) < .045)]
        r.append([np.nan] * 3 if len(s) < 4 else [np.percentile(abs(s[:, 0]), 97), s[:, 1].min(), s[:, 1].max()])
    r = np.array(r)
    for i in range(3):
        bad = np.isnan(r[:, i])
        if bad.any() and not bad.all():
            r[bad, i] = np.interp(zs[bad], zs[~bad], r[~bad, i])
    k = np.array([.25, .5, .25])
    for i in range(3):
        r[:, i] = np.convolve(np.pad(r[:, i], 1, mode="edge"), k, "valid")
    return r


def fit(part, body, wearer, gap, z_from, z_to):
    """Scales a worn part from its own wearer's trunk to this body's, then keeps it outside the cloth."""
    n = 24
    zs = np.linspace(z_from[0], z_from[1], n); zt = np.linspace(z_to[0], z_to[1], n)
    a = profile(wearer, zs, torso); b = profile(body, zt, torso)
    for v in part.data.vertices:
        z = v.co.z
        t = (z - z_from[0]) / (z_from[1] - z_from[0])
        A = [np.interp(z, zs, a[:, i]) for i in range(3)]
        nz = z_to[0] + t * (z_to[1] - z_to[0]); B = [np.interp(nz, zt, b[:, i]) for i in range(3)]
        x = v.co.x * (B[0] / A[0]) if abs(v.co.x) <= A[0] else math.copysign(B[0] + abs(v.co.x) - A[0], v.co.x)
        ma, mb = (A[1] + A[2]) / 2, (B[1] + B[2]) / 2; ha, hb = (A[2] - A[1]) / 2, (B[2] - B[1]) / 2
        dy = v.co.y - ma
        y = mb + (dy * hb / ha if abs(dy) <= ha else math.copysign(hb + abs(dy) - ha, dy))
        v.co = Vector((x, y, nz))
    push_out(part, body, gap)


def push_out(part, body, gap):
    faces = weight_of(body, torso)
    tree = bvh_of(body, [min(faces[v] for v in p.vertices) > .5 for p in body.data.polygons])
    for v in part.data.vertices:
        hit = tree.find_nearest(v.co, .12)
        if hit[0] is None:
            continue
        d = (v.co - hit[0]).dot(hit[1])
        if d < gap:
            v.co = v.co + hit[1] * (gap - d)


def hide_under(body, cover, reach=.09):
    """Drops cloth that lies fully under the cover, one ring short of its edge."""
    tree = bvh_of(cover); w = weight_of(body, torso)
    under = []
    for v in body.data.vertices:
        h = tree.ray_cast(v.co + v.normal * .001, v.normal, reach)
        under.append(w[v.index] > .6 and h[0] is not None)
    bm = bmesh.new(); bm.from_mesh(body.data); bm.verts.ensure_lookup_table()
    pos = {}
    for v in bm.verts:
        pos.setdefault(tuple(round(c, 4) for c in v.co), []).append(v.index)
    for g in pos.values(): # the picture's seams split points; treat them as one
        ok = all(under[i] for i in g)
        for i in g:
            under[i] = ok
    ring = [under[v.index] and all(under[e.other_vert(v).index] for e in v.link_edges) for v in bm.verts]
    gone = [f for f in bm.faces if all(ring[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(body.data); bm.free()
    return len(gone)


def tuck_under(body, cover, depth=.010):
    """Pulls cloth that would show through the cover to just behind it."""
    tree = bvh_of(cover); w = weight_of(body, torso)
    for v in body.data.vertices:
        if w[v.index] < .5:
            continue
        p, n, _, dist = tree.find_nearest(v.co, .06)
        if p is None:
            continue
        d = (v.co - p).dot(n)
        if d > -depth and abs(d) > .8 * dist - .002:
            v.co = p - n * depth


def push_in(body, cover, below, depth=.006, rounds=4):
    """What still shows through the cover after tucking, at the armholes above all: moved behind it, sleeves left alone."""
    arm = weight_of(body, lambda n: n.endswith("UpperArm") or n.endswith("Forearm")); shell = bvh_of(cover); n = 0
    spots = [(p.center.copy(), p.normal.copy()) for p in cover.data.polygons] + [(v.co.copy(), v.normal.copy()) for v in cover.data.vertices]
    spots = [q for q in spots if q[0].z < below] # the collar stays as it is
    for _ in range(rounds):
        tree = bvh_of(body); move = {}
        for c, d in spots:
            hit = tree.ray_cast(c + d * .0004, d, .035)
            if hit[0] is None or hit[1].dot(d) < .2:
                continue
            for i in body.data.polygons[hit[2]].vertices:
                if arm[i] < .85 and body.data.vertices[i].co.z < below:
                    move[i] = max(move.get(i, (0,))[0], hit[3] + depth), d
        if not move:
            break
        n += len(move)
        for i, (far, d) in move.items():
            body.data.vertices[i].co -= d * far
        body.data.update()
    return n


def take_weights(part, body, pick=None):
    """The part moves with the cloth beside it."""
    tree = KDTree(len(body.data.vertices)); ok = weight_of(body, pick) if pick else None
    for v in body.data.vertices:
        if ok is None or ok[v.index] > .5:
            tree.insert(v.co, v.index)
    tree.balance()
    names = {g.index: g.name for g in body.vertex_groups}
    part.vertex_groups.clear(); made = {}
    for v in part.data.vertices:
        d = {}
        for co, i, dist in tree.find_n(v.co, 4):
            for g in body.data.vertices[i].groups:
                n = names[g.group]
                if pick is None or pick(n.replace("Bip01 ", "")):
                    d[n] = d.get(n, 0) + g.weight / (dist + .004)
        s = sum(d.values()) or 1
        for n, w in d.items():
            if n not in made:
                made[n] = part.vertex_groups.new(name=n)
            made[n].add([v.index], w / s, "REPLACE")


def decal(trees, center, out_dir, up, size, rect, grid=4, lift=.0025):
    """A sewn-on patch or badge: a small grid laid over the cloth, with its own place in the picture."""
    d = Vector(out_dir).normalized(); u = (Vector(up) - d * Vector(up).dot(d)).normalized(); r = u.cross(d)
    vs, uvs, fs = [], [], []
    tops = [h[0] for h in (tr.ray_cast(Vector(center) + d * .25, -d, .5) for tr in trees) if h[0] is not None]
    top = max(tops, key=lambda p: p.dot(d)) if tops else Vector(center)
    for j in range(grid + 1):
        for i in range(grid + 1):
            s, t = i / grid - .5, j / grid - .5
            o = Vector(center) + r * (s * size[0]) + u * (t * size[1]) + d * .25
            best = None
            for tr in trees:
                h = tr.ray_cast(o, -d, .5)
                if h[0] is not None and (best is None or h[3] < best[3]):
                    best = h
            flat = Vector(center) + r * (s * size[0]) + u * (t * size[1])
            if best and abs((best[0] - top).dot(d)) < .035:
                p = best[0]
            else: # past the edge of the sleeve: round it, never across to the trunk
                h = min((tr.find_nearest(flat + d * (top - flat).dot(d)) for tr in trees), key=lambda x: x[3]); p = h[0]
            vs.append(p + d * lift); uvs.append((rect[0] + (s + .5) * rect[2], rect[1] + (t + .5) * rect[3]))
    n = grid + 1
    for j in range(grid):
        for i in range(grid):
            a = j * n + i; fs.append((a, a + 1, a + n + 1, a + n))
    me = bpy.data.meshes.new("decal"); me.from_pydata(vs, [], fs); l = me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        p.use_smooth = True
        for k in p.loop_indices:
            l.data[k].uv = uvs[me.loops[k].vertex_index]
    ob = bpy.data.objects.new("decal", me); bpy.context.scene.collection.objects.link(ob)
    if (me.polygons[0].normal).dot(d) < 0:
        me.flip_normals()
    return ob


class Atlas:
    """One picture for everything a person wears; the relief picture is half as large."""
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.col = np.zeros((h, w, 3), np.float32); self.nrm = np.zeros((h // 2, w // 2, 3), np.float32); self.nrm[:] = (.5, .5, 1)

    def put(self, x, y, w, h, color, normal):
        self.col[y:y + h, x:x + w] = color[..., :3]
        if normal is not None:
            self.nrm[y // 2:(y + h) // 2, x // 2:(x + w) // 2] = normal[..., :3]
        return (x / self.w, y / self.h, w / self.w, h / self.h)

    def file(self, x, y, w, h, folder, kind):
        f = texture(folder, kind, "normal")
        return self.put(x, y, w, h, pixels(texture(folder, kind, "color"), w, h, True), pixels(f, w // 2, h // 2, False) if f else None)


def fill(img, floor=.012):
    """Bleeds the painted parts outward over the black background, coarse to fine."""
    has = (img[..., :3].max(2) > floor).astype(np.float32)
    levels = [(img[..., :3] * has[..., None], has)]
    while levels[-1][0].shape[0] > 4:
        c, h = levels[-1]
        c = c[0::2, 0::2] + c[1::2, 0::2] + c[0::2, 1::2] + c[1::2, 1::2]; h = h[0::2, 0::2] + h[1::2, 0::2] + h[0::2, 1::2] + h[1::2, 1::2]
        k = 1 / np.maximum(h, 1); levels.append((c * k[..., None], np.minimum(h, 1)))
    c, h = levels.pop(); c = c / np.maximum(h, 1e-6)[..., None]
    while levels:
        f, h = levels.pop(); up = np.repeat(np.repeat(c, 2, 0), 2, 1)
        c = np.where((h > .999)[..., None], f, up)
    img[..., :3] = c
    return img


def join_all(first, rest):
    bpy.ops.object.select_all(action="DESELECT")
    for o in [first] + rest:
        o.select_set(True)
    bpy.context.view_layer.objects.active = first
    if rest:
        bpy.ops.object.join()
    return first


def shape(ob, arm, girth, height):
    """Heavier or slimmer, taller or shorter. Hands, feet and head keep their size."""
    if girth:
        soft = weight_of(ob, lambda n: n in ("Pelvis", "Spine", "Spine1", "Spine2"))
        limb = weight_of(ob, lambda n: n.split(" ")[-1] in ("UpperArm", "Thigh", "Calf", "Clavicle"))
        fore = weight_of(ob, lambda n: n.endswith("Forearm"))
        belly = arm.data.bones["Bip01 Spine"].head_local.z + .06
        move = {}; key = lambda c: (round(c.x * 700), round(c.y * 700), round(c.z * 700)) # pieces that touch stay together
        for v in ob.data.vertices:
            k = soft[v.index] * (1 + .9 * math.exp(-((v.co.z - belly) / .13) ** 2) * (1.25 if v.co.y < 0 else .5)) + limb[v.index] * .62 + fore[v.index] * .4
            nrm = Vector((v.normal.x, v.normal.y, v.normal.z * .15))
            move.setdefault(key(v.co), []).append(nrm * girth * k)
        for v in ob.data.vertices:
            near = move[key(v.co)]; v.co = v.co + sum(near, Vector((0, 0, 0))) / len(near)
    if height != 1:
        for o in (ob, arm):
            o.scale = (height,) * 3
        bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); arm.select_set(True); bpy.context.view_layer.objects.active = arm
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)


def build(root, name, rec, out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = Avatar(root, rec["body"])
    head = body if rec.get("head", rec["body"]) == rec["body"] else Avatar(root, rec["head"])
    cop = rec.get("uniform"); keeper = rec.get("keeper") # Just Steve of the boat shop
    img = pixels(texture(body.dir, "body", "color"), 1024, 1024, True)
    wear = rec.get("wear") # swimwear and beach clothes painted on the bare bodies
    if keeper:
        skin, want = shopkeeper.paint(img, body, head, root)
    elif head is not body:
        own = pixels(texture(head.dir, "body", "color"), 1024, 1024, True)
        has, want = hand_tone(body, img), hand_tone(head, own)
        neck = neck_tone(head, pixels(texture(head.dir, "head", "color"), 1024, 1024, True))
        print("SKIN", name, "hands", np.round(srgb(want) * 255), "neck", np.round(srgb(neck) * 255))
        want = (want + neck) / 2
        m = blur(skin_mask(img, has, rec.get("skin_tol", .11)), 2)[..., None]
        if wear:
            m = swimwear.bare(m[..., 0], body, wear)[..., None]
        lit = lin(img[..., :3])
        img[..., :3] = srgb(lit * (1 - m) + lit * (want / has) * m)
        skin = m[..., 0]
    else:
        skin = skin_mask(img, hand_tone(body, img), rec.get("skin_tol", .11))
        if wear:
            skin = swimwear.bare(skin, body, wear)
    tone = lin(np.array(rec["skin"], np.float32) / 255) if rec.get("skin") and not keeper else None # a skin tone of our own
    if tone is not None:
        lit = lin(img[..., :3]); m = skin[..., None]; img[..., :3] = srgb(lit * (1 - m) + lit * (tone / hand_tone(body, img)) * m)
    if cop:
        img = cop_uniform.dress(img, skin, body)
    elif wear:
        img = swimwear.dress(img, skin, body, wear, rec.get("cloth", ""))
    for u0, v0, u1, v1 in rec.get("cover", []): # a brand's name on the clothes: the cloth around it goes over it
        q = [int(k * img.shape[0]) for k in (u0, v0, u1, v1)]; part = img[q[1]:q[3], q[0]:q[2]]; white = part[..., :3].min(2)
        odd = blur((white > np.median(white) + .045).astype(np.float32), 2) > .04; dark = part[~odd & (np.abs(white - np.median(white)) < .03)]
        part[odd] = np.median(dark, 0) + (np.random.default_rng(2).random((int(odd.sum()), 1)) - .5) * .02
    for u0, v0, u1, v1, du, dv in rec.get("copy", []): # a badge or a print: plain cloth from beside it, with soft edges
        S = img.shape[0]; q = [int(k * S) for k in (u0, v0, u1, v1)]; w = np.zeros((S, S), np.float32); w[q[1]:q[3], q[0]:q[2]] = 1; w = blur(w, 6)[..., None]
        img[..., :3] = img[..., :3] * (1 - w) + np.roll(img[..., :3], (-int(dv * S), -int(du * S)), (0, 1)) * w
    if rec.get("mend_back"): # the hair's painted shadow on the shirt goes too
        vs = body.mesh.data.vertices; b = body.kinds.index("body"); n = body.bone("Neck")
        on = raster(uv_tris(body, lambda t: t.material_index == b and all(vs[v].co.y > n.y - .02 and vs[v].co.z > n.z - .42 and abs(vs[v].co.x) < .2 for v in t.vertices)), img.shape[0])
        lum = np.where(on, lin(img[..., :3]).mean(2), 0); a, c = lum.astype(np.float32), on.astype(np.float32)
        k = 64; tile = lambda m: np.repeat(np.repeat(m.reshape(k, 1024 // k, k, 1024 // k).mean((1, 3)), 1024 // k, 0), 1024 // k, 1)
        a, c = blur_wide(tile(a)), blur_wide(tile(c)); level = a / np.maximum(c, .02); goal = np.percentile(level[on], 80)
        img[..., :3] = np.where(on[..., None], srgb(lin(img[..., :3]) * np.clip(goal / np.maximum(level, .01), 1, 4)[..., None]), img[..., :3])
    if rec.get("recolor"):
        for h in rec["recolor"]:
            if h.get("above"): # only clothes above this height (metres)
                vs = body.mesh.data.vertices; h["on"] = blur(raster(uv_tris(body, lambda t: max(vs[v].co.z for v in t.vertices) < h["above"]), img.shape[0]).astype(np.float32), 3) < .05
        img = recolor(img, skin, rec["recolor"])
    for u0, v0, u1, v1, *rgb in rec.get("fill", []):
        img[int(v0 * img.shape[0]):int(v1 * img.shape[0]), int(u0 * img.shape[0]):int(u1 * img.shape[0]), :3] = np.array(rgb) / 255
    chest = None
    atlas = Atlas(2048, 1536) if cop or keeper or rec.get("open_neck") or rec.get("extra") else Atlas(2048, 1024)
    f = texture(body.dir, "body", "normal")
    body_rect = atlas.put(0, 0, 1024, 1024, img, swimwear.smooth(pixels(f, 512, 512, False)) if wear else pixels(f, 512, 512, False))
    head_rect = atlas.file(1024, 640, 1024, 896, head.dir, "head") if cop else atlas.file(1024, 0, 1024, 1024, head.dir, "head")
    if keeper:
        shopkeeper.head_picture(atlas, (1024, 0), head, root, want)
    elif tone is not None or rec.get("grey") or rec.get("old"):
        shopkeeper.head_picture(atlas, (1024, 0), head, root, tone, rec.get("grey", False), rec.get("old", 0))
    extra = {k: atlas.file(i * 512, 1024, 512, 512, body.dir, k) for i, k in enumerate(rec.get("extra", []))} # a helmet, a tool belt

    if head is body:
        body.keep((["body", "head"] if rec.get("no_strands") else ["body", "head", "opacity"]) + list(extra), mouth_inside)
    else:
        shift = body.bone("Neck") - head.bone("Neck")
        own_neck = neck_skin(body)
        if rec.get("open_neck"):
            chest = swimwear.neck_piece(sys.modules[__name__], root, body, head, atlas, want) if wear else open_neck(root, body, head, atlas, rec.get("neck_from"), rec.get("bare_nape"), rec.get("neck_reach", 1), tone)
        if rec.get("no_cap"):
            take_cap_off(head)
        if rec.get("mend_back"):
            print("MENDED", mend_back(body))
        head.keep(["head"] if rec.get("no_strands") else ["head", "opacity"], mouth_inside); body.keep(["body"])
        for v in head.mesh.data.vertices:
            v.co += shift
        if own_neck:
            seat_neck(head, own_neck, body.bone("Neck").z)
        if chest and wear:
            swimwear.cut(bmesh, head.mesh.data, body.bone("Neck").z - .012, False, head.kinds.index("head"))
        elif chest: # the new head ends where the wide neckline's own skin begins
            cut = body.bone("Neck").z - .035
            hk = head.kinds.index("head"); bm = bmesh.new(); bm.from_mesh(head.mesh.data)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index == hk and max(v.co.z for v in f.verts) < cut], context="FACES")
            bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
            bm.to_mesh(head.mesh.data); bm.free()
    worn = cop_uniform.wear(root, body, atlas) if cop else shopkeeper.wear(root, body, head, atlas, want, rec.get("girth", 0)) if keeper else []
    if chest:
        worn.append(chest)

    # Every face's uv goes to its place in the picture; hair cards keep their own.
    for av in {id(a): a for a in (body, head)}.values():
        place_uv(av.mesh.data, {i: {"body": body_rect, "head": head_rect, **extra}.get(k) for i, k in enumerate(av.kinds)})
        set_slots(av.mesh.data, [k == "opacity" for k in av.kinds])
    if cop and body.name == cop_uniform.VEST_FROM:
        cop_uniform.letter_box(body.mesh, cop_uniform.word_tile(atlas), body_rect)
    for o in worn:
        set_slots(o.data, [False] * max(1, len(o.data.materials)))
    ob = join_all(body.mesh, ([] if head is body else [head.mesh]) + worn); arm = body.arm
    for o in list(bpy.data.objects):
        if o not in (ob, arm):
            bpy.data.objects.remove(o)
    shape(ob, arm, 0 if keeper else rec.get("girth", 0), rec.get("height", 1))
    rig(ob, arm)

    solid = material("Person", new_image("color", fill(atlas.col), out), new_image("relief", atlas.nrm, out, data=True), False)
    cards = material("Hair", new_image("hair", hair_picture(head, rec.get("grey")), out, alpha=True), None, True) if any(p.material_index == 1 for p in ob.data.polygons) else None
    ob.name = ob.data.name = "Body"
    hair = split_hair(ob, cards) if cards else None
    ob.data.materials.clear(); ob.data.materials.append(solid)
    for p in ob.data.polygons:
        p.material_index = 0
    far = ob.copy(); far.data = ob.data.copy(); far.name = far.data.name = "Far"; bpy.context.scene.collection.objects.link(far)
    mod = far.modifiers.new("d", "DECIMATE"); mod.ratio = FAR_TRIS / tris(far.data); mod.use_collapse_triangulate = True
    bpy.ops.object.select_all(action="DESELECT"); far.select_set(True); bpy.context.view_layer.objects.active = far
    bpy.ops.object.modifier_move_to_index(modifier="d", index=0); bpy.ops.object.modifier_apply(modifier="d")
    path = os.path.join(out, name + ".glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_animations=False, export_image_format="AUTO", export_skins=True, export_yup=True, export_morph=False, export_influence_nb=4)
    info = {"name": name, "body": tris(ob.data), "hair": tris(hair.data) if hair else 0, "far": tris(far.data), "bones": len(arm.data.bones), "height": round(max((ob.matrix_world @ v.co).z for v in ob.data.vertices), 3), "mb": round(os.path.getsize(path) / 1e6, 2)}
    print("PERSON", json.dumps(info))
    return info


def set_slots(me, cut):
    flags = [cut[p.material_index] for p in me.polygons]
    me.materials.clear()
    for n in ("solid", "cards"):
        me.materials.append(bpy.data.materials.get(n) or bpy.data.materials.new(n))
    for p, f in zip(me.polygons, flags):
        p.material_index = 1 if f else 0
    me.uv_layers[0].name = "UVMap"
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])


def rig(ob, arm):
    """Weights go to the 42 bones the game uses, four a point."""
    names = [g.name for g in ob.vertex_groups]
    sums = []
    for v in ob.data.vertices:
        d = {}
        for g in v.groups:
            if g.weight > 0:
                b = game_bone(names[g.group]); d[b] = d.get(b, 0) + g.weight
        top = sorted(d.items(), key=lambda t: -t[1])[:4]; s = sum(w for _, w in top) or 1
        sums.append([(b, w / s) for b, w in top])
    ob.vertex_groups.clear(); made = {}
    for i, l in enumerate(sums):
        for b, w in l:
            if b not in made:
                made[b] = ob.vertex_groups.new(name=b)
            made[b].add([i], w, "REPLACE")
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = arm; arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for b in list(arm.data.edit_bones):
        if not kept(b.name):
            arm.data.edit_bones.remove(b)
    for b in arm.data.edit_bones:
        b.name = game_bone(b.name)
    # The source hangs the legs on the lowest spine bone and the arms on the neck. Bending the back or
    # turning the head must not swing them.
    e = arm.data.edit_bones
    for s in "lr":
        e["thigh_" + s].use_connect = False; e["thigh_" + s].parent = e["pelvis"]
        e["clavicle_" + s].use_connect = False; e["clavicle_" + s].parent = e["spine_03"]
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.name = arm.data.name = "Rig"


def hair_picture(head, gone_grey=False):
    o = pixels(texture(head.dir, "opacity", "color"), 512, 512, True)
    if gone_grey:
        shopkeeper.grey(o, (o[..., 3] > .2).astype(np.float32))
    # Spread the hair's colour under the see-through part, so no dark rim shows at a distance.
    o[..., 3] = np.clip(o[..., 3] * 1.7, 0, 1)
    a = o[..., 3:4]; c = o[..., :3] * a; k = a.copy()
    for _ in range(24):
        c = c + np.roll(c, 1, 0) + np.roll(c, -1, 0) + np.roll(c, 1, 1) + np.roll(c, -1, 1)
        k = k + np.roll(k, 1, 0) + np.roll(k, -1, 0) + np.roll(k, 1, 1) + np.roll(k, -1, 1)
    o[..., :3] = o[..., :3] * a + c / np.maximum(k, 1e-6) * (1 - a)
    return o


def split_hair(ob, cards):
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="DESELECT"); bpy.ops.object.mode_set(mode="OBJECT")
    for p in ob.data.polygons:
        p.select = p.material_index == 1
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.separate(type="SELECTED"); bpy.ops.object.mode_set(mode="OBJECT")
    hair = next(x for x in bpy.data.objects if x.type == "MESH" and x is not ob)
    hair.name = hair.data.name = "Hair"
    hair.data.materials.clear(); hair.data.materials.append(cards)
    for p in hair.data.polygons:
        p.material_index = 0
        p.use_smooth = True
    # Light the cards like one round head of hair, not like loose strips of paper: every strip faces
    # out, once (the source has them twice, back to back), and its light follows the head's shape.
    co = [v.co.copy() for v in hair.data.vertices]
    mid = sum(co, Vector()) / len(co); mid.z -= .05
    bm = bmesh.new(); bm.from_mesh(hair.data); seen = set(); twice = []
    for f in bm.faces:
        key = tuple(sorted(tuple(round(c, 4) for c in v.co) for v in f.verts))
        if key in seen:
            twice.append(f)
        seen.add(key)
    n = len(bm.faces)
    bmesh.ops.delete(bm, geom=twice, context="FACES")
    turn = [f for f in bm.faces if f.normal.dot(f.calc_center_median() - mid) < 0]
    bmesh.ops.reverse_faces(bm, faces=turn)
    print("HAIR", n, "double", len(twice), "turned", len(turn))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(hair.data); bm.free()
    co = [v.co.copy() for v in hair.data.vertices]
    hair.data.normals_split_custom_set_from_vertices([(c - mid).normalized() for c in co])
    return hair


def main():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    root, recipes, out = a[:3]
    with open(recipes) as f:
        rec = json.load(f)
    os.makedirs(out, exist_ok=True)
    for n in (a[3:] or list(rec)):
        build(root, n, rec[n], out)


if __name__ == "__main__":
    main()
