"""Knot My Boat, the bait shack beside the South Beach jetty: makes its model from code.

Our own design (2026-12-23). Needs Python and numpy, nothing else:
    python tools/models/make_boat_shop.py assets/props_world
writes boat_shop.glb (near) and boat_shop_far.glb. Same input, same files.

Metres, Y up, front towards +Z, y 0 is the sand, the deck's top is at 0.3.
One mesh per kind of surface, so the whole shop is a handful of draws:
  Wood   painted or bare boards. UV: the game's own wood photo, each board on one plank of it.
         Vertex colour: the paint (sRGB); alpha: how much paint is left (0 is bare wood).
  Tin    the corrugated roofs. Vertex colour as Wood.
  Plain  rope, floats, plastic, metal. UV: roughness, metallic. Alpha: 1 plain, 0 glows at night.
  Sign   boards with writing on boat_shop_signs.png.
  Goods  small things on shelves and hooks, as Plain. Low leaves this mesh out.
  Glass  window panes.
"""
import json, struct, sys
from math import cos, pi, sin, sqrt, tau
from pathlib import Path
import numpy as np

MINT = (164, 214, 190); MINT_DK = (92, 160, 146); CORAL = (232, 118, 96); WHITE = (238, 233, 220)
YELLOW = (236, 190, 92); NAVY = (44, 74, 98); BARE = (150, 138, 122); ROPE = (196, 168, 122)
STEEL = (150, 156, 160); BLACK = (34, 36, 40); WARM = (255, 206, 128)
TILE = 1.6  # metres of board per repeat of the wood photo
PLANKS = [(.012, .165), (.182, .37), (.387, .525), (.537, .683), (.697, .838), (.852, .99)]
FLOOR = 0.3
rng = np.random.default_rng(20261223)
PLAIN = 'Plain'  # small goods go to 'Goods', which Low leaves out
V3 = lambda *a: np.array(a, float)


class Mesh:
    def __init__(self): self.p, self.n, self.uv, self.c, self.i = [], [], [], [], []

    def tri_grid(self, P, N, UV, C, quads):
        b = len(self.p)
        self.p += [tuple(x) for x in P]; self.n += [tuple(x) for x in N]
        self.uv += [tuple(x) for x in UV]; self.c += [tuple(x) for x in C]
        for q in quads:
            self.i += [b + q[0], b + q[1], b + q[2]]
            if len(q) == 4: self.i += [b + q[0], b + q[2], b + q[3]]


M = {}
def mesh(k): return M.setdefault(k, Mesh())
def col(c, a=1.0): return (c[0] / 255, c[1] / 255, c[2] / 255, a)
def shade(c, f): return tuple(min(255, max(0, x * f)) for x in c)
def unit(v): return v / max(np.linalg.norm(v), 1e-9)
def rot(axis, deg):
    a = np.radians(deg); c, s = cos(a), sin(a)
    return np.array({'x': [[1, 0, 0], [0, c, -s], [0, s, c]], 'y': [[c, 0, s], [0, 1, 0], [-s, 0, c]], 'z': [[c, -s, 0], [s, c, 0], [0, 0, 1]]}[axis], float)
I3 = np.eye(3)


def quad(k, a, b, c, d, uv, colr):
    """Corners counter-clockwise seen from outside."""
    n = unit(np.cross(b - a, d - a))
    mesh(k).tri_grid([a, b, c, d], [n] * 4, uv, [colr] * 4 if not isinstance(colr, list) else colr, [(0, 1, 2, 3)])


def board(c, L, W, T, paint, left=.8, R=I3, ends=True, back=True, k='Wood'):
    """A board: L along R's x, W along R's y, T along R's z, its middle at c."""
    x, y, z = R[:, 0] * L / 2, R[:, 1] * W / 2, R[:, 2] * T / 2
    u0, u1 = PLANKS[rng.integers(6)]; v0 = rng.random(); v1 = v0 + L / TILE
    if rng.random() < .5: u0, u1 = u1, u0
    f = col(shade(paint, rng.uniform(.93, 1.06)), left * rng.uniform(.9, 1.0) if left > 0 else 0)
    e = u0 + (u1 - u0) * min(1, T / max(W, .01))
    face = lambda a, b, cc, d, uv: quad(k, a, b, cc, d, uv, f)
    face(c - x - y + z, c + x - y + z, c + x + y + z, c - x + y + z, [(u0, v0), (u0, v1), (u1, v1), (u1, v0)])
    if back: face(c + x - y - z, c - x - y - z, c - x + y - z, c + x + y - z, [(u0, v1), (u0, v0), (u1, v0), (u1, v1)])
    face(c - x + y + z, c + x + y + z, c + x + y - z, c - x + y - z, [(u0, v0), (u0, v1), (e, v1), (e, v0)])
    face(c - x - y - z, c + x - y - z, c + x - y + z, c - x - y + z, [(u0, v0), (u0, v1), (e, v1), (e, v0)])
    if ends:
        q = [(u0, v0), (e, v0), (e, v0 + W / TILE), (u0, v0 + W / TILE)]
        face(c + x - y + z, c + x - y - z, c + x + y - z, c + x + y + z, q)
        face(c - x - y - z, c - x - y + z, c - x + y + z, c - x + y - z, q)


UPR = rot('z', 90)  # a board standing up, face to +Z
def upright(c, H, W, T, paint, left=.8, yaw=0, **kw): board(c, H, W, T, paint, left, rot('y', yaw) @ UPR, **kw)


