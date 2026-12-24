"""The pieces that stand out from the city's walls and sit on its roofs: one file, one shared picture.

    blender --background --python tools/blender/make_city_bits.py -- <game folder> [preview folder]
    (or plain python3 with the bpy package)

Writes assets/props_world/city_bits.glb (one mesh per piece, named as in core/world/city_bits.gd) and
assets/textures/city_bits/{albedo,normal,orm}.png. All shapes and pictures are made here from code.

Metres, Y up, as in the game. Pieces for a wall stand on it at z = 0 and come out towards +Z, x runs
along the wall. Vertex colour: R = shade baked here, G = takes the building's colour, B = glows at
night, A = 1 normal, 0.5 = shows a sign from the sign sheet, 0 = moves in the wind.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import city_bits_skin as skin  # noqa: E402

V = Vector


class Piece:
    """Quads and triangles with their own corners, so every edge can be hard or smooth."""

    def __init__(self, name, budget, wall=False, ground=None):
        self.name, self.budget, self.wall, self.ground = name, budget, wall, ground
        self.faces = []  # ([points], [normals], [uvs], tint, glow, special)
        self.tint = self.glow = 0.0
        self.special = 1.0
        self.k = 0

    # -- pictures: metres along the band (u) and across it (v), or v as a share 0..1 of the band
    def uv(self, band, u, v):
        y0, h, d = skin.BANDS[band]
        pad = 5.0
        return (u * d / skin.SIZE, 1.0 - (y0 + pad + v * (h - 2 * pad)) / skin.HIGH)

    def face(self, pts, uvs, normals=None):
        pts = [V(p) for p in pts]
        if normals is None:
            n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
            if n.length < 1e-9 and len(pts) == 4:
                n = (pts[2] - pts[0]).cross(pts[3] - pts[0])
            n.normalize()
            normals = [n] * len(pts)
        self.faces.append((pts, [V(n).normalized() for n in normals], uvs, self.tint, self.glow, self.special))

    def quad(self, a, b, c, d, band, v0=None, v1=None, normals=None, u0=None, turn=False):
        """a b c d anticlockwise seen from outside: a-b runs along the band, a-d goes up it."""
        a, b, c, d = V(a), V(b), V(c), V(d)
        wide, high = max((b - a).length, (c - d).length), max((d - a).length, (c - b).length)
        if turn:
            wide, high = high, wide
        _, hpx, dens = skin.BANDS[band]
        if v0 is None:  # true size inside the band, at a place that differs from face to face
            share = min(1.0, high * dens / (hpx - 10.0))
            self.k += 1
            v0 = (self.k * 0.377 % 1.0) * (1.0 - share)
            v1 = v0 + share
        if u0 is None:
            u0 = (self.k * 0.618 % 1.0) * 3.0
        u1 = u0 + wide
        t = [self.uv(band, u0, v1), self.uv(band, u1, v1), self.uv(band, u1, v0), self.uv(band, u0, v0)]
        if turn:
            t = [t[1], t[2], t[3], t[0]]
        self.face([a, b, c, d], t, normals)

    def box(self, lo, hi, band, skip="", **kw):
        """skip: letters of the sides to leave out, from l r b t n f (left right bottom top near=+z far=-z)."""
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        if "n" not in skip:
            self.quad((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1), band, **kw)
        if "f" not in skip:
            self.quad((x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0), band, **kw)
        if "r" not in skip:
            self.quad((x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1), band, **kw)
        if "l" not in skip:
            self.quad((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0), band, **kw)
        if "t" not in skip:
            self.quad((x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0), band, **kw)
        if "b" not in skip:
            self.quad((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), band, **kw)

    def bar(self, p, q, w, band, h=None, sides=4, ends=False, up=(0, 1, 0)):
        """A straight bar from p to q, w wide (h high); 3 sides for thin rods."""
        p, q = V(p), V(q)
        along = (q - p).normalized()
        up = V(up)
        if abs(along.dot(up)) > 0.95:
            up = V((0, 0, 1))
        side = along.cross(up).normalized()
        up = side.cross(along).normalized()
        h = h or w
        if sides == 4:
            ring = [side * -w / 2 - up * h / 2, side * w / 2 - up * h / 2, side * w / 2 + up * h / 2, side * -w / 2 + up * h / 2]
        else:
            ring = [side * math.cos(t) * w / 2 + up * math.sin(t) * w / 2 for t in [math.pi / 2 + i * 2 * math.pi / sides for i in range(sides)]]
        n = len(ring)
        for i in range(n):
            a, b = ring[i], ring[(i + 1) % n]
            self.quad(p + a, q + a, q + b, p + b, band)
            f = self.faces[-1]
            if f[1][0].dot((a + b)) < 0:  # keep it facing out whichever way it was drawn
                pts, nrm, uvs = f[0][::-1], [-x for x in f[1]], f[2][::-1]
                self.faces[-1] = (pts, nrm, uvs, f[3], f[4], f[5])
        if ends and n == 4:
            for at, s in ((p, -1), (q, 1)):
                c = [at + r for r in ring]
                self.quad(*(c if s > 0 else c[::-1]), band)
                if self.faces[-1][1][0].dot(along * s) < 0:
                    f = self.faces[-1]
                    self.faces[-1] = (f[0][::-1], [-x for x in f[1]], f[2][::-1], f[3], f[4], f[5])

    def lathe(self, profile, segs, band, a0=0.0, a1=2 * math.pi, centre=(0, 0, 0), smooth=True, v=None, around=None):
        """profile: (radius, height) from bottom to top, seen from outside. around: metres of band per full turn."""
        c = V(centre)
        for j in range(len(profile) - 1):
            (r0, y0), (r1, y1) = profile[j], profile[j + 1]
            slope = V((y1 - y0, r0 - r1)).normalized()
            total = (around or 2 * math.pi * max(r0, r1)) * (a1 - a0) / (2 * math.pi)
            va, vb = (v[j], v[j + 1]) if v else (None, None)
            if v is None:
                _, hpx, dens = skin.BANDS[band]
                share = min(1.0, math.hypot(r1 - r0, y1 - y0) * dens / (hpx - 10.0))
                self.k += 1
                vb = (self.k * 0.377 % 1.0) * (1.0 - share)
                va = vb + share
            for i in range(segs):
                t0, t1 = a0 + (a1 - a0) * i / segs, a0 + (a1 - a0) * (i + 1) / segs
                d0, d1 = V((math.sin(t0), 0, math.cos(t0))), V((math.sin(t1), 0, math.cos(t1)))
                n0, n1 = d0 * slope.x + V((0, slope.y, 0)), d1 * slope.x + V((0, slope.y, 0))
                if not smooth:
                    n0 = n1 = (n0 + n1).normalized()
                u0, u1 = total * i / segs, total * (i + 1) / segs
                up = V((0, 1, 0))
                pts = [c + d0 * r0 + up * y0, c + d1 * r0 + up * y0, c + d1 * r1 + up * y1, c + d0 * r1 + up * y1]
                uvs = [self.uv(band, u0, va), self.uv(band, u1, va), self.uv(band, u1, vb), self.uv(band, u0, vb)]
                nrm = [n0, n1, n1, n0]
                if r1 < 1e-6:
                    pts, uvs, nrm = pts[:3], uvs[:3], nrm[:3]
                    uvs[2] = self.uv(band, (u0 + u1) / 2, vb)
                    nrm[2] = (n0 + n1).normalized()
                elif r0 < 1e-6:
                    pts, uvs, nrm = [pts[0], pts[2], pts[3]], [self.uv(band, (u0 + u1) / 2, va), uvs[2], uvs[3]], [(n0 + n1).normalized(), n1, n0]
                self.face(pts, uvs, nrm)

    def moulding(self, profile, x0, x1, bands, corner=0):
        """A profile of (out, up) points from bottom to top, pulled along x. bands: one per segment.
        corner = 1: instead the outer corner piece, two mitred ends standing beside the wall's edge."""
        for j in range(len(profile) - 1):
            (o0, y0), (o1, y1) = profile[j], profile[j + 1]
            band = bands[j] if isinstance(bands, (list, tuple)) else bands
            whole = band == "frieze"
            kw = {"v0": 0.0, "v1": 1.0, "u0": 0.0} if whole else {}
            if not corner:
                self.quad((x0, y0, o0), (x1, y0, o0), (x1, y1, o1), (x0, y1, o1), band, **kw)
            else:
                # wall edge at x = 0, z = 0; the corner fills x > 0, z > 0
                if o0 > 1e-6 or o1 > 1e-6:
                    self.quad((0, y0, o0), (o0, y0, o0), (o1, y1, o1), (0, y1, o1), band, **kw)
                    self.quad((o0, y0, o0), (o0, y0, 0), (o1, y1, 0), (o1, y1, o1), band, **kw)

    def slab(self, outline, y0, y1, band, top=True, bottom=True, sides=True, open_edges=()):
        """An upright prism over a flat outline of (x, z) points, anticlockwise seen from above (+x right, +z towards you)."""
        n = len(outline)
        if sides:
            for i in range(n):
                if i in open_edges:
                    continue
                (ax, az), (bx, bz) = outline[i], outline[(i + 1) % n]
                self.quad((ax, y0, az), (bx, y0, bz), (bx, y1, bz), (ax, y1, az), band)
        cx = sum(p[0] for p in outline) / n
        cz = sum(p[1] for p in outline) / n
        for y, on, s in ((y1, top, 1), (y0, bottom, -1)):
            if not on:
                continue
            for i in range(1, n - 1):
                tri = [outline[0], outline[i], outline[i + 1]]
                pts = [V((p[0], y, p[1])) for p in tri]
                if s < 0:
                    pts = pts[::-1]
                uvs = [self.uv(band, p.x - cx + 2.0, min(1.0, max(0.0, 0.5 + (p.z - cz) * 0.22))) for p in pts]
                self.face(pts, uvs)

    def tris(self):
        return sum(len(f[0]) - 2 for f in self.faces)

    def shade(self):
        """How much sky each corner sees: rays against the piece itself, the wall behind it or the roof below."""
        verts, polys = [], []
        for f in self.faces:
            i = len(verts)
            verts += f[0]
            polys.append(list(range(i, i + len(f[0]))))
        b = 40.0
        if self.wall:
            i = len(verts)
            verts += [V((-b, -b, 0)), V((b, -b, 0)), V((b, b, 0)), V((-b, b, 0))]
            polys.append([i, i + 1, i + 2, i + 3])
        if self.ground is not None:
            i = len(verts)
            verts += [V((-b, self.ground, b)), V((b, self.ground, b)), V((b, self.ground, -b)), V((-b, self.ground, -b))]
            polys.append([i, i + 1, i + 2, i + 3])
        tree = BVHTree.FromPolygons(verts, polys, all_triangles=False)
        rays = []
        N = 40
        for i in range(N):  # spread over the half ball, more of them near the normal
            r, t = math.sqrt((i + 0.5) / N), i * 2.39996
            rays.append((r * math.cos(t), r * math.sin(t), math.sqrt(1 - r * r)))
        out = []
        for pts, nrm, *_ in self.faces:
            mid = sum(pts, V((0, 0, 0))) / len(pts)
            row = []
            for p, n in zip(pts, nrm):
                a = n.orthogonal().normalized()
                c = n.cross(a)
                at = p.lerp(mid, 0.06) + n * 0.012
                hit = 0.0
                for x, y, z in rays:
                    d = a * x + c * y + n * z
                    h = tree.ray_cast(at, d, 1.6)
                    if h[0] is not None:
                        hit += 1.0 - 0.6 * (h[3] / 1.6)
                row.append(max(0.12, 1.0 - hit / N))
            out.append(row)
        return out


# ------------------------------------------------------------------ Midtown

IRON_W, IRON_D, STOREY = 4.2, 1.10, 3.5  # fire escape: width, depth, the storey it is drawn for


