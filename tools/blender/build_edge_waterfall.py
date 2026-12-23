"""Builds the Edge of the World waterfall & abyss-mist sector GLBs.

Outputs:
  assets/props_world/edge_set/Waterfall-sector.glb      (near, <= 18,000 tris)
  assets/props_world/edge_set/Waterfall-sector-far.glb  (far,  <=  5,000 tris)

Each GLB exports a single node "Body" with 1 mesh and 2 primitives:
  Surface 0: WaterCurtain  (POSITION, NORMAL, TEXCOORD_0, COLOR_0)
  Surface 1: AbyssMist     (POSITION, NORMAL, TEXCOORD_0, COLOR_0)

Run with Blender 5.3 bundled Python:
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \\
      -P tools/blender/build_edge_waterfall.py -- <repo_root> [--check]
"""
import json
import math
import os
import struct
import sys

import numpy as np

# ---------------------------------------------------------------------------
# World & model contract constants (must match EdgeMath / EdgeScenery / EdgeFallPath)
# ---------------------------------------------------------------------------
LIP_R = 2400.0
MODEL_R = 1200.0
MODEL_LIP_R = 1206.0
SCALE_K = LIP_R / MODEL_LIP_R  # ~1.99004975 (X/Z scaled, Y unscaled)
ARC_DEG = 10.0
ARC_RAD = math.radians(ARC_DEG)

APRON_D_START = -38.0  # world r ~ 2312.4 m (covers inner_r = 2340 m with margin)
LIP_D = 6.0            # world r = 2400.0 m (off = 0.0)

NEAR_TRI_BUDGET = 18000
FAR_TRI_BUDGET = 5000

# EdgeFallPath.FACE control points: (world_off_m, y_m)
FACE_POINTS = [
    (0.0, 0.0),
    (4.0, -0.4),
    (10.0, -1.8),
    (16.0, -4.0),
    (21.0, -8.0),
    (25.0, -14.0),
    (27.0, -25.0),
    (30.0, -40.0),
    (34.0, -60.0),
    (39.0, -80.0),
    (43.0, -120.0),
    (56.0, -160.0),
    (65.0, -232.0),
    (66.0, -10000.0),
]

# Smooth outer envelope inside EdgeFallPath.FACE (world_off_m vs y_m).
# Monotonically decreasing y, chosen to curve smoothly like falling water
# while leaving room for 3D fluting + 2 subtle stepped ribs strictly inside FACE.
ENVELOPE_Y = np.array([
    0.0, -0.35, -1.6, -3.8, -7.8, -13.8, -24.0, -38.0,
    -58.0, -80.0, -105.0, -120.0, -160.0, -232.0, -310.0,
], dtype=np.float64)
ENVELOPE_OFF = np.array([
    0.0, 3.6, 9.2, 15.0, 20.0, 23.8, 26.2, 28.8,
    32.6, 37.2, 40.3, 41.8, 50.8, 59.5, 62.5,
], dtype=np.float64)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / np.maximum(e1 - e0, 1e-9), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def face_y(off: float) -> float:
    """Exact replica of EdgeFallPath.face_y(off)."""
    if off <= 0.0:
        return 0.0
    for i in range(1, len(FACE_POINTS)):
        x0, y0 = FACE_POINTS[i - 1]
        x1, y1 = FACE_POINTS[i]
        if off <= x1:
            t = (off - x0) / (x1 - x0)
            return y0 + t * (y1 - y0)
    return -10000.0


def face_off_for_y(y):
    """Inverse of EdgeFallPath.FACE: maximum safe outward offset for height y <= 0."""
    y_arr = np.asarray(y, dtype=np.float64)
    ys = np.array([p[1] for p in FACE_POINTS], dtype=np.float64)
    xs = np.array([p[0] for p in FACE_POINTS], dtype=np.float64)
    # ys is descending -> reverse for np.interp
    return np.interp(y_arr, ys[::-1], xs[::-1])


def sector_pt(u, d, y):
    """Godot local axes (+X right, +Y up, +Z outward) for 10 deg sector."""
    a = ARC_RAD * (u - 0.5)
    r = MODEL_R + d
    x = r * np.sin(a)
    z = r * np.cos(a) - MODEL_R
    return np.stack([x, y, z], axis=-1)


def rotate_y_plus_10(v: np.ndarray) -> np.ndarray:
    """Rotate vector by +10 deg around +Y (matching Godot Basis(Vector3.UP, +10 deg))."""
    c = math.cos(ARC_RAD)
    s = math.sin(ARC_RAD)
    x = v[..., 0] * c + v[..., 2] * s
    y = v[..., 1]
    z = -v[..., 0] * s + v[..., 2] * c
    return np.stack([x, y, z], axis=-1)


def pchip_slopes(x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """Fritsch-Carlson monotone cubic slopes for smooth non-overshooting interpolation."""
    n = len(x)
    h = np.diff(x)
    delta = np.diff(y) / h
    m = np.zeros(n, dtype=np.float64)
    for i in range(1, n - 1):
        if delta[i - 1] * delta[i] > 0.0:
            w1 = 2.0 * h[i] + h[i - 1]
            w2 = h[i] + 2.0 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / delta[i - 1] + w2 / delta[i])
    # Endpoint slopes (zero at lip? No, preserve tangent into y=0)
    m[0] = ((2.0 * h[0] + h[1]) * delta[0] - h[0] * delta[1]) / (h[0] + h[1])
    if m[0] * delta[0] <= 0.0:
        m[0] = 0.0
    elif abs(m[0]) > 3.0 * abs(delta[0]):
        m[0] = 3.0 * delta[0]
    m[-1] = ((2.0 * h[-1] + h[-2]) * delta[-1] - h[-1] * delta[-2]) / (h[-1] + h[-2])
    if m[-1] * delta[-1] <= 0.0:
        m[-1] = 0.0
    elif abs(m[-1]) > 3.0 * abs(delta[-1]):
        m[-1] = 3.0 * delta[-1]
    return m


# Precompute monotone cubic spline for envelope: t = -y >= 0 -> off(t)
_ENV_T = -ENVELOPE_Y
_ENV_M = pchip_slopes(_ENV_T, ENVELOPE_OFF)


