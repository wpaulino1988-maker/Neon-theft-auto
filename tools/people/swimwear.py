"""Swimwear and beach clothes painted onto the two Rocketbox swimmers, by place on the body (our own colours)."""
import numpy as np

CLOTHS = {
    "teal": ((0.05, 0.42, 0.45), (0.93, 0.93, 0.88), "band"), "coral": ((0.87, 0.33, 0.27), (0.98, 0.80, 0.62), "band"),
    "navy": ((0.07, 0.12, 0.27), (0.85, 0.86, 0.88), "pin"), "palm": ((0.10, 0.36, 0.30), (0.95, 0.72, 0.36), "leaf"),
    "yellow": ((0.93, 0.70, 0.16), (0.16, 0.24, 0.42), "band"), "guard": ((0.78, 0.07, 0.07), (0.78, 0.07, 0.07), "plain"),
}


def positions(av, size):
    """For every pixel of the body picture: where on the body it sits (metres) and whether it is used."""
    me = av.mesh.data; uv = me.uv_layers[0].data; me.calc_loop_triangles(); b = av.kinds.index("body")
    pos = np.zeros((size, size, 3), np.float32); on = np.zeros((size, size), bool); nrm = np.zeros((size, size, 3), np.float32)
    co = np.array([v.co for v in me.vertices], np.float32); no = np.array([v.normal for v in me.vertices], np.float32)
    for t in me.loop_triangles:
        if t.material_index != b:
            continue
        p = np.array([uv[l].uv for l in t.loops]) * size
        x0, y0 = np.floor(p.min(0)).astype(int) - 1; x1, y1 = np.ceil(p.max(0)).astype(int) + 1
        x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, size), min(y1, size)
        if x1 <= x0 or y1 <= y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5)
        a, bb, c = p; d = (bb[1] - c[1]) * (a[0] - c[0]) + (c[0] - bb[0]) * (a[1] - c[1])
        if abs(d) < 1e-9:
            continue
        l1 = ((bb[1] - c[1]) * (gx - c[0]) + (c[0] - bb[0]) * (gy - c[1])) / d
        l2 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / d; l3 = 1 - l1 - l2
        m = (l1 > -.12) & (l2 > -.12) & (l3 > -.12)
        v = [co[i] for i in t.vertices]; n = [no[i] for i in t.vertices]
        at = l1[..., None] * v[0] + l2[..., None] * v[1] + l3[..., None] * v[2]
        an = l1[..., None] * n[0] + l2[..., None] * n[1] + l3[..., None] * n[2]
        pos[y0:y1, x0:x1][m] = at[m]; nrm[y0:y1, x0:x1][m] = an[m]; on[y0:y1, x0:x1] |= m
    return pos, nrm, on


def step(x, a, w):
    return np.clip((x - a) / w + .5, 0, 1)


def pattern(cloth, pos, h):
    a, b, kind = CLOTHS[cloth]; a = np.array(a); b = np.array(b); z = pos[..., 2]; x = pos[..., 0]; y = pos[..., 1]
    ang = np.arctan2(x, -y)
    if kind == "plain":
        k = np.zeros_like(z)
    elif kind == "band":
        k = np.clip(1 - np.abs(((z / .085) % 1) - .5) * 14 + 1.2, 0, 1) * (np.abs(((z / .34) % 1) - .5) < .13)
    elif kind == "pin":
        k = np.clip(1 - np.abs(((z / .035) % 1) - .5) * 9, 0, 1) * .8
    else: # big soft leaves
        u, v = ang * .16, z
        s = np.sin(u * 95 + 2.2 * np.sin(v * 41)) + np.sin(v * 70 + 1.7 * np.sin(u * 60 + 1.0)); k = step(s, .75, .35)
    return a * (1 - k[..., None]) + b * k[..., None]


def bare(skin, av, wear):
    """The swimmers' only cloth is a small suit, so skin that the colour test misses (reddish knees, pale calves) counts as skin."""
    if wear == "guard":
        pos, _, on = positions(av, skin.shape[0]); low = (pos[..., 2] < av.bone("L Calf").z + .06) & (pos[..., 2] > av.bone("L Foot").z + .06); arm = np.abs(pos[..., 0]) > .235
        return np.where((low | arm) & on, 1.0, skin).astype(np.float32)
    pos, _, on = positions(av, skin.shape[0]); z = pos[..., 2]; cx = np.abs(pos[..., 0])
    hip = av.bone("L Thigh").z; knee = av.bone("L Calf").z; chest = av.bone("Spine2").z
    low = (z > hip - (hip - knee) * .62) if wear == "shorts" else (z > hip - .13)
    suit = low & (z < hip + .13) & (cx < .24)
    if wear == "one_piece":
        suit |= (z > chest - .10) & (z < chest + .24) & (cx < .19)
    return np.where(suit, skin, 1.0).astype(np.float32)