def _escape_platform(p, y):
    w, d = IRON_W / 2, IRON_D
    p.bar((-w, y, d), (w, y, d), 0.05, "iron", h=0.12)
    p.bar((-w, y, 0.05), (w, y, 0.05), 0.05, "iron", h=0.10)
    for x in (-w, 0.02, w):
        p.bar((x, y, 0), (x, y, d), 0.05, "iron", h=0.10)
    top = y + 0.065
    for i in range(9):  # flat slats you can see the sky through; the front ones leave the stair hole
        z = 0.10 + i * 0.118
        right = w if z < 0.52 else 0.02
        p.box((-w, top - 0.012, z - 0.036), (right, top, z + 0.036), "iron", skip="lrnf")
    if True:
        p.box((1.45, top - 0.012, 0.52), (w, top, d), "iron", skip="lrf")


def _escape_rail(p, y):
    w, d = IRON_W / 2, IRON_D
    for h, t in ((0.98, 0.045), (0.52, 0.028), (0.14, 0.028)):
        p.bar((-w, y + h, d), (w, y + h, d), t, "iron")
        for x in (-w, w):
            p.bar((x, y + h, 0), (x, y + h, d), t, "iron")
    for x in (-w, -w / 3, w / 3, w):
        p.bar((x, y, d), (x, y + 1.0, d), 0.045, "iron")
    n = 22
    for i in range(1, n):
        x = -w + 2 * w * i / n
        p.bar((x, y + 0.14, d), (x, y + 0.98, d), 0.020, "iron", sides=3)
    for x in (-w, w):
        for i in (1, 2, 3, 4):
            z = d * i / 5
            p.bar((x, y + 0.14, z), (x, y + 0.98, z), 0.020, "iron", sides=3)


def fire_escape():
    p = Piece("fire_escape", 900, wall=True)
    y = 0.30
    _escape_platform(p, y)
    _escape_rail(p, y)
    for x in (-1.95, 1.95):
        p.bar((x, y - 0.80, 0.02), (x, y - 0.06, 1.0), 0.045, "iron")
    # the stair down to the platform below
    a, b = V((0.10, y + 0.06, 0.80)), V((1.72, y + 0.08 - STOREY, 0.80))
    for s in (-0.23, 0.23):
        off = V((0, 0, s))
        p.bar(a + off, b + off, 0.03, "iron", h=0.15)
        p.bar(a + off + V((0.10, 0.86, 0)), b + off + V((0.0, 0.92, 0)), 0.030, "iron", sides=3)
        for t in (0.04, 0.5, 0.97):
            q = a.lerp(b, t) + off
            p.bar(q, q + V((0.05, 0.88, 0)), 0.026, "iron", sides=3)
    for i in range(1, 11):
        q = a.lerp(b, i / 11.0)
        p.box((q.x - 0.10, q.y - 0.010, 0.58), (q.x + 0.10, q.y + 0.010, 1.02), "iron", skip="lf")
    return p


def fire_escape_low():
    """The lowest platform, over the shops: no stair down, but the drop ladder pulled up beside it."""
    p = Piece("fire_escape_low", 900, wall=True)
    y = 0.30
    _escape_platform(p, y)
    _escape_rail(p, y)
    for x in (-1.95, 1.95):
        p.bar((x, y - 0.34, 0.02), (x, y - 0.06, 0.78), 0.05, "iron")
    z = IRON_D + 0.06
    for x in (0.55, 0.95):
        p.bar((x, y - 1.15, z), (x, y + 2.15, z), 0.040, "iron")
    for i in range(12):
        yy = y - 1.02 + i * 0.28
        p.bar((0.55, yy, z), (0.95, yy, z), 0.024, "iron", sides=3)
    for x in (0.50, 1.0):
        p.bar((x, y, IRON_D), (x, y + 1.9, IRON_D), 0.045, "iron")
    p.bar((0.50, y + 1.9, IRON_D), (1.0, y + 1.9, IRON_D), 0.045, "iron")
    return p


def fire_escape_top():
    """The hooked ladder from the last platform over the roof edge. Drawn 4.6 m high."""
    p = Piece("fire_escape_top", 250, wall=True)
    for x in (-1.72, -1.30):
        p.bar((x, 0.36, 0.98), (x, 4.6, 0.98), 0.040, "iron")
        p.bar((x, 4.6, 0.98), (x, 4.95, 0.66), 0.040, "iron")
        p.bar((x, 4.95, 0.66), (x, 4.72, 0.0), 0.040, "iron")
    for i in range(15):
        yy = 0.62 + i * 0.285
        p.bar((-1.72, yy, 0.98), (-1.30, yy, 0.98), 0.024, "iron", sides=3)
    return p


def water_tank():
    """Cedar tank on a steel frame, 3.4 m across and 8 m tall."""
    p = Piece("water_tank", 700, ground=0.0)
    r, leg, base, high = 1.7, 1.18, 3.0, 3.35
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.box((sx * leg - 0.09, 0.05, sz * leg - 0.09), (sx * leg + 0.09, base, sz * leg + 0.09), "iron", skip="tb")
            p.box((sx * leg - 0.22, 0.0, sz * leg - 0.22), (sx * leg + 0.22, 0.05, sz * leg + 0.22), "iron", skip="b")
    for a, b in (((-leg, -leg), (leg, -leg)), ((leg, -leg), (leg, leg)), ((leg, leg), (-leg, leg)), ((-leg, leg), (-leg, -leg))):
        p.bar((a[0], 0.35, a[1]), (b[0], base - 0.25, b[1]), 0.05, "iron")
        p.bar((b[0], 0.35, b[1]), (a[0], base - 0.25, a[1]), 0.05, "iron")
        p.bar((a[0], base - 0.12, a[1]), (b[0], base - 0.12, b[1]), 0.12, "iron", h=0.22)
    for i in range(7):  # joists under the floor
        z = -1.5 + i * 0.5
        w = math.sqrt(max(0.0, (r + 0.05) ** 2 - z * z))
        p.box((-w, base, z - 0.07), (w, base + 0.20, z + 0.07), "staves", skip="", v0=0.08, v1=0.18)
    y = base + 0.20
    p.lathe([(0.0, y + 0.02), (r + 0.02, y)][::-1], 24, "staves", v=[0.10, 0.18][::-1], around=10.667)
    p.lathe([(r + 0.03, y), (r, y + high)], 24, "staves", v=[1.0, 0.0], around=10.667)
    # roof: two flat cones of boards, an eave with a dark underside, a cap and a hatch
    e = y + high
    p.lathe([(r - 0.05, e - 0.02), (r + 0.20, e - 0.05)], 24, "iron")
    p.lathe([(r + 0.20, e - 0.05), (r + 0.20, e + 0.03)], 24, "steel")
    p.lathe([(r + 0.20, e + 0.03), (0.22, e + 1.02)], 24, "steel", smooth=False)
    p.lathe([(0.24, e + 0.98), (0.24, e + 1.12), (0.0, e + 1.24)], 8, "steel")
    p.box((0.55, e + 0.36, 0.55), (1.05, e + 0.80, 1.05), "steel", skip="b")
    # pipe in the middle, ladder up the side
    p.lathe([(0.16, 0.0), (0.16, base)], 8, "iron")
    for x in (-0.20, 0.20):
        p.bar((x, 0.0, r + 0.22), (x, e + 0.30, r + 0.22), 0.035, "iron")
    for i in range(20):
        p.bar((-0.20, 0.35 + i * 0.32, r + 0.22), (0.20, 0.35 + i * 0.32, r + 0.22), 0.022, "iron", sides=3)
    return p


CORNICE = [(0.0, 0.0), (0.05, 0.0), (0.05, 0.10), (0.10, 0.13), (0.10, 0.17), (0.06, 0.17), (0.06, 0.60),
           (0.13, 0.66), (0.18, 0.74), (0.74, 0.80), (0.74, 0.92), (0.79, 0.97), (0.86, 1.06), (0.86, 1.13), (0.0, 1.18)]
CORNICE_BANDS = ["paint", "paint", "paint", "paint", "paint", "frieze", "paint", "paint", "paint", "paint", "paint", "paint", "paint", "steel"]


def _bracket(p, x, w):
    """A scrolled bracket under the overhang."""
    side = [(0.06, 0.24), (0.15, 0.22), (0.22, 0.34), (0.26, 0.52), (0.42, 0.64), (0.64, 0.68), (0.66, 0.79), (0.06, 0.79)]
    n = len(side)
    for i in range(n - 1):
        if side[i + 1][1] == 0.79 and i > 4 and side[i][0] > 0.6 and side[i + 1][0] < 0.1:
            continue
        (o0, y0), (o1, y1) = side[i], side[i + 1]
        p.quad((x - w / 2, y0, o0), (x + w / 2, y0, o0), (x + w / 2, y1, o1), (x - w / 2, y1, o1), "paint")
    for s in (-1, 1):
        for tri in ((0, 1, 2), (0, 2, 3), (0, 3, 7), (7, 3, 4), (7, 4, 5), (7, 5, 6)):
            pts = [V((x + s * w / 2, side[i][1], side[i][0])) for i in tri]
            n_ = (pts[1] - pts[0]).cross(pts[2] - pts[0])
            if n_.x * s < 0:
                pts = pts[::-1]
            p.face(pts, [p.uv("paint", q.z + 0.4, 0.25 + 0.5 * q.y) for q in pts])


def cornice():
    """1.2 m of a pressed tin and wood cornice, 0.86 m deep."""
    p = Piece("cornice", 200, wall=True)
    p.tint = 1.0
    p.moulding(CORNICE, -0.6, 0.6, CORNICE_BANDS)
    _bracket(p, 0.0, 0.17)
    for i in range(6):
        x = -0.5 + i * 0.2
        if abs(x) > 0.05:
            p.box((x - 0.055, 0.665, 0.12), (x + 0.055, 0.755, 0.24), "paint", skip="fbt")
    return p


def cornice_corner():
    p = Piece("cornice_corner", 200, wall=False)
    p.tint = 1.0
    p.moulding(CORNICE, 0, 0, CORNICE_BANDS, corner=1)
    return p


def awning():
    """Striped cloth on a steel frame, drawn 3.6 m wide; its back edge hangs at y = 0."""
    p = Piece("awning", 170, wall=True)
    n, w = 12, 3.6
    prof = [(0.03, 0.0), (0.48, -0.10), (0.95, -0.27), (1.32, -0.50)]
    for i in range(n):
        x0, x1 = -w / 2 + w * i / n, -w / 2 + w * (i + 1) / n
        p.tint = 1.0 if i % 2 == 0 else 0.0
        for j in range(3):
            (o0, y0), (o1, y1) = prof[j + 1], prof[j]
            p.quad((x0, y0, o0), (x1, y0, o0), (x1, y1, o1), (x0, y1, o1), "cloth")
        # the hanging edge, cut round
        xm = (x0 + x1) / 2
        o, y = prof[3]
        p.quad((x0, y - 0.15, o), (x1, y - 0.15, o), (x1, y, o), (x0, y, o), "cloth")
        p.face([V((x0, y - 0.15, o)), V((xm, y - 0.25, o)), V((x1, y - 0.15, o))], [p.uv("cloth", x0, 0.5), p.uv("cloth", xm, 0.7), p.uv("cloth", x1, 0.5)])
        # from below: the same cloth with the light coming through
        p.glow = 0.12
        p.quad((x1, prof[3][1] - 0.012, prof[3][0]), (x0, prof[3][1] - 0.012, prof[3][0]), (x0, -0.012, 0.03), (x1, -0.012, 0.03), "cloth")
        p.glow = 0.0
    p.tint = 1.0
    for s in (-1, 1):
        x = s * w / 2
        for a, b, c in (((0.03, 0.0), (0.03, -0.50), (0.48, -0.10)), ((0.48, -0.10), (0.03, -0.50), (0.95, -0.27)), ((0.95, -0.27), (0.03, -0.50), (1.32, -0.50))):
            pts = [V((x, q[1], q[0])) for q in (a, b, c)]
            if (pts[1] - pts[0]).cross(pts[2] - pts[0]).x * s < 0:
                pts = pts[::-1]
            p.face(pts, [p.uv("cloth", q.z, 0.2 - q.y) for q in pts])
    return p