def envelope_off(y):
    """Smooth outer world offset envelope for y <= 0, tangent-matched at lip."""
    t = np.clip(-np.asarray(y, dtype=np.float64), 0.0, _ENV_T[-1])
    idx = np.clip(np.searchsorted(_ENV_T, t, side="right") - 1, 0, len(_ENV_T) - 2)
    h = _ENV_T[idx + 1] - _ENV_T[idx]
    s = (t - _ENV_T[idx]) / h
    h00 = 2.0 * s ** 3 - 3.0 * s ** 2 + 1.0
    h10 = s ** 3 - 2.0 * s ** 2 + s
    h01 = -2.0 * s ** 3 + 3.0 * s ** 2
    h11 = s ** 3 - s ** 2
    return h00 * ENVELOPE_OFF[idx] + h10 * h * _ENV_M[idx] + h01 * ENVELOPE_OFF[idx + 1] + h11 * h * _ENV_M[idx + 1]


def smooth_ridge(phase, sharpness=0.06):
    """Periodic smooth rounded-chute ridge in [0, 1]: plump crests, crisp recessed valleys."""
    # abs(sin(phase)) smoothed -> 0 in troughs, 1 on crests
    s = np.sin(phase)
    a = np.sqrt(s * s + sharpness)
    lo = math.sqrt(sharpness)
    hi = math.sqrt(1.0 + sharpness)
    val = (a - lo) / (hi - lo)
    # Slightly fatten the upper arches for Niagara-like rounded columns
    return np.clip(val ** 0.72, 0.0, 1.0)


def periodic_bottom_y(u):
    """Ragged periodic bottom plumes in [-308, -212] using integer harmonics k in {2,3,5,7,11}."""
    tau_u = 2.0 * math.pi * u
    # Sweeping bays + dramatic sharp tapering tongues (Reference 1 silhouette)
    h = (
        0.42 * np.sin(2.0 * tau_u + 0.45)
        + 0.30 * np.sin(3.0 * tau_u + 2.10)
        + 0.24 * np.sin(5.0 * tau_u - 0.85)
        + 0.18 * np.sin(7.0 * tau_u + 1.35)
        + 0.13 * np.sin(11.0 * tau_u + 0.20)
    )
    # Normalize over [0, 1] using sampled range so plumes truly span [-306, -212]
    n = np.clip((h + 0.90) / 1.85, 0.0, 1.0)
    tongues = n ** 1.18
    return -212.0 - 94.0 * tongues  # strictly in [-306, -212] inside [-310, -210]


def flume_pattern(u, y, far=False):
    """Returns (ridge_01, relief_world_m, rib_01) strictly periodic in u in [0, 1]."""
    tau_u = 2.0 * math.pi * u
    # Subtle depth warp so chutes sway gently as they plunge (still strictly periodic in u!)
    depth = np.maximum(-y, 0.0)
    sway = 0.055 * np.sin(depth * 0.022) + 0.025 * np.sin(depth * 0.051 + 1.2)

    # Multi-scale rounded vertical chutes (integer cycles over sector -> seamless!)
    # Major monumental columns (k=5, 7, 9 -> ~46..84 m wide on 419 m arc)
    c1 = smooth_ridge(0.5 * (5.0 * tau_u + 0.30 + sway * 1.4), sharpness=0.05)
    c2 = smooth_ridge(0.5 * (7.0 * tau_u + 1.85 - sway * 1.1), sharpness=0.06)
    c3 = smooth_ridge(0.5 * (9.0 * tau_u - 0.90 + sway * 0.8), sharpness=0.07)
    # Secondary flutes (k=13, 17 -> ~25..32 m wide)
    c4 = smooth_ridge(0.5 * (13.0 * tau_u + 2.40 + sway * 1.7), sharpness=0.08)
    c5 = smooth_ridge(0.5 * (17.0 * tau_u + 0.70 - sway * 1.2), sharpness=0.09)
    if far:
        ridge = 0.34 * c1 + 0.28 * c2 + 0.20 * c3 + 0.12 * c4 + 0.06 * c5
    else:
        c6 = smooth_ridge(0.5 * (23.0 * tau_u + 1.15 + sway * 0.9), sharpness=0.10)
        ridge = 0.26 * c1 + 0.22 * c2 + 0.17 * c3 + 0.14 * c4 + 0.12 * c5 + 0.09 * c6

    # Gentle organic variation of chute strength along the arc so not all chutes are equal
    amp_mod = 0.78 + 0.22 * np.sin(3.0 * tau_u + 1.1) + 0.12 * np.cos(4.0 * tau_u - 0.6)
    amp_mod = np.clip(amp_mod, 0.55, 1.12)

    # Smooth fade-in of relief over the curling lip (flat on approach, full flutes by y = -16 m)
    lip_env = smoothstep(0.5, 16.0, depth)
    # Deepest relief in main curtain (2.0..4.4 m world relief inward from envelope)
    max_relief = (3.85 if not far else 3.4) * amp_mod
    # Deep recessed valleys pull inward: ridge=1 -> 0 m inward, ridge=0 -> max_relief inward
    relief = (1.0 - ridge) * max_relief * lip_env

    # Two subtle stepped cascade ribs (Reference 2 layered ledges around -38 m and -105 m)
    # Modulated by integer harmonics so they read organically across chutes
    rib_y1 = -38.0 + 3.2 * np.sin(4.0 * tau_u + 0.7) + 1.8 * np.sin(7.0 * tau_u - 1.1)
    rib_y2 = -105.0 + 5.5 * np.sin(3.0 * tau_u + 2.2) + 2.8 * np.sin(6.0 * tau_u + 0.3)
    rib1 = np.exp(-((y - rib_y1) / 8.5) ** 2) * (0.65 + 0.35 * c1)
    rib2 = np.exp(-((y - rib_y2) / 11.5) ** 2) * (0.60 + 0.40 * c2)
    # Slight aeration/turbulence weight on the lip curve itself (y = -0.5..-16 m)
    lip_turb = np.exp(-((y + 6.5) / 7.5) ** 2) * (0.45 + 0.55 * ridge)
    rib_mask = np.clip(np.maximum.reduce([rib1 * 0.92, rib2 * 0.85, lip_turb * 0.78]), 0.0, 1.0)

    return np.clip(ridge, 0.0, 1.0), relief, rib_mask, rib1, rib2


