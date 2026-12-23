"""The one police uniform: navy shirt and trousers, vest, duty belt, badge and shoulder patch.

The men's shirt and vest come as one body from Police_Male_06. The women's shirt comes from
Pilot_Female_02 and wears the same vest, cut from that body and fitted. Belt gear comes from
Police_Male_04, the holster from Police_Male_01 (all Microsoft Rocketbox, MIT).
"""
import os
import numpy as np
import bpy, bmesh
from mathutils import Vector

SHIRT = (32, 39, 60)
TROUSERS = (25, 30, 46)
PANEL = .34  # height of the word's panel against its width
LETTERS = ((.44, .37, .56, .425), (.44, .635, .56, .69))  # POLICE on the vest, front and back (u0, v0, u1, v1)
VEST_FROM = "Police_Male_06"
WORD = os.path.join(os.path.dirname(os.path.abspath(__file__)), "police_word.png")  # the panel on the vest, front and back
EMBLEM = os.path.join(os.path.dirname(os.path.abspath(__file__)), "police_emblem.png")  # left half patch, right half badge


def _b():
    import build_people
    return build_people


def tone(rgb):
    return _b().lin(np.array(rgb, np.float32) / 255)


def no_letters(full, u0=0, v0=0, u1=1, v1=1):
    """Paints the source's own lettering out of the vest's picture; letter_box() puts ours there."""
    h, w = full.shape[:2]
    for a, b, c, d in LETTERS:
        x0, x1 = (int((k - u0) / (u1 - u0) * w) for k in (a, c)); y0, y1 = (int((k - v0) / (v1 - v0) * h) for k in (b, d))
        part = full[y0:y1, x0:x1]; dark = part[..., :3].max(2) < .16
        part[~dark] = np.median(part[dark], 0)


def letter_box(ob, atlas_rect, to_atlas):
    """Cuts the word's panel into the vest and paints it straight from the front (and the back). Because its place in
    the picture follows from its place in space, the engine can simplify the mesh far away without tearing a letter.
    to_atlas: how this mesh's own picture coordinates become the big picture's, as (x, y, w, h)."""
    me = ob.data; bm = bmesh.new(); bm.from_mesh(me); uv = bm.loops.layers.uv[0]; X, Y, W, H = to_atlas
    for side, (a, b, c, d) in enumerate(LETTERS):
        a, c = X + a * W, X + c * W; b, d = Y + b * H, Y + d * H
        near = [(l[uv].uv.copy(), l.vert.co.copy()) for f in bm.faces for l in f.loops if a - .02 < l[uv].uv.x < c + .02 and b - .03 < l[uv].uv.y < d + .03]
        q = np.array([[u.x, u.y, 1, v.x, v.z] for u, v in near]); fx = np.polyfit(q[:, 0], q[:, 3], 1); fz = np.polyfit(q[:, 1], q[:, 4], 1)
        wide = abs(fx[0]) * (c - a) * 1.06; mid = Vector((0, 0, fz[0] * (b + d) / 2 + fz[1])); tall = wide * PANEL
        facing = lambda f: f.normal.y * (1 if side else -1) > .45 and abs(f.calc_center_median().x) < wide and abs(f.calc_center_median().z - mid.z) < tall * 2
        for co, no in (((-wide / 2, 0, 0), (1, 0, 0)), ((wide / 2, 0, 0), (1, 0, 0)), ((0, 0, mid.z - tall / 2), (0, 0, 1)), ((0, 0, mid.z + tall / 2), (0, 0, 1))):
            fs = [f for f in bm.faces if facing(f)]
            bmesh.ops.bisect_plane(bm, geom=list({v for f in fs for v in f.verts} | {e for f in fs for e in f.edges} | set(fs)), plane_co=Vector(co), plane_no=Vector(no))
        x, y, w, h = atlas_rect; n = 0
        for f in bm.faces:
            m = f.calc_center_median()
            if facing(f) and abs(m.x) < wide / 2 and abs(m.z - mid.z) < tall / 2:
                n += 1
                for l in f.loops:
                    u = l.vert.co.x / wide * (-1 if side else 1) + .5; v = (l.vert.co.z - mid.z) / tall + .5
                    l[uv].uv = (x + min(1, max(0, u)) * w, y + min(1, max(0, v)) * h)
        print("WORD", side, n, "faces", round(wide, 3), "m wide at", round(mid.z, 3))
    bm.to_mesh(me); bm.free()


