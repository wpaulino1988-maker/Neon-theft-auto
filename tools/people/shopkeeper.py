"""Just Steve, who keeps the boat shop: a shirt, an open fishing vest with a name tag, shorts, deck shoes, a faded cap
and a grey braid. The shirt and arms are Female_Adult_01's, the legs Female_Adult_12's, the head Female_Adult_02's,
the cap Security_Female_01's (all Microsoft Rocketbox, MIT, one skeleton). The vest's cloth, the name tag, the cap's
patch and the braid's hair are our own pictures, drawn by draw_steve.py."""
import os, math
import numpy as np
import bpy, bmesh
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SKIN = (134, 88, 60)
LEGS = "Female_Adult_12"
CAP = "Security_Female_01"
LINES = "Male_Adult_03"  # an older face with the same picture layout: only its wrinkles are used
VEST_AT, TAG_AT, PATCH_AT, BRAID_AT, CAP_AT = (0, 1024, 1024, 512), (1024, 1408, 384, 128), (1408, 1376, 256, 64), (1664, 1408, 128, 128), (1024, 1024, 512, 352)
NECK_W = .104
SHOE_AT = ((1536, 1024, 256, 352), (1792, 1024, 256, 352))


def _b():
    import build_people
    return build_people


def own(name, w, h):
    return _b().pixels(os.path.join(HERE, name + ".png"), w, h, True)


def toned(img, has, want, tol):
    B = _b(); m = B.blur(B.skin_mask(img, has, tol), 2)[..., None]; lit = B.lin(img[..., :3])
    img[..., :3] = B.srgb(lit * (1 - m) + lit * (want / has) * m)
    return m[..., 0]


def cloth(img, mask, rgb, bend, keep=.0):
    """This cloth in another colour, its folds and seams kept."""
    B = _b(); lum = B.lin(img[..., :3]) @ np.array([.2126, .7152, .0722], np.float32); mid = np.median(lum[mask > .5])
    k = np.clip(lum / mid, .25, 1.9)[..., None] ** bend; m = mask[..., None]
    img[..., :3] = img[..., :3] * (1 - m) + B.srgb(B.lin(np.array(rgb, np.float32) / 255) * k) * m