def shutter_box():
    """The box a roller shutter winds into, with its side rails, drawn 3.6 m wide; its top is at y = 0."""
    p = Piece("shutter_box", 60, wall=True)
    w = 1.8
    p.tint = 1.0
    p.box((-w, -0.30, 0.0), (w, 0.0, 0.26), "paint", skip="f")
    p.box((-w + 0.05, -0.42, 0.06), (w - 0.05, -0.30, 0.10), "roller", skip="ft")
    p.tint = 0.0
    for s in (-1, 1):
        p.box((s * (w - 0.04) - 0.04, -2.95, 0.0), (s * (w - 0.04) + 0.04, -0.30, 0.09), "steel", skip="ftb")
    return p


def ac_unit():
    """A window air conditioner. Its foot is on the sill at y = 0."""
    p = Piece("ac_unit", 60, wall=True)
    p.box((-0.31, 0.02, -0.10), (0.31, 0.44, 0.42), "steel", skip="fnb")
    p.quad((-0.31, 0.02, 0.42), (0.31, 0.02, 0.42), (0.31, 0.44, 0.42), (-0.31, 0.44, 0.42), "grille", v0=0.0, v1=1.0, u0=0.0)
    p.quad((-0.31, 0.02, -0.10), (0.31, 0.02, -0.10), (0.31, 0.02, 0.42), (-0.31, 0.02, 0.42), "steel")
    for x in (-0.24, 0.24):
        p.bar((x, -0.30, 0.01), (x, 0.0, 0.34), 0.03, "steel", sides=3)
    p.tint = 0.0
    p.box((-0.60, 0.02, -0.06), (-0.31, 0.44, -0.02), "steel", skip="flbt")
    p.box((0.31, 0.02, -0.06), (0.60, 0.44, -0.02), "steel", skip="frbt")
    return p


def _sign_face(p, x0, x1, y0, y1, z=None, x=None, s=1):
    """One upright sign from the sign sheet (UV 0..1 inside its cell)."""
    p.special = 0.5
    t = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]
    if x is None:
        p.face([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], t)
    elif s > 0:
        p.face([(x, y0, x1), (x, y0, x0), (x, y1, x0), (x, y1, x1)], t)
    else:
        p.face([(x, y0, x0), (x, y0, x1), (x, y1, x1), (x, y1, x0)], t)
    p.special = 1.0


def blade_sign():
    """Upright double-sided sign, 0.8 by 6.4 m, on two brackets. y = 0 is its lower edge."""
    p = Piece("blade_sign", 120, wall=True)
    z0, z1, h = 0.30, 1.16, 6.46
    p.tint = 1.0
    p.box((-0.11, -0.03, z0), (0.11, h, z1), "paint", skip="lr")
    p.tint = 0.0
    for s in (-1, 1):
        x = s * 0.11
        p.tint = 1.0
        for a, b in (((z0, -0.03), (z0 + 0.03, h)), ((z1 - 0.03, -0.03), (z1, h))):
            lo, hi = min(x, x + s * 0.03), max(x, x + s * 0.03)
            p.box((lo, a[1], a[0]), (hi, b[1], b[0]), "paint", skip="tb" + ("l" if s > 0 else "r"))
        p.tint = 0.0
        _sign_face(p, z0 + 0.03, z1 - 0.03, 0.0, 6.4, x=x + s * 0.004, s=s)
    for y in (0.55, h - 0.6):
        p.bar((0, y, 0.0), (0, y, z0), 0.07, "iron", h=0.10)
        p.box((-0.14, y - 0.18, 0.0), (0.14, y + 0.18, 0.03), "iron", skip="f")
    p.bar((0, h + 0.55, 0.02), (0, h, 0.8), 0.03, "iron", sides=3)
    return p


MIDTOWN = [fire_escape, fire_escape_low, fire_escape_top, water_tank, cornice, cornice_corner, awning, shutter_box, ac_unit, blade_sign]

# ------------------------------------------------------------------ South Beach

ROUND = 1.8  # radius of the round corners (DistrictLook.CORNER)
LEDGE = [(0.0, 0.0), (0.47, 0.0), (0.53, 0.03), (0.55, 0.07), (0.53, 0.11), (0.47, 0.14), (0.0, 0.17)]


def eyebrow():
    """One metre of the thin ledge that shades a row of windows. Its underside is at y = 0."""
    p = Piece("eyebrow", 40, wall=True)
    p.tint = 1.0
    n = [V((0, -1, 0)), V((0, -0.8, 0.6)), V((0, -0.3, 1)), V((0, 0.3, 1)), V((0, 0.8, 0.6)), V((0, 1, 0.1))]
    for j in range(6):
        (o0, y0), (o1, y1) = LEDGE[j], LEDGE[j + 1]
        na = nb = n[j]
        if 0 < j < 5:
            na, nb = (n[j - 1] + n[j]) / 2, (n[j] + n[j + 1]) / 2
        p.quad((-0.5, y0, o0), (0.5, y0, o0), (0.5, y1, o1), (-0.5, y1, o1), "stucco", normals=[na, na, nb, nb])
    return p


def eyebrow_corner():
    """The same ledge round a corner of 1.8 m radius. Its middle point is the corner's centre."""
    p = Piece("eyebrow_corner", 130)
    p.tint = 1.0
    p.lathe([(ROUND + o, y) for o, y in LEDGE], 9, "stucco", a1=math.pi / 2, smooth=True)
    return p


def _arc_wall(p, r, y0, y1, band, segs=9, v=None, smooth=True):
    p.lathe([(r, y0), (r, y1)], segs, band, a1=math.pi / 2, v=v, smooth=smooth)


def deco_corner():
    """One storey (3.3 m) of a round corner: a ribbon of glass bricks in a white frame, wall above and below."""
    p = Piece("deco_corner", 200)
    R = ROUND
    p.tint = 1.0
    _arc_wall(p, R, 0.0, 0.85, "stucco")
    _arc_wall(p, R, 2.40, 3.30, "stucco")
    p.tint = 0.0
    p.lathe([(R, 0.85), (R + 0.05, 0.85), (R + 0.05, 0.95), (R - 0.06, 0.95)], 9, "stucco", a1=math.pi / 2, smooth=True)
    p.lathe([(R - 0.06, 2.32), (R + 0.03, 2.32), (R + 0.03, 2.40), (R, 2.40)], 9, "stucco", a1=math.pi / 2, smooth=True)
    p.glow = 0.30
    a = 0.10
    for k in range(2):  # two and a bit courses of 0.6 m bricks, all the way round but for the posts
        y0, y1 = 0.95 + k * 0.685, 0.95 + (k + 1) * 0.685
        p.lathe([(R - 0.06, y0), (R - 0.06, y1)], 9, "glassbrick", a0=a, a1=math.pi / 2 - a, v=[1.0, 0.0])
    p.glow = 0.0
    for t0, t1 in ((0.0, a), (math.pi / 2 - a, math.pi / 2)):
        p.lathe([(R, 0.95), (R, 2.32)], 1, "stucco", a0=t0, a1=t1)
    return p


def deco_corner_top():
    """The roof edge over a round corner: a metre of wall, a coping, and the bit of flat roof inside it."""
    p = Piece("deco_corner_top", 120)
    R = ROUND
    p.tint = 1.0
    _arc_wall(p, R, 0.0, 0.90, "stucco")
    p.tint = 0.0
    p.lathe([(R, 0.90), (R + 0.08, 0.90), (R + 0.08, 1.0), (R - 0.22, 1.0), (R - 0.22, 0.97)], 9, "stucco", a1=math.pi / 2, smooth=False)
    p.lathe([(R - 0.22, 0.97), (0.0, 0.97)], 9, "stone", a1=math.pi / 2, smooth=False)
    return p


FIN = [(0.76, 0.34), (0.60, 0.52), (0.42, 0.70)]  # half width, how far out: three steps, the front one carries the name


def deco_fin():
    """One metre of the hotel's tall fin; stretched to the building's height."""
    p = Piece("deco_fin", 60, wall=True)
    back = 0.0
    for i, (w, o) in enumerate(FIN):
        p.tint = 1.0 if i == 1 else 0.0
        for s in (-1, 1):
            x = s * w
            q = [(x, 0.0, o), (x, 0.0, back), (x, 1.0, back), (x, 1.0, o)]
            p.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "stucco")
            if i < 2:
                nw = FIN[i + 1][0]
                a, b = (s * nw, x) if s > 0 else (x, s * nw)
                p.quad((a, 0.0, o), (b, 0.0, o), (b, 1.0, o), (a, 1.0, o), "stucco")
        back = o
    p.tint = 0.0
    p.quad((-0.42, 0.0, 0.70), (0.42, 0.0, 0.70), (0.42, 1.0, 0.70), (-0.42, 1.0, 0.70), "stucco")
    return p


def deco_fin_top():
    """The stepped head of the fin above the roof, with its mast, and the same from behind."""
    p = Piece("deco_fin_top", 400, ground=-0.9)
    p.tint = 0.0
    p.box((-0.76, -1.2, -0.30), (0.76, 0.05, 0.34), "stucco", skip="b")
    p.tint = 1.0
    p.box((-0.60, -1.2, -0.22), (0.60, 0.60, 0.52), "stucco", skip="b")
    p.tint = 0.0
    p.box((-0.42, -1.2, -0.16), (0.42, 1.10, 0.70), "stucco", skip="b")
    p.tint = 1.0
    p.box((-0.27, 1.10, -0.10), (0.27, 1.65, 0.62), "stucco", skip="b")
    p.tint = 0.0
    p.box((-0.15, 1.65, -0.04), (0.15, 2.15, 0.54), "stucco", skip="b")
    for i in range(3):  # three lines round the head
        y = 0.98 - i * 0.11
        p.tint = 1.0
        p.box((-0.445, y, -0.18), (0.445, y + 0.045, 0.725), "stucco", skip="")
    p.tint = 0.0
    p.lathe([(0.05, 2.15), (0.03, 3.15)], 6, "steel", centre=(0, 0, 0.25))
    p.lathe([(0.0, 3.10), (0.10, 3.16), (0.10, 3.26), (0.0, 3.32)], 8, "bronze", centre=(0, 0, 0.25))
    # the underside, where the fin starts over the door, is drawn by deco_fin_foot
    return p


def deco_fin_foot():
    """The rounded foot of the fin over the hotel door."""
    p = Piece("deco_fin_foot", 80, wall=True)
    for i, (w, o) in enumerate(FIN):
        p.tint = 1.0 if i == 1 else 0.0
        y = -0.10 * i
        p.quad((-w, y, 0.0), (w, y, 0.0), (w, y, o), (-w, y, o), "stucco")
        if i:
            for s in (-1, 1):
                q = [(s * w, y, o), (s * w, y, 0.0), (s * w, 0.0, 0.0), (s * w, 0.0, o)]
                p.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "stucco")
            p.quad((-w, y, o), (w, y, o), (w, 0.0, o), (-w, 0.0, o), "stucco")
    return p


def fin_sign():
    """The hotel's name, 0.8 by 6.4 m, on the front of the fin. y = 0 is its lower edge."""
    p = Piece("fin_sign", 20, wall=True)
    p.tint = 1.0
    _sign_face(p, -0.40, 0.40, 0.0, 6.4, z=0.712)
    p.tint = 0.0
    for s in (-1, 1):
        p.box((s * 0.41 - 0.012, -0.02, 0.70), (s * 0.41 + 0.012, 6.42, 0.735), "steel", skip="tbf")
    return p


def deco_crest():
    """The stepped middle of the roof edge, 6 m wide, with three portholes."""
    p = Piece("deco_crest", 260, ground=-0.1)
    d0, d1 = -0.28, 0.0
    steps = [(3.0, 0.0, 0.42), (2.2, 0.42, 0.84), (1.4, 0.84, 1.26)]
    for w, y0, y1 in steps:
        p.tint = 1.0
        p.box((-w, y0, d0), (w, y1, d1), "stucco", skip="bt")
        p.tint = 0.0
        p.box((-w - 0.05, y1 - 0.02, d0 - 0.05), (w + 0.05, y1 + 0.07, d1 + 0.05), "stucco")
    for x in (-2.25, 2.25):
        for y in (0.13, 0.25):
            p.tint = 0.0
            p.box((x - 0.55, y, d1), (x + 0.55, y + 0.05, d1 + 0.03), "stucco", skip="f")
    return p


