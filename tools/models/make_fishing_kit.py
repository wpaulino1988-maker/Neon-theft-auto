"""Rod, float and catches for the fishing at the South Beach jetty: makes fishing_kit.glb from code.

Our own design (2026-12-23). Needs Python and numpy; uses the shapes of make_boat_shop.py beside it:
    python tools/models/make_fishing_kit.py assets/props_world
Metres, Y up. One node per thing, all with one material: vertex colour (sRGB), UV: roughness, metallic.
  Rod     stands on its butt, tip up; the line's side is +Z
  Float   its middle at the origin
  Bream, Striped, Long, Round, Eel   fish one metre long, nose towards +Z, coloured by a tint in the shader
  Briefcase, Ticket
"""
import sys
from math import cos, pi, sin, sqrt, tau
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import numpy as np
import make_boat_shop as b
from make_boat_shop import V3, col, lathe, pbox, rot, tube, unit

BLK = (30, 32, 36)
INK = (26, 28, 30)


def part(name):
    b.PLAIN = name


def fish(name, H, W, n=22, m=14, tail=.20, dorsal=.13, mark=None, mouth=.035, forked=.5, back=(.32, .85)):
    """H and W give half height and half width along the body, 0 at the nose, 1 at the root of the tail."""
    part(name); P, N, C, F = [], [], [], []; L = 1 - tail
    for i in range(n + 1):
        t = i / n; h, w = H(t), W(t)
        for j in range(m):
            a = tau * j / m; up = sin(a); P.append(V3(cos(a) * w, up * h, .5 - t * L)); dh = (H(min(1, t + .02)) - H(max(0, t - .02))) / (.04 * L)
            N.append(unit(V3(cos(a) / max(w, .01), up / max(h, .01), 0)) * 1.0 + V3(0, 0, dh * .8)); g = .98 - .40 * max(0, min(1, (up + .15) / .8)) ** .8
            if mark: g *= mark(t, up)
            C.append((g, g, g, 1))
    for i in range(n):
        for j in range(m): F.append((i * m + j, (i + 1) * m + j, (i + 1) * m + (j + 1) % m, i * m + (j + 1) % m))
    b.mesh(name).tri_grid(P, [unit(x) for x in N], [(.28, .25)] * len(P), C, F)

    def fin(pts, shade=.58):
        q = [V3(*p) for p in pts]; c = (shade, shade, shade, 1)
        for s in (1, -1):
            k = q if s > 0 else q[::-1]; b.mesh(name).tri_grid(k, [V3(s, 0, 0)] * len(k), [(.5, 0)] * len(k), [c] * len(k), [(0, i, i + 1) for i in range(1, len(k) - 1)])
    zt = .5 - L; ht = H(1); fin([(0, 0, zt + .03), (0, ht + tail * .75, zt - tail), (0, ht * .3 + .01, zt - tail * (1 - forked)), (0, 0, zt - tail * (1 - forked))]); fin([(0, 0, zt + .03), (0, 0, zt - tail * (1 - forked)), (0, -ht * .3 - .01, zt - tail * (1 - forked)), (0, -ht - tail * .75, zt - tail)])
    if dorsal:
        top = [(t, H(t)) for t in np.linspace(*back, 7)]; q = [(0, h * .92, .5 - t * L) for t, h in top] + [(0, h + dorsal * (.35 + .65 * sin(pi * (1 - (t - back[0]) / (back[1] - back[0])) ** .7)), .5 - t * L - .03) for t, h in top[::-1]]
        for i in range(6): fin([q[i], q[i + 1], q[12 - i], q[13 - i]])
        fin([(0, -H(.72) * .9, .5 - .72 * L), (0, -H(.72) - dorsal * .7, .5 - .80 * L), (0, -H(.9) * .9, .5 - .90 * L)])
    for s in (-1, 1):
        w = W(.3); fin([(s * w * .95, -H(.3) * .15, .5 - .30 * L), (s * (w + .05), -H(.3) * .35, .5 - .46 * L), (s * (w + .02), -H(.3) * .75, .5 - .44 * L)], .72)
        e = V3(s * W(.13) * .93, H(.13) * .35, .5 - .13 * L); lathe(e, [(.004, -.010), (.026, -.004), (.026, .004), (.004, .012)], 10, (255, 250, 225), rot('z', -90 * s), .15); lathe(e + V3(s * .006, 0, 0), [(.004, -.006), (.014, .002), (.012, .009), (.003, .012)], 8, INK, rot('z', -90 * s), .1)
    if mouth: tube([V3(-W(.02) * .9, -H(.02) * .3, .5 - .035 * L), V3(0, -H(.0) * .3 - .004, .5 + .004), V3(W(.02) * .9, -H(.02) * .3, .5 - .035 * L)], .008, INK, 5)