def older(img, root, much=1.0):
    """The head's picture: sun-dark, with an older face's lines, and the hair gone grey."""
    B = _b(); S = img.shape[0]; lum = lambda p: p[..., :3] @ np.array([.3, .59, .11], np.float32)
    old = lum(B.pixels(B.texture(B.Avatar(root, LINES).dir, "head", "color"), S, S, True))
    fine = old - B.blur_wide(B.blur_wide(old, S // 90), S // 90)
    y, x = np.mgrid[0:S, 0:S] / S
    face = np.clip((.215 - np.hypot((x - .5), (y - .66) * .8)) / .05, 0, 1) * (1 - np.exp(-((x - .5) / .115) ** 4 - ((y - .585) / .062) ** 4)) # forehead, eyes, cheeks; not his shaven mouth and chin
    img[..., :3] = np.clip(img[..., :3] * (1 + np.clip(fine * 1.9 * much, -.30, .12) * face)[..., None], 0, 1)
    return img


def grey(img, hair):
    B = _b(); l = B.lin(img[..., :3]).mean(2); mid = np.median(l[hair > .5]) + 1e-4
    k = np.clip((l / mid), .15, 2.6) ** .55; c = B.lin(np.array((150, 148, 143), np.float32) / 255) * k[..., None]
    img[..., :3] = img[..., :3] * (1 - hair[..., None]) + B.srgb(c) * hair[..., None]


def paint(img, body, head, root):
    """The shirt in faded coral, the arms sun-dark. Returns the skin's mask and the tone."""
    B = _b(); want = B.lin(np.array(SKIN, np.float32) / 255); has = B.hand_tone(body, img)
    shirt = B.blur((img[..., :3].max(2) > .05).astype(np.float32), 1); skin = toned(img, has, want, .10)
    col = np.zeros(img.shape[:2], np.float32); S = img.shape[0]; col[:, int(.32 * S):int(.68 * S)] = 1; col[int(.455 * S):int(.75 * S)] = 1
    y, x = np.mgrid[0:S, 0:S] / S; pink = (img[..., 0] - img[..., 1] > .10) & (np.abs(img[..., 1] - img[..., 2]) < .16) & (img[..., 2] > img[..., 1] * .92)
    sleeve = (np.abs(x - .5) < .272) & (np.abs(x - .5) > .16) & (y > .47) & (y < .74)
    a, b, h = int(.600 * S), int(.634 * S), int(.045 * S) # the sleeves' torn-looking button tab
    for u0, u1 in ((.215, .268), (.732, .785)):
        img[a:b, int(u0 * S):int(u1 * S)] = img[a + h:b + h, int(u0 * S):int(u1 * S)]
    m = B.blur(((pink & (col > 0)) | sleeve).astype(np.float32), 2)
    cloth(img, np.clip(m * 1.3, 0, 1), (178, 112, 92), 1.0)
    return skin, want


def tidy(me, gone):
    bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in gone], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS"); bm.to_mesh(me); bm.free()


def head_picture(atlas, rect, head, root, want=None, gone_grey=True, old=1.0):
    """The head's place in the shared picture: another skin tone, grey hair, an older face; each only when asked for."""
    B = _b(); S = 1024; img = np.ones((S, S, 4), np.float32); img[..., :3] = atlas.col[rect[1]:rect[1] + S, rect[0]:rect[0] + S]
    has = B.neck_tone(head, img); lit = B.lin(img[..., :3]); l = lit.mean(2)
    y, x = np.mgrid[0:S, 0:S] / S; scalp = (y > .42) | ((x > .22) & (y < .40))
    dark = np.clip((.105 - B.blur(l, 3)) / .05, 0, 1); extra = (x < .34) & (y < .38 - x * .42) # eyes and mouth stay
    inner = np.hypot((x - .5), (y - .66) * np.where(y > .66, 1.0, .75)) < .205
    ears = np.hypot((np.abs(x - .5) - .262) / .046, (y - .652) / .080) < 1
    hair = B.blur(np.where(scalp & ~inner & ~ears & ~extra, dark, 0).astype(np.float32), 2)
    if gone_grey == "full": # a full head of hair, light strands too
        side = np.abs(x - .5) > .285; hair = B.blur(np.maximum(hair, ((y > .53) & side & ~ears & ~inner) | ((y > .88) & ~inner)).astype(np.float32), 2)
    if old:
        img = older(img, root, old)
    if want is not None:
        m = np.clip(B.skin_mask(img, has, .14) + (inner | ears) * 1.0, 0, 1) * (1 - hair); lips = np.exp(-((x - .5) / .062) ** 4 - ((y - .594) / .020) ** 4)
        m = np.where(extra, 0, m * (1 - .45 * lips)); m = B.blur(m.astype(np.float32), 3)[..., None]; lit = B.lin(img[..., :3]); img[..., :3] = B.srgb(lit * (1 - m) + lit * (want / has) * m)
    if gone_grey:
        grey(img, hair)
    atlas.col[rect[1]:rect[1] + S, rect[0]:rect[0] + S] = img[..., :3]


def legs(root, body, atlas, want):
    """Shorts, bare legs and shoes from LEGS take the place of this body's jeans and boots."""
    B = _b(); L = B.Avatar(root, LEGS); f = B.texture(L.dir, "body", "color"); img = B.pixels(f, 2048, 2048, True); n = B.pixels(B.texture(L.dir, "body", "normal"), 1024, 1024, False)
    S = 2048; y, x = np.mgrid[0:S, 0:S] / S; has = B.hand_tone(L, img); leg = ((x < .33) | (x > .67)) & (y < .222) & (img[..., 0] > img[..., 2] * 1.12) & (img[..., :3].max(2) > .25)
    skin = np.maximum(B.blur(B.skin_mask(img, has, .13), 2), B.blur(leg.astype(np.float32), 3)); lit = B.lin(img[..., :3])
    shin = np.median(lit[leg], 0); ref = np.where(leg[..., None], shin, has); img[..., :3] = B.srgb(lit * (1 - skin[..., None]) + lit * (want / ref) * skin[..., None])
    side = (x < .33) | (x > .67); short = side & (y < .505) & (y > .23) & (img[..., :3].max(2) > .03) & (skin < .4)
    cloth(img, B.blur((short & (y > .275)).astype(np.float32), 2), (116, 134, 150), .8) # washed denim
    cloth(img, B.blur((short & (y <= .275)).astype(np.float32), 2), (150, 164, 174), .25) # the plaid cuff, turned plain
    up = side & (y > .70); lum = img[..., :3].mean(2); green = (img[..., 1] > img[..., 0] * 1.3) & (img[..., 1] > img[..., 2] * 1.3)
    purple = (img[..., 2] > img[..., 1] * 1.22) & (img[..., 0] > img[..., 1] * 1.15) & (y < .86); white = B.blur(((lum > .55) & ~purple).astype(np.float32), 2) * (1 - green); leather = np.clip(1 - white - skin, 0, 1) * up
    cloth(img, B.blur(leather.astype(np.float32), 2), (104, 70, 44), .30); cloth(img, white * up, (205, 198, 182), .9)
    n = B.pixels(B.texture(L.dir, "body", "normal"), 2048, 2048, False)
    def shrink(p, w, h):
        ys = np.linspace(0, p.shape[0], h + 1).astype(int); xs = np.linspace(0, p.shape[1], w + 1).astype(int)
        q = np.add.reduceat(p, ys[:-1], 0) / np.maximum(np.diff(ys), 1)[:, None, None]; return np.add.reduceat(q, xs[:-1], 1) / np.maximum(np.diff(xs), 1)[None, :, None]
    src = (((0, 0, .33, .51), (0, 0, 332, 464)), ((.67, 0, 1, .51), (692, 0, 332, 464)), ((.12, .70, .34, 1), SHOE_AT[0]), ((.66, .70, .88, 1), SHOE_AT[1])); put = []
    for (a, b, c, d), (X, Y, W, H) in src:
        q = [int(k * 2048) for k in (a, b, c, d)]
        put.append(((a, b, c, d), atlas.put(X, Y, W, H, shrink(img[q[1]:q[3], q[0]:q[2]], W, H), shrink(n[q[1]:q[3], q[0]:q[2]], W // 2, H // 2))))
    me = L.mesh.data; uv = me.uv_layers[0].data; gone = []; b = L.kinds.index("body"); vs = me.vertices
    for p in me.polygons:
        c = sum((uv[l].uv for l in p.loop_indices), Vector((0, 0))) / len(p.loop_indices); z = max(vs[v].co.z for v in p.vertices); where = None
        if p.material_index == b and z < 1.06:
            low = min(vs[v].co.z for v in p.vertices); cx = min(abs(vs[v].co.x) for v in p.vertices)
            if cx < .19 and c.y < .51 and (c.x < .33 or c.x > .67):
                where = put[0 if c.x < .33 else 1]
            elif low < .3 and c.y > .70:
                where = put[2 if c.x < .5 else 3]
        if where is None:
            gone.append(p.index); continue
        (a, bb, cc, d), r = where
        for l in p.loop_indices:
            u = uv[l].uv; uv[l].uv = (r[0] + min(1, max(0, (u.x - a) / (cc - a))) * r[2], r[1] + min(1, max(0, (u.y - bb) / (d - bb))) * r[3])
    tidy(me, gone); return L.mesh


def drop_jeans(body):
    me = body.mesh.data; uv = me.uv_layers[0].data; vs = me.vertices; gone = []
    for p in me.polygons:
        c = sum((uv[l].uv for l in p.loop_indices), Vector((0, 0))) / len(p.loop_indices); z = max(vs[v].co.z for v in p.vertices); cx = max(abs(vs[v].co.x) for v in p.vertices)
        if cx < .22 and (z < .3 or ((c.x < .33 or c.x > .67) and c.y < .51 and z < 1.02)):
            gone.append(p.index)
    tidy(me, gone)


def vest(body, rect):
    """An open, sleeveless vest grown from the shirt itself, so it fits her: looser at the waist, a clean edge all round."""
    B = _b(); me = body.mesh.data; T = B.weight_of(body.mesh, B.torso); neck = body.bone("Neck"); sh = body.bone("L UpperArm"); b = body.kinds.index("body")
    ob = body.mesh.copy(); ob.data = me.copy(); bpy.context.scene.collection.objects.link(ob); ob.name = "vest"
    bm = bmesh.new(); bm.from_mesh(ob.data); uv = bm.loops.layers.uv[0]; bm.faces.ensure_lookup_table()
    mid = lambda f: sum((l[uv].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
    drop = [f for f in bm.faces if f.material_index != b or mid(f).y < .26 or not (.33 < mid(f).x < .67) and not (.45 < mid(f).y < .75) or max(v.co.z for v in f.verts) > neck.z + .03 or max(abs(v.co.x) for v in f.verts) > .24]
    bmesh.ops.delete(bm, geom=drop, context="FACES"); bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0006)
    for f in bm.faces:
        f.smooth = True
    hem = min(v.co.z for v in bm.verts) + .055; w = .160
    def cut(co, no): # keeps the side the normal points away from
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=Vector(co), plane_no=Vector(no), clear_outer=True)
    cut((0, 0, hem), (0, 0, -1))
    for s in (1, -1):
        cut((s * w, 0, sh.z), Vector((s, 0, .0)).normalized())
    # loose folds of the shirt don't show through: soften, then stand off from it
    for _ in range(6):
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    zs = [v.co.z for v in bm.verts]; axis = lambda z: Vector((0, np.interp(z, [neck.z - .5, neck.z], [.012, .035]), z)); bust = body.bone("Spine2").z + .01
    n = 14; lv = np.linspace(hem, bust, n); half = [max([abs(v.co.x) for v in bm.verts if abs(v.co.z - z) < .03] + [.1]) for z in lv]; full = max(half)
    for v in bm.verts:
        a = axis(v.co.z); d = v.co - a; d.z = 0
        if v.co.z < bust:
            k = np.interp(v.co.z, lv, half); grow = 1 + max(0, full * .92 / k - 1) * min(1, (bust - v.co.z) / .06); v.co = a + d * grow
    bm.to_mesh(ob.data); bm.free(); ob.data.update()
    ul = me.uv_layers[0].data; collar = {p.index for p in me.polygons if .33 < ul[p.loop_indices[0]].uv.x < .67 and ul[p.loop_indices[0]].uv.y < .26}; tree = B.bvh_of(body.mesh, [not (abs(p.center.x) < NECK_W and p.center.z > bust + .02) and p.index not in collar for p in me.polygons]) # the shirt's collar lies over the vest
    for _ in range(2):
        for v in ob.data.vertices:
            hit = tree.find_nearest(v.co, .1); out = (v.co - axis(v.co.z)); out.z = 0; out.normalize()
            if hit[0] is None:
                continue
            nrm = hit[1] if hit[1].dot(out) > 0 else out; gap = (v.co - hit[0]).dot(nrm)
            if gap < .013:
                v.co = v.co + nrm * (.013 - gap)
        ob.data.update()
    # Open front: the two edges part a little toward the hem and more at the throat.
    bm = bmesh.new(); bm.from_mesh(ob.data); uv = bm.loops.layers.uv[0]; top = neck.z - .055
    open_at = lambda z: .024 + .028 * max(0, (bust - z) / .3) + .080 * max(0, min(1, (z - bust) / .11))
    front = lambda c: c.y < .03
    for s in (1, -1):
        for a, c in ((hem, bust), (bust, bust + .11)):
            p = Vector((s * open_at(a), 0, a)); q = Vector((s * open_at(c), 0, c)); d = (q - p); no = Vector((d.z, 0, -d.x)).normalized()
            fs = [f for f in bm.faces if front(f.calc_center_median()) and a - .04 < f.calc_center_median().z < c + .04 and abs(f.calc_center_median().x - p.x) < .12]
            bmesh.ops.bisect_plane(bm, geom=list({v for f in fs for v in f.verts} | {e for f in fs for e in f.edges} | set(fs)), plane_co=p, plane_no=no)
    # round the neck: straight up and down, clear of the shirt's collar; and a clean line down the back, where the picture meets itself
    everything = lambda: bm.verts[:] + bm.edges[:] + bm.faces[:]
    for v in bm.verts: # no slivers beside the cuts
        for x in (0, NECK_W, -NECK_W):
            if abs(v.co.x - x) < .007 and not front(v.co):
                v.co.x = x
    for x in (NECK_W, -NECK_W, 0):
        bmesh.ops.bisect_plane(bm, geom=everything(), plane_co=Vector((x, 0, 0)), plane_no=Vector((1, 0, 0)))
    bmesh.ops.bisect_plane(bm, geom=everything(), plane_co=Vector((0, 0, neck.z - .030)), plane_no=Vector((0, 0, 1)))
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if abs(f.calc_center_median().x) < NECK_W and f.calc_center_median().z > neck.z - .030], context="FACES")
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if front(f.calc_center_median()) and abs(f.calc_center_median().x) < open_at(f.calc_center_median().z)], context="FACES")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.003); bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=.002)
    # only the biggest piece on each side survives, loose crumbs go
    seen = set(); parts = []
    for f in bm.faces:
        if f in seen:
            continue
        st, pc = [f], []; seen.add(f)
        while st:
            g = st.pop(); pc.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h); st.append(h)
        parts.append(pc)
    big = max(len(p) for p in parts); bmesh.ops.delete(bm, geom=[f for p in parts if len(p) < big * .3 for f in p], context="FACES"); bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    z0, z1 = hem, max(v.co.z for v in bm.verts); bm.normal_update()
    # straight edges
    rim = [v for v in bm.verts if v.is_boundary]
    for _ in range(3):
        for v in rim:
            ns = [e.other_vert(v).co for e in v.link_edges if e.is_boundary]
            if len(ns) == 2:
                v.co = v.co.lerp((ns[0] + ns[1]) / 2, .4)
    arm = B.weight_of(body.mesh, lambda n: n.endswith('UpperArm') or n.endswith('Forearm')); trunk = B.bvh_of(body.mesh, [p.index not in collar and max(arm[v] for v in p.vertices) < .25 for p in me.polygons])
    def ease(rounds): # evens out what the shirt's folds and the cuts left behind, but never into the shirt
        for _ in range(rounds):
            to = {}
            for v in bm.verts:
                ns = [e.other_vert(v).co for e in v.link_edges if e.is_boundary or not v.is_boundary]
                if ns and not (abs(v.co.x) < 1e-4 and v.co.y > 0) and not (v.is_boundary and (abs(v.co.x) > .125 or v.co.z < bust)):
                    to[v] = v.co.lerp(sum(ns, Vector((0, 0, 0))) / len(ns), .5)
            for v, c in to.items():
                out = c - axis(c.z); out.z = 0; out.normalize(); hit = trunk.find_nearest(c, .1)
                if hit[0] is not None:
                    nrm = hit[1] if hit[1].dot(out) > .2 else out; gap = (c - hit[0]).dot(nrm)
                    if gap < .011:
                        c = c + nrm * (.011 - gap)
                v.co = c
    bmesh.ops.symmetrize(bm, input=bm.verts[:] + bm.edges[:] + bm.faces[:], direction="X", dist=1e-5) # her left half, which lies clean, for both
    ease(8); bm.normal_update()
    for f in bm.faces:
        us = []; side = f.calc_center_median().x
        for l in f.loops:
            d = l.vert.co - axis(l.vert.co.z); x = d.x if abs(d.x) > .0008 or d.y < 0 else math.copysign(1e-5, side); us.append(.5 + math.atan2(x, -d.y) / (2 * math.pi))
        for l, u in zip(f.loops, us):
            l[uv].uv = (rect[0] + u * rect[2], rect[1] + (l.vert.co.z - z0) / (z1 - z0) * rect[3])
        f.material_index = 0
    bm.to_mesh(ob.data); bm.free()
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    bpy.ops.mesh.customdata_custom_splitnormals_clear() # the shirt's own light no longer fits the new shape
    m = ob.modifiers.new("s", "SOLIDIFY"); m.thickness = .005; m.offset = 1; m.use_rim = True; m.use_rim_only = False
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_move_to_index(modifier="s", index=0); bpy.ops.object.modifier_apply(modifier="s")
    for p in ob.data.polygons:
        p.use_smooth = True
    B.take_weights(ob, body.mesh, B.torso)
    print("VEST", len(ob.data.polygons), "z", round(z0, 3), round(z1, 3)); return ob


