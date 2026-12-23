"""Is the cut car still whole? Looks at the car from before and after from eight sides, from the top and from below.

blender -b --factory-startup -P check_vehicle_shape.py -- <original.glb> <cut.glb> [max hole in cm]
(or python3 check_vehicle_shape.py <original.glb> <cut.glb> with the bpy package)

A hole or a dent is a spot where the original has a surface and the cut car has none, or one that lies more than 3 cm
deeper (or sticks out more than 3 cm). Its width is that of the biggest square that fits in it. Exit code 1 when a hole is
wider than the limit, the size changed by more than 1 cm, or a lamp, a window or a plate is gone (less than nine tenths of
its spots still have a surface within 2 cm; the names may change, because plain colours share one material afterwards).
"""
import sys, math, re
import bpy
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

DEEP = 0.03
STEP = 0.0125
KEEP = re.compile(r"glass|window|light|lamp|led|plate|mirror", re.I)


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    pts, tris, mats = [], [], {}
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        me = o.data; me.calc_loop_triangles(); n = len(pts); mw = o.matrix_world
        pts += [mw @ v.co for v in me.vertices]
        for t in me.loop_triangles:
            tris.append(tuple(n + i for i in t.vertices))
            m = me.materials[t.material_index].name if me.materials else ""
            mats.setdefault(m, []).append((pts[n + t.vertices[0]] + pts[n + t.vertices[1]] + pts[n + t.vertices[2]]) / 3)
    P = np.array([tuple(p) for p in pts])
    return BVHTree.FromPolygons(pts, tris), P.min(0), P.max(0), len(tris), mats


def views():
    for a in range(0, 360, 45):
        r = math.radians(a)
        yield "%3d degrees" % a, Vector((math.cos(r) * .97, math.sin(r) * .97, .24)).normalized()
    yield "top", Vector((0, 0, 1))
    yield "below", Vector((0, 0, -1))


def depth(bvh, mid, size, d):
    up = Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((0, 1, 0))
    x = up.cross(d).normalized(); y = d.cross(x)
    w = int(size / STEP); out = np.full((w, w), np.inf); far = mid + d * size
    for j in range(w):
        row = far + y * ((j - w / 2) * STEP)
        for i in range(w):
            h = bvh.ray_cast(row + x * ((i - w / 2) * STEP), -d)
            if h[3] is not None:
                out[j, i] = h[3]
    return out


def widest(bad):
    """Side of the biggest full square of bad pixels, in metres."""
    s = np.zeros((bad.shape[0] + 1, bad.shape[1] + 1), int)
    for j in range(bad.shape[0]):
        for i in np.nonzero(bad[j])[0]:
            s[j + 1, i + 1] = 1 + min(s[j, i], s[j, i + 1], s[j + 1, i])
    return s.max() * STEP


def compare(a_path, b_path, limit=0.03):
    A, lo, hi, na, ma = load(a_path)
    B, lo2, hi2, nb, mb = load(b_path)
    mid = Vector((lo + hi) / 2); size = float(np.linalg.norm(hi - lo)) + .1
    bad = []; worst = 0
    print("triangles %d -> %d, materials %d -> %d" % (na, nb, len(ma), len(mb)))
    move = max(np.abs(lo - lo2).max(), np.abs(hi - hi2).max())
    if move > .01:
        bad.append("the size changed by %.1f cm" % (move * 100))
    for name, d in views():
        a, b = depth(A, mid, size, d), depth(B, mid, size, d)
        seen = np.isfinite(a)
        hole = seen & ~(b < a + DEEP)          # nothing there, or a surface behind it
        bump = np.isfinite(b) & ~(a < b + DEEP)  # sticks out
        w, u = widest(hole), widest(bump); worst = max(worst, w, u)
        print("  %-12s hole %4.1f cm  bump %4.1f cm  wrong %.2f%% of what you see" % (name, w * 100, u * 100, 100 * (hole | bump).sum() / max(1, seen.sum())))
        if max(w, u) > limit + 1e-6:
            bad.append("%s: %.1f cm" % (name.strip(), max(w, u) * 100))
    gone = []
    for m, spots in ma.items():
        if KEEP.search(m) and len(spots) > 8:
            left = sum(1 for p in spots if (B.find_nearest(p, .02)[0] is not None)) / len(spots)
            if left < .9:
                gone.append("%s (%d%% left)" % (m, left * 100))
    if gone:
        bad.append("gone: " + ", ".join(gone))
    print("SHAPE", "PASS" if not bad else "FAIL " + "; ".join(bad), "| worst %.1f cm" % (worst * 100))
    return not bad


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    sys.exit(0 if compare(a[0], a[1], float(a[2]) / 100 if len(a) > 2 else .03) else 1)
