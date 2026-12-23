"""The 20 odd finds at the edge of the world: things the game already has, made odd (Will, 2026-12-23).

Reads the game's own models and writes odd_finds.glb, one mesh per find, named by its id in
modules/fishing/catches.json. Needs Python, numpy and Pillow, and the art folder:
    python tools/models/make_odd_finds.py assets assets/props_world
Each find is about 1 m at its longest, its middle at the origin, front towards +Z. All share one
material: vertex colour (sRGB) taken from the model's own picture, alpha below 1 shines, UV: roughness, metallic.
So a find is one draw, in your hands or on Steve's wall, and nothing else has to load.
"""
import io, json, struct, sys
from math import cos, pi, sin, sqrt, tau
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import numpy as np
from PIL import Image
import make_boat_shop as b
from make_boat_shop import V3, lathe, pbox, rot, tube, unit
from make_fishing_kit import build as fishing_kit, part

BLK = (30, 32, 36)


# --- reading a model of the game ---
def model(path):
    """Every triangle corner of a GLB in its rest pose: list of (points Nx3, normals, colour rgba 0..1 sRGB, rough/metal, material no.)."""
    raw = Path(path).read_bytes(); n = struct.unpack('<I', raw[12:16])[0]; j = json.loads(raw[20:20 + n]); data = raw[28 + n:]
    def acc(i):
        a = j['accessors'][i]; v = j['bufferViews'][a['bufferView']]; t = {5126: 'f4', 5125: 'u4', 5123: 'u2', 5121: 'u1'}[a['componentType']]; k = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}[a['type']]
        w = np.dtype(t).itemsize * k; st = v.get('byteStride', w); off = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        x = np.lib.stride_tricks.as_strided(np.frombuffer(data, 'u1', offset=off, count=st * (a['count'] - 1) + w), (a['count'], w), (st, 1)).copy().view('<' + t).astype(float).reshape(a['count'], k)
        return x / {'u1': 255., 'u2': 65535.}[t] if a.get('normalized') else x
    def pic(ref):
        im = j['images'][j['textures'][ref['index']]['source']]; v = j['bufferViews'][im['bufferView']]; o = v.get('byteOffset', 0)
        return np.asarray(Image.open(io.BytesIO(data[o:o + v['byteLength']])).convert('RGB'), float) / 255
    up = {c: i for i, x in enumerate(j['nodes']) for c in x.get('children', [])}
    def local(x):
        if 'matrix' in x: return np.array(x['matrix'], float).reshape(4, 4).T
        m = np.eye(4); q = x.get('rotation', [0, 0, 0, 1]); a, c, d, w = q
        m[:3, :3] = np.array([[1 - 2 * (c * c + d * d), 2 * (a * c - d * w), 2 * (a * d + c * w)], [2 * (a * c + d * w), 1 - 2 * (a * a + d * d), 2 * (c * d - a * w)], [2 * (a * d - c * w), 2 * (c * d + a * w), 1 - 2 * (a * a + c * c)]]) * np.array(x.get('scale', [1, 1, 1])); m[:3, 3] = x.get('translation', [0, 0, 0]); return m
    def world(i): m = local(j['nodes'][i]); return world(up[i]) @ m if i in up else m
    pics, out = {}, []
    for i, x in enumerate(j['nodes']):
        if 'mesh' not in x: continue
        for p in j['meshes'][x['mesh']]['primitives']:
            at = p['attributes']; P, N = acc(at['POSITION']), acc(at['NORMAL']); H = np.c_[P, np.ones(len(P))]
            if 'skin' in x:
                s = j['skins'][x['skin']]; ib = acc(s['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1); J = np.array([world(k) @ ib[q] for q, k in enumerate(s['joints'])]); w = acc(at['WEIGHTS_0']); idx = acc(at['JOINTS_0']).astype(int); T = np.einsum('vk,vkab->vab', w / np.maximum(w.sum(1, keepdims=True), 1e-9), J[idx])
            else: T = np.repeat(world(i)[None], len(P), 0)
            P = np.einsum('vab,vb->va', T, H)[:, :3]; N = np.einsum('vab,vb->va', np.linalg.inv(T[:, :3, :3]).transpose(0, 2, 1), N); N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
            ix = acc(p['indices'])[:, 0].astype(int); mi = p.get('material', 0); m = j['materials'][mi]; pb = m.get('pbrMetallicRoughness', {})
            if np.linalg.det(T[0][:3, :3]) < 0: ix = ix.reshape(-1, 3)[:, ::-1].reshape(-1)
            f = np.array(pb.get('baseColorFactor', [1, 1, 1, 1])[:3]) ** (1 / 2.2); rm = np.array([pb.get('roughnessFactor', 1.), pb.get('metallicFactor', 1.)])
            vc = acc(at['COLOR_0'])[:, :3] ** (1 / 2.2) if 'COLOR_0' in at else None
            tex = lambda ref: pics.setdefault(ref['index'], None) if pics.get(ref['index']) is not None else pics.__setitem__(ref['index'], pic(ref)) or pics[ref['index']]
            A = tex(pb['baseColorTexture']) if 'baseColorTexture' in pb else None; O = tex(pb['metallicRoughnessTexture']) if 'metallicRoughnessTexture' in pb else None; E = tex(m['emissiveTexture']) if 'emissiveTexture' in m else None
            out.append(corners(P[ix], N[ix], acc(at['TEXCOORD_0'])[ix] if 'TEXCOORD_0' in at else None, vc[ix] if vc is not None else None, f, rm, A, O, E) + (mi,))
    return out


def look_up(im, uv):
    h, w = im.shape[:2]; return im[np.clip((uv[:, 1] % 1 * h).astype(int), 0, h - 1), np.clip((uv[:, 0] % 1 * w).astype(int), 0, w - 1)]


def corners(P, N, UV, VC, f, rm, A, O, E, deep=4):
    """Colour per corner. Where a triangle spans more than one colour of its picture it is cut in four, up to `deep` times."""
    if UV is None or A is None:
        c = (VC if VC is not None else np.ones((len(P), 3))) * f; return P, N, np.c_[c, np.ones(len(P))], np.tile(rm, (len(P), 1))
    done = []; P, N, UV = (x.reshape(-1, 3, x.shape[1]) for x in (P, N, UV)); size = np.ptp(P.reshape(-1, 3), axis=0).max()
    for level in range(deep + 1):
        g = np.array([[1, 0, 0], [0, 1, 0], [0, 0, 1], [.5, .5, 0], [0, .5, .5], [.5, 0, .5], [1 / 3] * 3]) * .86 + .14 / 3
        S = np.stack([look_up(A, np.einsum('k,tkc->tc', w, UV)) for w in g], 1); edge = np.linalg.norm(P[:, [1, 2, 0]] - P, axis=2).max(1)
        cut = (np.ptp(S, axis=1).max(1) > .16) & (edge > size * .035) & (level < deep)
        k = ~cut; done.append((P[k], N[k], UV[k]))
        if not cut.any(): break
        P, N, UV = (np.concatenate([np.stack([a, ab, ca], 1), np.stack([ab, bb, bc], 1), np.stack([ca, bc, c], 1), np.stack([ab, bc, ca], 1)]) for a, bb, c, ab, bc, ca in ((x[cut][:, 0], x[cut][:, 1], x[cut][:, 2], (x[cut][:, 0] + x[cut][:, 1]) / 2, (x[cut][:, 1] + x[cut][:, 2]) / 2, (x[cut][:, 2] + x[cut][:, 0]) / 2) for x in (P, N, UV)))
    P, N, UV = (np.concatenate([d[q] for d in done]) for q in range(3)); mid = UV.mean(1, keepdims=True); s = (UV * .84 + mid * .16).reshape(-1, 2)
    C = look_up(A, s) * f; R = np.tile(rm, (len(s), 1)); g = np.ones(len(s))
    if O is not None: o = look_up(O, s); R = np.c_[o[:, 1] * rm[0], o[:, 2] * rm[1]]
    if E is not None: e = look_up(E, s); lit = e.max(1); g = 1 - np.clip(lit, 0, 1) * .75; C = np.where(lit[:, None] > .15, np.maximum(C, e), C)
    return P.reshape(-1, 3), N.reshape(-1, 3), np.c_[C, g], R


# --- what makes them odd: parts about 1 m across, front to +Z ---
def ball(c, r, colr, squash=(1, 1, 1), n=14, m=8, rough=.5, glow=0.):
    """A ball, or an egg with squash."""
    lathe(c, [(r * squash[0] * sin(pi * k / m), -r * squash[1] * cos(pi * k / m)) for k in range(m + 1)], n, colr, rough=rough, glow=glow, caps=False)


def odd_parts():
    g = np.random.default_rng(11); RUB, SKY, KELP = (30, 31, 34), (222, 230, 236), (74, 104, 58)
    part('Wheel'); X = rot('z', 90)  # a car's wheel, axle along X
    lathe(V3(0, 0, 0), [(.30, -.13), (.44, -.14), (.485, -.11), (.50, 0), (.485, .11), (.44, .14), (.30, .13)], 36, RUB, X, .85, caps=False); lathe(V3(0, 0, 0), [(.31, .13), (.30, .10), (.27, .02), (.05, .035), (.05, .10), (.001, .11)], 30, b.STEEL, X, .25, .85, caps=False); lathe(V3(0, 0, 0), [(.001, -.11), (.05, -.10), (.05, -.035), (.27, -.02), (.30, -.10), (.31, -.13)], 30, b.STEEL, X, .25, .85, caps=False)
    for s in (-1, 1):
        for k in range(5): R = rot('x', 72 * k); pbox(R @ V3(0, .17, 0) + V3(s * .06, 0, 0), (.05, .27, .075), (196, 202, 206), R, .25, .8, bevel=.012)
        for k in range(24): a = tau * k / 24; pbox(V3(s * .137, .455 * cos(a), .455 * sin(a)), (.012, .045, .03), b.CORAL if k % 2 else b.WHITE, rot('x', np.degrees(a)), .7, bevel=.003)
    part('Whoosh')
    for r, a0, a1, x in ((.56, 20, 95, 0), (.62, 45, 110, .03), (.56, 200, 275, 0), (.62, 225, 290, -.03)): tube([V3(x, r * cos(np.radians(a)), r * sin(np.radians(a))) for a in np.linspace(a0, a1, 12)], .012, SKY, 6, rough=.6, glow=.25)
    part('Seaweed')
    for k in range(9):
        x = -.42 + .105 * k; L = g.uniform(.25, .62); tube([V3(x + .05 * sin(3 * t + k), -L * t, .02 * sin(5 * t + 2 * k)) for t in np.linspace(0, 1, 7)], .016, b.shade(KELP, g.uniform(.8, 1.35)), 5, rough=.35)
        for t in (.35, .6, .85): ball(V3(x + .05 * sin(3 * t + k) + .02, -L * t, .02), .026, b.shade(KELP, 1.5), (1, 1.4, 1), 8, 5, .3)
    part('Barnacles')
    for k in range(16): a, r = g.uniform(0, tau), g.uniform(.05, .5) ** .8; h = g.uniform(.04, .09); lathe(V3(r * cos(a), 0, r * sin(a)), [(h * .75, 0), (h * .55, h * .7), (h * .32, h), (h * .24, h * .8)], 7, b.shade((206, 200, 186), g.uniform(.8, 1.1)), rough=.95, caps=False)
    part('Muffler'); lathe(V3(0, 0, 0), [(.05, -.5), (.05, -.27), (.15, -.23), (.17, -.18), (.17, .18), (.15, .23), (.045, .27), (.045, .42), (.075, .45), (.08, .62), (.068, .62), (.062, .46)], 20, (150, 140, 130), R=X, rough=.45, metal=.7, cols=[b.STEEL] * 3 + [(168, 120, 84), (150, 146, 142), (168, 120, 84)] + [b.STEEL] * 6, caps=False)
    for s in (-.1, .1): lathe(V3(s, 0, 0), [(.176, -.015), (.18, 0), (.176, .015)], 20, BLK, X, .5, .4, caps=False)
    for nm, c0 in (('Puff', (214, 214, 210)), ('Cloud', (150, 164, 180)), ('Gas', (150, 196, 74))):
        part(nm)
        for p, r in (((0, 0, 0), .24), ((.25, -.03, .03), .18), ((-.25, -.02, 0), .19), ((.1, .14, -.03), .19), ((-.12, .13, .04), .17), ((.42, -.06, 0), .11), ((-.42, -.07, .02), .12)): ball(V3(*p), r, b.shade(c0, g.uniform(.94, 1.06)), (1, .82, 1), 14, 8, .95)
    part('Teeth')
    for y, s in ((.07, -1), (-.07, 1)):
        tube([V3(.36 * sin(a), y - s * .02, .36 * cos(a)) for a in np.linspace(-1.25, 1.25, 14)], .035, (206, 74, 84), 8, rough=.3)
        for k in range(11): a = -1.15 + .23 * k; h = .13 if k in (2, 8) else .09; lathe(V3(.37 * sin(a), y, .37 * cos(a)), [(.040, 0), (.036, s * h * .5), (.004, s * h)][::s], 7, (250, 246, 230), rough=.2, caps=False)
    for nm, lid in (('Eyes', 0), ('SleepyEyes', 1)):
        part(nm)
        for s in (-1, 1):
            ball(V3(s * .17, 0, 0), .15, (252, 250, 240), n=18, m=10, rough=.12); ball(V3(s * .17 - s * .02, -.03 if lid else .01, .10), .075, (28, 30, 36), (1, 1, .9), 14, 8, .08); ball(V3(s * .17 + .02, .035, .165), .018, (255, 255, 255), n=8, m=5, rough=.1)
            if lid: lathe(V3(s * .17, 0, 0), [(.162 * cos(t), .162 * sin(t)) for t in np.linspace(.02, 1.55, 6)], 18, (84, 92, 88), rot('x', 14), .6, caps=False)
    part('CrabLegs'); C = (222, 96, 62)
    for s in (-1, 1):
        for k in range(3): z = -.22 + .2 * k; tube([V3(s * .24, 0, z), V3(s * .42, .16, z * 1.2), V3(s * .56, -.02, z * 1.35), V3(s * .60, -.24, z * 1.45)], .032, C, 7, rough=.4)
        tube([V3(s * .22, .06, .24), V3(s * .52, .10, .34), V3(s * .56, .22, .46)], .038, C, 7, rough=.4); ball(V3(s * .56, .28, .54), .10, C, (.9, 1.1, 1), 12, 7, .35)
        for t in (-1, 1): tube([V3(s * .56 + t * .05, .34, .57), V3(s * .56 + t * .085, .45, .61), V3(s * .56 + t * .015, .53, .62)], .026, b.shade(C, 1.1), 6, rough=.35)
        tube([V3(s * .09, .1, .26), V3(s * .10, .30, .33)], .014, C, 5); ball(V3(s * .10, .34, .34), .05, (252, 250, 240), n=10, m=6, rough=.15); ball(V3(s * .10, .345, .375), .027, (26, 28, 32), n=8, m=5, rough=.1)
    part('Drops')
    for k in range(26): a, r = g.uniform(0, tau), .40 * sqrt(g.uniform(0, 1)); lathe(V3(r * cos(a), g.uniform(-.75, 0), r * sin(a)), [(.001, -.022), (.013, -.010), (.010, .010), (.001, .055)], 6, (120, 190, 232), rough=.05, metal=.1, caps=False)
    part('Fins')
    for s in (-1, 1):
        R = rot('y', 12 * s); P = [R @ V3(x, 0, z) + V3(s * .17, 0, 0) for x, z in ((-.05, -.12), (-.13, .46), (-.045, .42), (.045, .46), (.13, .46), (.05, -.12))]
        for h, cc in ((.0, b.CORAL), (.02, b.shade(b.CORAL, 1.12))): b.mesh('Fins').tri_grid([p + V3(0, h, 0) for p in (P if h else P[::-1])], [V3(0, 1 if h else -1, 0)] * 6, [(.4, 0)] * 6, [b.col(cc)] * 6, [(0, i, i + 1) for i in range(1, 5)][::1] if h else [(0, i, i + 1) for i in range(1, 5)])
        for x in (-.09, 0, .09): tube([R @ V3(x * .4, .024, -.08) + V3(s * .17, 0, 0), R @ V3(x, .024, .42) + V3(s * .17, 0, 0)], .010, b.YELLOW, 5)
        ball(V3(s * .17, .04, -.06), .062, b.shade(b.CORAL, .8), (1, .8, 1.4), 12, 7, .4); tube([V3(s * .17, .05, -.06), V3(s * .13, .24, -.10)], .022, (214, 120, 104), 7)
    part('Snorkel'); tube([V3(.0, -.30, .20), V3(.10, -.32, .20), V3(.20, -.20, .10), V3(.22, .10, .02), V3(.22, .42, -.02)], .032, b.YELLOW, 10, rough=.35); tube([V3(.22, .42, -.02), V3(.22, .52, -.02)], .037, b.CORAL, 10, rough=.35)
    part('Mask'); lathe(V3(0, 0, .02), [(.30, -.10), (.33, -.06), (.33, .05), (.28, .08), (.27, .03)], 24, (34, 40, 46), rot('x', 90) @ np.diag([1., 1., .72]), .45, caps=False); lathe(V3(0, 0, .055), [(.275, 0), (.001, .012)], 24, (120, 206, 222), rot('x', 90) @ np.diag([1., 1., .72]), .04, .1, glow=.25, caps=False)
    ball(V3(0, -.10, .10), .075, (34, 40, 46), (1, 1.1, 1), 12, 7, .45); tube([V3(.33 * cos(a), .03, -.30 + .33 * sin(a) if sin(a) < 0 else -.30 + .32 * sin(a)) for a in np.linspace(0, tau, 24)][:-1], .022, b.CORAL, 6, closed=True)
    part('Tank'); lathe(V3(0, 0, 0), [(.02, -.30), (.13, -.27), (.15, -.20), (.15, .20), (.12, .28), (.045, .32), (.045, .37)], 18, b.YELLOW, rough=.3, metal=.2); pbox(V3(0, .40, 0), (.12, .05, .06), b.STEEL, rough=.3, metal=.8); lathe(V3(0, -.05, 0), [(.154, -.03), (.156, 0), (.154, .03)], 18, BLK, caps=False); lathe(V3(0, .12, 0), [(.154, -.03), (.156, 0), (.154, .03)], 18, BLK, caps=False)
    part('Shaft'); lathe(V3(0, 0, 0), [(.47, -.50), (.47, 0), (.40, 0), (.40, -.48), (.001, -.481)], 24, (112, 66, 52), rough=.95, cols=[(128, 76, 60), (120, 72, 58), (40, 28, 26), (8, 8, 10), (6, 6, 8)], caps=False)
    for r in range(4):
        for k in range(12): a = tau * (k + .5 * (r % 2)) / 12; pbox(V3(.475 * cos(a), -.44 + .125 * r, .475 * sin(a)), (.03, .105, .225), b.shade((150, 88, 68), g.uniform(.75, 1.15)), rot('y', -np.degrees(a)), .95, bevel=.01)
    for y in (-.1, -.28): tube([V3(-.12, y, .36), V3(-.12, y, .28), V3(.12, y, .28), V3(.12, y, .36)], .014, b.STEEL, 6, metal=.8)
    part('Handle'); tube([V3(-.26, 0, 0), V3(-.24, .16, 0), V3(-.16, .22, 0), V3(.16, .22, 0), V3(.24, .16, 0), V3(.26, 0, 0)], .032, (40, 44, 50), 9, rough=.4); tube([V3(-.13, .22, 0), V3(.13, .22, 0)], .046, b.CORAL, 10, rough=.5)
    for s in (-1, 1): pbox(V3(s * .26, 0, 0), (.09, .05, .08), b.STEEL, rough=.3, metal=.8)
    part('Cap'); lathe(V3(0, 0, 0), [(.27, -.08), (.27, .02), (.36, .12), (.34, .18), (.001, .20)], 24, (30, 40, 66), rot('x', -8), .7, caps=False); lathe(V3(0, -.03, 0), [(.276, -.04), (.276, .04)], 24, (18, 20, 26), rough=.3, caps=False); lathe(V3(0, -.075, .20), [(.20, 0), (.23, .012), (.20, .02)], 18, (18, 20, 26), rot('x', 14), .2); lathe(V3(0, .08, .325), [(.055, 0), (.045, .02), (.001, .03)], 6, (240, 200, 90), rot('x', 70), .25, .8)
    part('Phones'); tube([V3(.40 * cos(a), .40 * sin(a), 0) for a in np.linspace(0, pi, 14)], .035, (34, 36, 42), 8, rough=.4)
    for s in (-1, 1): lathe(V3(s * .40, -.02, 0), [(.12, -.05), (.14, -.02), (.14, .04), (.10, .07)], 18, b.MINT, rot('z', -90 * s), .5)
    part('Note'); 
    for x in (-.12, .14): ball(V3(x, -.2, 0), .07, (26, 28, 34), (1.25, .85, .5), 12, 7, .3); tube([V3(x + .07, -.18, 0), V3(x + .07, .22, 0)], .016, (26, 28, 34), 6)
    pbox(V3(.08, .20, 0), (.29, .07, .03), (26, 28, 34), rot('z', 0), .3)
    part('GreenLens'); lathe(V3(0, 0, 0), [(.42, -.04), (.40, .06), (.25, .14), (.001, .18)], 20, (70, 255, 130), rot('x', 90), .15, glow=.85, caps=False)
    part('LifeRing')
    for k in range(8): tube([V3(.42 * cos(a), 0, .42 * sin(a)) for a in np.linspace(tau * k / 8, tau * (k + 1) / 8, 6)], .115, b.CORAL if k % 2 else b.WHITE, 12, rough=.5, cap=False)
    tube([V3((.54 + .03 * abs(sin(2 * a))) * cos(a), .02, (.54 + .03 * abs(sin(2 * a))) * sin(a)) for a in np.linspace(0, tau, 33)][:-1], .016, b.ROPE, 6, closed=True)
    part('Tag'); pbox(V3(0, 0, 0), (.62, .40, .012), (250, 244, 226), rough=.85, bevel=.003); pbox(V3(0, .165, .008), (.62, .07, .004), b.CORAL, rough=.8, bevel=.001)
    for s in (-1, 1):
        A = [V3(s * .13 * cos(a) , -.03 + s * .13 * sin(a), .012) for a in np.linspace(.35, 2.75, 9)]; tube(A, .017, (30, 44, 66), 6); e, d = A[-1], unit(A[-1] - A[-2]); lathe(e, [(.045, 0), (.001, .08)], 8, (30, 44, 66), np.column_stack([np.cross(d, V3(0, 0, 1)), d, V3(0, 0, 1)]), caps=False)
    part('Lid'); lathe(V3(0, 0, 0), [(.44, -.03), (.445, .0), (.44, .012)], 8, (62, 54, 50), rot('y', 22.5), .5, .6); pbox(V3(0, .02, .1), (.18, .02, .03), BLK, rough=.4, metal=.6)
    part('Cuffs'); hoop = lambda c, r, R, k=.012: tube([R @ V3(r * cos(a), r * sin(a), 0) + c for a in np.linspace(0, tau, 21)][:-1], k, b.STEEL, 7, closed=True, rough=.22, metal=.9)
    hoop(V3(0, 0, 0), .075, rot('y', 90)); pbox(V3(0, -.085, 0), (.03, .05, .05), b.STEEL, rough=.3, metal=.9)
    for k in range(5): hoop(V3(.012 * k, -.125 - .03 * k, .01 * k), .02, rot('y', 90 * (k % 2)), .005)
    hoop(V3(.07, -.35, .06), .075, rot('y', 25)); pbox(V3(.065, -.268, .058), (.05, .05, .03), b.STEEL, rot('y', 25), .3, .9)
    part('Strings'); LINE = (150, 240, 214)
    for k in range(6): d = -.024 + .0096 * k; tube([V3(.150 + d, .40, .030), V3(.139 + d, .345, .048), V3(.0 + d * 1.25, -.235, .062)], .0024, LINE, 5, rough=.2, glow=.35)
    tube([V3(.03 * sin(t * 7) * (1 - t) - .30 * t, -.235 - .30 * t + .22 * t * (1 - t), .062 + .22 * t) for t in np.linspace(0, 1, 16)], .0028, LINE, 5, rough=.2, glow=.35)
    part('Hook'); tube([V3(0, .12, 0), V3(0, 0, 0)] + [V3(.05 - .05 * cos(a), -.05 * sin(a), 0) for a in np.linspace(.3, 3.6, 10)], .008, b.STEEL, 7, rough=.2, metal=.9)
    part('Sandwich')
    for y, c0, h in ((-.05, (226, 184, 120), .06), (0, (110, 170, 74), .03), (.03, (236, 120, 96), .03), (.075, (226, 184, 120), .06)): pbox(V3(0, y, 0), (.34, h, .30), c0, rot('y', 4 * y * 90), .85, bevel=.02)


# --- the finds ---
IM, CO, SE = 'immersion/', 'coastal_models/coastal/', 'coastal_models/second_set/'


def shorten(P, y0, h, lo, hi, keep):
    """Takes the length out of a long pole between two heights (parts of the whole)."""
    a, z = y0 + lo * h, y0 + hi * h; y = P[:, 1]
    P[:, 1] = np.where(y < a, y, np.where(y > z, y - (z - a) * (1 - keep), a + (y - a) * keep)); return P


def put(name, bits, turn=(0, 0, 0)):
    """Adds odd parts to a find: (part, place, turn in degrees, size)."""
    m = b.mesh(name)
    for what, at, tw, k in bits:
        R = rot('y', tw[1]) @ rot('x', tw[0]) @ rot('z', tw[2]); s = PARTS[what]; m.tri_grid((np.array(s.p) * k) @ R.T + V3(*at), np.array(s.n) @ R.T, s.uv, s.c, np.array(s.i).reshape(-1, 3).tolist())


def find(name, src, bits, turn=None, warp=None, only=None, move=None, tint=None, dry=0.):
    """The game's own model, one metre at its longest with its middle at the origin, and the odd parts on it."""
    if src:
        prims = [list(x) for x in model(ART / src)]
        ys = np.concatenate([x[0][:, 1] for x in prims])
        for x in prims:
            if warp: x[0] = shorten(x[0], ys.min(), np.ptp(ys), *warp)
            if only is not None: k = np.repeat(only(x[0].reshape(-1, 3, 3).mean(1)), 3); x[:4] = [y[k] for y in x[:4]]
        if turn is not None:
            R = rot('y', turn[1]) @ rot('x', turn[0]) @ rot('z', turn[2])
            for x in prims: x[0], x[1] = x[0] @ R.T, x[1] @ R.T
        al = np.concatenate([x[0] for x in prims]); lo, hi = al.min(0), al.max(0); k = 1 / (hi - lo).max(); m = b.mesh(name)
        for P, N, C, R, mi in prims:
            P = (P - (lo + hi) / 2) * k
            if move and mi in move: Q, at = move[mi]; P, N = P @ Q.T + V3(*at), N @ Q.T
            if tint and mi in tint: C = np.c_[np.tile(np.array(tint[mi]) / 255, (len(P), 1)), C[:, 3]]
            R = np.where((R > .19) & (R < .31) & [False, True], .19, R)  # .2 to .3 means fish skin in the shader
            R[:, 0] = np.maximum(R[:, 0], dry); C[:, :3] = np.clip(C[:, :3], 0, 1); m.tri_grid(P, N, R, C, np.arange(len(P)).reshape(-1, 3).tolist())
        print(f'{name:16s}', 'size', np.round((hi - lo) * k, 3), 'triangles', sum(len(x[0]) // 3 for x in prims))
    put(name, bits)


def finds():
    find('mower', IM + 'mower.glb', [('Seaweed', (0, .46, -.42), (12, 0, 0), .42), ('Seaweed', (.1, -.20, .12), (-60, 30, 0), .3), ('Puff', (.34, -.18, .02), (0, 40, 0), .34), ('Puff', (.52, -.05, -.02), (0, 80, 0), .22)])
    b.mesh('spinning_wheel'); put('spinning_wheel', [('Wheel', (0, 0, 0), (0, 0, 0), .92), ('Whoosh', (0, 0, 0), (0, 0, 0), 1.), ('Seaweed', (0, -.40, 0), (0, 90, 0), .3)])
    find('lamp_tailpipe', CO + 'Street-lamp.glb', [('Muffler', (0, -.66, -.341), (0, 90, -90), .46), ('Puff', (0, -1.04, -.341), (0, 0, 0), .4)], warp=(.16, .82, .18))
    find('toothy_hydrant', CO + 'Fire-hydrant.glb', [('Teeth', (0, .16, .03), (0, 0, 0), .52), ('Eyes', (0, .33, .12), (-14, 0, 0), .52), ('Seaweed', (0, .47, 0), (0, 0, 0), .24)])
    find('cone_crab', IM + 'cone.glb', [('CrabLegs', (0, -.40, 0), (0, 0, 0), .85)])
    find('rain_umbrella', IM + 'umbrella_open.glb', [('Cloud', (0, .20, .10), (0, 0, 0), .62), ('Drops', (0, .10, .06), (0, 0, 0), .72)])
    find('swim_pigeon', IM + 'pigeon.glb', [('Fins', (0, -.255, .02), (0, 0, 0), .7)], only=lambda c: np.abs(c[:, 2]) < .42)
    find('manhole', IM + 'manhole.glb', [('Shaft', (0, 0, 0), (0, 0, 0), .92), ('Lid', (0, .42, -.575), (75, 0, 0), 1.)], move={1: (rot('x', 75), (0, .42, -.56))})
    find('diving_chicken', 'wildlife/wildlife_chicken_rigged.glb', [('Mask', (0, .405, .35), (0, 0, 0), .29), ('Snorkel', (-.01, .405, .27), (0, 0, 0), .33)])
    find('breathing_bag', 'props_world/street_trashbag_b.glb', [('SleepyEyes', (0, .12, .27), (-16, 0, 0), .5), ('Snorkel', (0, .12, .20), (0, 0, 0), .6), ('Puff', (.14, .5, .16), (0, 0, 0), .2)], dry=1.5)
    find('burping_bin', CO + 'Litter-bin.glb', [('SleepyEyes', (0, .30, .27), (0, 0, 0), .5), ('Gas', (.05, .62, .05), (0, 20, 0), .5), ('Gas', (.26, .82, .03), (0, 60, 0), .28)])
    find('tiny_vending', IM + 'vending.glb', [('Handle', (0, .5, 0), (0, 0, 0), .8), ('Sandwich', (0, -.28, .2), (10, 0, 0), .5)])
    find('light_bar', SE + 'Police-light-bar.glb', [('Cap', (-.12, .15, 0), (0, 0, 6), .5), ('Seaweed', (.3, .08, .1), (0, 0, 0), .3)])
    find('dj_desk', SE + 'DJ-console.glb', [('Phones', (0, .1, .12), (0, 0, 0), .4), ('Note', (-.2, .34, 0), (0, 0, 10), .5), ('Note', (.24, .44, 0), (0, 0, -8), .38)])
    find('green_light', CO + 'Traffic-light.glb', [('GreenLens', (.3325, y, .054), (0, 0, 0), .112) for y in (.4215, .3035, .1855)], warp=(.22, .70, .15))
    find('line_guitar', IM + 'guitar.glb', [('Strings', (0, 0, 0), (0, 0, 0), 1.), ('Float', (-.30, -.555, .28), (0, 0, 0), 1.3), ('Hook', (-.30, -.72, .28), (0, 30, 0), 1.)], turn=(-90, 180, 0))
    find('tiny_cow', IM + 'cow.glb', [('LifeRing', (0, 0, 0), (0, 0, 0), .6)])
    find('own_parcel', SE + 'Parcels.glb', [('Tag', (.13, -.24, .322), (0, 0, 0), .5), ('Barnacles', (-.2, .49, .1), (0, 0, 0), .2), ('Seaweed', (.2, .5, .28), (0, 0, 0), .4)])
    put('briefcase', [('Briefcase', (0, -.31, 0), (0, 0, 0), 2.1), ('Barnacles', (.26, -.14, .143), (90, 0, 0), .26), ('Seaweed', (-.28, .33, .165), (0, 0, 0), .5), ('Cuffs', (.10, .415, .02), (-31, 0, 0), 1.)])
    put('parking_ticket', [('Ticket', (0, -.1, 0), (0, 0, 0), 4.6), ('LifeRing', (0, -.05, 0), (0, 0, 0), .8)])


NAMES = ('mower', 'spinning_wheel', 'lamp_tailpipe', 'toothy_hydrant', 'cone_crab', 'rain_umbrella', 'swim_pigeon', 'manhole', 'diving_chicken', 'breathing_bag', 'burping_bin', 'tiny_vending', 'light_bar', 'dj_desk', 'green_light', 'line_guitar', 'tiny_cow', 'own_parcel', 'briefcase', 'parking_ticket')

if __name__ == '__main__':
    ART, o = Path(sys.argv[1]), Path(sys.argv[2]); o.mkdir(parents=True, exist_ok=True)
    fishing_kit(); odd_parts(); PARTS = dict(b.M); b.M.clear(); finds()
    for k in list(b.M): b.M[k + '_odd'] = b.M.pop(k)  # a name that ends in _wheel would be read as a car's wheel
    b.write_glb(o / 'odd_finds.glb', [k + '_odd' for k in NAMES])