def porthole():
    """A round window in a raised frame, 0.9 m across. Its middle is y = 0."""
    p = Piece("porthole", 130, wall=True)
    r, n = 0.45, 14
    ring = [(r + 0.10, 0.0), (r + 0.10, 0.06), (r + 0.02, 0.09), (r - 0.04, 0.03)]

    def at(rad, z, t):
        return V((math.sin(t) * rad, math.cos(t) * rad, z))
    for i in range(n):
        t0, t1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        for j in range(3):
            (r0, z0), (r1, z1) = ring[j], ring[j + 1]
            p.quad(at(r0, z0, t1), at(r0, z0, t0), at(r1, z1, t0), at(r1, z1, t1), "stucco")
        p.glow = 0.30
        pts = [V((0, 0, 0.012)), at(r - 0.04, 0.012, t1), at(r - 0.04, 0.012, t0)]
        p.face(pts, [p.uv("glassbrick", q.x + 1.0, 0.5 + q.y) for q in pts])
        p.glow = 0.0
    return p


PORCH_W, PORCH_D = 3.0, 2.4


def _porch(p, door):
    w, d = PORCH_W / 2, PORCH_D
    p.box((-w, 0.0, 0.0), (w, 0.12, d), "terrazzo", skip="fblr")
    p.box((-w, 0.0, d), (w, 0.12, d + 0.03), "stone", skip="fblr")
    # the roof: thin, with a round nose and a coloured line
    y = 2.72
    p.quad((-w, y, 0.0), (w, y, 0.0), (w, y, d + 0.10), (-w, y, d + 0.10), "stucco")
    p.quad((-w, y + 0.24, d + 0.10), (w, y + 0.24, d + 0.10), (w, y + 0.28, 0.0), (-w, y + 0.28, 0.0), "stucco")
    for (o0, y0), (o1, y1), t in (((0.10, 0.0), (0.18, 0.05), 0.0), ((0.18, 0.05), (0.20, 0.09), 0.0), ((0.20, 0.09), (0.20, 0.15), 1.0), ((0.20, 0.15), (0.18, 0.19), 0.0), ((0.18, 0.19), (0.10, 0.24), 0.0)):
        p.tint = t
        p.quad((-w, y + y0, d + o0), (w, y + y0, d + o0), (w, y + y1, d + o1), (-w, y + y1, d + o1), "stucco")
    p.tint = 0.0
    p.glow = 0.55  # round lamps set into the ceiling
    for x in (-0.75, 0.75):
        p.lathe([(0.12, y - 0.012), (0.0, y - 0.018)][::-1], 8, "stucco", centre=(x, 0, 1.2))
    p.glow = 0.0
    # one thin column at the left edge of every bay
    x = -w
    z = d - 0.16
    p.lathe([(0.13, 0.12), (0.13, 0.20), (0.075, 0.24), (0.065, y - 0.16), (0.11, y - 0.08), (0.14, y)], 10, "stucco", centre=(x, 0, z))
    if not door:  # pipe railing
        for h, r in ((0.95, 0.045), (0.66, 0.03), (0.40, 0.03)):
            p.bar((-w, h, z), (w, h, z), r, "steel")
        for xx in (-0.5, 0.5):
            p.bar((xx, 0.12, z), (xx, 0.95, z), 0.03, "steel")


def deco_porch():
    """A 3 m bay of the raised porch in front of a hotel: terrazzo floor, thin column, railing, flat roof."""
    p = Piece("deco_porch", 600, wall=True)
    _porch(p, False)
    return p


def deco_porch_open():
    """The bay in front of a door: no railing."""
    p = Piece("deco_porch_open", 600, wall=True)
    _porch(p, True)
    return p


def _both(p, a, b, c, d, band, **kw):
    """A quad seen from either side."""
    p.quad(a, b, c, d, band, **kw)
    p.quad(b, a, d, c, band, **kw)


def deco_column():
    """The last thin column of the porch."""
    p = Piece("deco_column", 130, wall=True)
    y = 2.72
    p.lathe([(0.13, 0.12), (0.13, 0.20), (0.075, 0.24), (0.065, y - 0.16), (0.11, y - 0.08), (0.14, y)], 10, "stucco", centre=(0, 0, PORCH_D - 0.16))
    return p


def deco_porch_side():
    """Closes the porch on either end: the side railing and the edges of floor and roof."""
    p = Piece("deco_porch_side", 60, wall=True)
    d, y = PORCH_D, 2.72
    for h, r in ((0.95, 0.045), (0.66, 0.03), (0.40, 0.03)):
        p.bar((0, h, 0.0), (0, h, d - 0.16), r, "steel")
    _both(p, (0.0, 0.0, d + 0.03), (0.0, 0.0, 0.0), (0.0, 0.12, 0.0), (0.0, 0.12, d + 0.03), "stone")
    _both(p, (0.0, y, d + 0.10), (0.0, y, 0.0), (0.0, y + 0.28, 0.0), (0.0, y + 0.24, d + 0.10), "stucco")
    _both(p, (0.0, y + 0.05, d + 0.18), (0.0, y, d + 0.10), (0.0, y + 0.24, d + 0.10), (0.0, y + 0.19, d + 0.18), "stucco")
    return p


SOUTH_BEACH = [eyebrow, eyebrow_corner, deco_corner, deco_corner_top, deco_fin, deco_fin_top, deco_fin_foot, fin_sign, deco_crest, porthole, deco_porch, deco_porch_open, deco_column, deco_porch_side]

# ------------------------------------------------------------------ Downtown

def canopy_long():
    """4 m of a thin bronze and glass canopy over tall shop windows. Its underside is at y = 0."""
    p = Piece("canopy_long", 200, wall=True)
    w, d = 2.0, 2.3
    p.box((-w, 0.0, 0.0), (w, 0.20, d), "bronze", skip="flrtb")
    p.box((-w, 0.05, d), (w, 0.15, d + 0.05), "bronze", skip="flr")
    p.quad((-w, 0.0, 0.0), (w, 0.0, 0.0), (w, 0.0, d), (-w, 0.0, d), "stucco")
    p.quad((-w, 0.20, d), (w, 0.20, d), (w, 0.22, 0.0), (-w, 0.22, 0.0), "steel")
    for x in (-w + 0.04, 0.0, w - 0.04):
        p.bar((x, -0.03, 0.05), (x, -0.03, d), 0.07, "bronze", h=0.06)
    p.glow = 0.55
    for x in (-1.45, -0.55, 0.55, 1.45):
        for z in (0.75, 1.65):
            p.quad((x - 0.12, -0.006, z - 0.12), (x + 0.12, -0.006, z - 0.12), (x + 0.12, -0.006, z + 0.12), (x - 0.12, -0.006, z + 0.12), "stucco")
    p.glow = 0.0
    for x in (-1.2, 1.2):  # rods to the wall
        p.bar((x, 0.2, d - 0.25), (x, 1.75, 0.02), 0.035, "bronze")
        p.box((x - 0.10, 1.60, 0.0), (x + 0.10, 1.90, 0.04), "bronze", skip="f")
    for s in (-1, 1):  # ends
        q = [(s * w, 0.0, d), (s * w, 0.0, 0.0), (s * w, 0.22, 0.0), (s * w, 0.20, d)]
        p.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "bronze")
    return p


def door_canopy():
    """The cloth canopy a doorman stands under: from the door out over the pavement on brass posts."""
    p = Piece("door_canopy", 260, wall=True)
    w, d, y0, rise, n = 1.25, 3.2, 2.62, 0.55, 8
    p.tint = 1.0
    pts = [(-w, 0.0)] + [(-w * math.cos(math.pi * i / n), rise * math.sin(math.pi * i / n)) for i in range(1, n)] + [(w, 0.0)]
    for i in range(n):
        (x0, a0), (x1, a1) = pts[i], pts[i + 1]
        n0, n1 = V((x0 / w, a0 / rise + 0.15, 0)).normalized(), V((x1 / w, a1 / rise + 0.15, 0)).normalized()
        p.quad((x0, y0 + a0, 0.05), (x0, y0 + a0, d), (x1, y0 + a1, d), (x1, y0 + a1, 0.05), "cloth", normals=[n0, n0, n1, n1])
        p.glow = 0.12
        p.quad((x0, y0 + a0 - 0.012, d), (x0, y0 + a0 - 0.012, 0.05), (x1, y0 + a1 - 0.012, 0.05), (x1, y0 + a1 - 0.012, d), "cloth")
        p.glow = 0.0
        if 0 < i < n - 0:
            p.face([V((0, y0, d)), V((x1, y0 + a1, d)), V((x0, y0 + a0, d))], [p.uv("cloth", q, 0.5) for q in (0.0, x1, x0)])
        else:
            p.face([V((0, y0, d)), V((x1, y0 + a1, d)), V((x0, y0 + a0, d))], [p.uv("cloth", q, 0.5) for q in (0.0, x1, x0)])
    for s in (-1, 1):  # the hanging edge down both sides and across the front
        x = s * w
        q = [(x, y0 - 0.26, d), (x, y0 - 0.26, 0.05), (x, y0, 0.05), (x, y0, d)]
        p.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "cloth")
        p.quad(*(q if s < 0 else [q[1], q[0], q[3], q[2]]), "cloth")
    p.quad((-w, y0 - 0.26, d + 0.005), (w, y0 - 0.26, d + 0.005), (w, y0, d + 0.005), (-w, y0, d + 0.005), "cloth")
    p.tint = 0.0
    p.quad((-w, y0 - 0.26, d + 0.012), (w, y0 - 0.26, d + 0.012), (w, y0 - 0.235, d + 0.012), (-w, y0 - 0.235, d + 0.012), "bronze")
    for s in (-1, 1):
        x = s * (w - 0.06)
        for z in (d - 0.08, d - 1.6):
            p.lathe([(0.09, 0.0), (0.09, 0.06), (0.030, 0.09), (0.030, y0)], 6, "bronze", centre=(x, 0, z))
    return p


def flagpole():
    """A pole that leans out from the wall with a flag of our own: two fields in the building's colour."""
    p = Piece("flagpole", 150, wall=True)
    a, b = V((0, 0, 0.0)), V((0, 2.35, 2.35))
    p.bar(a, b, 0.07, "steel", sides=6)
    p.box((-0.12, -0.18, 0.0), (0.12, 0.18, 0.06), "bronze", skip="f")
    p.lathe([(0.0, 0.0), (0.09, 0.06), (0.09, 0.12), (0.0, 0.18)], 6, "bronze", centre=b)
    # the flag hangs from the pole's outer half; it moves in the wind (alpha 0, UV2.x = how far from the pole)
    top0, top1 = a.lerp(b, 0.36), a.lerp(b, 0.96)
    n, m = 6, 4
    p.special = 0.0

    def at(i, j):
        e = top0.lerp(top1, i / n)
        drop = 1.75 * j / m
        return V((0.10 * math.sin(i * 1.1 + j * 0.9) * (j / m), e.y - drop - 0.03, e.z + 0.05 * math.sin(j * 1.7)))
    for i in range(n):
        for j in range(m):
            p.tint = 1.0 if j >= 2 else 0.0
            q = [at(i, j + 1), at(i + 1, j + 1), at(i + 1, j), at(i, j)]
            uv = [p.uv("cloth", v.z, 0.1 + 0.8 * (v.y % 0.4)) for v in q]
            p.face(q[::-1], uv[::-1])
            p.face(q, uv)
    p.special = 1.0
    return p