def dress(img, skin, body):
    """Repaints a white shirt and any trousers in the uniform's colours, folds kept."""
    B = _b()
    me = body.mesh.data; S = img.shape[0]; b = body.kinds.index("body")
    legs = B.weight_of(body.mesh, lambda n: n.split(" ")[-1] in ("Thigh", "Calf"))
    hips = B.weight_of(body.mesh, lambda n: n == "Pelvis")
    feet = B.weight_of(body.mesh, lambda n: n.split(" ")[-1] in ("Foot", "Toe0"))
    def area(pick):
        return B.raster(B.uv_tris(body, lambda t: t.material_index == b and pick(t)), S)
    low = area(lambda t: min(legs[v] + hips[v] for v in t.vertices) > .5 and max(feet[v] for v in t.vertices) < .5)
    shoes = area(lambda t: max(feet[v] for v in t.vertices) >= .5)
    lit = B.lin(img[..., :3]); lum = lit @ np.array([.2126, .7152, .0722], np.float32)
    top, bot = img[..., :3].max(2), img[..., :3].min(2)
    white = (lum > .16) & ((top - bot) < .22)
    bare = B.weight_of(body.mesh, lambda n: n.endswith("Forearm") or n.endswith("Hand") or "Finger" in n)
    cloth = white & (skin < .35) & ~area(lambda t: min(bare[v] for v in t.vertices) > .5)
    if body.name == VEST_FROM:
        no_letters(img); lit = B.lin(img[..., :3])
        for u0, v0, u1, v1 in LETTERS:
            cloth[int(v0 * S):int(v1 * S), int(u0 * S):int(u1 * S)] = False
    hip = np.zeros_like(lum, bool)
    if body.name == VEST_FROM: # the source wears a gold badge on the right hip: plain cloth there
        co = me.vertices; p = body.bone("Pelvis").z
        spot = B.blur(area(lambda t: all(-.19 < co[v].co.x < -.045 and co[v].co.y < .02 and p - .13 < co[v].co.z < p + .05 for v in t.vertices)).astype(np.float32), 6)
        hip = (spot > .02) & low & ~shoes; cloth &= ~hip
        soft = np.median(lum[low & ~shoes & ~cloth]) * (.93 + .14 * np.random.default_rng(1).random(lum.shape))
        lum = lum * (1 - spot) + soft * spot
    legs_only = low & ~shoes & ~cloth
    def paint(mask, color, bend, soft):
        m = B.blur(mask.astype(np.float32), soft)[..., None]
        mid = np.median(lum[mask])
        k = np.clip(lum / mid, .12, 2.2)[..., None] ** bend
        return lit * (1 - m) + tone(color) * k * m
    # The trousers' upper edge holds the belt, a buckle and a badge of the source body: all go plain black.
    belt = area(lambda t: min(hips[v] for v in t.vertices) > .5 and min(me.vertices[v].co.z for v in t.vertices) > body.bone("Pelvis").z + .025) & legs_only
    lit = paint(legs_only, TROUSERS, .8, 1)
    lit = np.where(belt[..., None], np.minimum(lit, .012), lit)
    edge = ~hip & (img[..., 0] > img[..., 2] * 1.6) & (lum > .12) & (skin < .35)  # gold braid
    cloth |= edge & area(lambda t: min(legs[v] for v in t.vertices) < .2)
    lum = np.where(edge, np.median(lum[cloth]) * .9, lum)
    lit = paint(cloth, SHIRT, 1.25, 1)
    img[..., :3] = B.srgb(lit)
    return img