def bump(peak, at, a=.62, c=.95, end=.16, start=.18):
    """A fish's outline: rounded nose, highest at `at`, slim before the tail."""
    def f(t):
        x = (t / at) ** a if t < at else 1 - (((t - at) / (1 - at)) ** (1 / c)) ** 1.35 * (1 - end)
        return peak * (start + (1 - start) * sin(min(1, x) * pi / 2) if t < at else x)
    return f


def rod():
    part('Rod'); L = 2.15
    lathe(V3(0, 0, 0), [(.017, 0), (.019, .02), (.016, .05), (.015, .16)], 10, (196, 156, 110), rough=.9); lathe(V3(0, .16, 0), [(.012, 0), (.012, .14)], 10, INK, rough=.35, metal=.4); lathe(V3(0, .30, 0), [(.015, 0), (.016, .06), (.013, .16), (.009, .19)], 10, (196, 156, 110), rough=.9)
    for i in range(18):  # the blank, in short lengths so that it can bend
        y0, y1 = .48 + (L - .48) * i / 18, .48 + (L - .48) * (i + 1) / 18; r = lambda y: .0078 * (1 - (y - .48) / (L - .48)) + .0016
        lathe(V3(0, 0, 0), [(r(y0), y0), (r(y1), y1)], 6, b.CORAL if i in (0, 1, 7) else (54, 96, 110), rough=.25, caps=i == 17)
    for k, y in enumerate((.62, .92, 1.20, 1.46, 1.69, 1.89, 2.04, 2.15)):
        r = .017 - .0017 * k; tube([V3(cos(a) * r, y, .010 + r + sin(a) * r) for a in np.linspace(0, tau, 10, endpoint=False)], .0016, b.STEEL, 4, True, .2, .9)
    lathe(V3(0, .23, .055), [(.020, -.022), (.027, -.018), (.027, .012), (.022, .018)], 14, b.STEEL, rot('x', 0), .25, .85); lathe(V3(0, .23, .055), [(.018, .02), (.024, .024), (.024, .045), (.019, .05)], 12, b.CORAL, rough=.35); tube([V3(0, .23, .012), V3(0, .23, .035)], .007, INK, 6)
    tube([V3(-.02, .222, .055), V3(-.055, .222, .055), V3(-.06, .20, .075)], .004, b.STEEL, 6, metal=.8, rough=.3); lathe(V3(-.062, .195, .078), [(.006, -.016), (.009, 0), (.006, .016)], 8, INK)