def tower_crown():
    """The stepped head of a 1930s stone tower, drawn on a 10 by 10 m roof: three steps, ribs, a copper cap."""
    p = Piece("tower_crown", 600, ground=0.0)
    y = 0.0
    for half, high in ((3.9, 2.6), (2.9, 2.4), (2.0, 2.0)):
        p.tint = 1.0
        p.box((-half, y, -half), (half, y + high, half), "stone", skip="bt")
        p.quad((-half, y + high, half), (half, y + high, half), (half, y + high, -half), (-half, y + high, -half), "stone")
        for turn in range(4):
            c, s = [(1, 0), (0, 1), (-1, 0), (0, -1)][turn]

            def R(x, yy, z):
                return V((c * x + s * z, yy, -s * x + c * z))
            k = 5 if half > 2.5 else 3
            for i in range(k):  # tall slots that are lit at night, between ribs
                x = (i - (k - 1) / 2) * (half * 1.7 / k)
                w = half * 0.42 / k
                p.tint, p.glow = 0.0, 0.42
                p.quad(R(x - w, y + 0.45, half + 0.012), R(x + w, y + 0.45, half + 0.012), R(x + w, y + high - 0.40, half + 0.012), R(x - w, y + high - 0.40, half + 0.012), "glassbrick", v0=0.0, v1=1.0)
                p.tint, p.glow = 1.0, 0.0
            for x in (-half + 0.18, half - 0.18):  # corner piers with a point
                a, b, t = R(x - 0.18, y, half + 0.12), R(x + 0.18, y, half + 0.12), R(x, y + high + 0.75, half - 0.02)
                p.quad(a, b, b + V((0, high + 0.25, 0)), a + V((0, high + 0.25, 0)), "stone")
                p.face([a + V((0, high + 0.25, 0)), b + V((0, high + 0.25, 0)), t], [p.uv("stone", 0, .5), p.uv("stone", .3, .5), p.uv("stone", .15, .1)])
                bk0, bk1 = R(x - 0.18, y, half - 0.2), R(x + 0.18, y, half - 0.2)
                p.quad(b, bk1, bk1 + V((0, high + 0.25, 0)), b + V((0, high + 0.25, 0)), "stone")
                p.quad(bk0, a, a + V((0, high + 0.25, 0)), bk0 + V((0, high + 0.25, 0)), "stone")
        p.tint = 0.0
        p.box((-half - 0.09, y + high - 0.22, -half - 0.09), (half + 0.09, y + high + 0.03, half + 0.09), "stone", skip="b")
        y += high
    # copper roof: a steep eight-sided cap and a mast
    p.lathe([(1.75, y), (1.15, y + 1.7), (0.35, y + 3.6), (0.12, y + 4.1)], 8, "copper", smooth=False)
    p.lathe([(0.09, y + 4.0), (0.04, y + 7.6)], 6, "steel")
    return p


def machine_room():
    """Lift room, two cooling towers and a pipe on a flat roof, 6 by 4 m."""
    p = Piece("machine_room", 260, ground=0.0)
    p.tint = 1.0
    p.box((-2.9, 0.0, -1.9), (-0.2, 2.9, 1.9), "paint", skip="b")
    p.tint = 0.0
    p.box((-3.0, 2.9, -2.0), (-0.1, 3.02, 2.0), "steel", skip="b")
    p.quad((-2.5, 0.0, 1.915), (-1.6, 0.0, 1.915), (-1.6, 2.05, 1.915), (-2.5, 2.05, 1.915), "steel")
    p.quad((-1.3, 1.5, 1.915), (-0.5, 1.5, 1.915), (-0.5, 2.3, 1.915), (-1.3, 2.3, 1.915), "grille", v0=0.0, v1=1.0, u0=0.0)
    for z in (-0.95, 0.95):
        p.box((0.45, 0.35, z - 0.85), (2.85, 1.75, z + 0.85), "grille", skip="tb", v0=0.0, v1=1.0)
        p.quad((0.45, 1.75, z + 0.85), (2.85, 1.75, z + 0.85), (2.85, 1.75, z - 0.85), (0.45, 1.75, z - 0.85), "steel")
        p.lathe([(0.66, 1.75), (0.60, 2.15), (0.52, 2.15), (0.50, 1.80)], 12, "steel", centre=(1.65, 0, z))
        p.lathe([(0.50, 1.86), (0.0, 1.88)], 12, "iron", centre=(1.65, 0, z), smooth=False)
        for x in (0.6, 2.7):
            p.box((x - 0.06, 0.0, z - 0.7), (x + 0.06, 0.35, z + 0.7), "iron", skip="tb")
    p.bar((-0.2, 0.55, 0.0), (2.6, 0.55, 0.0), 0.16, "steel", sides=6)
    return p


def mast():
    """A thin mast with a red lamp, drawn 10 m high."""
    p = Piece("mast", 90, ground=0.0)
    p.lathe([(0.17, 0.0), (0.12, 4.0), (0.07, 8.0), (0.03, 10.0)], 6, "steel")
    for t in range(3):
        a = t * 2 * math.pi / 3
        p.bar((0, 4.6, 0), (math.sin(a) * 1.6, 0.0, math.cos(a) * 1.6), 0.025, "iron", sides=3)
    p.tint = p.glow = 1.0
    p.lathe([(0.0, 9.9), (0.17, 10.05), (0.17, 10.25), (0.0, 10.4)], 6, "stucco")
    return p


DOWNTOWN = [canopy_long, door_canopy, flagpole, tower_crown, machine_room, mast]


# ------------------------------------------------------------------ Estates (Palm Beach)

RUN, RISE = 7.0, 2.75  # clay roof: from the eave in to the ridge, and up
_SLOPE = math.hypot(RUN, RISE)
_COURSES = 6  # bands of four rows of tiles


_TILES = "clay"  # the band the roof pieces take their tiles from


def _tile_strip(p, a, b, c, d, t0, t1):
    """a-b eave side, d-c ridge side; t0, t1 = where the strip starts and ends up the slope (0 to 1)."""
    y0, h, dens = skin.BANDS[_TILES]

    def uv(q, v):
        return (q * dens / skin.SIZE, 1.0 - (y0 + 2 + v * (h - 4)) / skin.HIGH)
    p.face([a[0], b[0], c[0], d[0]] if (c[0] - d[0]).length > 1e-6 else [a[0], b[0], c[0]],
           [uv(a[1], 1.0), uv(b[1], 1.0), uv(c[1], 0.0), uv(d[1], 0.0)][:4 if (c[0] - d[0]).length > 1e-6 else 3])


def _tile_ends(p, a, b, out):
    """The round ends of the lowest tiles along the eave from a to b."""
    n = int(round((b - a).length / 0.25))
    step = (b - a) / n
    up = V((0, 1, 0))
    for i in range(n):
        m = a + step * (i + 0.5) + out * 0.06 - up * 0.01
        r = step.length * 0.36
        s = step.normalized()
        ring = [m - s * r, m - s * r * 0.62 + up * r * 0.78, m + s * r * 0.62 + up * r * 0.78, m + s * r]
        p.face([ring[0], ring[3], ring[2], ring[1]], [p.uv(_TILES, 0.1, 0.05), p.uv(_TILES, 0.2, 0.05), p.uv(_TILES, 0.2, 0.02), p.uv(_TILES, 0.1, 0.02)])
        back = -out * 0.30 + up * 0.13
        p.quad(ring[1], ring[2], ring[2] + back, ring[1] + back, _TILES, v0=0.14, v1=0.22, u0=0.09)


def clay_roof_corner():
    """A quarter of a hipped clay roof. The eave corner is at 0,0,0; the roof lies in x < 0, z < 0."""
    p = Piece("clay_roof_corner", 800, ground=-0.45)
    top = V((-RUN, RISE, -RUN))
    for k in range(_COURSES):
        t0, t1 = k / _COURSES, (k + 1) / _COURSES
        # facing +z: between x = -RUN and the hip line
        a, b = V((-RUN, RISE * t0, -RUN * t0)), V((-RUN * t0, RISE * t0, -RUN * t0))
        d, c = V((-RUN, RISE * t1, -RUN * t1)), V((-RUN * t1, RISE * t1, -RUN * t1))
        _tile_strip(p, (a, a.x), (b, b.x), (c, c.x), (d, d.x), t0, t1)
        # facing +x
        a, b = V((-RUN * t0, RISE * t0, -RUN * t0)), V((-RUN * t0, RISE * t0, -RUN))
        d, c = V((-RUN * t1, RISE * t1, -RUN * t1)), V((-RUN * t1, RISE * t1, -RUN))
        _tile_strip(p, (a, -a.z), (b, -b.z), (c, -c.z), (d, -d.z), t0, t1)
    _tile_ends(p, V((-RUN, 0, 0)), V((0, 0, 0)), V((0, 0, 1)))
    _tile_ends(p, V((0, 0, 0)), V((0, 0, -RUN)), V((1, 0, 0)))
    p.bar(V((0.02, 0.06, 0.02)), top + V((0, 0.08, 0)), 0.30, _TILES, sides=6)
    _eave(p, -RUN, 0.0, corner=True)
    return p


def _eave(p, x0, x1, corner=False):
    """Fascia, wooden soffit and rafter ends under the roof edge."""
    e, dn = 0.75, 0.16
    p.quad((x0, -dn, 0.0), (x1, -dn, 0.0), (x1, 0.0, 0.0), (x0, 0.0, 0.0), "staves", v0=0.09, v1=0.16)
    p.quad((x0, -dn, -e), (x1 if not corner else x1 - e, -dn, -e), (x1, -dn, 0.0), (x0, -dn, 0.0), "staves", v0=0.22, v1=0.33)
    n = int(round((x1 - x0) / 0.7))
    for i in range(n):
        x = x0 + (i + 0.5) * (x1 - x0) / n
        if corner and x > -e:
            continue
        p.box((x - 0.05, -dn - 0.12, -e), (x + 0.05, -dn, -0.10), "staves", skip="tf", v0=0.09, v1=0.16)
    if corner:
        p.quad((0.0, -dn, 0.0), (0.0, -dn, x0), (0.0, 0.0, x0), (0.0, 0.0, 0.0), "staves", v0=0.09, v1=0.16)
        p.quad((0.0, -dn, x0), (0.0, -dn, 0.0), (-e, -dn, -e), (-e, -dn, x0), "staves", v0=0.22, v1=0.33)
        for i in range(n):
            z = x0 + (i + 0.5) * -x0 / n
            if z > -e:
                continue
            p.box((-e, -dn - 0.12, z - 0.05), (-0.10, -dn, z + 0.05), "staves", skip="tl", v0=0.09, v1=0.16)


def clay_roof_mid():
    """One metre of the long side of the roof, from the eave (y = 0, z = 0) in to the ridge."""
    p = Piece("clay_roof_mid", 140, ground=-0.45)
    for k in range(_COURSES):
        t0, t1 = k / _COURSES, (k + 1) / _COURSES
        q = [V((-0.5, RISE * t0, -RUN * t0)), V((0.5, RISE * t0, -RUN * t0)), V((0.5, RISE * t1, -RUN * t1)), V((-0.5, RISE * t1, -RUN * t1))]
        _tile_strip(p, (q[0], 0.0), (q[1], 1.0), (q[2], 1.0), (q[3], 0.0), t0, t1)
    _tile_ends(p, V((-0.5, 0, 0)), V((0.5, 0, 0)), V((0, 0, 1)))
    p.bar(V((-0.5, RISE + 0.03, -RUN)), V((0.5, RISE + 0.03, -RUN)), 0.32, _TILES, sides=6)
    _eave(p, -0.5, 0.5)
    return p


ARCH_W, ARCH_D, ARCH_H = 3.0, 2.2, 3.75