def build_curtain_params(far=False):
    """Defines normalized profile coordinate s in [0..n_rows-1]:
    returns (apron_ds, fall_ts, cols) where fall_ts in [0, 1] maps from y=0 to y_bottom(u).
    Trimmed flat apron rows so hero AbyssMist cumulus banks get silky-smooth geometry.
    """
    if far:
        apron_ds = np.array([-38.0, -16.0, -2.0, 6.0], dtype=np.float64)
        fall_ts = np.concatenate([
            np.linspace(0.0, 0.06, 6, endpoint=False),    # y ~ 0 .. -16 m (curling lip)
            np.linspace(0.06, 0.48, 9, endpoint=False),   # y ~ -16 .. -128 m (ribs + chutes)
            np.linspace(0.48, 1.0, 9),                    # y ~ -128 .. y_bottom (plumes)
        ])[1:]  # skip 0.0 (covered by apron d=6.0)
        cols = 41  # 40 segments (~10.5 m world)
    else:
        apron_ds = np.array([-38.0, -20.0, -7.5, -1.0, 3.0, 6.0], dtype=np.float64)
        fall_ts = np.concatenate([
            np.linspace(0.0, 0.055, 11, endpoint=False),   # curling lip (smooth rounded arc)
            np.linspace(0.055, 0.22, 9, endpoint=False),   # upper flutes & rib 1 (-38 m)
            np.linspace(0.22, 0.48, 10, endpoint=False),   # mid flutes & rib 2 (-105 m)
            np.linspace(0.48, 0.78, 6, endpoint=False),    # lower curtain
            np.linspace(0.78, 1.0, 8),                     # ragged tapering plume tips
        ])[1:]
        cols = 81  # 80 segments (~5.2 m world)
    return apron_ds, fall_ts, cols


def evaluate_curtain_strip(u, apron_ds, fall_ts, far=False):
    """Evaluates (pts, uv, col) for one column parameter u (scalar or 1D array).

    u can be any real number (including < 0 or > 1) for exact periodic central differences.
    """
    u_arr = np.atleast_1d(np.asarray(u, dtype=np.float64))
    n_apron = len(apron_ds)
    n_fall = len(fall_ts)
    n_rows = n_apron + n_fall
    n_u = len(u_arr)

    y_bot = periodic_bottom_y(u_arr)  # (n_u,)
    # Smooth lip-lip modulation (zero height! stays y = 0.0 across apron)
    d = np.zeros((n_rows, n_u), dtype=np.float64)
    y = np.zeros((n_rows, n_u), dtype=np.float64)
    col_r = np.zeros((n_rows, n_u), dtype=np.float64)
    col_g = np.zeros((n_rows, n_u), dtype=np.float64)
    col_b = np.ones((n_rows, n_u), dtype=np.float64)

    # --- Approach apron: flat y = 0.0 from d = -38.0 to d = +6.0 ---
    d[:n_apron, :] = apron_ds[:, None]
    y[:n_apron, :] = 0.0
    # Subtle flume hint emerging in the last ~18 m world before the lip (d ~ -3..+6)
    ridge_lip, _, _, _, _ = flume_pattern(u_arr[None, :], np.full((1, n_u), -6.0), far=far)
    apron_w = smoothstep(-5.0, 6.0, apron_ds)[:, None]
    col_r[:n_apron, :] = 0.25 * (1.0 - apron_w) + (0.28 + 0.58 * ridge_lip) * apron_w
    col_g[:n_apron, :] = 0.22 * smoothstep(-1.0, 6.0, apron_ds)[:, None] * (0.45 + 0.55 * ridge_lip)
    col_b[:n_apron, :] = 1.0

    # --- Curling lip & fluted curtain ---
    # Map fall_ts non-linearly so lip curvature stays uniform across varying y_bot(u):
    # First part of t uses absolute depth so ALL u share a silky uniform circular lip!
    # Wait: keep y(t, u) smoothly transitioning from uniform depth at top to y_bot(u) at bottom.
    t = fall_ts[:, None]  # (n_fall, 1)
    # Blend depth scale: near lip (y > -45 m) use fixed reference depth -255 m so the
    # lip curve is completely level and smooth across the entire 360 deg ring!
    # Deeper down, smoothly stretch/contract to hit y_bot(u) exactly at t = 1.
    blend_bot = smoothstep(0.08, 0.72, t)
    target_bot = (-255.0) * (1.0 - blend_bot) + y_bot[None, :] * blend_bot
    yf = t * target_bot
    # Enforce strictly monotonic y <= 0.0 down every column
    yf = np.minimum(yf, 0.0)
    # Ensure exact y_bot at final row
    yf[-1, :] = y_bot

    ridge, relief, rib_mask, rib1, rib2 = flume_pattern(u_arr[None, :], yf, far=far)

    # Outer envelope strictly inside EdgeFallPath.FACE
    off_env = envelope_off(yf)
    # Add very subtle rounded cascade ledge bulges around -38 m and -105 m (staying inside FACE!)
    rib_bulge = (rib1 * 1.15 + rib2 * 1.25) * smoothstep(2.0, 20.0, -yf)
    # Pull recessed troughs inward (3D vertical water chutes)
    off = off_env + rib_bulge - relief

    # Taper bottom 65 m above y_bot(u): fade COLOR.b 1 -> 0 and tuck valleys gently inward
    dist_from_bot = yf - y_bot[None, :]  # 0 at bottom tip, positive above
    # Valleys taper slightly earlier than crests -> crisp pointed water tongues!
    taper_span = 68.0 - 18.0 * ridge
    b_fade = smoothstep(0.0, taper_span, dist_from_bot)
    inward_taper = (1.0 - b_fade) * (2.6 + 2.2 * (1.0 - ridge)) * smoothstep(100.0, 220.0, -yf)
    off = off - inward_taper

    # Strictly clamp every vertex with y < -0.1 inside EdgeFallPath.FACE - 0.15 m margin
    safe_off = np.maximum(face_off_for_y(yf) - 0.15, 0.0)
    # Smoothly preserve tangency right at the lip (0..0.4 m depth)
    clamp_w = smoothstep(0.0, 0.6, -yf)
    off = off * (1.0 - clamp_w) + np.minimum(off, safe_off) * clamp_w
    off = np.maximum(off, 0.0)

    df = LIP_D + off / SCALE_K
    d[n_apron:, :] = df
    y[n_apron:, :] = yf

    # Blend ridge R cleanly from lip into vertical curtain
    lip_blend = smoothstep(0.0, 10.0, -yf)
    col_r[n_apron:, :] = (0.28 + 0.58 * ridge) * (1.0 - lip_blend) + ridge * lip_blend
    col_g[n_apron:, :] = rib_mask
    col_b[n_apron:, :] = b_fade

    # Convert (u, d, y) to local Godot coordinates
    u_grid = np.broadcast_to(u_arr[None, :], (n_rows, n_u))
    pts = sector_pt(u_grid, d, y)  # (n_rows, n_u, 3)

    # Continuous world-metre arc-length UV.y along flow (zero stretching around the bend!)
    dd_world = np.diff(d, axis=0) * SCALE_K
    dy = np.diff(y, axis=0)
    ds = np.hypot(dd_world, dy)
    arc_v = np.zeros((n_rows, n_u), dtype=np.float64)
    arc_v[1:, :] = np.cumsum(ds, axis=0)

    uv = np.stack([u_grid, arc_v], axis=-1)
    col = np.stack([col_r, col_g, col_b, np.ones_like(col_r)], axis=-1)
    return pts, uv, np.clip(col, 0.0, 1.0)