def vest_part(root, atlas, x, y):
    """The vest alone, cut out of Police_Male_06 by its dark cloth in the middle of the picture."""
    B = _b()
    a = B.Avatar(root, VEST_FROM); path = B.texture(a.dir, "body", "color")
    small = B.pixels(path, 512, 512, True); lum = small[..., :3].mean(2)
    a.keep(["body"], lambda k, c, u: c.z < .95 or not (.285 < u.x < .715 and .20 < u.y < .905 and (lum[int(u.y * 511), int(u.x * 511)] < .30 or any(q[0] < u.x < q[2] and q[1] < u.y < q[3] for q in LETTERS))))
    # Its part of the picture: u .28 to .72, v .22 to .90
    U0, U1, V0, V1 = .28, .72, .22, .90; w, h = 640, 640
    full = B.pixels(path, 2048, 2048, True); no_letters(full); crop = full[int(V0 * 2048):int(V1 * 2048), int(U0 * 2048):int(U1 * 2048)]
    n = B.pixels(B.texture(a.dir, "body", "normal"), 1024, 1024, False)[int(V0 * 1024):int(V1 * 1024), int(U0 * 1024):int(U1 * 1024)]
    def shrink(p, w, h):
        ys = (np.linspace(0, p.shape[0], h + 1)).astype(int); xs = (np.linspace(0, p.shape[1], w + 1)).astype(int)
        q = np.add.reduceat(p, ys[:-1], 0) / np.maximum(np.diff(ys), 1)[:, None, None]
        return np.add.reduceat(q, xs[:-1], 1) / np.maximum(np.diff(xs), 1)[None, :, None]
    r = atlas.put(x, y, w, h, shrink(crop, w, h), shrink(n, w // 2, h // 2))
    uv = a.mesh.data.uv_layers[0].data
    for l in uv:
        l.uv = (r[0] + (l.uv.x - U0) / (U1 - U0) * r[2], r[1] + (l.uv.y - V0) / (V1 - V0) * r[3])
    a.to_atlas = (r[0] - U0 / (U1 - U0) * r[2], r[1] - V0 / (V1 - V0) * r[3], r[2] / (U1 - U0), r[3] / (V1 - V0))
    return a


def wear(root, body, atlas):
    B = _b(); parts = []
    woman = "Female" in body.name
    cover = None
    if woman:
        wearer = B.Avatar(root, VEST_FROM); wearer.keep(["body"])
        v = vest_part(root, atlas, 1024, 0)
        zs = [c.co.z for c in v.mesh.data.vertices]
        belt = body.bone("Spine").z
        chest = body.bone("Neck").z
        B.fit(v.mesh, body.mesh, wearer.mesh, .012, (min(zs), max(zs)), (belt + .045, chest + .012))
        B.take_weights(v.mesh, body.mesh, B.torso)
        B.tuck_under(body.mesh, v.mesh); print("PUSHED", B.push_in(body.mesh, v.mesh, chest - .075))
        print("HIDDEN", B.hide_under(body.mesh, v.mesh))
        letter_box(v.mesh, word_tile(atlas), v.to_atlas)
        parts.append(v.mesh); cover = v.mesh
    # Belt gear
    g = B.Avatar(root, "Police_Male_04"); kind = "equipment"
    def drop(k, c, u):
        lanyard = u.x > .70 and u.y < .275 and c.z > 1.2
        keys = c.x > .17 and c.y < -.028 and c.z < .95
        if c.z < 1.03 and c.x < -.03: # that side is the holster's: of this gear only the belt itself stays there
            near = skin.find_nearest(c); return near[0] is None or near[3] > .028 or c.z < .955
        return lanyard or keys or c.z < .84
    gw = B.Avatar(root, "Police_Male_04"); gw.keep(["body"]); skin = B.bvh_of(gw.mesh)
    g.keep([kind, "equpiment"], drop)
    r = atlas.file(0, 1024, 512, 512, g.dir, kind)
    B.place_uv(g.mesh.data, {i: r for i in range(8)})
    h = B.Avatar(root, "Police_Male_01"); hw = B.Avatar(root, "Police_Male_01"); hw.keep(["body"])
    h.keep(["equipment", "pistol"], lambda k, c, u: c.x > -.1)
    re = atlas.file(512, 1024, 512, 256, h.dir, "equipment"); rp = atlas.file(512, 1280, 512, 256, h.dir, "pistol")
    B.place_uv(h.mesh.data, {i: {"equipment": re, "pistol": rp}.get(k) for i, k in enumerate(h.kinds)})
    base = (.80, 1.56); rise = body.bone("Spine").z - gw.bone("Spine").z
    top = body.bone("Neck").z - gw.bone("Neck").z
    for a, w in ((g, gw), (h, hw)):
        was = [v.co.copy() for v in a.mesh.data.vertices]
        B.fit(a.mesh, body.mesh, w.mesh, .006, base, (base[0] + rise, base[1] + top))
        if a is h: # holster and pistol are stiff: they move to this hip as one piece
            step = np.median(np.array([v.co - c for v, c in zip(a.mesh.data.vertices, was)]), 0); print("HOLSTER", np.round(step, 3))
            for v, c in zip(a.mesh.data.vertices, was):
                v.co = c + Vector(step)
        B.take_weights(a.mesh, body.mesh, lambda n: n == "Pelvis" or n.startswith("Spine") or n.endswith("Clavicle"))
        parts.append(a.mesh)
    limit(g.mesh, 1500); limit(h.mesh, 600)
    parts += marks(body, cover, atlas)
    return parts


def word_tile(atlas):
    return atlas.put(1664, 480, 384, 128, _b().pixels(WORD, 384, 128, True), None)


def limit(ob, n):
    B = _b(); t = B.tris(ob.data)
    if t <= n:
        return
    m = ob.modifiers.new("d", "DECIMATE"); m.ratio = n / t
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_move_to_index(modifier="d", index=0); bpy.ops.object.modifier_apply(modifier="d")


def marks(body, cover, atlas):
    """Badge on the vest's left breast, patch on both sleeves. police_emblem.png: patch left, badge right."""
    B = _b()
    if not os.path.exists(EMBLEM):
        return []
    im = B.pixels(EMBLEM, 768, 320, True)
    plain = B.srgb(tone(SHIRT)), np.array([.075, .075, .08])
    out = []
    for i in range(2):
        p = im[:, i * 384:(i + 1) * 384]; a = p[..., 3:4]
        q = p[..., :3] * a + plain[i] * (1 - a)
        out.append(atlas.put(1664, 0, 384, 320, q, None) if i == 0 else atlas.put(1664, 320, 192, 160, q.reshape(160, 2, 192, 2, 3).mean((1, 3)), None))
    cloth = [B.bvh_of(body.mesh)] + ([B.bvh_of(cover)] if cover else [])
    made = []
    for side in ("L", "R"):
        s = body.bone(side + " UpperArm"); e = body.bone(side + " Forearm"); along = (e - s).normalized()
        out_dir = Vector((0, -1, 0)).cross(along) * (1 if side == "L" else -1)
        if out_dir.z < 0:
            out_dir = -out_dir
        k, z = (.36, .80) if cover else (.43, 1) # the women's sleeves are shorter
        d = B.decal(cloth[:1], s + (e - s) * k, out_dir, -along, (.098 * z, .082 * z), out[0], grid=8, lift=.0035)
        B.take_weights(d, body.mesh, lambda n: n.endswith("UpperArm"))
        made.append(d)
    n = body.bone("Neck")
    d = B.decal(cloth, Vector((.112, n.y - .1, n.z - .118)), Vector((.25, -1, .1)), Vector((0, 0, 1)), (.060, .050), out[1], lift=.004)
    B.take_weights(d, body.mesh, B.torso)
    made.append(d)
    return made