def build():
    rod(); part('Float'); lathe(V3(0, 0, 0), [(.003, -.075), (.004, -.045), (.026, -.018), (.031, 0), (.026, .018), (.007, .035), (.004, .085)], 12, b.WHITE, rough=.3, cols=[INK, b.WHITE, b.WHITE, b.CORAL, b.CORAL, b.CORAL])
    fish('Bream', bump(.185, .36), bump(.075, .32, end=.12))
    fish('Striped', bump(.20, .36), bump(.078, .32, end=.12), mark=lambda t, u: .30 if .16 < t < .93 and sin(t * 40) > .35 else 1.0)
    fish('Long', bump(.075, .40, .5, end=.32, start=.10), bump(.050, .40, .5, end=.22, start=.10), dorsal=.07, tail=.17, mark=lambda t, u: .22 if abs(u - .12) < .20 and t > .16 else 1.0, forked=.62)
    H = bump(.128, .42, .55, end=.20, start=.16)  # a tarpon: long, flat-sided and silver, its mouth turned up, one thread trailing from the back fin
    fish('Tarpon', H, bump(.052, .40, .55, end=.16, start=.12), n=26, m=16, tail=.20, dorsal=.13, mouth=0, forked=.80, back=(.46, .60), mark=lambda t, u: .62 if u > .80 else (.80 if u > .62 else 1.0))
    tube([V3(0, H(.58) + .035 - .02 * k, .5 - .60 * .80 - .045 * k) for k in range(5)], .004, (120, 126, 132), 5); tube([V3(-.026, -.018, .462), V3(-.012, .002, .492), V3(0, .010, .502), V3(.012, .002, .492), V3(.026, -.018, .462)], .0042, INK, 6)
    fish('Round', bump(.255, .46, .55, end=.13, start=.25), bump(.245, .46, .55, end=.13, start=.25), tail=.15, dorsal=.05, forked=.1, mark=lambda t, u: .5 if u > .3 and sin(t * 31) * sin(u * 23 + t * 9) > .45 else 1.0)
    g = np.random.default_rng(4); h = bump(.25, .46, .55, end=.13, start=.25)
    for i in range(70):
        t, a = g.uniform(.18, .82), g.uniform(0, tau); r = h(t); p = V3(cos(a) * r, sin(a) * r, .5 - t * .85); tube([p, p * V3(1.17, 1.17, 1.0)], .005, (250, 244, 226), 4)
    part('Eel'); pts = [V3(.045 * sin(z * 9), .02 * sin(z * 6), z) for z in np.linspace(.5, -.5, 34)]; P, N, C, F = [], [], [], []; m = 10
    for i, p in enumerate(pts):
        t = i / 33; r = .036 * min(1, (t * 9 + .35) ** .5) * (1 - t ** 3 * .85)
        for j in range(m): a = tau * j / m; d = V3(cos(a), sin(a) * 1.25, 0); P.append(p + d * r); N.append(unit(d)); g2 = .95 - .5 * max(0, sin(a)) - (.25 if sin(t * 60 + a * 3) > .55 else 0); C.append((g2, g2, g2, 1))
    F = [(i * m + j, (i + 1) * m + j, (i + 1) * m + (j + 1) % m, i * m + (j + 1) % m) for i in range(33) for j in range(m)]; b.mesh('Eel').tri_grid(P, N, [(.2, .1)] * len(P), C, F)
    for s in (-1, 1): lathe(V3(.045 * sin(4.3) + s * .026, .03, .475), [(.003, -.005), (.010, 0), (.006, .006)], 8, (250, 240, 200), rot('z', -90 * s), .1)
    part('Briefcase'); pbox(V3(0, .17, 0), (.46, .32, .12), (92, 58, 36), rough=.5, bevel=.02); tube([V3(-.07, .33, 0), V3(-.065, .375, 0), V3(.065, .375, 0), V3(.07, .33, 0)], .011, (60, 38, 24), 7)
    for s in (-1, 1): pbox(V3(s * .14, .30, .062), (.045, .035, .012), (214, 176, 88), rough=.25, metal=.9, bevel=.004)
    pbox(V3(.1, .335, .035), (.12, .012, .06), (122, 160, 112), rough=.9, bevel=.002, R=rot('y', 14))
    part('Ticket'); pbox(V3(0, .10, 0), (.10, .20, .004), (250, 246, 226), rough=.8, bevel=.001); pbox(V3(0, .182, .0024), (.10, .036, .002), (214, 72, 60), rough=.8, bevel=.0005)
    for i in range(5): pbox(V3(-.01 - .008 * (i % 2), .14 - .02 * i, .0026), (.062 - .016 * (i % 2), .005, .001), (70, 76, 84), rough=.8, bevel=.0002)


def main(out):
    build(); b.write_glb(out / 'fishing_kit.glb', ('Rod', 'Float', 'Bream', 'Striped', 'Long', 'Tarpon', 'Round', 'Eel', 'Briefcase', 'Ticket'))


if __name__ == '__main__':
    o = Path(sys.argv[1]); o.mkdir(parents=True, exist_ok=True); main(o)