def arch_bay():
    """One bay of an arcade: a column on its left, a round arch, a tiled lean-to roof."""
    p = Piece("arch_bay", 500, wall=True, ground=0.0)
    w, d, h = ARCH_W / 2, ARCH_D, ARCH_H
    pier, r, spring, thick = 0.19, w - 0.24, 1.98, 0.34
    n = 10
    p.tint = 1.0
    arc = [(-r * math.cos(math.pi * i / n), spring + r * math.sin(math.pi * i / n)) for i in range(n + 1)]
    for z, s in ((d, 1), (d - thick, -1)):
        for i in range(n):
            (x0, y0), (x1, y1) = arc[i], arc[i + 1]
            q = [(x0, y0, z), (x1, y1, z), (x1, h - 0.45, z), (x0, h - 0.45, z)]
            p.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "stucco")
        for a, b in ((-w, -r), (r, w)):
            q = [(a, spring, z), (b, spring, z), (b, h - 0.45, z), (a, h - 0.45, z)]
            p.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "stucco")
    for i in range(n):  # inside of the arch
        (x0, y0), (x1, y1) = arc[i], arc[i + 1]
        n0, n1 = V((-x0, spring - y0, 0)), V((-x1, spring - y1, 0))
        p.quad((x1, y1, d), (x0, y0, d), (x0, y0, d - thick), (x1, y1, d - thick), "stucco", normals=[n1, n0, n0, n1])
    p.quad((-w, spring, d - thick), (-r, spring, d - thick), (-r, spring, d), (-w, spring, d), "stucco")
    p.quad((r, spring, d - thick), (w, spring, d - thick), (w, spring, d), (r, spring, d), "stucco")
    p.tint = 0.0
    z = d - thick / 2
    p.lathe([(0.24, 0.0), (0.24, 0.10), (0.17, 0.16), (0.15, 1.72), (0.19, 1.80), (0.25, 1.93)], 12, "stone", centre=(-w, 0, z))
    p.box((-w - 0.26, 1.90, z - 0.26), (-w + 0.26, spring + 0.001, z + 0.26), "stone", skip="t")
    p.quad((-w, 0.02, d + 0.12), (w, 0.02, d + 0.12), (w, 0.02, 0.0), (-w, 0.02, 0.0), "terrazzo")
    # ceiling of boards and the lean-to of tiles
    p.quad((-w, h - 0.46, 0.0), (w, h - 0.46, 0.0), (w, h - 0.46, d), (-w, h - 0.46, d), "staves", v0=0.22, v1=0.33)
    a = [V((-w, h - 0.40, d + 0.28)), V((w, h - 0.40, d + 0.28)), V((w, h + 0.42, 0.0)), V((-w, h + 0.42, 0.0))]
    m0, m1 = a[0].lerp(a[3], 0.5), a[1].lerp(a[2], 0.5)
    _tile_strip(p, (a[0], 0.0), (a[1], 3.0), (m1, 3.0), (m0, 0.0), 0, 0)
    _tile_strip(p, (m0, 0.0), (m1, 3.0), (a[2], 3.0), (a[3], 0.0), 0, 0)
    _tile_ends(p, a[0], a[1], V((0, 0, 1)))
    p.quad((-w, h - 0.52, d + 0.27), (w, h - 0.52, d + 0.27), (w, h - 0.40, d + 0.27), (-w, h - 0.40, d + 0.27), "staves", v0=0.09, v1=0.16)
    p.quad((-w, h - 0.52, d), (w, h - 0.52, d), (w, h - 0.52, d + 0.27), (-w, h - 0.52, d + 0.27), "staves", v0=0.22, v1=0.33)
    return p


def arch_side():
    """Either end of the arcade: its last column and the side arch, up to the tiled roof."""
    p = Piece("arch_side", 240, wall=True, ground=0.0)
    z = ARCH_D - 0.17
    p.lathe([(0.24, 0.0), (0.24, 0.10), (0.17, 0.16), (0.15, 1.72), (0.19, 1.80), (0.25, 1.93)], 12, "stone", centre=(0, 0, z))
    p.box((-0.26, 1.90, z - 0.26), (0.26, 1.981, z + 0.26), "stone", skip="t")
    d, h, spring, t = ARCH_D, ARCH_H, 1.98, 0.12
    r = (d - 0.34) / 2
    n = 8
    p.tint = 1.0
    arc = [(r - r * math.cos(math.pi * i / n), spring + r * math.sin(math.pi * i / n)) for i in range(n + 1)]
    for x, s in ((t, 1), (-t, -1)):
        for i in range(n):
            (z0, y0), (z1, y1) = arc[i], arc[i + 1]
            q = [(x, y1, z1), (x, y0, z0), (x, h - 0.42, z0), (x, h - 0.42, z1)]
            p.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "stucco")
        q = [(x, spring, d), (x, spring, 2 * r), (x, h - 0.42, 2 * r), (x, h - 0.42, d)]
        p.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "stucco")
        pts = [V((x, h - 0.45, d + 0.22)), V((x, h - 0.45, 0.0)), V((x, h + 0.40, 0.0))]
        uvs = [p.uv("stucco", 0.0, 0.9), p.uv("stucco", 2.2, 0.9), p.uv("stucco", 2.2, 0.1)]
        p.face(pts if s > 0 else pts[::-1], uvs if s > 0 else uvs[::-1])
    for i in range(n):  # inside of the arch
        (z0, y0), (z1, y1) = arc[i], arc[i + 1]
        n0, n1 = V((0, spring - y0, r - z0)), V((0, spring - y1, r - z1))
        p.quad((-t, y0, z0), (t, y0, z0), (t, y1, z1), (-t, y1, z1), "stucco", normals=[n0, n0, n1, n1])
    p.quad((-t, spring, 2 * r), (t, spring, 2 * r), (t, spring, d), (-t, spring, d), "stucco")
    return p


def iron_balcony():
    """A small black iron balcony with bellied bars, 2.2 m wide. Its floor is at y = 0."""
    p = Piece("iron_balcony", 500, wall=True)
    w, d = 1.10, 0.72
    p.box((-w, -0.10, 0.0), (w, 0.0, d), "stone", skip="f")
    for x in (-0.80, 0.80):  # stone brackets
        side = [(0.0, -0.10), (0.55, -0.10), (0.52, -0.18), (0.24, -0.28), (0.14, -0.46), (0.0, -0.52)]
        for i in range(1, 5):
            (o0, y0), (o1, y1) = side[i], side[i + 1]
            p.quad((x - 0.08, y1, o1), (x + 0.08, y1, o1), (x + 0.08, y0, o0), (x - 0.08, y0, o0), "stone")
        for s in (-1, 1):
            for i in range(1, 5):
                pts = [V((x + s * 0.08, side[j][1], side[j][0])) for j in (0, i, i + 1)]
                if (pts[1] - pts[0]).cross(pts[2] - pts[0]).x * s < 0:
                    pts = pts[::-1]
                p.face(pts, [p.uv("stone", q.z, 0.5 - q.y) for q in pts])
    for h, t in ((0.92, 0.045), (0.08, 0.03)):
        p.bar((-w + 0.03, h, d - 0.04), (w - 0.03, h, d - 0.04), t, "iron")
        for s in (-1, 1):
            p.bar((s * (w - 0.03), h, 0.0), (s * (w - 0.03), h, d - 0.04), t, "iron")
    belly = [(0.08, 0.0), (0.26, 0.09), (0.48, 0.05), (0.92, 0.0)]
    n = 13
    for i in range(n + 1):
        x = -w + 0.03 + (2 * w - 0.06) * i / n
        for (a, o0), (b, o1) in zip(belly, belly[1:]):
            p.bar((x, a, d - 0.04 + o0), (x, b, d - 0.04 + o1), 0.018, "iron", sides=3)
    for s in (-1, 1):
        for i in (1, 2, 3):
            z = (d - 0.04) * i / 4
            for (a, o0), (b, o1) in zip(belly, belly[1:]):
                p.bar((s * (w - 0.03 + o0), a, z), (s * (w - 0.03 + o1), b, z), 0.018, "iron", sides=3)
    return p


def shutters():
    """A pair of open shutters for a window 1.75 m wide, 1.55 m high. y = 0 is the sill."""
    p = Piece("shutters", 60, wall=True)
    p.tint = 1.0
    for s in (-1, 1):
        x0, x1 = (s * 0.93, s * 1.43) if s > 0 else (-1.43, -0.93)
        p.quad((x0, 0.0, 0.07), (x1, 0.0, 0.07), (x1, 1.55, 0.07), (x0, 1.55, 0.07), "louvre", v0=0.0, v1=1.0, u0=0.0)
        p.box((x0, 0.0, 0.0), (x1, 1.55, 0.07), "paint", skip="nf")
        p.tint = 0.0
        for y in (0.18, 1.34):
            xh = s * 0.93
            p.box((xh - 0.05, y, 0.0), (xh + 0.05, y + 0.03, 0.09), "iron", skip="flr")
        p.tint = 1.0
    return p


def lantern():
    """A wall lantern on a curled arm. y = 0 is the middle of its plate."""
    p = Piece("lantern", 120, wall=True)
    p.box((-0.06, -0.16, 0.0), (0.06, 0.16, 0.025), "iron", skip="fb")
    for a, b in (((0, 0.05, 0.02), (0, 0.20, 0.12)), ((0, 0.20, 0.12), (0, 0.20, 0.26))):
        p.bar(a, b, 0.022, "iron")
    c = (0, 0, 0.26)
    p.lathe([(0.0, 0.19), (0.05, 0.17), (0.14, 0.07)][::-1], 6, "iron", centre=c, smooth=False)
    p.glow = 0.55
    p.lathe([(0.075, -0.26), (0.115, 0.07)], 6, "stucco", centre=c, smooth=False)
    p.glow = 0.0
    p.lathe([(0.0, -0.33), (0.085, -0.26), (0.085, -0.24), (0.07, -0.24)], 6, "iron", centre=c, smooth=False)
    for i in range(6):
        t = (i + 0.0) * math.pi / 3
        p.bar((math.sin(t) * 0.080, -0.26, 0.26 + math.cos(t) * 0.080), (math.sin(t) * 0.122, 0.07, 0.26 + math.cos(t) * 0.122), 0.012, "iron", sides=3)
    return p


def hedge_pot():
    """A clipped ball of box on a stem over a cube of it, in a clay pot, 1.75 m tall."""
    p = Piece("hedge_pot", 200, ground=0.0)
    p.tint = 1.0
    p.lathe([(0.23, 0.0), (0.31, 0.46), (0.35, 0.48), (0.35, 0.56), (0.28, 0.54)], 9, "stucco")
    p.tint = 0.0
    prof = [(0.29, 0.52), (0.38, 0.66), (0.33, 0.82), (0.13, 0.96), (0.29, 1.10), (0.38, 1.30), (0.31, 1.56), (0.0, 1.74)]
    p.lathe(prof, 9, "hedge")
    return p


def chimney():
    p = Piece("chimney", 150, ground=0.0)
    p.tint = 1.0
    p.box((-0.55, -1.6, -0.38), (0.55, 1.5, 0.38), "stucco", skip="tb")
    p.tint = 0.0
    p.box((-0.63, 1.28, -0.46), (0.63, 1.38, 0.46), "stone", skip="")
    p.box((-0.60, 1.5, -0.43), (0.60, 1.60, 0.43), "stone", skip="")
    for x in (-0.27, 0.27):
        p.lathe([(0.13, 1.60), (0.10, 1.95), (0.14, 1.98), (0.14, 2.04), (0.0, 2.04)], 8, "clay", centre=(x, 0, 0), v=[0.14, 0.05, 0.04, 0.03, 0.02])
    return p


# ------------------------------------------------------------------ Neon strip, Old Town, Harbor, Suburbs

def sign_panel():
    """A flat upright sign in a deep steel box on the front of a tower, 0.8 by 6.4 m. y = 0 is its lower edge."""
    p = Piece("sign_panel", 110, wall=True)
    z, h = 0.42, 6.46
    p.box((-0.44, -0.06, 0.10), (0.44, h, z - 0.05), "steel", skip="nf")
    p.tint = 1.0
    for lo, hi in (((-0.44, -0.06), (-0.40, h)), ((0.40, -0.06), (0.44, h)), ((-0.40, -0.06), (0.40, 0.0)), ((-0.40, 6.40), (0.40, h))):
        p.box((lo[0], lo[1], z - 0.05), (hi[0], hi[1], z + 0.02), "paint", skip="f")
    _sign_face(p, -0.40, 0.40, 0.0, 6.4, z=z)
    p.tint = 0.0
    for y in (0.7, 3.2, 5.7):
        p.bar((-0.30, y, 0.0), (-0.30, y, 0.12), 0.08, "iron")
        p.bar((0.30, y, 0.0), (0.30, y, 0.12), 0.08, "iron")
    return p