def build_water_curtain(far=False):
    """Builds Surface 0 (WaterCurtain) with exact periodic boundary positions and normals."""
    apron_ds, fall_ts, cols = build_curtain_params(far=far)
    us = np.linspace(0.0, 1.0, cols, dtype=np.float64)
    du = us[1] - us[0]

    pts, uv, col = evaluate_curtain_strip(us, apron_ds, fall_ts, far=far)
    rows = pts.shape[0]

    # Exact periodic central-difference tangents along u (including u=-du and u=1+du!)
    pts_prev, _, _ = evaluate_curtain_strip(np.array([-du]), apron_ds, fall_ts, far=far)
    pts_next, _, _ = evaluate_curtain_strip(np.array([1.0 + du]), apron_ds, fall_ts, far=far)

    p_left = np.concatenate([pts_prev, pts[:, :-1, :]], axis=1)
    p_right = np.concatenate([pts[:, 1:, :], pts_next], axis=1)
    du_vec = p_right - p_left  # points roughly +X (tangent right)

    # Central-difference tangent along flow row (s)
    ds_vec = np.empty_like(pts)
    ds_vec[0, :] = pts[1, :] - pts[0, :]
    ds_vec[-1, :] = pts[-1, :] - pts[-2, :]
    ds_vec[1:-1, :] = pts[2:, :] - pts[:-2, :]  # points +Z on apron, -Y on curtain

    # Right-hand rule: (+Z) x (+X) = +Y on apron, (-Y) x (+X) = +Z outward on curtain!
    nrm = np.cross(ds_vec, du_vec)
    lens = np.linalg.norm(nrm, axis=-1, keepdims=True)
    nrm = nrm / np.maximum(lens, 1e-12)

    # Build CCW outward/upward-facing triangles: [a, a + cols, a + 1], [a + cols, a + cols + 1, a + 1]
    r_idx, c_idx = np.mgrid[0:rows - 1, 0:cols - 1]
    a = (r_idx * cols + c_idx).ravel()
    tris = np.stack([
        a, a + cols, a + 1,
        a + cols, a + cols + 1, a + 1,
    ], axis=1).ravel().astype(np.uint32)

    return (
        pts.reshape(-1, 3).astype(np.float32),
        nrm.reshape(-1, 3).astype(np.float32),
        uv.reshape(-1, 2).astype(np.float32),
        col.reshape(-1, 4).astype(np.float32),
        tris,
    )


def value_noise_3d(p: np.ndarray, seed: int) -> np.ndarray:
    """Smooth low-frequency 3D sinusoidal pseudo-noise for velvety cumulus lobes."""
    f = float(seed) * 1.6180339
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    n = (
        0.58 * np.sin(x * 1.6 + y * 1.4 + z * 1.5 + f)
        + 0.28 * np.sin(x * 2.4 - y * 2.1 + z * 2.0 + f * 2.3)
        + 0.14 * np.cos(x * 3.1 + y * 2.7 - z * 2.9 + f * 0.7)
    )
    return n