def pbox(c, size, colr, R=I3, rough=.6, metal=0., glow=0., bevel=.012):
    """A plain box with cut edges, so it catches the light."""
    h = np.array(size, float) / 2; b = min(bevel, h.min() * .6); C = col(colr, 1 - glow); uv = (rough, metal)
    sg = [(i, j, l) for i in (-1, 1) for j in (-1, 1) for l in (-1, 1)]
    P, N, F = [], [], []
    idx = {}
    for s in sg:
        for ax in range(3):
            v = np.array([s[q] * (h[q] if q == ax else h[q] - b) for q in range(3)]); n = np.zeros(3); n[ax] = s[ax]
            idx[(s, ax)] = len(P); P.append(R @ v + c); N.append(R @ n)
    def add(ids):
        p = [P[i] for i in ids]; n = np.cross(p[1] - p[0], p[2] - p[0]); m = sum(p) / len(p) - c
        F.append(ids if n @ m > 0 else ids[::-1])
    for ax in range(3):
        a, d = [q for q in range(3) if q != ax]
        for s0 in (-1, 1):
            def sgn(i, j):
                t = [0, 0, 0]; t[ax] = s0; t[a] = i; t[d] = j; return tuple(t)
            add([idx[(sgn(i, j), ax)] for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    for ax in range(3):  # edges along ax
        a, d = [q for q in range(3) if q != ax]
        for i in (-1, 1):
            for j in (-1, 1):
                def sgn(t0):
                    t = [0, 0, 0]; t[ax] = t0; t[a] = i; t[d] = j; return tuple(t)
                add([idx[(sgn(-1), a)], idx[(sgn(1), a)], idx[(sgn(1), d)], idx[(sgn(-1), d)]])
    for s in sg: add([idx[(s, 0)], idx[(s, 1)], idx[(s, 2)]])
    mesh(PLAIN).tri_grid(P, N, [uv] * len(P), [C] * len(P), F)


def BULB(r): return [(r * sin(a), -r * cos(a)) for a in np.linspace(.05, 2.25, 8)] + [(r * .5, r * 1.15), (r * .45, r * 1.5)]  # round below, narrow at the socket


def lathe(c, prof, n, colr, R=I3, rough=.6, metal=0., glow=0., cols=None, caps=True):
    """prof: (radius, height) from bottom to top along R's y."""
    prof = [(max(r, 1e-4), y) for r, y in prof]; m = mesh(PLAIN); P, N, C, F = [], [], [], []
    for j in range(len(prof) - 1):
        (r0, y0), (r1, y1) = prof[j], prof[j + 1]; b = len(P); d = unit(V3(y1 - y0, r0 - r1, 0))
        cc = col(cols[j] if cols else colr, 1 - glow)
        for (r, y) in ((r0, y0), (r1, y1)):
            for i in range(n + 1):
                a = tau * i / n; P.append(R @ V3(r * cos(a), y, r * sin(a)) + c); N.append(R @ V3(d[0] * cos(a), d[1], d[0] * sin(a))); C.append(cc)
        for i in range(n): F.append((b + i, b + n + 1 + i, b + n + 2 + i, b + i + 1))
    if caps:
        for (r, y), s, cc in ((prof[0], -1, cols[0] if cols else colr), (prof[-1], 1, cols[-1] if cols else colr)):
            if r < .004: continue
            b = len(P); P.append(R @ V3(0, y, 0) + c); N.append(R @ V3(0, s, 0)); C.append(col(cc, 1 - glow))
            for i in range(n + 1):
                a = tau * i / n; P.append(R @ V3(r * cos(a), y, r * sin(a)) + c); N.append(R @ V3(0, s, 0)); C.append(col(cc, 1 - glow))
            for i in range(n): F.append((b, b + 2 + i, b + 1 + i) if s > 0 else (b, b + 1 + i, b + 2 + i))
    m.tri_grid(P, N, [(rough, metal)] * len(P), C, F)


def tube(pts, r, colr, n=8, closed=False, rough=.85, metal=0., glow=0., strands=0, cap=True):
    """A tube along pts. strands > 0 twists that many strands into a rope."""
    pts = [np.array(p, float) for p in pts]; m = len(pts); P, N, C, F = [], [], [], []
    tan = [unit(pts[(i + 1) % m] - pts[i - 1]) if closed or 0 < i < m - 1 else unit(pts[min(i + 1, m - 1)] - pts[max(i - 1, 0)]) for i in range(m)]
    u = unit(np.cross(tan[0], V3(0, 1, 0) if abs(tan[0][1]) < .9 else V3(1, 0, 0))); frames = []; run = 0.
    for i in range(m):
        u = unit(u - tan[i] * (u @ tan[i])); frames.append((u, np.cross(tan[i], u)))
    twist_fix = 0.
    if closed:
        ue = unit(frames[-1][0] - tan[0] * (frames[-1][0] @ tan[0])); twist_fix = np.arctan2(ue @ frames[0][1], ue @ frames[0][0])
    for i in range(m):
        u, v = frames[i]; tw = -twist_fix * i / m if closed else 0.
        if i: run += np.linalg.norm(pts[i] - pts[i - 1])
        for j in range(n):
            a = tau * j / n + tw; bump = 1.
            if strands:
                ph = strands * (tau * j / n) - run / r * .9; bump = 1 + .16 * cos(ph)
            d = cos(a) * u + sin(a) * v; P.append(pts[i] + d * r * bump); N.append(d)
            C.append(col(shade(colr, 1.0 if not strands else .80 + .25 * (bump - .84) / .32), 1 - glow))
    rings = m if closed else m - 1
    for i in range(rings):
        a, b = i * n, ((i + 1) % m) * n
        for j in range(n): F.append((a + j, a + (j + 1) % n, b + (j + 1) % n, b + j))
    if not closed and cap:
        for e, s in ((0, -1), (m - 1, 1)):
            ids = [e * n + j for j in range(n)]; F.append(tuple(ids[::-1][:4]) if s < 0 else tuple(ids[:4]))
            if n > 4: F.append(tuple([ids[0]] + ids[3:6][::1]) if s > 0 else tuple(([ids[0]] + ids[3:6])[::-1]))
    mesh(PLAIN).tri_grid(P, N, [(rough, metal)] * len(P), C, F)


def rope(pts, r, step=None, colr=ROPE, n=9, closed=False):
    """Even steps along a path of points, laid as three-strand rope."""
    pts = [np.array(p, float) for p in pts]
    if closed: pts = pts + [pts[0]]
    d = np.r_[0, np.cumsum([np.linalg.norm(b - a) for a, b in zip(pts, pts[1:])])]
    k = max(3, int(d[-1] / (step or r * 1.7))); A = np.array(pts)
    s = np.linspace(0, d[-1], k + 1)[:-1 if closed else None]
    tube(np.stack([np.interp(s, d, A[:, q]) for q in range(3)], 1), r, colr, n, closed, strands=3)


def sag(a, b, drop, k=10):
    a, b = np.array(a, float), np.array(b, float)
    return [a + (b - a) * t + V3(0, -drop * 4 * t * (1 - t), 0) for t in np.linspace(0, 1, k + 1)]


SHEET = (2048, 1536)
LABELS = {'tackle': (0, 1024, 512, 256), 'worms': (512, 1024, 512, 256), 'shrimp': (1024, 1024, 512, 256), 'reel': (1536, 1024, 256, 256), 'spool': (1792, 1024, 256, 256),
          'sinkers': (0, 1280, 512, 256), 'flares': (512, 1280, 512, 256), 'lures': (1024, 1280, 512, 128), 'teeth': (1024, 1408, 512, 128), 'sun': (1536, 1280, 256, 256), 'crackers': (1792, 1280, 256, 256)}
SIGNS = {'main': (0, 0, 2048, 512), 'notmine': (0, 512, 768, 160), 'bait': (768, 512, 512, 256), 'chalk': (1280, 512, 384, 512),
         'wall': (1664, 512, 384, 384), 'ice': (0, 672, 384, 192), 'hours': (384, 672, 384, 192), 'service': (0, 864, 768, 160), 'open': (768, 768, 512, 128), 'finds': (768, 896, 512, 128), 'steve': (1664, 896, 384, 128)}
def cell(name):
    x0, y0, sw, sh = {**SIGNS, **LABELS}[name]; e = 2
    return (x0 + e) / SHEET[0], (x0 + sw - e) / SHEET[0], (y0 + e) / SHEET[1], (y0 + sh - e) / SHEET[1]


def sign(name, c, w, h, R=I3, k='Sign'):
    u0, u1, v0, v1 = cell(name); x, y = R[:, 0] * w / 2, R[:, 1] * h / 2
    quad(k, c - x - y, c + x - y, c + x + y, c - x + y, [(u0, v1), (u1, v1), (u1, v0), (u0, v0)], (1, 1, 1, 1))


# --- goods with printed labels (mesh 'Labels', the signs' picture; Low leaves it out with the goods) -----

def label(name, c, w, h, R=I3): sign(name, c, w, h, R, 'Labels')


def wrap(name, c, r0, r1, h0, h1, yaw=0., span=200, n=10):
    """A label round the front of a tub or tin whose side runs from radius r0 to r1."""
    u0, u1, v0, v1 = cell(name); g = 1.012
    for i in range(n):
        a, b = [np.radians(yaw + span * ((i + q) / n - .5)) for q in (0, 1)]; ua, ub = u0 + (u1 - u0) * i / n, u0 + (u1 - u0) * (i + 1) / n
        at = lambda t, r, h: c + V3(sin(t) * r * g, h, cos(t) * r * g); quad('Labels', at(a, r0, h0), at(b, r0, h0), at(b, r1, h1), at(a, r1, h1), [(ua, v1), (ub, v1), (ub, v0), (ua, v0)], (1, 1, 1, 1))


def tackle_box(c, colr, w=.42, yaw=0.):
    """Two halves, a rolled edge, a handle and two latches. c: middle of its bottom."""
    R = rot('y', yaw); h, d = w * .5, w * .52; at = lambda x, y, z: c + R @ V3(x, y, z)
    pbox(at(0, h * .31, 0), (w, h * .62, d), colr, R, .42, bevel=.018); pbox(at(0, h * .66, 0), (w * 1.05, h * .07, d * 1.07), shade(colr, .72), R, .5); pbox(at(0, h * .84, 0), (w * .98, h * .30, d * .96), shade(colr, 1.12), R, .42, bevel=.03)
    tube([at(-w * .2, h * .97, 0), at(-w * .19, h * 1.17, 0), at(w * .19, h * 1.17, 0), at(w * .2, h * .97, 0)], .011, BLACK, 7, rough=.5)
    for s in (-1, 1): pbox(at(s * w * .34, h * .68, d * .54), (w * .10, h * .24, .012), STEEL, R, .3, .8, bevel=.003)
    label('tackle', at(0, h * .33, d * .5 + .0025), w * .78, h * .50, R)


def spool(c, r, line, R=I3):
    """A reel of fishing line lying on its rim, its label to the front."""
    Q = R @ rot('x', 90); lathe(c, [(r, -.034), (r, -.028)], 22, WHITE, Q, .5); lathe(c, [(r * .8, -.03), (r * .84, 0), (r * .8, .03)], 22, line, Q, .25, caps=False); lathe(c, [(r, .028), (r, .034)], 22, WHITE, Q, .5)
    label('spool', c + R @ V3(0, 0, .0362), r * 1.36, r * 1.36, R)


def reel(c, colr, R=I3, s=1.):
    """A spinning reel standing on its foot."""
    at = lambda x, y, z: c + R @ (V3(x, y, z) * s); Q = R @ rot('x', 90)
    pbox(at(0, .006, 0), (.075 * s, .010 * s, .018 * s), BLACK, R, .4, .3, bevel=.003); tube([at(0, .008, 0), at(0, .05, 0)], .008 * s, BLACK, 7, rough=.35); lathe(at(0, .072, -.012), [(.012 * s, -.03 * s), (.027 * s, -.02 * s), (.030 * s, .008 * s), (.024 * s, .018 * s)], 16, colr, Q, .3, .3)
    lathe(at(0, .072, .03), [(.031 * s, -.018 * s), (.033 * s, -.014 * s), (.024 * s, -.010 * s), (.024 * s, .010 * s), (.033 * s, .014 * s), (.030 * s, .020 * s), (.010 * s, .024 * s)], 18, STEEL, Q, .22, .85, cols=[STEEL, STEEL, (214, 226, 220), STEEL, STEEL, STEEL])
    tube([at(-.02, .072, -.012), at(-.055, .072, -.012), at(-.06, .035, -.012)], .0045 * s, STEEL, 6, rough=.3, metal=.8); lathe(at(-.066, .034, -.012), [(.006 * s, -.012 * s), (.010 * s, 0), (.006 * s, .012 * s)], 10, BLACK, R)


def tub(c, name, lid, s=1., yaw=0.):
    lathe(c, [(.070 * s, 0), (.074 * s, .004 * s), (.086 * s, .125 * s)], 22, WHITE, rough=.4); lathe(c, [(.093 * s, .118 * s), (.093 * s, .136 * s), (.086 * s, .142 * s), (.080 * s, .138 * s)], 22, lid, rough=.35); wrap(name, c, .0755 * s, .0845 * s, .018 * s, .108 * s, yaw)


def can(c, name, yaw=0.): lathe(c, [(.055, 0), (.057, .003), (.055, .007), (.055, .083), (.057, .087), (.055, .09), (.050, .087)], 22, STEEL, rough=.28, metal=.85); wrap(name, c, .055, .055, .010, .080, yaw)


def bottle(c, colr, cap, yaw=0.): lathe(c, [(.030, 0), (.036, .008), (.037, .11), (.033, .135), (.016, .152)], 18, colr, rough=.35); lathe(c, [(.017, .150), (.018, .182), (.015, .186)], 16, cap, rough=.4); wrap('sun', c, .0372, .0372, .022, .094, yaw, 118, 8)


# --- the shop ---------------------------------------------------------------------------------
HX, HZ, WALL_H, TH = 4.5, 3.5, 3.0, .10   # half width, half depth, wall height above the deck, wall thickness
DECK = (-8.0, 5.1, -5.0, 6.4)
DOOR = (-1.25, 1.25, 0.0, 2.45); HATCH = (-3.75, -2.0, 1.05, 2.15); PORT = (2.25, 3.35, 1.05, 2.15)
SIDE = (-0.6, 1.2, 0.0, 2.4)                # the way in from the pier, on the -X wall: z from, z to
BACK = (-1.6, 2.6, .95, 2.3)                # the sea window


def clapboard(width, holes, R, o, paint, height=WALL_H, expo=.165):
    """Siding on a wall: o is the wall's middle at the foot, R's x runs along it and z points out."""
    rows = int(np.ceil(height / expo))
    for r in range(rows):
        y0 = r * expo; h = min(expo, height - y0); ym = y0 + h / 2; spans = [(-width / 2, width / 2)]
        for hx0, hx1, hy0, hy1 in holes:
            if y0 + h > hy0 + .01 and y0 < hy1 - .01:
                spans = [s for a, b in spans for s in ((a, min(b, hx0)), (max(a, hx1), b)) if s[1] - s[0] > .02]
        for a, b in spans:
            cuts = [a]
            while cuts[-1] < b - 1.6: cuts.append(cuts[-1] + rng.uniform(1.9, 3.8))
            cuts = [x for x in cuts if x < b - .3] + [b]
            for s, e in zip(cuts, cuts[1:]):
                dirt = 1 - .16 * max(0, 1 - y0 / .7); left = .86 - .22 * max(0, 1 - y0 / .9) + rng.uniform(-.12, .06)
                tilt = R @ rot('x', -5.5)
                board(o + R @ V3((s + e) / 2, ym, TH / 2 + .012), e - s - .004, h + .018, .016, shade(paint, dirt), left, tilt, ends=False, back=False)


def inner(width, holes, R, o, height=WALL_H):
    n = int(width / .2); w = width / n
    for i in range(n):
        x = -width / 2 + (i + .5) * w; sp = [(0., height)]
        for hx0, hx1, hy0, hy1 in holes:
            if hx0 - .02 < x < hx1 + .02: sp = [s for a, b in sp for s in ((a, min(b, hy0)), (max(a, hy1), b)) if s[1] - s[0] > .02]
        for a, b in sp:
            upright(o + R @ V3(x, (a + b) / 2, -TH / 2 - .01), b - a, w - .004, .02, WHITE, .9, 0, ends=False, back=False) if False else \
                board(o + R @ V3(x, (a + b) / 2, -TH / 2 - .01), b - a, w - .004, .02, (222, 222, 208), .88, R @ rot('y', 180) @ UPR, ends=False, back=False)


def frame(h, R, o, paint, w=.12, sill=True, depth=.17):
    x0, x1, y0, y1 = h; zc = 0.
    for x in (x0 - w / 2 + .02, x1 + w / 2 - .02): board(o + R @ V3(x, (y0 + y1) / 2, zc), y1 - y0 + .02, w, TH + .09, paint, .85, R @ UPR)
    board(o + R @ V3((x0 + x1) / 2, y1 + w / 2 - .02, zc), x1 - x0 + 2 * w + .1, w, TH + .11, paint, .85, R)
    if sill: board(o + R @ V3((x0 + x1) / 2, y0 - .03, .04), x1 - x0 + 2 * w + .08, .06, TH + depth, paint, .8, R)


def tin(c, wx, wz, slope, paint, left=.8, pitch=.15, rows=3, far=False):
    """A corrugated roof, its middle at c, falling towards +Z by slope degrees."""
    R = rot('x', slope); n = 2 if far else int(wx / pitch) * 4; P, N, UV, C = [], [], [], []
    for j in range(rows + 1):
        for i in range(n + 1):
            x = -wx / 2 + wx * i / n; ph = tau * x / pitch; y = 0 if far else .018 * cos(ph); dy = 0 if far else -.018 * sin(ph) * tau / pitch
            z = -wz / 2 + wz * j / rows; P.append(R @ V3(x, y, z) + c); N.append(R @ unit(V3(-dy, 1, 0))); UV.append((x / 1.6, z / 1.6))
            C.append(col(paint, left * (1 - .35 * (j == rows))))
    q = [(j * (n + 1) + i, (j + 1) * (n + 1) + i, (j + 1) * (n + 1) + i + 1, j * (n + 1) + i + 1) for j in range(rows) for i in range(n)]
    mesh('Tin').tri_grid(P, N, UV, C, q)
    low = [np.array(p) - R @ V3(0, .012, 0) for p in P]
    mesh('Tin').tri_grid(low, [-np.array(x) for x in N], UV, [(.45, .44, .42, .25)] * len(P), [t[::-1] for t in q])


def hull_pts(t, s, side, L=4.6, B=.82, D=.62):
    """t 0 at the stern, 1 at the bow; s 0 at the keel, 1 at the rail."""
    full = (sin(pi * min(1, (t * .78 + .26))) ** .72) if t < .999 else 0
    b = B * max(full, 0) * (1 if t < .55 else (1 - ((t - .55) / .45) ** 2.6))
    x = side * b * (s ** .62); y = D * s ** 1.55 + .30 * max(0, t - .45) ** 2 * 1.4 + .10 * max(0, .3 - t) + .22 * s * max(0, t - .5) ** 2 * 2
    return V3((t - .5) * L + .28 * s * max(0, t - .75) * 2, y, x)


def rowboat(c, R, far=False):
    """An old clinker boat, bow towards R's x."""
    nt, ns = (8, 3) if far else (22, 7)
    ts = np.linspace(0, 1, nt + 1)
    for side in (1, -1):
        for k in range(ns):
            s0, s1 = k / ns, (k + 1) / ns; paint, left = ((178, 62, 48), .72) if s1 < .45 else ((MINT_DK, .75) if k == ns - 1 else (WHITE, .78))
            for a, b in zip(ts, ts[1:]):
                p = [hull_pts(a, s0, side), hull_pts(b, s0, side), hull_pts(b, s1, side), hull_pts(a, s1, side)]
                if not far and k: 
                    for q in (0, 1): p[q] = p[q] + V3(0, -.012, side * .014)
                w = [R @ x + c for x in p]; u0, u1 = PLANKS[k % 6]; uv = [(u0, a * 2.9), (u0, b * 2.9), (u1, b * 2.9), (u1, a * 2.9)]
                cc = col(shade(paint, 1 - .1 * (k % 2)), left)
                if side > 0: quad('Wood', w[0], w[1], w[2], w[3], uv, cc)
                else: quad('Wood', w[1], w[0], w[3], w[2], [uv[1], uv[0], uv[3], uv[2]], cc)
                if not far:  # the inside
                    g = [R @ (x * V3(1, 1, .955) + V3(0, .02, 0)) + c for x in p]; ci = col(BARE, .12)
                    if side > 0: quad('Wood', g[1], g[0], g[3], g[2], [uv[1], uv[0], uv[3], uv[2]], ci)
                    else: quad('Wood', g[0], g[1], g[2], g[3], uv, ci)
    # transom
    ring = [hull_pts(0, s, 1) for s in np.linspace(0, 1, 7)] + [hull_pts(0, s, -1) for s in np.linspace(1, 0, 7)[:-1]]
    w = [R @ p + c for p in ring]; n = R @ V3(-1, 0, 0); m = sum(w) / len(w)
    mesh('Wood').tri_grid([m] + w, [n] * (len(w) + 1), [(.1, .5)] + [(.1 + .06 * sin(i), .5 + .1 * cos(i)) for i in range(len(w))], [col(WHITE, .7)] * (len(w) + 1), [(0, i + 1, (i + 1) % len(w) + 1) for i in range(len(w))])
    if far: return
    for side in (1, -1): tube([R @ (hull_pts(t, 1, side) + V3(0, .01, 0)) + c for t in ts], .028, (120, 84, 52), 6, rough=.6)
    keel = [R @ (hull_pts(t, 0, 1) + V3(0, -.03, 0)) + c for t in ts] + [R @ (hull_pts(1, s, 1) + V3(.02, 0, 0)) + c for s in np.linspace(.15, 1.05, 7)]
    tube(keel, .035, (110, 78, 50), 6, rough=.7)
    for t in (.16, .42, .66):
        a, b = hull_pts(t, .72, 1), hull_pts(t, .72, -1); board(R @ ((a + b) / 2) + c, np.linalg.norm(a - b), .24, .035, BARE, .2, R @ rot('y', 90) @ rot('x', -90))


def knot(c, scale, r, R=I3):
    """One enormous knot (a trefoil laid flat, both ends hanging)."""
    P = [R @ (V3(sin(t) + 2 * sin(2 * t), cos(t) - 2 * cos(2 * t), -1.15 * sin(3 * t)) * scale) + c for t in np.linspace(0, tau, 120, endpoint=False)]
    rope(P, r, r * 1.1, n=12, closed=True)


def build_near():
    y = FLOOR
    # posts and deck
    for x in np.linspace(DECK[0] + .35, DECK[1] - .35, 7):
        for z in np.linspace(DECK[2] + .35, DECK[3] - .35, 6):
            lathe(V3(x, 0, z), [(.13, -1.1), (.12, .18)], 8, (104, 90, 74), rough=.95, caps=False)
    z = DECK[2]; w = .145
    while z < DECK[3] - .01:
        x = DECK[0]
        cuts = [x] + sorted(rng.uniform(DECK[0] + 2, DECK[1] - 2, 2).tolist()) + [DECK[1]]
        if cuts[2] - cuts[1] < .5: del cuts[2]
        for a, b in zip(cuts, cuts[1:]):
            board(V3((a + b) / 2, y - .022 + rng.uniform(-.003, .003), z + w / 2), b - a - .006, w - .008, .044, shade((176, 164, 146), rng.uniform(.86, 1.1)), 0, rot('x', -90), back=False)
        z += w
    for (a, b, zz) in ((DECK[0], DECK[1], DECK[3]), (DECK[0], DECK[1], DECK[2])):
        board(V3((a + b) / 2, y - .13, zz + (.02 if zz > 0 else -.02)), b - a, .2, .05, BARE, 0)
    for xx in (DECK[0], DECK[1]): board(V3(xx + (.02 if xx > 0 else -.02), y - .13, (DECK[2] + DECK[3]) / 2), DECK[3] - DECK[2], .2, .05, BARE, 0, rot('y', 90))
    # front ramp, 3.2 m wide
    run, ang = 1.7, -np.degrees(np.arctan2(.30, 1.7))
    for i in range(11):
        t = (i + .5) / 11; board(V3(0, y - .02 - .30 * t, DECK[3] + run * t), 3.2, .148, .04, (170, 158, 140), 0, rot('x', -90 - ang), back=False)
    # walls
    F, B, Lw, Rw = I3, rot('y', 180), rot('y', -90), rot('y', 90)
    oF, oB, oL, oR = V3(0, y, HZ), V3(0, y, -HZ), V3(-HX, y, 0), V3(HX, y, 0)
    flip = lambda h: (-h[1], -h[0], h[2], h[3])
    walls = [(2 * HX, [DOOR, HATCH, PORT], F, oF), (2 * HX, [flip(BACK)], B, oB), (2 * HZ, [SIDE], Lw, oL), (2 * HZ, [], Rw, oR)]
    for wd, holes, R, o in walls:
        clapboard(wd, holes, R, o, MINT); inner(wd, holes, R, o)
    frame(DOOR, F, oF, CORAL, .16, False); frame(HATCH, F, oF, CORAL); frame(SIDE, Lw, oL, CORAL, .15, False); frame(flip(BACK), B, oB, CORAL)
    for sx in (-1, 1):
        for sz in (-1, 1):
            upright(V3(sx * (HX + .035), y + WALL_H / 2, sz * (HZ - .02)), WALL_H, .15, .03, WHITE, .85, 90 * sx); upright(V3(sx * (HX - .02), y + WALL_H / 2, sz * (HZ + .075)), WALL_H, .15, .03, WHITE, .85, 0 if sz > 0 else 180)
    # the porthole: a square plate with a round window in a rope ring
    pc = V3((PORT[0] + PORT[1]) / 2, y + (PORT[2] + PORT[3]) / 2, HZ + .075); r0, half = .47, .62; n = 32
    P, UV, Q = [], [], []
    for i in range(n + 1):
        a = tau * i / n + pi / 4; d = V3(cos(a), sin(a), 0); k = half / max(abs(d[0]), abs(d[1]))
        for r in (r0, k): P.append(pc + d * r); UV.append((.05 + .1 * (d[0] * r + .6), (d[1] * r) / TILE))
    mesh('Wood').tri_grid(P, [(0, 0, 1)] * len(P), UV, [col(WHITE, .85)] * len(P), [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(n)])
    rope([pc + V3(cos(a) * .52, sin(a) * .52, .03) for a in np.linspace(0, tau, 40, endpoint=False)], .045, closed=True)
    ring = [pc + V3(cos(a) * r0, sin(a) * r0, -.05) for a in np.linspace(0, tau, n, endpoint=False)]
    mesh('Glass').tri_grid([pc + V3(0, 0, -.05)] + ring, [(0, 0, 1)] * (n + 1), [(0, 0)] * (n + 1), [(1, 1, 1, 1)] * (n + 1), [(0, i + 1, (i + 1) % n + 1) for i in range(n)])
    for a in (0, 90): board(pc + V3(0, 0, -.03), .94, .035, .03, WHITE, .9, rot('z', a))
    # sea window: glass and bars
    bx0, bx1, by0, by1 = BACK; g = [V3(bx1, y + by0, -HZ), V3(bx0, y + by0, -HZ), V3(bx0, y + by1, -HZ), V3(bx1, y + by1, -HZ)]
    quad('Glass', *g, [(0, 0), (1, 0), (1, 1), (0, 1)], (1, 1, 1, 1))
    for x in np.linspace(bx0, bx1, 5)[1:-1]: upright(V3(x, y + (by0 + by1) / 2, -HZ), by1 - by0, .05, .05, WHITE, .88)
    # hatch shutter propped open, and a shelf under it
    hx = (HATCH[0] + HATCH[1]) / 2; hw = HATCH[1] - HATCH[0]; R = rot('x', -62)
    for i in range(6): board(V3(hx, y + HATCH[3] + .03, HZ + .1) + R @ V3(0, -(i + .5) * .185, 0), hw + .06, .178, .03, YELLOW, .82, R)
    for sx in (-1, 1): tube([V3(hx + sx * hw * .46, y + HATCH[2] + .02, HZ + .08), V3(hx + sx * hw * .46, y + 1.72, HZ + .92)], .014, STEEL, 6, rough=.4, metal=.8)
    board(V3(hx, y + HATCH[2] - .05, HZ + .26), hw + .3, .42, .045, WHITE, .75, rot('x', -90))
    # the screen doors, folded back against the wall
    for sx in (-1, 1):
        dc = V3(sx * (DOOR[1] + .60), y + 1.2, HZ + .17)
        if sx < 0: dc[0] = -1.62
        w = 1.08 if sx > 0 else .62
        for x in (-w / 2 + .05, w / 2 - .05): upright(dc + V3(x, 0, 0), 2.36, .1, .04, CORAL, .8)
        for yy in (-1.13, -.35, 1.13): board(dc + V3(0, yy, 0), w - .1, .1, .038, CORAL, .8)
        a = dc + V3(-w / 2 + .1, -1.1, 0); b = dc + V3(w / 2 - .1, 1.1, 0)
        quad('Glass', V3(a[0], a[1], a[2]), V3(b[0], a[1], a[2]), V3(b[0], b[1], a[2]), V3(a[0], b[1], a[2]), [(9, 9)] * 4, (1, 1, 1, .5))
    # roof and ceiling
    slope = 4.6
    tin(V3(0, y + WALL_H + .12, -.42), 2 * HX + .34, 2 * HZ + .74, -slope, (196, 192, 184), .35)
    for x in np.linspace(-HX + .3, HX - .3, 9): board(V3(x, y + WALL_H - .02, -.1), 2 * HZ, .13, .06, BARE, 0, rot('y', 90) @ rot('z', -slope))
    # stepped front: three steps, a white cap on each
    base = y + 2.62
    for hw2, y0, y1 in ((4.72, base, base + .98), (3.72, base + .98, base + 1.52), (2.72, base + 1.52, base + 1.92)):
        x = -hw2
        while x < hw2 - .01:
            w = min(.19, hw2 - x)
            for zz, yaw in ((HZ + .19, 0), (HZ + .07, 180)): upright(V3(x + w / 2, (y0 + y1) / 2, zz), y1 - y0, w - .003, .022, MINT, .84, yaw, ends=False, back=False)
            x += w
        for sx in (-1, 1): board(V3(sx * hw2, (y0 + y1) / 2, HZ + .13), y1 - y0, .16, .03, WHITE, .85, rot('y', 90) @ UPR)
        board(V3(0, y1 + .03, HZ + .13), 2 * hw2 + .12, .24, .06, WHITE, .86, rot('x', -90))
    for k, yy in enumerate((.20, .40, .60)):
        for sx in (-1, 1): board(V3(sx * 3.92, base + yy, HZ + .215), 1.5, .075, .03, CORAL, .85)
    # the sign, front and back
    sign('main', V3(0, base + .86, HZ + .262), 6.0, 1.5)
    for yy in (base + .86 - .79, base + .86 + .79): board(V3(0, yy, HZ + .245), 6.16, .08, .07, CORAL, .85)
    for sx in (-1, 1): board(V3(sx * 3.04, base + .86, HZ + .245), 1.5, .08, .07, CORAL, .85, UPR)
    sign('main', V3(0, base + 1.26, HZ + .045), 5.0, 1.25, rot('y', 180))
    # porch roof on four posts
    tin(V3(0, y + 2.42, HZ + 1.42), 9.3, 2.5, 7.5, CORAL, .82)
    for x in (-4.4, -1.75, 1.75, 4.4):
        upright(V3(x, y + 1.12, HZ + 2.45), 2.25, .13, .13, WHITE, .82)
        for s in (-1, 1): board(V3(x + s * .24, y + 2.02, HZ + 2.45), .62, .07, .06, WHITE, .82, rot('z', -s * 45 if s > 0 else 45)) if abs(x + s * .5) < 4.6 else None
    board(V3(0, y + 2.26, HZ + 2.45), 9.0, .16, .1, WHITE, .84)
    for x in np.linspace(-4.4, 4.4, 9): board(V3(x, y + 2.37, HZ + 1.4), 2.45, .09, .05, BARE, 0, rot('y', 90) @ rot('z', 7.5))
    # bulbs along the porch
    for i, p in enumerate(sag((-4.5, y + 2.16, HZ + 2.56), (0, y + 2.16, HZ + 2.56), .16, 9) + sag((0, y + 2.16, HZ + 2.56), (4.5, y + 2.16, HZ + 2.56), .16, 9)[1:]):
        lathe(p + V3(0, -.09, 0), BULB(.036), 14, WARM, glow=1, rough=.2, caps=False); lathe(p + V3(0, -.03, 0), [(.018, -.01), (.018, .03)], 10, BLACK)
    for a in (-4.5, 0): tube(sag((a, y + 2.17, HZ + 2.56), (a + 4.5, y + 2.17, HZ + 2.56), .16, 9), .007, BLACK, 4)
    # the boat on top, a bit crooked, and far too much rope
    bc = V3(.15, base + 2.28, HZ + .02); bR = rot('y', -7) @ rot('z', 6.5)
    rowboat(bc, bR)
    sign('notmine', bc + bR @ V3(1.0, .56, .735), 1.25, .26, bR @ rot('y', 11.5) @ rot('x', -19))
    for x, tilt in ((-1.0, 8), (1.0, -8)):
        for zz in (-.42, .42): board(bc + V3(x, -.20, zz), .62, .1, .09, BARE, 0, UPR)
        board(bc + V3(x, -.02, 0), 1.2, .12, .09, BARE, 0, rot('y', 90))
    for x, jit in ((-1.55, .05), (-1.42, -.04), (-1.28, .06), (-.55, 0), (-.42, .08), (.18, -.05), (.33, .05), (.48, -.02), (1.15, .07), (1.62, 0), (1.75, .06)):
        t = .5 + x / 4.6; loop = [bR @ (hull_pts(t, s, 1) + V3(jit * s, 0, .035)) + bc for s in np.linspace(1, .05, 9)] + [bR @ (hull_pts(t, s, -1) + V3(-jit * s, 0, -.035)) + bc for s in np.linspace(.05, 1, 9)]
        loop.append((loop[0] + loop[-1]) / 2 + V3(0, .05 + abs(jit), 0)); rope(loop, .03, .07, closed=True, n=6)
    for x, tx in ((-1.9, -4.35), (-1.45, -3.4), (-.5, -2.2), (.5, 1.6), (1.4, 3.3), (1.9, 4.35)):  # lines down to the front
        a = bR @ (hull_pts(.5 + x / 4.6, .85, 1) + V3(0, 0, .04)) + bc; b = V3(tx, base + (.98 if abs(tx) > 3.8 else 1.54 if abs(tx) > 2.7 else 1.95), HZ + .27)
        rope([a, (a + b) / 2 + V3(0, -.05, .05), b], .024, .05, n=6); lathe(b, [(.05, -.03), (.05, .03)], 8, STEEL, rough=.4, metal=.8)
    knot(bc + V3(-.25, .22, .96), .155, .078, rot('z', 8))
    for s in (-1, 1): rope([bc + V3(-.25 + s * .12, -.1, 1.02), bc + V3(-.25 + s * .2, -.38, .98), bc + V3(-.25 + s * .17, -.66 - .1 * s, .86)], .06, .075, n=9)
    rope([bc + V3(-.25 + .34 * cos(a), .56 + .1 * sin(a * 3), .55 + .1 * sin(a)) for a in np.linspace(0, tau * 3, 40)], .03, .055, n=6)
    # neon fish chasing a hook, over the hatch
    fc = V3(-2.9, y + 2.60 - .30, HZ + .20); fish = [(cos(a) * .42, sin(a) * .17 * (1 - .25 * cos(a))) for a in np.linspace(.32, tau - .32, 26)]
    # (hangs under the porch roof, seen from the ramp)
    # floats, life rings, oars, net on the pier side; traps, tanks, ice
    outside(y); inside(y)


FLOATS = [CORAL, WHITE, YELLOW, MINT_DK, NAVY, (214, 72, 60)]
def buoy(c, s=1., a=0, R=I3):
    k1, k2 = FLOATS[a % 6], FLOATS[(a * 5 + 2) % 6]; prof = [(.02, -.26), (.085, -.2), (.105, -.08), (.105, .02), (.105, .1), (.07, .2), (.02, .23)]
    lathe(c, [(r * s, h * s) for r, h in prof], 10, k1, R, .75, cols=[k1, k1, k2, WHITE, k1, k1]); lathe(c, [(.014 * s, .2 * s), (.014 * s, .42 * s)], 6, (170, 140, 100), R)
    rope([c + R @ V3(0, .4 * s, 0), c + R @ V3(.02, .5 * s, -.02), c + R @ V3(0, .62 * s, -.03)], .009, .03, n=5)


def ring_buoy(c, r, R=I3):
    P = [c + R @ V3(cos(a) * r, sin(a) * r, 0) for a in np.linspace(0, tau, 24, endpoint=False)]; tube(P, r * .24, WHITE, 10, True, .55)
    for k in range(4):
        a0 = k * pi / 2 + .5; tube([c + R @ V3(cos(a) * r, sin(a) * r, 0) for a in np.linspace(a0, a0 + .45, 6)], r * .25, CORAL, 10, rough=.55, cap=False)
    rope([c + R @ (V3(cos(a), sin(a), 0) * r * (1.32 + .08 * cos(4 * a - 2))) for a in np.linspace(0, tau, 36, endpoint=False)], .012, .035, n=5, closed=True)


def trap(c, R=I3):
    """A slatted crab trap."""
    L, W, H = .82, .52, .36
    for i in range(6):
        t = -W / 2 + W * (i + .5) / 6; board(c + R @ V3(0, H, t), L, .05, .016, BARE, 0, R @ rot('x', -90)); board(c + R @ V3(0, .01, t), L, .05, .016, BARE, 0, R @ rot('x', -90))
    for s in (-1, 1):
        for i in range(4): board(c + R @ V3(0, .05 + i * .09, s * W / 2), L, .045, .016, BARE, 0, R)
        for x in (-L / 2, 0, L / 2): board(c + R @ V3(x, H / 2, s * (W / 2 - .02)), H, .04, .03, BARE, 0, R @ UPR)
        for i in range(5): tube([c + R @ V3(s * L / 2, .02, -W / 2 + W * (i + .5) / 5), c + R @ V3(s * L / 2, H - .02, -W / 2 + W * (i + .5) / 5)], .006, (60, 92, 84), 4)
        for i in range(3): tube([c + R @ V3(s * L / 2, .09 + .09 * i, -W / 2), c + R @ V3(s * L / 2, .09 + .09 * i, W / 2)], .006, (60, 92, 84), 4)


def coil(c, r, thick, turns=3, layers=3, colr=ROPE):
    P = [c + V3(cos(a) * (r - thick * .1 * (a / tau % 1)), thick * (.8 + a / tau * 1.55), sin(a) * r) for a in np.linspace(0, tau * turns, turns * 18)]
    rope(P, thick, thick * 2.2, colr, 6)


def goods(on):
    global PLAIN
    PLAIN = 'Goods' if on else 'Plain'


def outside(y):
    # pier-side wall: floats in rows, oars, two life rings
    x = -HX - .13
    for i, z in enumerate(np.linspace(-3.2, -1.0, 8)): buoy(V3(x, y + (1.75 if i % 2 else 2.05) + .06 * sin(i * 3), z), 1.05, i)
    for i, z in enumerate(np.linspace(-2.95, -1.25, 6)): buoy(V3(x, y + 1.18 + .08 * sin(i * 2.2), z), 1.0, i + 3)
    tube([V3(x, y + 2.68, -3.35), V3(x, y + 2.68, -.85)], .02, (120, 90, 60), 6)
    ring_buoy(V3(x - .02, y + 1.75, 2.35), .34, rot('y', -90))
    for s in (-1, 1):
        a, b = V3(x - .03 - .02 * s, y + .55, 2.35 - s * .95), V3(x - .03 - .02 * s, y + 2.75, 2.35 + s * .75)
        tube([a, b], .022, (176, 128, 78), 6, rough=.6); d = unit(b - a); board(a - d * .22, .62, .15, .02, CORAL, .8, np.stack([d, np.cross(V3(-1, 0, 0), d), V3(-1, 0, 0)], 1))
    # side deck: bait tanks with a bubbling pipe, ice chest, crab traps, rope, barrel of rods
    for i, (cx, cz) in enumerate(((-7.2, -3.9), (-5.95, -4.05))):
        lathe(V3(cx, y, cz), [(.50, 0), (.54, .1), (.54, .62), (.57, .64), (.57, .7), (.50, .7), (.50, .60)], 22, (70, 120, 150), rough=.45, caps=False); lathe(V3(cx, y, cz), [(.50, .59), (.50, .6)], 22, (60, 96, 96), rough=.05)
        tube([V3(cx - .4, y + .02, cz - .5), V3(cx - .4, y + 1.0, cz - .5), V3(cx - .1, y + 1.05, cz - .1), V3(cx, y + .66, cz)], .025, WHITE, 6, rough=.4)
    sign('bait', V3(-6.6, y + 1.32, -4.62), 1.1, .55, rot('y', 0)); 
    for sx in (-.45, .45): upright(V3(-6.6 + sx, y + .8, -4.66), 1.6, .08, .05, BARE, 0)
    board(V3(-6.6, y + 1.32, -4.65), 1.16, .62, .03, WHITE, .8)
    c = V3(-5.25, y, 2.6); R = rot('y', -90)
    pbox(c + V3(0, .42, 0), (.75, .84, 1.5), (228, 232, 230), rough=.35, bevel=.05); pbox(c + V3(0, .88, 0), (.79, .08, 1.54), (60, 110, 150), rough=.35, bevel=.03); sign('ice', c + V3(-.386, .46, 0), 1.1, .55, R)
    for k, (tx, ty, tz, a) in enumerate(((-7.3, 0, 4.6, 5), (-7.35, .37, 4.55, -6), (-6.35, 0, 4.75, 12), (-7.25, .74, 4.6, 14), (-7.35, 0, 3.7, 85))): trap(V3(tx, y + ty, tz), rot('y', a))
    goods(True); coil(V3(-6.3, y, 3.7), .27, .035, 5); coil(V3(3.7, y, 5.6), .30, .04, 4)
    for i, (dx, dz) in enumerate(((-6.95, 5.4), (-6.6, 5.55), (-6.75, 5.2))): buoy(V3(dx, y + .12, dz), 1.1, i + 1, rot('z', 90) @ rot('x', 50 * i))
    goods(False)
    # kayaks on their sides against the far wall
    for i, (kc, cc) in enumerate(((V3(HX + .42, y + .55, -.3), YELLOW), (V3(HX + .42, y + 1.35, -.15), (214, 72, 60)))):
        P, N, C, F = [], [], [], []; n = 14; m = 12
        for a in range(n + 1):
            t = a / n; w = sin(pi * min(max(t, .001), .999)) ** .55
            for b in range(m): ph = tau * b / m; P.append(kc + V3(.17 * w * sin(ph) * (1 if sin(ph) > 0 else .75), .33 * w * cos(ph), (t - .5) * 3.4)); N.append(unit(V3(sin(ph) * 1.6, cos(ph), (.5 - t) * .5))); C.append(col(cc))
        F = [(a * m + b, (a + 1) * m + b, (a + 1) * m + (b + 1) % m, a * m + (b + 1) % m) for a in range(n) for b in range(m)]
        mesh(PLAIN).tri_grid(P, N, [(.35, 0)] * len(P), C, F); lathe(kc + V3(.15, 0, 0), [(.21, -.01), (.23, .02), (.19, .03)], 16, BLACK, rot('z', -90) @ np.diag([1, 1, 2.0]))
        for zz in (-1.0, 1.0): board(kc + V3(-.12, -.36, zz), .55, .06, .06, BARE, 0)
    for zz in (-1.3, .7): upright(V3(HX + .68, y + .95, zz), 1.9, .08, .08, BARE, 0)
    # outboard motor on a stand, pier side
    c = V3(-7.35, y, .6)
    for s in (-1, 1): board(c + V3(0, .38, s * .28), .95, .07, .07, BARE, 0, rot('z', 72 if s > 0 else 108)); board(c + V3(0, .38, s * .28), .95, .07, .07, BARE, 0, rot('z', 108 if s > 0 else 72))
    board(c + V3(0, .78, 0), .8, .12, .06, BARE, 0, rot('y', 90)); pbox(c + V3(-.02, 1.08, 0), (.46, .46, .32), (240, 240, 236), rough=.3, bevel=.07); pbox(c + V3(-.02, 1.13, 0), (.47, .1, .33), CORAL, rough=.3, bevel=.02)
    pbox(c + V3(.0, .62, 0), (.16, .62, .09), BLACK, rough=.4, bevel=.02); pbox(c + V3(-.05, .3, 0), (.36, .06, .1), BLACK, rough=.4); lathe(c + V3(-.2, .26, 0), [(.05, 0), (.05, .2), (.02, .3)], 10, BLACK, rot('z', 90))
    for a in range(3):
        R = rot('z', 90) @ rot('y', 120 * a); pbox(c + V3(-.36, .26, 0) + R @ V3(.1, 0, 0), (.15, .015, .08), STEEL, R @ rot('x', 25), .3, .8, bevel=.004)
    # front porch: bench, barrel of rods, board on the ground
    for zz in (.0, .16, .32): board(V3(3.0, y + .46, HZ + .32 + zz), 1.7, .13, .035, WHITE, .7, rot('x', -90))
    for sx in (-.7, .7): upright(V3(3.0 + sx, y + .22, HZ + .48), .44, .4, .05, WHITE, .7, 90)
    c = V3(-1.62, y, HZ + 1.15); prof = [(.22, 0), (.27, .16), (.29, .34), (.27, .52), (.22, .68)]
    lathe(c, prof, 14, (128, 92, 60), rough=.8); [lathe(c, [(r + .006, h - .02), (r + .006, h + .02)], 14, STEEL, rough=.5, metal=.7, caps=False) for r, h in ((.255, .12), (.255, .56))]
    for i in range(6):
        a = tau * i / 6 + .3; b = c + V3(cos(a) * .12, .3, sin(a) * .12); t = c + V3(cos(a) * .42, 2.0, sin(a) * .32 - .05); d = t - b
        tube([b + d * .0, b + d * .22], .016, (150, 110, 74), 6); tube([b + d * .22, b + d * .6, t], .007, FLOATS[i], 5, rough=.3); lathe(b + d * .2 + V3(cos(a) * .03, 0, sin(a) * .03), [(.03, -.03), (.035, 0), (.03, .03)], 8, BLACK, rot('x', 90), .3, .5)
    c = V3(1.9, y, HZ + 2.75)
    for s in (-1, 1): sign('chalk', c + V3(0, .5, s * .17), .62, .83, (I3 if s > 0 else rot('y', 180)) @ rot('x', -12))
    for s in (-1, 1):
        for sx in (-.33, .33): board(c + V3(sx, .5, s * .16), 1.06, .05, .035, BARE, 0, (I3 if s > 0 else rot('y', 180)) @ rot('x', -12) @ UPR)
    sign('hours', V3(3.95, y + 1.62, HZ + .10), .76, .38)
    sign('service', V3(hx_mid(), y + .72, HZ + .095), 1.7, .36)
    # rope rail along the sea side and the far side
    P = [V3(x, y, DECK[2] + .15) for x in np.linspace(DECK[0] + .15, DECK[1] - .15, 7)] + [V3(DECK[1] - .15, y, z) for z in np.linspace(DECK[2] + .15, DECK[3] - .15, 6)[1:]]
    for i, p in enumerate(P):
        upright(p + V3(0, .52, 0), 1.04, .1, .1, WHITE, .75); lathe(p, [(.075, 1.04), (.08, 1.07), (.05, 1.12), (.004, 1.14)], 8, WHITE, caps=False)
        if i:
            for h, d in ((.95, .12), (.52, .1)): rope(sag(P[i - 1] + V3(0, h, 0), p + V3(0, h, 0), d), .022, .075, n=5)
    goods(True)  # a net over the rail, with floats
    a, b = P[1], P[3]
    for k in range(17):
        t = k / 16; p = a + (b - a) * t; tube([p + V3(0, .93 - .08 * sin(pi * t * 2) ** 2, -.05), p + V3(.1, .5, -.14), p + V3(-.05, .12 + .05 * sin(k), -.1)], .005, (92, 128, 120), 3)
        if k < 16:
            q = a + (b - a) * (k + 1) / 16
            for h in (.8, .62, .44, .26): tube([p + V3(0, h, -.1), q + V3(0, h - .03, -.1)], .005, (92, 128, 120), 3)
    for k in range(6): buoy(a + (b - a) * (k + .5) / 6 + V3(0, .86, -.1), .5, k, rot('z', 90))


def hx_mid(): return (HATCH[0] + HATCH[1]) / 2


def rod(b, t, i):
    d = t - b; tube([b, b + d * .2], .015, (150, 110, 74), 5); tube([b + d * .2, t], .006, FLOATS[i % 6], 4, rough=.3); lathe(b + d * .17, [(.028, -.025), (.032, 0), (.028, .025)], 8, BLACK, rot('z', 90), .3, .5)


def inside(y):
    goods(False)
    # floor of the hut is the deck. Counter along the back left, Ty stands behind it.
    cx, cz = -1.9, -1.55
    for i in range(16): upright(V3(cx - 1.6 + .2 * i + .1, y + .5, cz + .32), 1.0, .194, .025, CORAL, .85, ends=False, back=False)
    for i in range(4): upright(V3(cx + 1.6, y + .5, cz + .2 - .2 * i), 1.0, .194, .025, CORAL, .85, 90, ends=False, back=False)
    for i in range(4): board(V3(cx, y + 1.03, cz + .27 - .18 * i), 3.4, .176, .05, (150, 108, 70), .15, rot('x', -90))
    pbox(V3(cx + .9, y + 1.18, cz), (.42, .26, .4), (70, 76, 80), rough=.4, metal=.3, bevel=.03); pbox(V3(cx + .9, y + 1.36, cz - .08), (.4, .16, .2), (60, 66, 70), rot('x', -25), .4, .3); pbox(V3(cx + .9, y + 1.17, cz + .205), (.3, .05, .01), YELLOW, rough=.5)
    lathe(V3(cx + .3, y + 1.055, cz + .05), [(.09, 0), (.1, .02), (.1, .2), (.07, .24), (.075, .26)], 22, (196, 214, 214), rough=.1); wrap('teeth', V3(cx + .3, y + 1.055, cz + .05), .1, .1, .06, .15, 0, 150); lathe(V3(cx - .2, y + 1.055, cz + .1), [(.045, 0), (.05, .006), (.055, .12), (.050, .12), (.046, .02)], 20, CORAL, caps=False)
    goods(True)  # wall behind: pegboard with lures, shelves with boxes
    for r in range(5):
        for k in range(15):
            p = V3(-4.1 + .19 * k, y + 1.25 + .24 * r, -HZ + .13 - .03); c = FLOATS[(k * 3 + r * 5) % 6]
            if p[0] > -1.75: continue
            pbox(p, (.11, .17, .008), (236, 230, 214), rough=.8, bevel=.002); lathe(p + V3(0, -.01, .015), [(.002, -.05), (.016, -.02), (.018, .01), (.004, .045)], 6, c, rough=.25, caps=False)
    # rods along the right wall in a rack
    for zz in (y + .35, y + 1.35): board(V3(HX - .16, zz, -.6), 3.6, .07, .1, (150, 108, 70), .1, rot('y', 90))
    for i in range(16): rod(V3(HX - .2, y + .06, -2.3 + i * .225), V3(HX - .13, y + 2.35 + .12 * sin(i * 2.1), -2.3 + i * .225), i)
    # shelves by the sea window: tackle boxes, tins, line
    for h in (.35, .75):
        board(V3(.9, y + h, -HZ + .28), 3.6, .36, .035, (150, 108, 70), .1, rot('x', -90))
    z = -HZ + .29; top, low = y + .768, y + .368
    for x, c, w, a in ((-.62, CORAL, .42, 0), (-.13, NAVY, .42, 4), (2.42, MINT_DK, .42, -5)): tackle_box(V3(x, top, z), c, w, a)
    for k, (px, py) in enumerate(((0, 0), (1, 0), (2, 0), (.5, .866), (1.5, .866))): spool(V3(.29 + .150 * px, top + .075 + .150 * py, z), .075, (MINT, CORAL, YELLOW, (90, 150, 206), (150, 206, 96))[k])
    for k, x in enumerate((.86, 1.06, 1.26)): pbox(V3(x, top + .08, z), (.17, .16, .17), (238, 233, 220), rough=.75, bevel=.004); label('reel', V3(x, top + .08, z + .0865), .16, .15)
    for k, x in enumerate((.96, 1.17)): reel(V3(x, top + .16, z), (CORAL, NAVY)[k], rot('y', 24 - 40 * k), 1.35)
    for k in range(5): pbox(V3(1.50 + .152 * k, top + .115, z + .02 * (k % 2)), (.145, .23, .07), YELLOW, rough=.75, bevel=.004); label('crackers', V3(1.50 + .152 * k, top + .115, z + .02 * (k % 2) + .0365), .140, .222)
    for k in range(4): tub(V3(-.76 + .205 * k, low, z), 'worms', MINT_DK, 1.05, 6 - 5 * k)
    for k in range(3): tub(V3(-.66 + .205 * k, low + .15, z - .01), 'worms', MINT_DK, 1.05, 10 * k - 8)
    for k in range(6): can(V3(.17 + .125 * (k % 3) + .06 * (k // 3), low + .0905 * (k // 3), z), 'sinkers', 9 * (k % 3) - 8)
    for k in range(3): pbox(V3(.80 + .015 * k, low + .056 + .113 * k, z), (.33, .11, .22), (222, 92, 52), rot('y', 3 * k - 3), .7, bevel=.004); label('flares', V3(.80 + .015 * k, low + .056 + .113 * k, z) + rot('y', 3 * k - 3) @ V3(0, 0, .1115), .31, .10, rot('y', 3 * k - 3))
    for k in range(6): bottle(V3(1.13 + .092 * k, low, z + .035 * (k % 2)), YELLOW, CORAL, 5 * (k % 3) - 5)
    for k in range(4): tub(V3(1.80 + .215 * k, low, z), 'shrimp', CORAL, 1.1, 5 * k - 8)
    label('lures', V3(-2.95, y + 2.50, -HZ + .125), 1.5, .375)
    # middle of the floor: a table made of a hatch cover, rope, life jackets, buckets
    for i in range(6): board(V3(1.6, y + .74, .15 + .17 * i - .42), 1.9, .165, .045, (160, 120, 80), .1, rot('x', -90))
    for sx in (-.8, .8):
        for sz in (-.35, .4): upright(V3(1.6 + sx, y + .36, .1 + sz), .72, .08, .08, BARE, 0)
    coil(V3(1.0, y + .77, .1), .2, .025, 5); coil(V3(1.55, y + .77, .25), .18, .022, 6, (206, 86, 72)); coil(V3(1.6, y, .1), .3, .035, 4)
    for k in range(4): pbox(V3(2.2, y + .81 + .075 * k, .05 + .02 * (k % 2)), (.46, .07, .36), CORAL if k % 2 else YELLOW, rot('y', 6 * k), .8, bevel=.03)
    for k, (bx, bz) in enumerate(((3.5, 2.5), (3.15, 2.75), (3.6, 2.95))): lathe(V3(bx, y, bz), [(.12, 0), (.155, .3), (.165, .3), (.165, .32), (.15, .32), (.118, .03)], 14, (WHITE, (70, 120, 150), CORAL)[k], rough=.4, caps=False)
    goods(False)  # the bait fridge: lit from inside
    c = V3(3.75, y, -2.75); pbox(c + V3(0, .95, -.1), (.95, 1.9, .55), (236, 238, 234), rough=.35, bevel=.04); pbox(c + V3(0, 1.0, .17), (.8, 1.45, .02), (150, 210, 220), rough=.1, glow=.55, bevel=.005)
    for k in range(4): 
        for j in range(4): tub(c + V3(-.28 + .19 * j, .42 + .34 * k, .2), ('worms', 'shrimp')[(k + j // 2) % 2], (MINT_DK, CORAL)[(k + j // 2) % 2])
    sign('open', c + V3(0, 1.83, .182), .8, .2)
    # the wall of finds, on the pier side: twenty hooks, empty for now (FIND_HOOKS in hero_boat_shop.gd)
    R = rot('y', 90); wc = V3(-HX + .10, y + 1.55, 2.42)
    for i in range(9): board(wc + V3(0, -.8 + .2 * i, 0), 1.96, .194, .02, NAVY, .9, R)
    sign('finds', wc + V3(.03, 1.02, 0), 1.3, .325, R)
    for row in range(4):
        for k in range(5): h = wc + R @ V3(-.76 + .38 * k, .62 - .42 * row, .02); tube([h, h + V3(.05, -.01, 0), h + V3(.07, .03, 0)], .006, STEEL, 5, rough=.3, metal=.8)
    sign('wall', V3(3.95, y + 1.85, HZ - .10), .8, .8, rot('y', 180))
    sign('steve', V3(-2.75, y + .74, -1.55 + .34), .72, .24)
    for i, z in enumerate((-2.2, -.4, 1.4)): lathe(V3(0, y + 2.55, z), [(.02, .35), (.022, .2), (.05, .185), (.10, .13), (.145, .06), (.17, 0), (.166, 0), (.140, .058), (.095, .125)], 28, MINT_DK, rough=.4, caps=False); lathe(V3(0, y + 2.56, z), BULB(.05), 22, WARM, glow=1, caps=False)
    for i, (x, z) in enumerate(((-3.2, .8), (-2.6, 1.3), (3.0, 1.6), (3.4, .9), (2.4, 2.3), (-3.6, 2.4))): buoy(V3(x, y + 2.35, z), .9, i + 2)
    goods(True)  # net across the ceiling corner
    for k in range(9): tube(sag((-HX + .1, y + 2.8, .2 + k * .35), (-1.4 - .1 * k, y + 2.85, HZ - .1), .35, 6), .005, (92, 128, 120), 3)
    for k in range(7): tube(sag((-HX + .4 + k * .4, y + 2.75 - .1 * sin(k), 3.3), (-HX + .15 + k * .4, y + 2.72, .4 + .3 * k), .3, 6), .005, (92, 128, 120), 3)


def build_far():
    goods(False); y = FLOOR
    def slab(c, s, paint, left, R=I3):
        s = np.array(s, float); board(np.array(c, float), s[0], s[1], s[2], paint, left, R)
    slab(((DECK[0] + DECK[1]) / 2, y - .1, (DECK[2] + DECK[3]) / 2), (DECK[1] - DECK[0], .2, DECK[3] - DECK[2]), (150, 138, 122), 0)
    F, B, Lw, Rw = I3, rot('y', 180), rot('y', -90), rot('y', 90)
    for R, o, w in ((F, V3(0, y, HZ), 2 * HX), (B, V3(0, y, -HZ), 2 * HX), (Lw, V3(-HX, y, 0), 2 * HZ), (Rw, V3(HX, y, 0), 2 * HZ)):
        for k in range(3): board(o + R @ V3(0, WALL_H * (k + .5) / 3, .05), w + .1, WALL_H / 3, .03, shade(MINT, .92 + .04 * k), .82, R, ends=False, back=False)
    for h, R, o in ((DOOR, F, V3(0, y, HZ)), (HATCH, F, V3(0, y, HZ)), (PORT, F, V3(0, y, HZ)), (SIDE, Lw, V3(-HX, y, 0)), ((-BACK[1], -BACK[0], BACK[2], BACK[3]), B, V3(0, y, -HZ))):
        c = o + R @ V3((h[0] + h[1]) / 2, (h[2] + h[3]) / 2, .075); pbox(c, (h[1] - h[0], h[3] - h[2], .02), (58, 58, 56), R, .4, glow=0.0, bevel=.001)
        board(o + R @ V3((h[0] + h[1]) / 2, h[3] + .05, .08), h[1] - h[0] + .3, .12, .05, CORAL, .85, R, ends=False, back=False)
    tin(V3(0, y + WALL_H + .14, -.15), 2 * HX + .7, 2 * HZ + .9, -4.6, (196, 192, 184), .35, rows=1, far=True); tin(V3(0, y + 2.42, HZ + 1.42), 9.3, 2.5, 7.5, CORAL, .82, rows=1, far=True)
    base = y + 2.62
    for hw2, y0, y1 in ((4.72, base, base + .98), (3.72, base + .98, base + 1.52), (2.72, base + 1.52, base + 1.92)):
        board(V3(0, (y0 + y1) / 2, HZ + .13), 2 * hw2, y1 - y0, .14, MINT, .84); board(V3(0, y1 + .03, HZ + .13), 2 * hw2 + .12, .24, .06, WHITE, .86, rot('x', -90))
    for sx in (-1, 1): board(V3(sx * 3.92, base + .4, HZ + .21), 1.5, .3, .03, CORAL, .8)
    sign('main', V3(0, base + .86, HZ + .262), 6.0, 1.5); sign('main', V3(0, base + 1.26, HZ + .045), 5.0, 1.25, rot('y', 180))
    for x in (-4.4, -1.75, 1.75, 4.4): upright(V3(x, y + 1.12, HZ + 2.45), 2.25, .13, .13, WHITE, .82)
    pbox(V3(0, y + 2.02, HZ + 2.56), (9.0, .05, .04), WARM, glow=.6, bevel=.004)
    bc = V3(.15, base + 2.28, HZ + .02); bR = rot('y', -7) @ rot('z', 6.5); rowboat(bc, bR, True)
    for x in (-1.4, -.5, .33, 1.65):
        t = .5 + x / 4.6; tube([bR @ (hull_pts(t, s, 1) + V3(0, 0, .035)) + bc for s in (1, .5, .05)] + [bR @ (hull_pts(t, s, -1) + V3(0, 0, -.035)) + bc for s in (.5, 1)], .06, ROPE, 4, cap=False)
    pbox(bc + V3(-.25, .22, .9), (.62, .62, .2), ROPE, rot('z', 45), .9, bevel=.12)
    pbox(V3(-6.6, y + .35, -4), (2.3, .7, 1.1), (70, 120, 150)); pbox(V3(-5.25, y + .45, 2.6), (.79, .92, 1.54), (228, 232, 230)); pbox(V3(-7.1, y + .5, 4.6), (1.7, 1.0, .7), (130, 118, 100), rough=.9)
    pbox(V3(HX + .42, y + .95, -.2), (.3, 1.4, 3.2), YELLOW, bevel=.12)
    for i in range(7): pbox(V3(-HX - .14, y + 1.5 + .4 * (i % 2), -3.1 + .32 * i), (.18, .4, .2), FLOATS[i % 6], bevel=.05)


def write_glb(path, order=('Wood', 'Tin', 'Plain', 'Goods', 'Sign', 'Labels', 'Glass')):
    bufs, views, accs, meshes, nodes = [], [], [], [], []; off = 0
    def add(a, target, typ, ct):
        nonlocal off
        b = a.tobytes(); b += b'\0' * (-len(b) % 4); bufs.append(b); views.append({'buffer': 0, 'byteOffset': off, 'byteLength': len(b), 'target': target}); off += len(b)
        d = {'bufferView': len(views) - 1, 'componentType': ct, 'count': len(a), 'type': typ}
        if typ == 'VEC3' and target == 34962: d['min'], d['max'] = a.min(0).tolist(), a.max(0).tolist()
        if ct == 5121: d['normalized'] = True
        accs.append(d); return len(accs) - 1
    names = [k for k in order if k in M]; tris = {}
    for n, k in enumerate(names):
        m = M[k]; p, nn = np.array(m.p, '<f4'), np.array(m.n, '<f4'); nn /= np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-6)
        at = {'POSITION': add(p, 34962, 'VEC3', 5126), 'NORMAL': add(nn, 34962, 'VEC3', 5126), 'TEXCOORD_0': add(np.array(m.uv, '<f4'), 34962, 'VEC2', 5126), 'COLOR_0': add((np.clip(np.array(m.c), 0, 1) * 255).round().astype('u1'), 34962, 'VEC4', 5121)}
        ix = add(np.array(m.i, '<u4'), 34963, 'SCALAR', 5125); meshes.append({'name': k, 'primitives': [{'attributes': at, 'indices': ix, 'material': n}]}); nodes.append({'name': k, 'mesh': n}); tris[k] = len(m.i) // 3
    doc = {'asset': {'version': '2.0', 'generator': 'make_boat_shop.py'}, 'scene': 0, 'scenes': [{'nodes': list(range(len(nodes)))}], 'nodes': nodes, 'meshes': meshes, 'materials': [{'name': k} for k in names], 'accessors': accs, 'bufferViews': views, 'buffers': [{'byteLength': off}]}
    j = json.dumps(doc, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4); b = b''.join(bufs)
    Path(path).write_bytes(struct.pack('<III', 0x46546C67, 2, 28 + len(j) + len(b)) + struct.pack('<II', len(j), 0x4E4F534A) + j + struct.pack('<II', len(b), 0x004E4942) + b)
    print(Path(path).name, sum(tris.values()), 'triangles', tris, len(j) + len(b) >> 10, 'KB')


if __name__ == '__main__':
    out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
    build_near(); write_glb(out / 'boat_shop.glb'); M.clear(); rng = np.random.default_rng(7)
    build_far(); write_glb(out / 'boat_shop_far.glb')
