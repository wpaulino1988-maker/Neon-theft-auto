"""57 materials to a handful, and the same look: used by recut_car.py.

Every plain colour of the car becomes one small square in one picture, every small picture (badges, dials, lamps) a patch in
the same picture. What stays by itself: the paint (so the speed shop can colour it), glass, things that glow, cut-outs, and
pictures that repeat across a surface (carpet, leather).
"""
import re
import bpy
import numpy as np

CELL = 8


def lin2srgb(c):
    c = np.clip(np.asarray(c, float), 0, 1)
    return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)


def info(m):
    """What a glTF material holds: colour, roughness, metal, pictures, see-through."""
    r = {"col": (.8, .8, .8, 1), "rough": 1.0, "metal": 0.0, "img": None, "other": False, "blend": False, "mask": False, "glow": False}
    if m is None or not m.node_tree:
        return r
    b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if b is None:
        r["other"] = True; return r

    def pic(sock):
        if not sock.is_linked:
            return None
        n = sock.links[0].from_node; seen = 0
        while n.type != "TEX_IMAGE" and seen < 4:
            nxt = [i for i in n.inputs if i.is_linked]
            if not nxt:
                return "?"
            n = nxt[0].links[0].from_node; seen += 1
        return n.image if n.type == "TEX_IMAGE" else "?"
    r["col"] = tuple(b.inputs["Base Color"].default_value); r["rough"] = b.inputs["Roughness"].default_value; r["metal"] = b.inputs["Metallic"].default_value
    r["img"] = pic(b.inputs["Base Color"])
    if r["img"] and r["img"] != "?":           # a tint over the picture
        n = b.inputs["Base Color"].links[0].from_node
        if n.type != "TEX_IMAGE":
            r["other"] = True
    if pic(b.inputs["Roughness"]) or pic(b.inputs["Metallic"]) or pic(b.inputs["Normal"]):
        r["other"] = True
    a = b.inputs["Alpha"]
    r["blend"] = a.is_linked or a.default_value < .99
    r["mask"] = r["blend"] and m.blend_method in ("CLIP", "HASHED") if hasattr(m, "blend_method") else False
    e = b.inputs["Emission Strength"].default_value > 0 and (b.inputs["Emission Color"].is_linked or max(b.inputs["Emission Color"].default_value[:3]) > 0)
    r["glow"] = bool(e)
    return r


def same_look(m):
    """Two materials with the same answer look the same."""
    out = []
    for n in sorted(m.node_tree.nodes, key=lambda n: (n.bl_idname, n.label)):
        if n.type == "TEX_IMAGE":
            out.append(("pic", n.image.name if n.image else "", n.outputs[0].links[0].to_socket.name if n.outputs[0].is_linked else ""))
        elif n.type != "OUTPUT_MATERIAL":
            for i in n.inputs:
                if not i.is_linked and hasattr(i, "default_value"):
                    v = i.default_value
                    out.append((n.type, i.name, tuple(round(x, 2) for x in v) if hasattr(v, "__len__") and not isinstance(v, str) else round(v, 2) if isinstance(v, float) else str(v)))
    return tuple(out) + (m.use_backface_culling,)


def pixels(img):
    w, h = img.size; a = np.empty(w * h * img.channels, np.float32); img.pixels.foreach_get(a)
    a = a.reshape(h, w, img.channels)
    return a[..., :3] if img.channels >= 3 else np.repeat(a[..., :1], 3, 2)