def wood_balcony():
    """One window's length (2.9 m) of a wooden balcony: joists, turned rails, posts and a tiled lean-to.
    Its floor is at y = 0; pieces side by side make one long balcony."""
    p = Piece("wood_balcony", 640, wall=True)
    w, d, h = 1.45, 1.15, 2.55
    p.tint = 1.0
    p.box((-w, -0.09, 0.0), (w, 0.0, d), "paint", skip="flr")
    for x in (-1.09, -0.36, 0.36, 1.09):  # joists with a curved end
        p.box((x - 0.055, -0.27, 0.0), (x + 0.055, -0.09, d - 0.12), "paint", skip="tf")
    for x in (-w, 0.0):  # posts, the next piece brings the last one
        p.box((x - 0.05, 0.0, d - 0.12), (x + 0.05, h, d - 0.02), "paint", skip="tb")
        for s in (-1, 1):
            q = w if x == -w and s < 0 else x
            p.bar((q + s * 0.03, h - 0.42, d - 0.07), (q + s * 0.40, h - 0.06, d - 0.07), 0.05, "paint", h=0.07)
    for y, t in ((0.95, 0.09), (0.12, 0.06)):
        p.box((-w, y - t / 2, d - 0.11), (w, y + t / 2, d - 0.03), "paint", skip="lrf")
    n = 14
    for i in range(n):  # turned balusters
        x = -w + (i + 0.5) * 2 * w / n
        p.lathe([(0.022, 0.15), (0.042, 0.36), (0.018, 0.52), (0.034, 0.74), (0.020, 0.91)], 4, "paint", centre=(x, 0, d - 0.07), v=[0.5, 0.45, 0.4, 0.35, 0.3])
    p.box((-w, h - 0.02, d - 0.13), (w, h + 0.12, d - 0.01), "paint", skip="lr")
    p.quad((-w, h + 0.02, 0.0), (w, h + 0.02, 0.0), (w, h + 0.02, d), (-w, h + 0.02, d), "paint")
    p.tint = 0.0
    a = [V((-w, h + 0.10, d + 0.16)), V((w, h + 0.10, d + 0.16)), V((w, h + 0.55, 0.0)), V((-w, h + 0.55, 0.0))]
    _tile_strip(p, (a[0], 0.0), (a[1], 3.0), (a[2], 3.0), (a[3], 0.0), 0, 0)
    _tile_ends(p, a[0], a[1], V((0, 0, 1)))
    return p


def balcony_end():
    """The side rail and last post of a wooden balcony. x = 0 is the balcony's end."""
    p = Piece("balcony_end", 210, wall=True)
    d, h = 1.15, 2.55
    p.tint = 1.0
    p.box((-0.05, 0.0, d - 0.12), (0.05, h, d - 0.02), "paint", skip="tb")
    p.box((-0.04, -0.27, 0.0), (0.04, 0.0, d), "paint", skip="f")
    for y, t in ((0.95, 0.09), (0.12, 0.06)):
        p.box((-0.04, y - t / 2, 0.0), (0.04, y + t / 2, d - 0.1), "paint", skip="fn")
    for i in range(5):
        p.lathe([(0.022, 0.15), (0.042, 0.36), (0.018, 0.52), (0.034, 0.74), (0.020, 0.91)], 4, "paint", centre=(0, 0, 0.14 + i * 0.2), v=[0.5, 0.45, 0.4, 0.35, 0.3])
    for s in (-1, 1):  # the triangle under the tiles
        q = [V((s * 0.03, h - 0.02, d)), V((s * 0.03, h - 0.02, 0.0)), V((s * 0.03, h + 0.52, 0.0)), V((s * 0.03, h + 0.12, d))]
        p.face(q if s > 0 else q[::-1], [p.uv("paint", 0, .9), p.uv("paint", 1, .9), p.uv("paint", 1, .2), p.uv("paint", 0, .7)][::s])
    return p


def dock_canopy():
    """Rusty corrugated roof over a loading door, 4 m wide, hung on two rods. y = 0 is its back edge."""
    p = Piece("dock_canopy", 90, wall=True)
    w, d = 2.0, 2.1
    a = [V((-w, -0.38, d)), V((w, -0.38, d)), V((w, 0.0, 0.0)), V((-w, 0.0, 0.0))]
    p.tint = 1.0
    p.quad(*a, "roller", v0=0.0, v1=1.0, turn=False)
    p.quad(a[1] - V((0, 0.03, 0)), a[0] - V((0, 0.03, 0)), a[3] - V((0, 0.03, 0)), a[2] - V((0, 0.03, 0)), "roller", v0=0.0, v1=1.0)
    p.tint = 0.0
    p.box((-w, -0.52, d - 0.06), (w, -0.38, d), "iron")
    for x in (-w + 0.05, w - 0.05):
        p.bar((x, -0.10, 0.0), (x, -0.46, d - 0.05), 0.07, "iron", h=0.10)
        p.bar((x, 1.15, 0.0), (x, -0.40, d - 0.25), 0.035, "iron", sides=3)
        p.box((x - 0.10, 1.02, 0.0), (x + 0.10, 1.28, 0.03), "iron", skip="f")
    return p


def roof_monitor():
    """A saw-tooth skylight for a warehouse roof, 4 by 3 m: glass to one side, tin down the other."""
    p = Piece("roof_monitor", 90, ground=0.0)
    w, z0, z1, h = 2.0, 1.45, -1.55, 1.75
    p.quad((-w, 0.0, z0), (w, 0.0, z0), (w, 0.35, z0), (-w, 0.35, z0), "steel")
    p.glow = 0.35
    p.quad((-w, 0.35, z0), (w, 0.35, z0), (w, h, z0 - 0.35), (-w, h, z0 - 0.35), "glassbrick")
    p.glow = 0.0
    p.tint = 1.0
    p.quad((w, 0.05, z1), (-w, 0.05, z1), (-w, h + 0.03, z0 - 0.33), (w, h + 0.03, z0 - 0.33), "roller", v0=0.0, v1=1.0)
    p.tint = 0.0
    for s in (-1, 1):
        q = [V((s * w, 0.0, z0)), V((s * w, 0.0, z1)), V((s * w, h, z0 - 0.35)), V((s * w, 0.35, z0))]
        p.face(q if s > 0 else q[::-1], [p.uv("steel", 0, .9), p.uv("steel", 3, .9), p.uv("steel", 1, .1), p.uv("steel", 0, .7)][::s])
    for i in range(5):
        x = -w + 0.04 + i * (2 * w - 0.08) / 4
        p.bar((x, 0.35, z0 + 0.03), (x, h, z0 - 0.32), 0.06, "iron")
    p.box((-w - 0.06, h - 0.04, z0 - 0.42), (w + 0.06, h + 0.08, z0 - 0.26), "steel", skip="b")
    return p


def _in_cement(make, name):
    def piece():
        global _TILES
        _TILES = "cement"
        try:
            p = make()
        finally:
            _TILES = "clay"
        p.name = name
        return p
    return piece


cement_roof_corner = _in_cement(clay_roof_corner, "cement_roof_corner")
cement_roof_mid = _in_cement(clay_roof_mid, "cement_roof_mid")


def carport():
    """A flat roof on thin steel posts beside the house, 5.6 m long and 3.1 m out, a screen of pierced
    blocks at its far end. x runs along the wall."""
    p = Piece("carport", 260, wall=True, ground=0.0)
    w, d, h = 2.8, 3.1, 2.45
    p.tint = 1.0
    p.box((-w, h, 0.0), (w, h + 0.24, d), "paint", skip="fb")
    p.quad((-w, h, 0.0), (w, h, 0.0), (w, h, d), (-w, h, d), "stucco")
    p.tint = 0.0
    p.box((-w - 0.02, h + 0.22, -0.0), (w + 0.02, h + 0.27, d + 0.02), "stone", skip="f")
    for x in (-w + 0.35, 0.0, w - 0.35):
        for s in (-0.07, 0.07):  # pairs of posts with a zigzag between them
            p.bar((x + s, 0.0, d - 0.18), (x + s, h, d - 0.18), 0.035, "iron")
        for i in range(6):
            y0, s = 0.1 + i * 0.38, -1 if i % 2 else 1
            p.bar((x - 0.07 * s, y0, d - 0.18), (x + 0.07 * s, y0 + 0.38, d - 0.18), 0.022, "iron", sides=3)
    p.tint = 1.0
    for r in range(2):  # two bands of blocks
        y0, y1 = r * 0.8, r * 0.8 + 0.8
        for x, s in ((-w + 0.10, -1), (-w + 0.28, 1)):
            q = [(x, y0, 0.0), (x, y0, 2.4), (x, y1, 2.4), (x, y1, 0.0)]
            p.quad(*(q if s < 0 else [q[1], q[0], q[3], q[2]]), "breeze", v0=0.0, v1=1.0, u0=0.0)
    p.box((-w + 0.08, 1.6, 0.0), (-w + 0.30, 1.68, 2.42), "stucco", skip="f")
    p.quad((-w + 0.10, 0.0, 2.4), (-w + 0.28, 0.0, 2.4), (-w + 0.28, 1.6, 2.4), (-w + 0.10, 1.6, 2.4), "stucco")
    p.tint = 0.0
    p.quad((-w, 0.03, d), (w, 0.03, d), (w, 0.03, 0.0), (-w, 0.03, 0.0), "terrazzo")
    return p


def breeze_screen():
    """A free-standing screen of pierced blocks beside the front door, 2 m wide, 2.4 m high, square to the wall."""
    p = Piece("breeze_screen", 60, wall=True, ground=0.0)
    p.tint = 1.0
    for r in range(3):
        y0, y1 = r * 0.8, r * 0.8 + 0.8
        for x, s in ((-0.09, -1), (0.09, 1)):
            q = [(x, y0, 0.0), (x, y0, 1.6), (x, y1, 1.6), (x, y1, 0.0)]
            p.quad(*(q if s < 0 else [q[1], q[0], q[3], q[2]]), "breeze", v0=0.0, v1=1.0, u0=0.0)
    p.quad((-0.09, 0.0, 1.6), (0.09, 0.0, 1.6), (0.09, 2.4, 1.6), (-0.09, 2.4, 1.6), "stucco")
    p.box((-0.12, 2.4, 0.0), (0.12, 2.48, 1.64), "stucco", skip="f")
    return p


# ------------------------------------------------------------------ the old Florida roadside

def zigzag_roof():
    """One fold (3.35 m wide, 10.7 m deep) of a folded roof of the 1950s. y = 0 is the wall's top, z = 0 its front edge."""
    p = Piece("zigzag_roof", 60, ground=-0.3)
    w, h, z1, t = 3.35 / 2, 1.70, -10.7, 0.13
    p.tint = 1.0
    prof = [(-w, 0.0), (0.0, h), (w, 0.0)]
    for (x0, y0), (x1, y1) in zip(prof, prof[1:]):
        p.quad((x0, y0 + t, 0.0), (x1, y1 + t, 0.0), (x1, y1 + t, z1), (x0, y0 + t, z1), "stucco")
        p.quad((x0, y0, 0.0), (x1, y1, 0.0), (x1, y1 + t, 0.0), (x0, y0 + t, 0.0), "paint")
        p.quad((x1, y1, z1), (x0, y0, z1), (x0, y0 + t, z1), (x1, y1 + t, z1), "paint")
        p.quad((x1, y1, 0.0), (x0, y0, 0.0), (x0, y0, z1), (x1, y1, z1), "stucco")
    p.tint = 0.0
    for z, s in ((-0.45, 1), (z1 + 0.45, -1)):  # glass under each fold
        q = [V((-w, 0.0, z)), V((w, 0.0, z)), V((0.0, h, z))]
        p.glow = 0.3
        p.face(q if s > 0 else [q[1], q[0], q[2]], [p.uv("glassbrick", 0, .95), p.uv("glassbrick", 3.3, .95), p.uv("glassbrick", 1.6, .1)])
        p.glow = 0.0
    return p


def sign_post():
    """Two steel posts on a stone foot for a motel sign, 7 m high. The sign's lower edge is at y = 3.2."""
    p = Piece("sign_post", 80, ground=0.0)
    for x in (-0.62, 0.62):
        p.bar((x, 0.0, 0.0), (x, 7.0, 0.0), 0.17, "steel")
        p.box((x - 0.13, 6.98, -0.13), (x + 0.13, 7.10, 0.13), "steel", skip="b")
    for y in (3.35, 5.0, 6.6):
        p.bar((-0.62, y, 0.0), (0.62, y, 0.0), 0.10, "steel")
    p.box((-1.0, 0.0, -0.40), (1.0, 0.55, 0.40), "stone", skip="b")
    return p