flat = None # where the body's own relief (old seams, the navel) is smoothed under our cloth


def letters(pos, nrm, word, z0, tall, back):
    """1 where a printed word covers the cloth, seen straight from the front or the back."""
    import bpy, os # the word is a picture, because Blender's own Python can't draw text
    im = bpy.data.images.load(os.path.join(os.path.dirname(os.path.abspath(__file__)), word.lower() + ".png")); a = np.empty(im.size[0] * im.size[1] * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(im.size[1], im.size[0], 4)[::-1, :, 0]
    h, w = a.shape; wide = tall * w / h
    u = (pos[..., 0] * (-1 if back else 1) / wide + .5) * w; v = (z0 + tall / 2 - pos[..., 2]) / tall * h
    ok = (u >= 0) & (u < w - 1) & (v >= 0) & (v < h - 1) & ((nrm[..., 1] > .2) if back else (nrm[..., 1] < -.2))
    out = np.zeros(u.shape, np.float32); out[ok] = a[v[ok].astype(int), u[ok].astype(int)]; return out


def dress(img, skin, av, wear, cloth):
    global flat
    size = img.shape[0]; pos, nrm, on = positions(av, size); z = pos[..., 2]; x = pos[..., 0]; y = pos[..., 1]
    hip = av.bone("L Thigh").z; knee = av.bone("L Calf").z; chest = av.bone("Spine2").z; neck = av.bone("Neck").z
    cx = np.abs(x); out = img.copy(); lum = img[..., :3].mean(2)
    own = blur(((1 - skin) > .4).astype(np.float32), 2) * on # cloth already in the picture
    if wear == "shorts":
        hem = hip - (hip - knee) * .55; waist = hip + .10
        m = step(z, hem, .006) * (1 - step(z, waist, .006)) * (cx < .34)
        edge = np.maximum((np.abs(z - hem - .012) < .010) * m, (np.abs(z - waist + .012) < .013) * m)
        c = pattern(cloth, pos, hip); c = c * (1 - .28 * edge[..., None])
    elif wear == "one_piece":
        front = nrm[..., 1] < .15
        top = np.where(front, chest + .125 - .030 * np.exp(-(cx / .05) ** 2) - 2.6 * np.maximum(cx - .108, 0), chest - .01 + .30 * np.maximum(cx - .03, 0) - .9 * np.maximum(cx - .11, 0))
        strap = (np.abs(cx - .092 + .12 * np.clip(z - chest - .10, 0, .15)) < .012) & (z > chest) & (z < neck + .05) & (cx < .13)
        leg = np.where(front, hip - .125 + .95 * np.maximum(cx - .035, 0) - 1.2 * np.maximum(cx - .150, 0), hip - .125 + .55 * np.maximum(cx - .035, 0))
        body = cx < .200
        m = step(z, leg, .006) * (1 - step(z, top, .006)) * body
        m = np.maximum(m, blur(strap.astype(np.float32), 1))
        edge = ((np.abs(z - top) < .009) | (np.abs(z - leg) < .009)) * m; c = pattern(cloth, pos, hip) * (1 - .20 * edge[..., None])
    else: # guard: red top, white shorts
        m = np.clip(own * 1.4, 0, 1) * (z > hip + .055) * (cx < .235); c = np.zeros((size, size, 3)); c[:] = CLOTHS[cloth or "guard"][0]
        w = 0 * m if cloth else np.maximum(letters(pos, nrm, "LIFEGUARD", chest + .035, .034, False), letters(pos, nrm, "LIFEGUARD", chest + .005, .036, True)); c = c * (1 - w[..., None]) + .93 * w[..., None]
    m = m * on
    if wear == "guard": # the old top had panels of its own: each is brought to one brightness, only the folds stay
        px = img[m > .5][:, :3]; mid = [np.percentile(px, q, axis=0) for q in (10, 50, 90)]
        for _ in range(8):
            who = np.argmin([((px - k) ** 2).sum(1) for k in mid], 0); mid = [px[who == i].mean(0) if (who == i).any() else mid[i] for i in range(3)]
        d = np.argmin([((img[..., :3] - k) ** 2).sum(2) for k in mid], 0); level = blur(np.choose(d, [k.mean() for k in mid]).astype(np.float32), 1)
        shade = np.clip(lum / np.maximum(level, .04), .55, 1.25)[..., None]; flat = m * 0
    else: # keep the soft shading of the picture under the cloth, not its print
        k = blur(np.where(on, lum, 0), 14) / np.maximum(blur(on.astype(np.float32), 14), .05); ref = np.median(lum[on]) + 1e-3
        shade = np.clip(.90 + .16 * (k / ref - 1), .78, 1.05)[..., None]; flat = m * .75
    noise = (np.random.default_rng(3).random((size, size, 1)) - .5) * .03 # weave
    if wear != "guard": # what shows of the old suit becomes skin
        ok = on & (skin > .9) & (cx < .2) & (z > hip - .25); tone = np.median(img[ok][:, :3], 0); gone = np.clip(own * 1.6, 0, 1)[..., None]
        out[..., :3] = out[..., :3] * (1 - gone) + tone * (.93 + .07 * shade) * gone
    out[..., :3] = out[..., :3] * (1 - m[..., None]) + np.clip(c * shade + noise * c, 0, 1) * m[..., None]
    return out


def smooth(normal):
    """The same body's relief picture, flattened under the cloth."""
    if flat is None:
        return normal
    f = normal.shape[0]; k = flat.reshape(f, flat.shape[0] // f, f, flat.shape[1] // f).mean((1, 3))[..., None]; out = normal.copy()
    out[..., :3] = normal[..., :3] * (1 - k) + np.array([.5, .5, 1.0]) * k; return out


def neck_piece(bp, root, body, head, atlas, tone_low):
    """The body's own neck and chest skin under the new head: one clean cut, toned from the head's neck into the body."""
    import bmesh
    from mathutils import Vector
    a = bp.Avatar(root, body.name); size = 512
    img = bp.pixels(bp.texture(a.dir, "head", "color"), 1024, 1024, True); img = img.reshape(size, 2, size, 2, 4).mean((1, 3))
    has = bp.neck_tone(a, bp.pixels(bp.texture(a.dir, "head", "color"), 1024, 1024, True)); want = bp.neck_tone(head, bp.pixels(bp.texture(head.dir, "head", "color"), 1024, 1024, True))
    kinds = a.kinds; a.kinds = ["body" if k == "head" else "-" for k in kinds]; pos, _, on = positions(a, size); a.kinds = kinds
    skin = bp.skin_mask(img, has, .13); top = body.bone("Neck").z + .012; lit = bp.lin(img[..., :3])
    k = np.clip((pos[..., 2] - (top - .11)) / .09, 0, 1)[..., None]; goal = tone_low * (1 - k) + want * k
    lum = lit.mean(2, keepdims=True); shade = np.clip(lum / max(float(has.mean()), 1e-3), .45, 1.35); shade = np.where(skin[..., None] > .5, shade, .9)
    img[..., :3] = bp.srgb(goal * shade)
    n = bp.pixels(bp.texture(a.dir, "head", "normal"), 512, 512, False); r = atlas.put(0, 1024, 512, 512, img, n[::2, ::2] if atlas_half(atlas) else n)
    a.keep(["head"], lambda kk, c, u: c.z > top + .10)
    me = a.mesh.data; cut(bmesh, me, top + .050, True)
    for l in me.uv_layers[0].data:
        l.uv = (r[0] + l.uv.x * r[2], r[1] + l.uv.y * r[3])
    for v in me.vertices: # just under the new head's skin where the two overlap
        q = min(1, max(0, (v.co.z - (top - .035)) / .02)); v.co = v.co - Vector((v.normal.x, v.normal.y, 0)) * (.002 + .10 * min(.05, max(0, v.co.z - top))) * q
    return a.mesh


def atlas_half(atlas):
    return True


def cut(bmesh, me, z, above, keep_mat=None):
    """Cuts the mesh at one height and drops the part above (or below) it."""
    from mathutils import Vector
    bm = bmesh.new(); bm.from_mesh(me)
    faces = [f for f in bm.faces if keep_mat is None or f.material_index == keep_mat]
    geom = list({v for f in faces for v in f.verts} | {e for f in faces for e in f.edges} | set(faces), ) if keep_mat is not None else bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=Vector((0, 0, z)), plane_no=Vector((0, 0, 1)))
    gone = [f for f in bm.faces if (keep_mat is None or f.material_index == keep_mat) and ((f.calc_center_median().z > z) == above)]
    bmesh.ops.delete(bm, geom=gone, context="FACES"); bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(me); bm.free()


def blur(m, n):
    for _ in range(n):
        m = (m + np.roll(m, 1, 0) + np.roll(m, -1, 0) + np.roll(m, 1, 1) + np.roll(m, -1, 1)) / 5
    return m