def merge(o, paint, size=2048, keep=()):
    """paint: names that stay as they are. Returns the names that are left."""
    me = o.data; mats = list(me.materials); n = len(me.polygons)
    mi = np.empty(n, int); me.polygons.foreach_get("material_index", mi)
    ls = np.empty(n, int); me.polygons.foreach_get("loop_start", ls)
    lt = np.empty(n, int); me.polygons.foreach_get("loop_total", lt); assert (lt == 3).all(), "cut first: triangles only"
    uv = np.zeros((len(me.loops), 2), np.float32)
    layer = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")
    layer.uv.foreach_get("vector", uv.reshape(-1)) if False else None
    buf = np.empty(len(me.loops) * 2, np.float32); layer.data.foreach_get("uv", buf); uv = buf.reshape(-1, 2).copy()
    F = ls[:, None] + np.arange(3)
    flat = []       # (faces, colour srgb per face, rough, metal)
    pics = {}       # image -> [material numbers]
    stay = []
    inf = [info(m) for m in mats]
    for k, m in enumerate(mats):
        f = np.nonzero(mi == k)[0]; r = inf[k]
        if not len(f):
            continue
        if m is None or m.name in paint or m.name in keep or r["blend"] or r["mask"] or r["glow"] or r["other"] or r["img"] == "?":
            stay.append(k); continue
        if r["img"] is None:
            flat.append((f, np.repeat(lin2srgb(r["col"][:3])[None], len(f), 0), r["rough"], r["metal"])); continue
        px = pixels(r["img"]); h, w = px.shape[:2]; u = uv[F[f]]
        x = (np.floor(u[..., 0] * w).astype(int)) % w; y = (np.floor(u[..., 1] * h).astype(int)) % h
        c = px[y, x].reshape(len(f), 3, 3); mid = u.mean(1)
        cm = px[(np.floor(mid[:, 1] * h).astype(int)) % h, (np.floor(mid[:, 0] * w).astype(int)) % w]
        off = np.abs(c - cm[:, None]).max((1, 2))
        if max(w, h) <= 16 or np.percentile(off, 98) < .02:   # a swatch: one colour a face
            flat.append((f, cm, r["rough"], r["metal"])); continue
        lo = np.floor(u.min(1) + 1e-4); hi = u.max(1) - lo
        if (hi > 1.002).mean() > .02:
            stay.append(k); continue
        uv[F[f]] = np.clip(u - lo[:, None], 0, 1)
        pics.setdefault(r["img"].name, []).append(k)
    if not flat and not pics:
        return [m.name for m in mats if m]
    # squares for the plain colours
    keys = {}; face_key = np.full(n, -1)
    for f, c, ro, me_ in flat:
        q = np.concatenate([np.round(c * 63).astype(int), np.full((len(c), 1), int(round(ro * 32))), np.full((len(c), 1), int(round(me_ * 32)))], 1)
        for i, t in zip(f, map(tuple, q)):
            face_key[i] = keys.setdefault(t, len(keys))
    # pictures: biggest first, on shelves; shrunk together until they fit
    ims = {name: pixels(bpy.data.images[name]) for name in pics}
    if not ims:
        size = 128
        while (size // CELL) ** 2 < len(keys):
            size *= 2
    scale = 1.0; pad = 4
    while True:
        place = {}; y = ((len(keys) + size // CELL - 1) // (size // CELL)) * CELL; x = shelf = 0; ok = True
        for name in sorted(ims, key=lambda q: -ims[q].shape[0]):
            h, w = ims[name].shape[:2]; s = min(scale, 1024 / max(w, h)); w2, h2 = max(4, int(w * s)), max(4, int(h * s))
            if x + w2 + 2 * pad > size:
                x = 0; y += shelf; shelf = 0
            if y + h2 + 2 * pad > size:
                ok = False; break
            place[name] = (x + pad, y + pad, w2, h2); x += w2 + 2 * pad; shelf = max(shelf, h2 + 2 * pad)
        if ok:
            break
        scale *= .8
    A = np.zeros((size, size, 4), np.float32); A[..., 3] = 1; R = np.zeros_like(A); R[..., 0] = 1; R[..., 1] = 1; R[..., 3] = 1
    per = size // CELL
    for t, i in keys.items():
        yy, xx = (i // per) * CELL, (i % per) * CELL
        A[yy:yy + CELL, xx:xx + CELL, :3] = np.array(t[:3]) / 63; R[yy:yy + CELL, xx:xx + CELL, 1] = t[3] / 32; R[yy:yy + CELL, xx:xx + CELL, 2] = t[4] / 32
    for name, (x, y, w2, h2) in place.items():
        p = ims[name]; h, w = p.shape[:2]
        # area average, then the rim pulled outwards so small sizes don't bleed
        yi = (np.arange(-pad, h2 + pad).clip(0, h2 - 1)); xi = (np.arange(-pad, w2 + pad).clip(0, w2 - 1)); k = max(1, int(round(h / h2)))
        acc = 0
        for a in range(k):
            for b in range(k):
                acc = acc + p[np.minimum(((yi + (a + .5) / k) * h / h2).astype(int), h - 1)][:, np.minimum(((xi + (b + .5) / k) * w / w2).astype(int), w - 1)]
        A[y - pad:y + h2 + pad, x - pad:x + w2 + pad, :3] = acc / (k * k)
        r = inf[pics[name][0]]; R[y - pad:y + h2 + pad, x - pad:x + w2 + pad, 1] = r["rough"]; R[y - pad:y + h2 + pad, x - pad:x + w2 + pad, 2] = r["metal"]
        for k_ in pics[name]:
            f = np.nonzero(mi == k_)[0]; u = uv[F[f]]
            uv[F[f]] = np.stack([(x + u[..., 0] * w2) / size, (y + u[..., 1] * h2) / size], -1)
    f = np.nonzero(face_key >= 0)[0]; i = face_key[f]
    uv[F[f]] = np.stack([((i % per) + .5) * CELL / size, ((i // per) + .5) * CELL / size], -1)[:, None]
    layer.data.foreach_set("uv", uv.reshape(-1))

    def picture(name, a, colour):
        im = bpy.data.images.new(name, size, size, alpha=False)
        if not colour:
            im.colorspace_settings.name = "Non-Color"
        im.pixels.foreach_set(a.reshape(-1)); im.pack(); return im
    ia, ir = picture("body_colors", A, True), picture("body_rough_metal", R, False)
    m = bpy.data.materials.new("Body_parts"); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    t1 = nt.nodes.new("ShaderNodeTexImage"); t1.image = ia; nt.links.new(t1.outputs[0], b.inputs["Base Color"])
    t2 = nt.nodes.new("ShaderNodeTexImage"); t2.image = ir; s = nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(t2.outputs[0], s.inputs[0])
    nt.links.new(s.outputs[1], b.inputs["Roughness"]); nt.links.new(s.outputs[2], b.inputs["Metallic"])
    m.use_backface_culling = False
    done = np.zeros(len(mats), bool); done[[k for k in range(len(mats)) if k not in stay]] = True
    # glass with the same look is one material too
    left = []; new = np.zeros(n, int); names = {}
    for k in stay:
        r = inf[k]; m0 = mats[k]
        key = ("one", k) if m0 is None or m0.name in paint or not m0.node_tree else same_look(m0)
        if key not in names:
            names[key] = len(left); left.append(mats[k])
        new[mi == k] = names[key]
    new[done[mi]] = len(left); left.append(m)
    me.materials.clear()
    for x in left:
        me.materials.append(x)
    me.polygons.foreach_set("material_index", new.astype(np.int32)); me.update()
    print("materials %d -> %d (%d colours, %d pictures in one of %d x %d): %s" % (len(mats), len(left), len(keys), len(place), size, size, ", ".join(x.name for x in left)))
    return [x.name for x in left]