def build_mist_lobe(u_center, off_center, y_center, rx_world, ry, rz_world,
                    segs_u, segs_v, tier_sun, density, feather, seed, y_ceil=-14.0, base_flat=0.45):
    """Builds one organically displaced, flat-bottomed cumulus/spray lobe.

    All vertices are positioned in Godot local sector coordinates and strictly clamped
    y <= y_ceil (never above sea level or interfering with boats on the lip).
    Normals are smooth seam-free outward normals for seamless Fresnel feathering.
    """
    # Unit sphere grid: theta in [0..pi] top->bottom, phi in [0..2pi]
    th = np.linspace(0.0, math.pi, segs_v + 1)[:, None]
    ph = np.linspace(0.0, 2.0 * math.pi, segs_u + 1)[None, :]
    sx = np.sin(th) * np.cos(ph)
    sy = np.cos(th) * np.ones_like(ph)
    sz = np.sin(th) * np.sin(ph)
    unit_dir = np.stack([sx, sy, sz], axis=-1)  # (v+1, u+1, 3)

    # Classic cumulus shelf profile: billowing cauliflower tops, flatter horizontal underside
    top_puff = 1.0 + 0.18 * np.clip(sy, 0.0, 1.0)
    flat_base = 1.0 - base_flat * np.clip(-sy, 0.0, 1.0) ** 1.15
    n1 = value_noise_3d(unit_dir, seed)
    n2 = value_noise_3d(unit_dir * 1.55 + 0.7, seed + 17)
    disp = 1.0 + 0.14 * n1 + 0.06 * n2

    # Local lobe offsets in (tangent_m, y_m, radial_off_m) world metres
    lx = sx * rx_world * disp * top_puff
    ly = sy * ry * disp * flat_base
    lz = sz * rz_world * disp * top_puff

    # Convert tangent world metres to sector parameter u
    r_world_at_center = LIP_R + off_center
    arc_world_total = r_world_at_center * ARC_RAD
    u_v = u_center + lx / arc_world_total
    off_v = np.maximum(off_center + lz, 26.0)
    d_v = LIP_D + off_v / SCALE_K
    y_v = np.minimum(y_center + ly, y_ceil)

    pts = sector_pt(u_v, d_v, y_v)

    # Smooth outward lobe normals aligned to sector local frame (+X tangent, +Y up, +Z outward)
    ang = ARC_RAD * (u_center - 0.5)
    t_ax = np.array([math.cos(ang), 0.0, -math.sin(ang)])
    u_ax = np.array([0.0, 1.0, 0.0])
    r_ax = np.array([math.sin(ang), 0.0, math.cos(ang)])

    # Ellipsoid gradient normal (pure silky outward dome for seamless Fresnel feathering)
    en = (
        (sx / max(rx_world, 1.0))[..., None] * t_ax
        + (sy / max(ry, 1.0))[..., None] * u_ax
        + (sz / max(rz_world, 1.0))[..., None] * r_ax
    )
    en /= np.maximum(np.linalg.norm(en, axis=-1, keepdims=True), 1e-9)

    # Periodic central-difference geometric normal (skip duplicated seam column segs_u!)
    dp_v = np.zeros_like(pts)
    dp_v[1:-1] = pts[2:] - pts[:-2]
    dp_v[0] = pts[1] - pts[0]
    dp_v[-1] = pts[-1] - pts[-2]
    unique_pts = pts[:, :-1, :]  # segs_u unique columns
    dp_u_uniq = np.roll(unique_pts, -1, axis=1) - np.roll(unique_pts, 1, axis=1)
    dp_u = np.concatenate([dp_u_uniq, dp_u_uniq[:, :1, :]], axis=1)
    gn = np.cross(dp_v, dp_u)
    gn_len = np.linalg.norm(gn, axis=-1, keepdims=True)
    gn = np.where(gn_len > 1e-6, gn / np.maximum(gn_len, 1e-6), en)
    gn = np.where(np.sum(gn * en, axis=-1, keepdims=True) < 0.0, -gn, gn)

    nrm = en * 0.85 + gn * 0.15
    nrm /= np.maximum(np.linalg.norm(nrm, axis=-1, keepdims=True), 1e-9)

    # Ensure poles & seam have identical crisp outward normals
    nrm[0, :] = u_ax
    nrm[-1, :] = -u_ax
    nrm[:, -1] = nrm[:, 0]

    # UVs: smooth sphere-mapped coordinates for billowing shader noise
    uv_x = np.broadcast_to(ph / (2.0 * math.pi), (segs_v + 1, segs_u + 1)) + seed * 0.137
    uv_y = np.broadcast_to(th / math.pi, (segs_v + 1, segs_u + 1)) + seed * 0.091
    uv = np.stack([uv_x, uv_y], axis=-1)

    # Vertex colors:
    #   R = top_sun_grad (1 sunlit puff top, 0 cool shadowed underside)
    #   G = density_var
    #   B = edge_feather
    #   A = 1.0
    top_grad = np.clip(0.5 + 0.5 * sy + 0.12 * n1, 0.0, 1.0)
    col_r = np.clip(top_grad * (0.42 + 0.58 * tier_sun) + 0.06 * np.clip(sz, 0.0, 1.0), 0.0, 1.0)
    col_g = np.clip(density * (0.84 + 0.24 * n2), 0.0, 1.0)
    col_b = np.clip(feather * (0.86 + 0.14 * (1.0 - np.abs(sy) * 0.30)), 0.0, 1.0)
    col = np.stack([col_r, col_g, col_b, np.ones_like(col_r)], axis=-1)

    # CCW outward-facing triangles (cull_back enabled in edge_waterfall_mist.gdshader)
    cols = segs_u + 1
    idx = []
    for r in range(segs_v):
        for c in range(segs_u):
            a = r * cols + c
            b = a + 1
            d0 = a + cols
            e = d0 + 1
            if r > 0:
                idx.append((a, d0, b))
            if r < segs_v - 1:
                idx.append((d0, e, b))
    tris = np.array(idx, dtype=np.uint32)
    p_flat = pts.reshape(-1, 3)
    n_flat = nrm.reshape(-1, 3)
    v0 = p_flat[tris[:, 0]]
    v1 = p_flat[tris[:, 1]]
    v2 = p_flat[tris[:, 2]]
    fn = np.cross(v1 - v0, v2 - v0)
    avg_n = n_flat[tris[:, 0]] + n_flat[tris[:, 1]] + n_flat[tris[:, 2]]
    flip = np.sum(fn * avg_n, axis=-1) < 0.0
    tris[flip] = tris[flip][:, [0, 2, 1]]

    return (
        p_flat.astype(np.float32),
        n_flat.astype(np.float32),
        uv.reshape(-1, 2).astype(np.float32),
        col.reshape(-1, 4).astype(np.float32),
        tris.ravel().astype(np.uint32),
    )