def sign_arm():
    """A steel arm 1 m long that holds a sign out from the wall, with its plate."""
    p = Piece("sign_arm", 24, wall=True)
    p.bar((0, 0, 0), (0, 0, 1.0), 0.07, "iron", h=0.11, ends=True)
    p.box((-0.12, -0.16, 0.0), (0.12, 0.16, 0.03), "iron", skip="f")
    return p


def moving_sign():
    """A flat lit sign 1 m wide and 1 m high (CityBits stretches it): the picture in front (B = 1), two dark
    layers behind it for its thickness. x = 0 is its middle, y = 0 its lower edge, seen from +z only."""
    p = Piece("moving_sign", 8)
    for z, glow in ((0.10, 1.0), (0.05, 0.0), (0.0, 0.0)):
        p.glow = glow
        p.face([(-0.5, 0.0, z), (0.5, 0.0, z), (0.5, 1.0, z), (-0.5, 1.0, z)], [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)])
    p.glow = 0.0
    return p


def bait_shack():
    """A bait shop of faded boards, 5 m wide, 3.6 m high to the eave, 5.5 m deep, tin roof, a hatch over
    the counter. Its floor is at y = 0, its middle at 0,0; the counter looks along +z."""
    p = Piece("bait_shack", 900, ground=0.0)
    w, d, h, top = 2.5, 2.75, 2.75, 3.95

    def boards(a, b, y0, y1a, y1b):
        """Upright boards from a to b, each its own shade and a little askew."""
        a, b = V((a[0], 0, a[1])), V((b[0], 0, b[1]))
        n = max(1, round((b - a).length / 0.27))
        out = (b - a).normalized().cross(V((0, 1, 0)))
        for i in range(n):
            u, v = a.lerp(b, i / n), a.lerp(b, (i + 0.93) / n)
            k = 0.012 + 0.022 * ((i * 7 + int(a.x * 3 + a.z * 5)) % 3)
            ya, yb = y1a + (y1b - y1a) * i / n, y1a + (y1b - y1a) * (i + 1) / n
            o = out * k
            up = V((0, 1, 0))
            p.tint = 1.0 if (i * 5 + int(b.x)) % 9 else 0.0
            p.quad(u + o + up * y0, v + o + up * y0, v + o + up * yb, u + o + up * ya, "paint" if p.tint else "staves", turn=True)
    # walls: the front has the counter's opening, the back a door
    boards((-w, d), (-1.7, d), 0, h, h)
    boards((1.7, d), (w, d), 0, h, h)
    boards((-1.7, d), (1.7, d), 0, 1.05, 1.05)
    boards((-1.7, d), (1.7, d), 2.35, h, h)
    boards((w, d), (w, 0), 0, h, top)
    boards((w, 0), (w, -d), 0, top, h)
    boards((-w, -d), (-w, 0), 0, h, top)
    boards((-w, 0), (-w, d), 0, top, h)
    boards((w, -d), (-w, -d), 0, h, h)
    p.tint = 0.0
    for a, b in (((-w, -d), (w, -d)), ((-w, d), (w, d)), ((-w, -d), (-w, d)), ((w, -d), (w, d))):  # dark behind the gaps
        n = V((b[1] - a[1], 0, a[0] - b[0])).normalized()
        if n.dot(V((a[0] + b[0], 0, a[1] + b[1]))) < 0:
            a, b = b, a
        if a[1] == d and b[1] == d:
            for x0, x1, y0, y1 in ((-w, -1.7, 0, h), (1.7, w, 0, h), (-1.7, 1.7, 0, 1.05), (-1.7, 1.7, 2.35, h)):
                p.quad((x0, y0, d), (x1, y0, d), (x1, y1, d), (x0, y1, d), "staves", v0=0.1, v1=0.2)
        else:
            p.quad((a[0], 0, a[1]), (b[0], 0, b[1]), (b[0], h, b[1]), (a[0], h, a[1]), "staves", v0=0.1, v1=0.2)
    # inside: back wall, shelves with tins, a lamp
    p.glow = 0.45  # lit by its lamp at night
    p.quad((-1.7, 1.05, d - 1.5), (1.7, 1.05, d - 1.5), (1.7, 2.35, d - 1.5), (-1.7, 2.35, d - 1.5), "staves", v0=0.3, v1=0.7)
    p.quad((-1.7, 1.05, d), (1.7, 1.05, d), (1.7, 1.05, d - 1.5), (-1.7, 1.05, d - 1.5), "staves")
    for x, s in ((-1.7, 1), (1.7, -1)):
        q = [(x, 1.05, d), (x, 1.05, d - 1.5), (x, 2.35, d - 1.5), (x, 2.35, d)]
        p.quad(*(q if s > 0 else [q[1], q[0], q[3], q[2]]), "staves", v0=0.3, v1=0.7)
    p.box((-1.6, 1.62, d - 1.48), (1.6, 1.66, d - 1.18), "staves", skip="f")
    p.glow = 0.2
    for i in range(11):
        x = -1.45 + i * 0.29
        p.lathe([(0.07, 0.0), (0.07, 0.20), (0.0, 0.20)], 6, ("copper", "steel", "clay")[i % 3], centre=(x, 1.66, d - 1.33))
    p.glow = 1.0
    p.lathe([(0.0, 0.0), (0.07, 0.05), (0.0, 0.14)], 5, "stucco", centre=(0, 2.12, d - 0.7))
    p.glow = 0.0
    p.box((-1.85, 1.02, d), (1.85, 1.09, d + 0.42), "staves", skip="f")  # the counter
    for x in (-1.4, 1.4):
        p.bar((x, 0.62, d), (x, 1.02, d + 0.34), 0.06, "staves")
    # the hatch, held up by two sticks
    p.tint = 1.0
    a = [V((-1.72, 2.36, d + 0.05)), V((1.72, 2.36, d + 0.05))]
    up, out = 0.28, 1.12
    q = [a[0] + V((0, up, out)), a[1] + V((0, up, out)), a[1], a[0]]
    p.quad(*q, "paint")
    p.quad(*[v - V((0, 0.05, 0)) for v in (q[1], q[0], q[3], q[2])], "paint")
    p.quad(q[0] - V((0, 0.05, 0)), q[1] - V((0, 0.05, 0)), q[1], q[0], "paint")
    p.tint = 0.0
    for x in (-1.6, 1.6):
        p.bar((x, 1.3, d + 0.03), (x, 2.36 + up * 0.9, d + 1.02), 0.045, "staves")
    # corner posts, tin roof in two slopes with a rusty ridge
    for x in (-w, w):
        for z in (-d, d):
            p.box((x - 0.07, 0, z - 0.07), (x + 0.07, h, z + 0.07), "staves", skip="tb")
    e, over = 0.40, 0.35
    slope = (top - h) / d
    p.tint = 0.55
    for s in (1, -1):
        q = [V((-s * (w + over), h - slope * e + 0.10, s * (d + e))), V((s * (w + over), h - slope * e + 0.10, s * (d + e))), V((s * (w + over), top + 0.10, 0.0)), V((-s * (w + over), top + 0.10, 0.0))]
        for i in range(5):  # sheets, each lapping over the last
            t0, t1 = i / 5, (i + 1) / 5
            l = V((0, 0.012 * (i % 2), 0))
            p.quad(q[0].lerp(q[1], t0) + l, q[0].lerp(q[1], t1) + l, q[3].lerp(q[2], t1) + l, q[3].lerp(q[2], t0) + l, "roller", v0=0.0, v1=1.0, turn=True)
        b = [v - V((0, 0.05, 0)) for v in q]
        p.quad(b[1], b[0], b[3], b[2], "staves", v0=0.2, v1=0.9)
    p.tint = 0.0
    p.bar((-w - over, top + 0.12, 0), (w + over, top + 0.12, 0), 0.26, "copper", h=0.05)
    for z in (-d - e, d + e):
        p.box((-w - over, h - slope * e - 0.02, z - 0.03), (w + over, h - slope * e + 0.10, z + 0.03), "staves", skip="b")
    # posts for the board with the name (RoadsideLook hangs it), an ice chest, coiled rope, two buoys on the wall
    p.tint = 0.0
    p.bar((-1.1, h, d + 0.02), (-1.1, top + 1.0, d + 0.02), 0.06, "staves")
    p.bar((1.1, h, d + 0.02), (1.1, top + 1.0, d + 0.02), 0.06, "staves")
    p.box((1.75, 0, d + 0.12), (2.6, 0.75, d + 0.62), "steel", skip="b")
    for x, y, band in ((-2.15, 1.7, "clay"), (-2.30, 1.35, "stucco")):
        p.lathe([(0.0, -0.18), (0.09, -0.13), (0.09, 0.10), (0.0, 0.18)], 7, band, centre=(x, y, d + 0.13))
    return p


ROADSIDE = [zigzag_roof, sign_post, sign_arm, moving_sign, bait_shack]
REST = [sign_panel, wood_balcony, balcony_end, dock_canopy, roof_monitor, cement_roof_corner, cement_roof_mid, carport, breeze_screen]
ESTATES = [clay_roof_corner, clay_roof_mid, arch_bay, arch_side, iron_balcony, shutters, lantern, hedge_pot, chimney]
ALL = MIDTOWN + SOUTH_BEACH + DOWNTOWN + ESTATES + REST + ROADSIDE


# ------------------------------------------------------------------ into Blender and out again

def to_blender(p, mat):
    verts, polys, nrms, uvs, cols = [], [], [], [], []
    shade = p.shade()
    for (pts, ns, uv, tint, glow, special), sh in zip(p.faces, shade):
        i = len(verts)
        verts += [(q.x, -q.z, q.y) for q in pts]
        polys.append(tuple(range(i, i + len(pts))))
        nrms += [(n.x, -n.z, n.y) for n in ns]
        uvs += uv
        cols += [(a, tint, glow, special) for a in sh]
    me = bpy.data.meshes.new(p.name)
    me.from_pydata(verts, [], polys)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.array(uvs, float).ravel())
    if p.name == "flagpole":
        # glTF turns the second number over on the way out and back in; only the first is used
        me.uv_layers.new(name="UV2").data.foreach_set("uv", np.array([(min(1.0, max(0.0, (q.z - q.y - 0.05) / 1.75)), 0.0) for f in p.faces for q in f[0]], float).ravel())
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    ca.data.foreach_set("color", np.array(cols, float).ravel())
    me.color_attributes.active_color = ca
    me.polygons.foreach_set("use_smooth", [True] * len(polys))
    me.normals_split_custom_set(nrms)
    me.materials.append(mat)
    me.validate(clean_customdata=False)
    ob = bpy.data.objects.new(p.name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def save_png(a, path):
    h, w, _ = a.shape
    im = bpy.data.images.new("out", w, h, alpha=False, float_buffer=False)
    im.colorspace_settings.name = "Non-Color"
    px = np.ones((h, w, 4), np.float32)
    px[..., :3] = a[::-1]
    im.pixels.foreach_set(px.ravel())
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)


def main(game):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = bpy.data.materials.new("city_bits")
    ok = True
    for make in ALL:
        p = make()
        n = p.tris()
        print("%-20s %4d triangles (at most %d)%s" % (p.name, n, p.budget, "" if n <= p.budget else "  TOO MANY"))
        ok = ok and n <= p.budget
        if "--boxes" in sys.argv:
            q = [v for f in p.faces for v in f[0]]
            lo, hi = [min(v[i] for v in q) for i in range(3)], [max(v[i] for v in q) for i in range(3)]
            print("    box (%.2f, %.2f, %.2f) size (%.2f, %.2f, %.2f)" % (*lo, *(b - a for a, b in zip(lo, hi))))
        to_blender(p, mat)
    out = os.path.join(game, "assets/props_world/city_bits.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_normals=True, export_tangents=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="PLACEHOLDER", export_animations=False)
    tex = os.path.join(game, "assets/textures/city_bits")
    os.makedirs(tex, exist_ok=True)
    if "--no-pictures" not in sys.argv:
        for part, a in zip(("albedo", "normal", "orm"), skin.build()):
            save_png(a, os.path.join(tex, part + ".png"))
    print("city_bits:", "OK" if ok else "FAIL", out)
    return ok


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    sys.exit(0 if main(args[0]) else 1)