def cap(root, head, atlas):
    """The cap from CAP, its word painted out, faded blue, on this head; the hair under it goes in."""
    B = _b(); a = B.Avatar(root, CAP); kind = "hat"; img = B.pixels(B.texture(a.dir, kind, "color"), 1024, 512, True); n = B.pixels(B.texture(a.dir, kind, "normal"), 512, 256, False)
    lum = img[..., :3].mean(2); q = [int(.51 * 1024), int(.14 * 512), int(.69 * 1024), int(.27 * 512)]; part = img[q[1]:q[3], q[0]:q[2]]; dark = part[..., :3].mean(2) < .22
    part[~dark] = np.median(part[dark], 0); y, x = np.mgrid[0:512, 0:1024] / np.array([512, 1024])[:, None, None]
    on = (img[..., :3].max(2) > .015).astype(np.float32); cloth(img, B.blur(on, 1), (92, 122, 138), .55); noise = np.random.default_rng(9).random((32, 64)).astype(np.float32)
    fade = B.blur_wide(B.blur_wide(np.repeat(np.repeat(noise, 16, 0), 16, 1), 12), 12); img[..., :3] = np.clip(img[..., :3] * (.93 + .34 * fade[..., None]) + .05 * fade[..., None], 0, 1)
    X, Y, W, H = CAP_AT; im = bpy.data.images.new("c", 1024, 512, alpha=True); im.pixels.foreach_set(img.ravel()); im.scale(W, H); s = np.empty(W * H * 4, np.float32); im.pixels.foreach_get(s)
    im2 = bpy.data.images.new("n", 512, 256, alpha=True, is_data=True); im2.pixels.foreach_set(n.ravel()); im2.scale(W // 2, H // 2); t = np.empty(W * H, np.float32); im2.pixels.foreach_get(t)
    r = atlas.put(X, Y, W, H, s.reshape(H, W, 4), t.reshape(H // 2, W // 2, 4))
    a.keep([kind]); B.place_uv(a.mesh.data, {i: r for i in range(8)})
    for v in a.mesh.data.vertices:
        c = Vector((0, .03, 1.62)); v.co = c + (v.co - c) * 1.035
    hk = head.kinds.index("head"); tree = B.bvh_of(a.mesh); c = Vector((0, .04, 1.62)); moved = 0
    for v in head.mesh.data.vertices: # what stands out through the cap goes just inside it
        d = v.co - c
        if v.co.z < 1.625 or d.length < .01:
            continue
        hit = tree.ray_cast(c, d.normalized(), .25)
        if hit[0] is not None and hit[3] < d.length + .004:
            v.co = c + d.normalized() * (hit[3] - .005); moved += 1
    print("CAP", len(a.mesh.data.polygons), "hair tucked", moved); return a


def braid(head, atlas):
    """Three strands from the nape down between the shoulder blades."""
    B = _b(); X, Y, W, H = BRAID_AT; r = atlas.put(X, Y, W, H, own("braid", W, H), None); start = Vector((0, .155, 1.565)); n = head.bone("Neck")
    way = [Vector((0, .140, 1.612)), Vector((0, .172, 1.570)), Vector((.002, .178, 1.50)), Vector((.008, .196, 1.41)), Vector((.018, .202, 1.32)), Vector((.024, .197, 1.22))]
    at = lambda t: way[int(min(t * 5, 4.999))].lerp(way[int(min(t * 5, 4.999)) + 1], t * 5 - int(min(t * 5, 4.999)))
    vs, fs, uvs = [], [], []; rows, sides, turns = 34, 6, 4.4
    for k in range(3):
        base = len(vs)
        for i in range(rows + 1):
            t = i / rows; p = at(t); fat = (.0165 * (1 - .30 * t)) * min(1, .55 + t * 6) * (1 if t < .93 else .72); ph = 2 * math.pi * (t * turns + k / 3)
            q = p + Vector((math.sin(ph) * fat * 1.15, math.sin(2 * ph) * fat * .55, 0)); nx = at(min(1, t + .02)) - at(max(0, t - .02)); nx.normalize(); lean = Vector((math.cos(ph) * .75, 0, 0)); ax = (nx + lean).normalized(); sx = ax.cross(Vector((0, 1, 0))).normalized(); sy = ax.cross(sx)
            for j in range(sides):
                a = 2 * math.pi * j / sides; vs.append(q + sx * math.cos(a) * fat + sy * math.sin(a) * fat * .8); uvs.append((j / sides, (t * 5) % 1 if False else t))
        for i in range(rows):
            for j in range(sides):
                a, b = base + i * sides + j, base + i * sides + (j + 1) % sides; fs.append((a, b, b + sides, a + sides))
    me = bpy.data.meshes.new("braid"); me.from_pydata(vs, [], fs); l = me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        p.use_smooth = True; js = [me.loops[k].vertex_index % sides for k in p.loop_indices]; wrap = max(js) - min(js) > 1
        for k, j in zip(p.loop_indices, js):
            u, v = uvs[me.loops[k].vertex_index]; u = 1.0 if wrap and j == 0 else u; l.data[k].uv = (r[0] + (.02 + .96 * u) * r[2], r[1] + (.02 + .96 * v) * r[3])
    ob = bpy.data.objects.new("braid", me); bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    g = {k: ob.vertex_groups.new(name="Bip01 " + k) for k in ("Head", "Neck", "Spine2")}
    for v in me.vertices:
        z = v.co.z; h = min(1, max(0, (z - 1.50) / .07)); s = min(1, max(0, (1.52 - z) / .10)); m = max(0, 1 - h - s); t = h + s + m
        for k, w in (("Head", h), ("Neck", m), ("Spine2", s)):
            if w > 0:
                g[k].add([v.index], w / t, "REPLACE")
    return ob


def tag(shell, center, out, size, r):
    """A stiff plate, laid on the cloth's highest points."""
    d = out.normalized(); up = (Vector((0, 0, 1)) - d * d.z).normalized(); right = up.cross(d); q = []
    for i in range(9):
        for j in range(5):
            a, b = (i / 8 - .5) * size[0], (j / 4 - .5) * size[1]; h = shell.ray_cast(center + right * a + up * b + d * .25, -d, .5)
            if h[0] is not None:
                q.append((a, b, (h[0] - center).dot(d)))
    q = np.array(q); k = np.linalg.lstsq(np.c_[q[:, 0], q[:, 1], np.ones(len(q))], q[:, 2], rcond=None)[0]; lift = (q[:, 2] - (q[:, 0] * k[0] + q[:, 1] * k[1] + k[2])).max() + .0012
    at = lambda s, t, e: center + right * (s * size[0]) + up * (t * size[1]) + d * (s * size[0] * k[0] + t * size[1] * k[1] + k[2] + lift + e)
    c = ((-.5, -.5), (.5, -.5), (.5, .5), (-.5, .5)); vs = [at(s, t, .0022) for s, t in c] + [at(s, t, -.004) for s, t in c]; fs = [(0, 1, 2, 3)] + [(i, i + 4, (i + 1) % 4 + 4, (i + 1) % 4) for i in range(4)]
    me = bpy.data.meshes.new("tag"); me.from_pydata(vs, [], fs); l = me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        for x in p.loop_indices:
            s, t = c[me.loops[x].vertex_index % 4]; s, t = (s, t) if p.index == 0 else (-.495, -.49); l.data[x].uv = (r[0] + (s + .5) * r[2], r[1] + (t + .5) * r[3])
    ob = bpy.data.objects.new("tag", me); bpy.context.scene.collection.objects.link(ob); print("TAG", me.polygons[0].normal.dot(d) > 0); return ob


def stiff(ob, body):
    """Every point moves alike: the plate never bends."""
    B = _b(); B.take_weights(ob, body, B.torso); names = {g.index: g.name for g in ob.vertex_groups}; w = {}
    for v in ob.data.vertices:
        for g in v.groups:
            w[names[g.group]] = w.get(names[g.group], 0) + g.weight / len(ob.data.vertices)
    for n, k in w.items():
        ob.vertex_groups[n].add(range(len(ob.data.vertices)), k, "REPLACE")


def wear(root, body, head, atlas, want, girth):
    """Everything she wears that isn't in the body's own mesh."""
    B = _b(); L = legs(root, body, atlas, want); drop_jeans(body)
    for m in (body.mesh, L): # her build comes first: the vest and the tag are fitted to it
        B.shape(m, body.arm, girth, 1); m.data.update()
    r = atlas.put(*VEST_AT, own("vest", VEST_AT[2], VEST_AT[3]), None)
    v = vest(body, r); shell = B.bvh_of(v); print("PUSHED", B.push_in(body.mesh, v, body.bone("Neck").z - .06, .005))
    uv = head.mesh.data.uv_layers[0].data; hk = head.kinds.index("head") # the source's ponytail makes room for the braid
    tidy(head.mesh.data, [p.index for p in head.mesh.data.polygons if p.material_index == hk and p.center.y > .105 and (sum((uv[l].uv for l in p.loop_indices), Vector((0, 0))) / len(p.loop_indices)).y < .385])
    c = cap(root, head, atlas); b = braid(head, atlas); n = body.bone("Neck"); parts = [L, v, c.mesh, b]
    t = atlas.put(*TAG_AT, own("just_steve", 384, 128), None); d = tag(shell, Vector((.090, n.y - .12, n.z - .150)), Vector((.18, -1, .12)), (.069, .023), t); stiff(d, body.mesh); parts.append(d)
    p = atlas.put(*PATCH_AT, own("knot_cap", 256, 64), None); q = B.decal([B.bvh_of(c.mesh)], Vector((0, -.1, 1.727)), Vector((0, -1, .62)), Vector((0, 0, 1)), (.078, .0195), p, lift=.002); B.take_weights(q, c.mesh); parts.append(q)
    return parts