def build_abyss_mist(far=False):
    """Builds Surface 1 (AbyssMist): clean bottom spray veil + 3 cohesive cumulus cloud shelves.

    Tier 1: Lower spray veil hugging the ragged bottom breakup (y -120..-230 m, off 46..72 m),
            keeping the entire upper fluted waterfall curtain crisp and unobstructed.
    Tier 2: 3 wide, cohesive, overlapping flat-bottomed cumulus cloud shelves floating in
            open abyss air beside/below the plumes (Garry Gay Reference 1).
    """
    rng = np.random.default_rng(20261223)
    all_p, all_n, all_uv, all_c, all_i = [], [], [], [], []
    base = 0

    def add_lobe(u_c, off_c, y_c, rx, ry, rz, su, sv, sun, dens, feath, seed, y_ceil=-14.0, base_flat=0.45):
        nonlocal base
        p, n, uv, c, i = build_mist_lobe(u_c, off_c, y_c, rx, ry, rz, su, sv, sun, dens, feath, seed, y_ceil, base_flat)
        all_p.append(p)
        all_n.append(n)
        all_uv.append(uv)
        all_c.append(c)
        all_i.append(i + base)
        base += len(p)

    # --- Tier 1: Lower spray veil at the ragged bottom breakup (y = -120..-230 m) ---
    n_spray = 2 if far else 6
    su_s, sv_s = (12, 7) if far else (14, 9)
    for idx in range(n_spray):
        u_c = (idx + rng.uniform(0.28, 0.72)) / n_spray
        rx = float(rng.uniform(42.0, 58.0) if not far else rng.uniform(68.0, 86.0))
        ry = float(rng.uniform(22.0, 32.0) if not far else rng.uniform(28.0, 36.0))
        rz = float(rng.uniform(16.0, 22.0))
        off_c = float(rng.uniform(52.0, 68.0))
        y_c = float(rng.uniform(-210.0, -148.0))
        sun = float(0.50 + 0.34 * ((y_c + 230.0) / 110.0))
        dens = float(rng.uniform(0.42, 0.68))
        feath = float(rng.uniform(0.66, 0.90))
        add_lobe(u_c, off_c, y_c, rx, ry, rz, su_s, sv_s, sun, dens, feath, 100 + idx, y_ceil=-108.0, base_flat=0.30)

    # --- Tier 2: 3 cohesive wide flat-bottomed cumulus cloud shelves ---
    # Each shelf is a tightly overlapping cluster of billowing domes along a shared base plane,
    # with wide airy abyss gaps between shelves (matching Garry Gay Reference 1).
    # (u_center, off_center, base_y, shelf_width_u, max_dome_h, seed_base)
    shelves = [
        (0.19, 112.0, -82.0, 0.24, 34.0, 500),   # high sunlit shelf cresting ~ -20..-32 m
        (0.54, 134.0, -162.0, 0.28, 38.0, 600),  # grand deep floating abyss shelf
        (0.85, 102.0, -124.0, 0.22, 30.0, 700),  # mid-level drifting shelf
    ]
    if far:
        # 3 overlapping lobes per shelf matching near silhouettes exactly
        offsets_per_shelf = [
            (-0.42, -6.0, 0.80, 0.72, 0.84),
            (0.00, 4.0, 1.15, 1.00, 1.08),
            (0.42, 8.0, 0.88, 0.78, 0.88),
        ]
        su_c, sv_c = 16, 10
    else:
        # 6 tightly overlapping cauliflower domes forming each cohesive cloud shelf
        offsets_per_shelf = [
            (-0.46, -8.0, 0.76, 0.64, 0.80),
            (-0.24, 12.0, 0.94, 0.86, 0.96),
            (-0.04, -4.0, 1.16, 1.04, 1.12),  # tall sunlit center crown
            (0.16, 14.0, 0.98, 0.88, 0.98),
            (0.34, -10.0, 0.84, 0.72, 0.86),
            (0.48, 6.0, 0.70, 0.58, 0.76),
        ]
        su_c, sv_c = 20, 12

    for u_mid, off_mid, base_y, width_u, max_h, seed_base in shelves:
        for j, (du_frac, d_off, w_scale, h_scale, d_scale) in enumerate(offsets_per_shelf):
            seed = seed_base + j * 13
            u_c = max(0.06, min(0.94, u_mid + du_frac * width_u + float(rng.uniform(-0.012, 0.012))))
            off_c = max(68.0, min(168.0, off_mid + d_off + float(rng.uniform(-6.0, 6.0))))
            ry = max_h * h_scale * float(rng.uniform(0.92, 1.06))
            rx = (44.0 if not far else 58.0) * w_scale * float(rng.uniform(0.92, 1.08))
            rz = (32.0 if not far else 38.0) * d_scale * float(rng.uniform(0.92, 1.08))
            # Align undersides roughly onto shared shelf plane `base_y`!
            # Remember flat bottom reaches y_c - ry * (1 - 0.50) * 1.10 ≈ y_c - 0.55 * ry
            y_c = base_y + ry * 0.55 + float(rng.uniform(-4.0, 4.0))
            # Guarantee rounded top stays safely below y = -14 m (no snow mounds, no flat clipping)
            y_c = min(-14.0 - ry * 1.28, y_c)
            sun = float(0.70 + 0.30 * ((y_c + 200.0) / 160.0)) * (0.90 + 0.10 * h_scale)
            dens = float(0.74 + 0.22 * h_scale)
            feath = float(0.84 + 0.14 * (1.0 - abs(du_frac)))
            add_lobe(u_c, off_c, y_c, rx, ry, rz, su_c, sv_c, sun, dens, feath, seed, y_ceil=-8.0, base_flat=0.52)

    return (
        np.concatenate(all_p),
        np.concatenate(all_n),
        np.concatenate(all_uv),
        np.concatenate(all_c),
        np.concatenate(all_i),
    )


def write_two_surface_glb(out_path: str, curtain, mist):
    """Writes a glTF 2.0 binary with 1 node 'Body', 1 mesh, 2 primitives."""
    blob = bytearray()
    g = {
        "asset": {"version": "2.0", "generator": "build_edge_waterfall.py"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"name": "Body", "mesh": 0}],
        "meshes": [{"name": "Body", "primitives": []}],
        "materials": [
            {
                "name": "WaterCurtain",
                "doubleSided": False,
                "pbrMetallicRoughness": {
                    "baseColorFactor": [0.05, 0.28, 0.44, 1.0],
                    "metallicFactor": 0.0,
                    "roughnessFactor": 0.14,
                },
            },
            {
                "name": "AbyssMist",
                "doubleSided": False,
                "alphaMode": "BLEND",
                "pbrMetallicRoughness": {
                    "baseColorFactor": [0.90, 0.95, 0.98, 0.58],
                    "metallicFactor": 0.0,
                    "roughnessFactor": 0.95,
                },
            },
        ],
        "accessors": [],
        "bufferViews": [],
        "buffers": [],
    }

    def acc(arr: np.ndarray, ctype: int, kind: str, target: int, bounds: bool = False) -> int:
        while len(blob) % 4:
            blob.append(0)
        g["bufferViews"].append({
            "buffer": 0,
            "byteOffset": len(blob),
            "byteLength": arr.nbytes,
            "target": target,
        })
        blob.extend(arr.tobytes())
        a = {
            "bufferView": len(g["bufferViews"]) - 1,
            "componentType": ctype,
            "count": int(len(arr)),
            "type": kind,
        }
        if bounds:
            a["min"] = [float(x) for x in arr.min(0)]
            a["max"] = [float(x) for x in arr.max(0)]
        g["accessors"].append(a)
        return len(g["accessors"]) - 1

    for mat_idx, (p, n, uv, c, i) in enumerate((curtain, mist)):
        prim = {
            "attributes": {
                "POSITION": acc(p.astype("<f4"), 5126, "VEC3", 34962, True),
                "NORMAL": acc(n.astype("<f4"), 5126, "VEC3", 34962, False),
                "TEXCOORD_0": acc(uv.astype("<f4"), 5126, "VEC2", 34962, False),
                "COLOR_0": acc(c.astype("<f4"), 5126, "VEC4", 34962, False),
            },
            "indices": acc(i.astype("<u4"), 5125, "SCALAR", 34963, False),
            "material": mat_idx,
        }
        g["meshes"][0]["primitives"].append(prim)

    g["buffers"].append({"byteLength": len(blob)})
    js = json.dumps(g, separators=(",", ":")).encode("utf-8")
    js += b" " * (-len(js) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "wb") as f:
        total_len = 12 + 8 + len(js) + 8 + len(blob)
        f.write(struct.pack("<III", 0x46546C67, 2, total_len))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


# ---------------------------------------------------------------------------
# Built-in GLB validator (--check)
# ---------------------------------------------------------------------------
def read_glb_prim(g, bin_data, prim):
    def read_acc(idx):
        a = g["accessors"][idx]
        bv = g["bufferViews"][a["bufferView"]]
        start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        count = a["count"]
        comp = {5126: "<f4", 5125: "<u4"}[a["componentType"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        arr = np.frombuffer(bin_data, dtype=comp, count=count * width, offset=start)
        return arr.reshape(count, width) if width > 1 else arr

    at = prim["attributes"]
    return (
        read_acc(at["POSITION"]).astype(np.float64),
        read_acc(at["NORMAL"]).astype(np.float64),
        read_acc(at["TEXCOORD_0"]).astype(np.float64),
        read_acc(at["COLOR_0"]).astype(np.float64),
        read_acc(prim["indices"]).astype(np.int64),
    )


def check_glb(path: str, tri_budget: int, label: str) -> list[str]:
    errs = []
    if not os.path.isfile(path):
        return [f"{label}: missing file {path}"]
    with open(path, "rb") as f:
        data = f.read()
    magic, ver, length = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67 or ver != 2 or length != len(data):
        return [f"{label}: invalid GLB header"]
    js_len, js_type = struct.unpack_from("<II", data, 12)
    if js_type != 0x4E4F534A:
        return [f"{label}: missing JSON chunk"]
    g = json.loads(data[20:20 + js_len].decode("utf-8"))
    bin_off = 20 + js_len
    bin_len, bin_type = struct.unpack_from("<II", data, bin_off)
    if bin_type != 0x004E4942:
        return [f"{label}: missing BIN chunk"]
    bin_data = data[bin_off + 8:bin_off + 8 + bin_len]

    # 1. Single node "Body", 1 mesh, 2 primitives
    nodes = g.get("nodes", [])
    meshes = g.get("meshes", [])
    mats = g.get("materials", [])
    if len(nodes) != 1 or nodes[0].get("name") != "Body":
        errs.append(f"{label}: expected single node 'Body', got {nodes}")
    if len(meshes) != 1:
        errs.append(f"{label}: expected 1 mesh, got {len(meshes)}")
        return errs
    prims = meshes[0].get("primitives", [])
    if len(prims) != 2:
        errs.append(f"{label}: expected 2 primitives, got {len(prims)}")
        return errs
    m0 = mats[prims[0]["material"]].get("name")
    m1 = mats[prims[1]["material"]].get("name")
    if (m0, m1) != ("WaterCurtain", "AbyssMist"):
        errs.append(f"{label}: expected materials (WaterCurtain, AbyssMist), got ({m0}, {m1})")

    wc_p, wc_n, wc_uv, wc_c, wc_i = read_glb_prim(g, bin_data, prims[0])
    ms_p, ms_n, ms_uv, ms_c, ms_i = read_glb_prim(g, bin_data, prims[1])

    wc_tris = len(wc_i) // 3
    ms_tris = len(ms_i) // 3
    total_tris = wc_tris + ms_tris
    if total_tris > tri_budget:
        errs.append(f"{label}: tris {total_tris} exceeds budget {tri_budget}")

    # Finite & unit normals
    for name, p, n, uv, c in (("WaterCurtain", wc_p, wc_n, wc_uv, wc_c), ("AbyssMist", ms_p, ms_n, ms_uv, ms_c)):
        for aname, arr in (("POSITION", p), ("NORMAL", n), ("TEXCOORD_0", uv), ("COLOR_0", c)):
            if not np.all(np.isfinite(arr)):
                errs.append(f"{label}/{name}: non-finite values in {aname}")
        n_err = float(np.max(np.abs(np.linalg.norm(n, axis=1) - 1.0)))
        if n_err > 1e-3:
            errs.append(f"{label}/{name}: non-unit normals max error {n_err:.6f}")

    # 2. Periodic seam on WaterCurtain (u=0 rotated +10 deg around (0,0,-1200) vs u=1)
    u0_mask = wc_uv[:, 0] < 1e-6
    u1_mask = wc_uv[:, 0] > 1.0 - 1e-6
    u0_idx = np.where(u0_mask)[0]
    u1_idx = np.where(u1_mask)[0]
    if len(u0_idx) != len(u1_idx) or len(u0_idx) < 10:
        errs.append(f"{label}: seam vertex count mismatch u0={len(u0_idx)} u1={len(u1_idx)}")
        max_pos_err = max_nrm_err = max_col_err = float("inf")
    else:
        # Sort both sides by UV.y (arc length along flow)
        u0_idx = u0_idx[np.argsort(wc_uv[u0_idx, 1])]
        u1_idx = u1_idx[np.argsort(wc_uv[u1_idx, 1])]
        pivot = np.array([0.0, 0.0, -MODEL_R])
        p0_rot = rotate_y_plus_10(wc_p[u0_idx] - pivot) + pivot
        n0_rot = rotate_y_plus_10(wc_n[u0_idx])
        max_pos_err = float(np.max(np.linalg.norm(p0_rot - wc_p[u1_idx], axis=1)))
        max_nrm_err = float(np.max(np.linalg.norm(n0_rot - wc_n[u1_idx], axis=1)))
        max_col_err = float(np.max(np.abs(wc_c[u0_idx] - wc_c[u1_idx])))
        max_uv_err = float(np.max(np.abs(wc_uv[u0_idx, 1] - wc_uv[u1_idx, 1])))
        if max_pos_err >= 1e-4:
            errs.append(f"{label}: seam pos error {max_pos_err:.6e} >= 1e-4")
        if max_nrm_err >= 1e-3:
            errs.append(f"{label}: seam normal error {max_nrm_err:.6e} >= 1e-3")
        if max_col_err >= 1e-4:
            errs.append(f"{label}: seam color error {max_col_err:.6e} >= 1e-4")
        if max_uv_err >= 1e-4:
            errs.append(f"{label}: seam UV.y error {max_uv_err:.6e} >= 1e-4")

    # 3. Boat clearance on WaterCurtain
    r_local = np.hypot(wc_p[:, 0], wc_p[:, 2] + MODEL_R)
    d_local = r_local - MODEL_R
    off_world = (d_local - LIP_D) * SCALE_K
    over_lip = off_world > 0.5
    margins = np.array([face_y(float(o)) - float(yy) for o, yy in zip(off_world[over_lip], wc_p[over_lip, 1])])
    min_clearance = float(margins.min()) if len(margins) else 0.0
    if min_clearance < -0.05:
        errs.append(f"{label}: boat clearance violation! min (face_y - y) = {min_clearance:.4f} m")

    # 4. Bounds & zero snow mounds (y <= 0.05 on BOTH surfaces)
    min_d = float(d_local.min())
    min_y = float(wc_p[:, 1].min())
    max_y_wc = float(wc_p[:, 1].max())
    max_y_ms = float(ms_p[:, 1].max())
    if min_d > -35.0:
        errs.append(f"{label}: WaterCurtain min d={min_d:.2f} > -35.0")
    if min_y > -200.0:
        errs.append(f"{label}: WaterCurtain min y={min_y:.2f} > -200.0")
    if max_y_wc > 0.05:
        errs.append(f"{label}: WaterCurtain max y={max_y_wc:.4f} > 0.05")
    if max_y_ms > 0.05:
        errs.append(f"{label}: AbyssMist max y={max_y_ms:.4f} > 0.05")

    # 5. Winding sanity check
    apron_mask = d_local < 4.0
    if np.any(apron_mask):
        min_apron_ny = float(wc_n[apron_mask, 1].min())
        if min_apron_ny < 0.99:
            errs.append(f"{label}: apron normal min ny={min_apron_ny:.4f} < 0.99 (winding flipped?)")
    deep_mask = wc_p[:, 1] < -20.0
    if np.any(deep_mask):
        out_dir = np.stack([wc_p[deep_mask, 0], np.zeros(np.sum(deep_mask)), wc_p[deep_mask, 2] + MODEL_R], axis=-1)
        out_dir /= np.linalg.norm(out_dir, axis=-1, keepdims=True)
        min_dot = float(np.sum(wc_n[deep_mask] * out_dir, axis=-1).min())
        if min_dot < 0.0:
            errs.append(f"{label}: curtain normal faces inward (min radial dot={min_dot:.4f})")

    # Report summary
    ms_r = np.hypot(ms_p[:, 0], ms_p[:, 2] + MODEL_R) - MODEL_R
    ms_off = (ms_r - LIP_D) * SCALE_K
    print(
        f"[{label}] tris={total_tris}/{tri_budget} (water={wc_tris}, mist={ms_tris}) "
        f"water_d=[{min_d:.2f}, {d_local.max():.2f}] water_y=[{min_y:.2f}, {max_y_wc:.3f}] "
        f"mist_off=[{ms_off.min():.1f}, {ms_off.max():.1f}] mist_y=[{ms_p[:, 1].min():.1f}, {max_y_ms:.1f}] "
        f"seam_pos={max_pos_err:.2e} seam_nrm={max_nrm_err:.2e} seam_col={max_col_err:.2e} "
        f"min_clear={min_clearance:+.3f}m"
    )
    return errs


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not args:
        print("Usage: blender -b --factory-startup -P build_edge_waterfall.py -- <repo_root> [--check]")
        sys.exit(2)
    root = args[0].replace("\\", "/").rstrip("/")
    do_check = "--check" in args
    out_dir = os.path.join(root, "assets", "props_world", "edge_set")

    near_path = os.path.join(out_dir, "Waterfall-sector.glb")
    far_path = os.path.join(out_dir, "Waterfall-sector-far.glb")

    near_curtain = build_water_curtain(far=False)
    near_mist = build_abyss_mist(far=False)
    write_two_surface_glb(near_path, near_curtain, near_mist)

    far_curtain = build_water_curtain(far=True)
    far_mist = build_abyss_mist(far=True)
    write_two_surface_glb(far_path, far_curtain, far_mist)

    if do_check:
        errs = []
        errs.extend(check_glb(near_path, NEAR_TRI_BUDGET, "NEAR"))
        errs.extend(check_glb(far_path, FAR_TRI_BUDGET, "FAR"))
        if errs:
            for e in errs:
                print("FAIL:", e)
            sys.exit(1)
        print("PASS build_edge_waterfall")
    else:
        print("DONE build_edge_waterfall")


if __name__ == "__main__":
    main()
