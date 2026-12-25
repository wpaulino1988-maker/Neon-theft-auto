"""Builds Step 2 (Vegetation & Landscapes) Highlands pilot GLBs and shared 2048 atlas.

Does NOT touch tools/blender/build_vegetation.py or any source kit.

  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup \
      -P tools/blender/build_vegetation_pilot.py -- <repo_root> [--force] [--preview <dir>]

Outputs (metres, +Y up in GLB, 1 mesh / 1 surface / 1 empty PLACEHOLDER material each):
  assets/textures/foliage/veg_atlas.png   2048x2048 RGBA shared atlas
  assets/props_world/veg_tree_a_{near,mid,far}.glb
  assets/props_world/veg_tree_b_{near,mid,far}.glb
  assets/props_world/veg_pine_{near,mid}.glb
  assets/props_world/alpine_pine_tree_far.glb
  assets/props_world/veg_undergrowth_a.glb
  assets/props_world/veg_undergrowth_b.glb
  assets/props_world/veg_grass_clump.glb
  assets/props_world/veg_hedge_2m_{near,mid}.glb
  assets/props_world/veg_ivy_panel.glb
  assets/props_world/veg_weed_{a,b}.glb
  assets/props_world/veg_rock_{a,b,c}_{near,mid}.glb

Vertex colors ("Col", FLOAT_COLOR, CORNER): R = wind sway (0 on bark/root), G = AO, B = tint.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
ROOT = os.path.abspath(ARGS[0])
FORCE = "--force" in ARGS
PREVIEW_DIR = None
if "--preview" in ARGS:
    idx = ARGS.index("--preview")
    if idx + 1 < len(ARGS):
        PREVIEW_DIR = os.path.abspath(ARGS[idx + 1])

PROPS_ENV = os.path.join(ROOT, "assets", "props_env")
PROPS_WORLD = os.path.join(ROOT, "assets", "props_world")
TEX_DIR = os.path.join(ROOT, "assets", "textures", "foliage")
ATLAS_PATH = os.path.join(TEX_DIR, "veg_atlas.png")
ATLAS_SZ = 2048

# Atlas layout in top-to-bottom pixel coords (y0, x0, y1, x1)
CELLS = {
    "leaves": (0, 0, 1024, 1024),
    "bark": (0, 1024, 512, 1536),          # 2x2 tiled 256x256 bark
    "pine": (0, 1536, 512, 2048),
    "grass_c": (512, 1024, 1024, 1536),
    "rostlinka": (512, 1536, 1024, 2048),
    "far_tree_a": (1024, 0, 1536, 512),
    "far_tree_b": (1024, 512, 1536, 1024),
    "far_pine": (1024, 1024, 1536, 1536),
    "weed_a": (1024, 1536, 1536, 2048),
    "weed_b": (1536, 0, 2048, 512),
    "ivy": (1536, 512, 2048, 1024),
    "hedge_core": (1536, 1024, 2048, 1536),
}

# Triangle budgets (target; script exits 1 if tris > int(target * 1.10) or surfaces != 1)
TRI_TARGETS = {
    "veg_tree_a_near": 800,
    "veg_tree_a_mid": 400,
    "veg_tree_a_far": 8,
    "veg_tree_b_near": 600,
    "veg_tree_b_mid": 300,
    "veg_tree_b_far": 8,
    "veg_pine_near": 584,
    "veg_pine_mid": 240,
    "alpine_pine_tree_far": 8,
    "veg_undergrowth_a": 80,
    "veg_undergrowth_b": 50,
    "veg_grass_clump": 37,
    "veg_hedge_2m_near": 160,
    "veg_hedge_2m_mid": 24,
    "veg_ivy_panel": 16,
    "veg_weed_a": 12,
    "veg_weed_b": 12,
    "veg_rock_a_near": 700,
    "veg_rock_a_mid": 200,
    "veg_rock_b_near": 700,
    "veg_rock_b_mid": 200,
    "veg_rock_c_near": 700,
    "veg_rock_c_mid": 200,
}


# ---------- image helpers (top-to-bottom float32 RGBA arrays) ----------

def img_to_array(img, size_wh=None):
    src = img
    temp = None
    if size_wh is not None and (img.size[0] != size_wh[0] or img.size[1] != size_wh[1]):
        temp = img.copy()
        temp.scale(size_wh[0], size_wh[1])
        src = temp
    w, h = src.size
    a = np.empty(w * h * 4, np.float32)
    src.pixels.foreach_get(a)
    if temp is not None:
        bpy.data.images.remove(temp)
    return a.reshape(h, w, 4)[::-1].copy()


def load_png(path, size_wh=None):
    im = bpy.data.images.load(path)
    arr = img_to_array(im, size_wh)
    bpy.data.images.remove(im)
    return arr


def save_png(arr, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    h, w = arr.shape[:2]
    if arr.shape[2] == 3:
        arr = np.dstack([arr, np.ones((h, w), np.float32)])
    im = bpy.data.images.new(os.path.basename(path), w, h, alpha=True)
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(np.clip(arr, 0.0, 1.0)[::-1].astype(np.float32).ravel())
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)


def _shrink(a, n):
    h, w = a.shape[:2]
    return a.reshape(h // n, n, w // n, n, -1).mean((1, 3))


def bleed_rgb(rgb, good):
    """Fill RGB outside good alpha mask from nearest good pixels (coarse to fine)."""
    if not np.any(good):
        return rgb
    h, w = good.shape
    levels = [(rgb * good[..., None], good.astype(np.float32))]
    cur_h, cur_w = h, w
    while min(cur_h, cur_w) > 1 and (cur_h % 2 == 0) and (cur_w % 2 == 0):
        c, m = levels[-1]
        levels.append((_shrink(c, 2), _shrink(m[..., None], 2)[..., 0]))
        cur_h //= 2
        cur_w //= 2
    c, m = levels[-1]
    fill = c / np.maximum(m, 1e-6)[..., None]
    for c, m in reversed(levels[:-1]):
        up = np.repeat(np.repeat(fill, 2, 0), 2, 1)
        k = np.clip(m * 4.0, 0.0, 1.0)[..., None]
        fill = up * (1.0 - k) + (c / np.maximum(m, 1e-6)[..., None]) * k
    return np.where(good[..., None], rgb, fill)


def clean_cutout(arr, alpha_thresh=0.55):
    out = arr.copy()
    good = out[..., 3] > alpha_thresh
    out[..., :3] = bleed_rgb(out[..., :3], good)
    return out


def resample_rgba(src, out_h, out_w):
    """Bilinear resize of top-to-bottom float32 RGBA array using numpy."""
    sh, sw = src.shape[:2]
    if sh == out_h and sw == out_w:
        return src.copy()
    ys = np.linspace(0.0, sh - 1.0, out_h, dtype=np.float32)
    xs = np.linspace(0.0, sw - 1.0, out_w, dtype=np.float32)
    y0 = np.floor(ys).astype(np.int32)
    x0 = np.floor(xs).astype(np.int32)
    y1 = np.minimum(y0 + 1, sh - 1)
    x1 = np.minimum(x0 + 1, sw - 1)
    wy = (ys - y0)[:, None, None]
    wx = (xs - x0)[None, :, None]
    top = src[y0[:, None], x0[None, :]] * (1.0 - wx) + src[y0[:, None], x1[None, :]] * wx
    bot = src[y1[:, None], x0[None, :]] * (1.0 - wx) + src[y1[:, None], x1[None, :]] * wx
    return (top * (1.0 - wy) + bot * wy).astype(np.float32)


def alpha_over_inplace(dst, src, y0, x0, wrap=False):
    """Composite src over dst at (y0, x0) using straight-alpha over."""
    dh, dw = dst.shape[:2]
    sh, sw = src.shape[:2]
    if wrap:
        ys = (np.arange(sh) + y0) % dh
        xs = (np.arange(sw) + x0) % dw
        sub = dst[np.ix_(ys, xs)]
        sa = np.clip(src[..., 3:4], 0.0, 1.0)
        da = np.clip(sub[..., 3:4], 0.0, 1.0)
        oa = sa + da * (1.0 - sa)
        num = src[..., :3] * sa + sub[..., :3] * da * (1.0 - sa)
        out_rgb = np.where(oa > 1e-5, num / np.maximum(oa, 1e-5), sub[..., :3])
        dst[np.ix_(ys, xs)] = np.concatenate([out_rgb, oa], axis=-1)
        return
    sy0 = max(0, -y0)
    sx0 = max(0, -x0)
    dy0 = max(0, y0)
    dx0 = max(0, x0)
    h = min(sh - sy0, dh - dy0)
    w = min(sw - sx0, dw - dx0)
    if h <= 0 or w <= 0:
        return
    s = src[sy0:sy0 + h, sx0:sx0 + w]
    d = dst[dy0:dy0 + h, dx0:dx0 + w]
    sa = np.clip(s[..., 3:4], 0.0, 1.0)
    da = np.clip(d[..., 3:4], 0.0, 1.0)
    oa = sa + da * (1.0 - sa)
    num = s[..., :3] * sa + d[..., :3] * da * (1.0 - sa)
    out_rgb = np.where(oa > 1e-5, num / np.maximum(oa, 1e-5), d[..., :3])
    dst[dy0:dy0 + h, dx0:dx0 + w] = np.concatenate([out_rgb, oa], axis=-1)


def stamp_crop(dst, src, crop_yxyx, dst_y, dst_x, dst_h, dst_w, flip_v=False, flip_h=False, tint=None, wrap=False, alpha_mul=1.0):
    cy0, cx0, cy1, cx1 = crop_yxyx
    c = src[cy0:cy1, cx0:cx1].copy()
    if flip_v:
        c = c[::-1]
    if flip_h:
        c = c[:, ::-1]
    c = resample_rgba(c, dst_h, dst_w)
    if tint is not None:
        c[..., :3] = np.clip(c[..., :3] * np.array(tint, np.float32)[None, None, :], 0.0, 1.0)
    if alpha_mul != 1.0:
        c[..., 3] = np.clip(c[..., 3] * alpha_mul, 0.0, 1.0)
    alpha_over_inplace(dst, c, dst_y, dst_x, wrap=wrap)


def enhance_pine_spruce_green(arr):
    """Shift muddy brownish-olive pine bough needles toward rich deep alpine spruce green."""
    out = arr.copy()
    h, w = out.shape[:2]
    rgb = out[..., :3]
    a = out[..., 3]
    opaque = a > 0.12
    lum = 0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]
    # Gentle contrast stretch around spruce needle midtone so shaded inner boughs read lush
    lum_c = np.clip((lum - 0.24) * 1.28 + 0.25, 0.03, 0.85)
    # Detect inner woody stem lightly so the twig stays darker forest-brown instead of neon green
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    u = xx / max(1.0, w - 1.0)
    v_bot = (h - 1.0 - yy) / max(1.0, h - 1.0)
    stem_prox = np.clip(1.0 - np.abs(u - 0.5) / 0.038, 0.0, 1.0) * np.clip(1.0 - (v_bot - 0.20) / 0.45, 0.0, 1.0)
    brownish = np.clip(((rgb[..., 0] - rgb[..., 1]) - 0.065) / 0.10, 0.0, 1.0)
    twig_w = np.clip(stem_prox * 0.85 + brownish * stem_prox * 0.4, 0.0, 0.90)

    # Rich healthy alpine spruce needle palette (cooler deep emerald/spruce green)
    nr = np.clip(lum_c * 0.46 + np.maximum(0.0, rgb[..., 0] - lum) * 0.20, 0.02, 0.48)
    ng = np.clip(lum_c * 1.04 + np.maximum(0.0, rgb[..., 1] - lum) * 0.45, 0.06, 0.72)
    nb = np.clip(lum_c * 0.43 + np.maximum(0.0, rgb[..., 2] - lum) * 0.15, 0.02, 0.42)
    # Warm dark bark tint for the central twig
    tr = np.clip(lum_c * 0.78, 0.04, 0.42)
    tg = np.clip(lum_c * 0.62, 0.03, 0.34)
    tb = np.clip(lum_c * 0.42, 0.02, 0.24)
    new_rgb = np.stack([
        nr * (1.0 - twig_w) + tr * twig_w,
        ng * (1.0 - twig_w) + tg * twig_w,
        nb * (1.0 - twig_w) + tb * twig_w,
    ], axis=-1)
    out[..., :3] = np.where(opaque[..., None], new_rgb, rgb)
    return out


def build_weed_a_cell(planten1_arr):
    """Build asymmetric upright broadleaf/wildflower weed tuft (512x512) from PLANTEN_1_diffuse."""
    sz = 512
    canvas = np.zeros((sz, sz, 4), np.float32)
    # All pieces in PLANTEN_1 hang upside down from roots -> flip_v=True puts base at bottom
    # Three distinct yarrow sprigs (no mirror duplicate) staggered naturally across width
    stamp_crop(canvas, planten1_arr, (540, 40, 975, 175), 32, 34, 488, 162, flip_v=True, tint=(0.92, 1.06, 0.88))
    stamp_crop(canvas, planten1_arr, (540, 200, 975, 320), 6, 176, 514, 152, flip_v=True, tint=(0.96, 1.06, 0.90))
    stamp_crop(canvas, planten1_arr, (540, 350, 975, 480), 48, 308, 472, 166, flip_v=True, tint=(0.94, 1.05, 0.90))
    # Strawberry trefoil leaves asymmetric height/placement filling mid-to-low width
    stamp_crop(canvas, planten1_arr, (700, 520, 1020, 770), 215, 28, 308, 225, flip_v=True, tint=(0.92, 1.08, 0.90))
    stamp_crop(canvas, planten1_arr, (720, 520, 1020, 770), 262, 268, 262, 206, flip_v=True, tint=(0.95, 1.07, 0.90))
    # Single hero flowering leafy clump anchored slightly off-center (no butterfly mirror!)
    stamp_crop(canvas, planten1_arr, (38, 0, 512, 265), 14, 92, 518, 330, flip_v=True, tint=(0.96, 1.08, 0.92))
    # Narrow leafy sprig on the opposite side to balance silhouette asymmetrically
    stamp_crop(canvas, planten1_arr, (20, 290, 480, 495), 95, 275, 425, 185, flip_v=True, tint=(0.92, 1.05, 0.88))
    # Low dense green cover hiding root tips near ground line
    stamp_crop(canvas, planten1_arr, (540, 40, 975, 175), 185, 130, 345, 220, flip_v=True, tint=(0.82, 0.96, 0.80))
    return clean_cutout(canvas, 0.42)


def build_weed_b_cell(plant2_arr):
    """Build upright wild roadside grass & seedhead weed clump (512x512) from PLANT_2_diffuse."""
    sz = 512
    canvas = np.zeros((sz, sz, 4), np.float32)
    # Tall seedhead stems fanning upward behind main blades
    stamp_crop(canvas, plant2_arr, (0, 620, 545, 995), 6, 40, 502, 425, flip_v=True, tint=(0.96, 1.04, 0.92))
    stamp_crop(canvas, plant2_arr, (555, 410, 985, 555), 35, 175, 470, 165, flip_v=True, tint=(0.98, 1.04, 0.90))
    # Flanking grass tufts
    stamp_crop(canvas, plant2_arr, (0, 70, 245, 315), 145, 12, 362, 285, flip_v=True, tint=(0.92, 1.04, 0.88))
    stamp_crop(canvas, plant2_arr, (0, 340, 255, 550), 135, 222, 372, 280, flip_v=True, flip_h=True, tint=(0.92, 1.04, 0.88))
    # Tall central green blade clump
    stamp_crop(canvas, plant2_arr, (555, 570, 1015, 770), 32, 130, 478, 250, flip_v=True, tint=(0.94, 1.06, 0.90))
    # Wide dense base grass clump across lower two-thirds
    stamp_crop(canvas, plant2_arr, (275, 175, 535, 585), 175, 16, 336, 480, flip_v=True, tint=(0.92, 1.05, 0.88))
    stamp_crop(canvas, plant2_arr, (275, 175, 535, 585), 215, 65, 296, 385, flip_v=True, flip_h=True, tint=(0.82, 0.95, 0.78))
    return clean_cutout(canvas, 0.42)


def build_ivy_cell(huis_leafs_arr, ivy_branches_arr):
    """Composite woody climbing stems (huis_plus_leafsleafs) + rich green ivy leaves (ivy_branches)."""
    sz = 512
    canvas = np.zeros((sz, sz, 4), np.float32)
    # Remove any stray warm autumn beech leaf edge pixels from ivy_branches_diffuse
    ivy_clean = ivy_branches_arr.copy()
    warm_leaf = (ivy_clean[..., 0] - ivy_clean[..., 1]) > 0.06
    ivy_clean[..., 3] = np.where(warm_leaf, 0.0, ivy_clean[..., 3])
    # 1. Underlayer: lush dark-green climbing ivy vine from right half of ivy_branches_diffuse
    # (Excludes orange autumn beech leaves on bottom-left!)
    ivy_vine = (155, 600, 1024, 1024)
    stamp_crop(canvas, ivy_clean, ivy_vine, 0, -25, 512, 315, tint=(0.92, 1.12, 0.88))
    stamp_crop(canvas, ivy_clean, ivy_vine, 10, 215, 502, 320, flip_h=True, tint=(0.96, 1.16, 0.92))
    stamp_crop(canvas, ivy_clean, ivy_vine, 42, 95, 470, 325, tint=(0.88, 1.08, 0.84))
    # Delicate trailing green side sprigs from top-left of ivy_branches_diffuse
    top_sprigs = (0, 0, 490, 495)
    stamp_crop(canvas, ivy_clean, top_sprigs, 0, 0, 330, 330, flip_v=True, tint=(0.95, 1.14, 0.90))
    stamp_crop(canvas, ivy_clean, top_sprigs, 120, 195, 340, 320, flip_v=True, flip_h=True, tint=(0.90, 1.10, 0.86))

    # 2. Overlayer from huis_plus_leafsleafs_diffuse: woody climbing branches + green vine sprigs
    woody_stems = (25, 400, 520, 575)
    stamp_crop(canvas, huis_leafs_arr, woody_stems, 10, 35, 502, 190, flip_v=True, tint=(0.88, 0.80, 0.68))
    stamp_crop(canvas, huis_leafs_arr, woody_stems, 20, 265, 492, 195, flip_v=True, flip_h=True, tint=(0.86, 0.78, 0.66))
    # Extra lush trailing green foliage sprigs from bottom-right of huis_plus_leafsleafs_diffuse
    trailing_green = (745, 710, 1024, 1005)
    stamp_crop(canvas, huis_leafs_arr, trailing_green, 18, 15, 290, 290, tint=(0.92, 1.18, 0.86))
    stamp_crop(canvas, huis_leafs_arr, trailing_green, 210, 225, 302, 290, flip_h=True, tint=(0.92, 1.16, 0.86))
    # 3. Extra full-height vine overlays (no cropped hard horizontal edge!) for lush lower-to-mid density
    stamp_crop(canvas, ivy_clean, ivy_vine, 25, 15, 495, 295, flip_h=True, tint=(0.84, 1.06, 0.80))
    stamp_crop(canvas, ivy_clean, ivy_vine, 65, 195, 455, 295, tint=(0.88, 1.08, 0.84))
    return clean_cutout(canvas, 0.42)


def build_hedge_core_cell(leaves_arr, ivy_branches_arr):
    """Dense opaque dark evergreen-leaf sheet (512x512, alpha=1.0) over (0.07, 0.13, 0.06)."""
    sz = 512
    canvas = np.empty((sz, sz, 4), np.float32)
    canvas[..., 0] = 0.07
    canvas[..., 1] = 0.13
    canvas[..., 2] = 0.06
    canvas[..., 3] = 1.0

    # Dense leafy sub-crops from leaves_arr (1024x1024) and dark green ivy_branches_arr
    leaf_crops = [
        (leaves_arr, (420, 145, 725, 435)),
        (leaves_arr, (255, 515, 720, 810)),
        (leaves_arr, (460, 535, 760, 825)),
        (ivy_branches_arr, (580, 610, 995, 990)),
        (ivy_branches_arr, (320, 600, 740, 960)),
    ]
    rng = np.random.default_rng(707)
    # 72 wrapped stamps so tile boundaries are completely seamless & zero bare spots remain
    for i in range(72):
        src, crop = leaf_crops[i % len(leaf_crops)]
        dh = int(rng.integers(140, 250))
        dw = int(rng.integers(140, 250))
        dy = int(rng.integers(0, sz))
        dx = int(rng.integers(0, sz))
        fh = bool(rng.integers(0, 2))
        fv = bool(rng.integers(0, 2))
        shade = float(rng.uniform(0.32, 0.56))
        if i >= 48:
            shade = float(rng.uniform(0.46, 0.72))
        tint = (shade * 0.68, shade * 0.98, shade * 0.62)
        stamp_crop(canvas, src, crop, dy, dx, dh, dw, flip_v=fv, flip_h=fh, tint=tint, wrap=True, alpha_mul=0.95)
    canvas[..., 3] = 1.0
    return canvas


def cell_uv_rect(name, pad_px=4.0):
    y0, x0, y1, x1 = CELLS[name]
    u0 = (x0 + pad_px) / ATLAS_SZ
    u1 = (x1 - pad_px) / ATLAS_SZ
    v0 = 1.0 - (y1 - pad_px) / ATLAS_SZ
    v1 = 1.0 - (y0 + pad_px) / ATLAS_SZ
    return u0, v0, u1, v1


def find_image(mat, name_hint=None):
    if mat is None or not mat.use_nodes:
        return None
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image is not None:
            if name_hint is None or name_hint.lower() in n.image.name.lower():
                return n.image
    return None


def find_basecolor_image(mat):
    if mat is None or not mat.use_nodes:
        return None
    bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return None
    todo = [lk.from_node for lk in bsdf.inputs["Base Color"].links]
    while todo:
        n = todo.pop()
        if n.type == "TEX_IMAGE" and n.image is not None:
            return n.image
        for inp in n.inputs:
            for lk in inp.links:
                todo.append(lk.from_node)
    return None


# ---------- geometry helpers ----------

def load_kit(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    return {o.name: o for o in (set(bpy.data.objects) - before) if o.type == "MESH"}


def copy_world_mesh(src, name):
    me = src.data.copy()
    me.transform(src.matrix_world)
    if src.matrix_world.determinant() < 0:
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def mesh_coords(ob):
    a = np.empty(len(ob.data.vertices) * 3, np.float32)
    ob.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def mesh_tri_count(ob):
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


def mesh_bounds(ob):
    p = mesh_coords(ob)
    return p.min(axis=0), p.max(axis=0)


def transform_mesh(ob, mat4):
    ob.data.transform(mat4)
    ob.data.update()


def set_uvs_rect(ob, cell_name, pad_px=4.0, tile_2x2=False, clamp_only=False):
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv_layer = me.uv_layers.active.data
    u0, v0, u1, v1 = cell_uv_rect(cell_name, pad_px=pad_px)
    for poly in me.polygons:
        lis = list(poly.loop_indices)
        pts = np.array([uv_layer[li].uv[:] for li in lis], np.float32)
        if tile_2x2:
            # Shift each face by integer floor so it starts in [0, 1), clamp within [0, 2]
            shift = np.floor(pts.min(axis=0))
            pts = pts - shift
            # If a large face wraps beyond 2 tiles, softly fit its span into [0, 2]
            span = pts.max(axis=0)
            for ax in (0, 1):
                if span[ax] > 2.0:
                    pts[:, ax] = np.clip(pts[:, ax], 0.0, 2.0)
            pts = pts * 0.5
        elif clamp_only:
            pts = np.clip(pts, 0.002, 0.998)
        else:
            pts = np.clip(pts, 0.0, 1.0)
        pts[:, 0] = u0 + pts[:, 0] * (u1 - u0)
        pts[:, 1] = v0 + pts[:, 1] * (v1 - v0)
        for li, uv in zip(lis, pts):
            uv_layer[li].uv = (float(uv[0]), float(uv[1]))


def make_cylindrical_uvs(ob, cell_name, v_repeat_m=3.0):
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv_layer = me.uv_layers.active.data
    u0, v0, u1, v1 = cell_uv_rect(cell_name, pad_px=2.0)
    verts = me.vertices
    for poly in me.polygons:
        us = []
        vs = []
        for li in poly.loop_indices:
            co = verts[me.loops[li].vertex_index].co
            ang = (math.atan2(co.y, co.x) / (2.0 * math.pi)) + 0.5
            us.append(ang)
            vs.append(co.z / v_repeat_m)
        # Keep seam triangle continuous
        if max(us) - min(us) > 0.5:
            us = [u + 1.0 if u < 0.5 else u for u in us]
        u_arr = np.array(us, np.float32)
        v_arr = np.array(vs, np.float32)
        u_arr -= np.floor(u_arr.min())
        v_arr -= np.floor(v_arr.min())
        u_arr = np.clip(u_arr, 0.0, 1.98) * 0.5
        v_arr = np.clip(v_arr, 0.0, 1.98) * 0.5
        for li, u, v in zip(poly.loop_indices, u_arr, v_arr):
            uv_layer[li].uv = (float(u0 + u * (u1 - u0)), float(v0 + v * (v1 - v0)))


def decimate_object(ob, target_tris):
    cur = mesh_tri_count(ob)
    if cur <= target_tris:
        return
    mod = ob.modifiers.new("Dec", "DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = max(0.0005, min(1.0, float(target_tris) / float(cur)))
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    ob.select_set(False)


def set_corner_colors(ob, colors_rgba):
    me = ob.data
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    ca = me.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    ca.data.foreach_set("color", np.asarray(colors_rgba, np.float32).ravel())
    me.color_attributes.active_color = ca
    me.color_attributes.default_color_name = "Col"


def paint_bark_colors(ob, crown_lo_z, crown_hi_z):
    me = ob.data
    n = len(me.loops)
    cols = np.empty((n, 4), np.float32)
    h_span = max(0.5, crown_hi_z - crown_lo_z)
    for li, lp in enumerate(me.loops):
        z = me.vertices[lp.vertex_index].co.z
        # Slightly darker at trunk root and deep inside canopy
        ao = 0.50 + 0.25 * max(0.0, min(1.0, 1.0 - (z - crown_lo_z) / h_span))
        if z < 0.8:
            ao *= 0.85 + 0.15 * max(0.0, z / 0.8)
        cols[li] = (0.0, ao, 0.5, 1.0)
    set_corner_colors(ob, cols)


def cluster_leaf_cards(ob, target_cards, max_scale=1.55, seed=101):
    """Groups connected leaf-card polygons, keeps one card per spatial cluster, enlarges it."""
    me = ob.data
    n_polys = len(me.polygons)
    if n_polys == 0:
        return

    # Union-find connected polygons via quantized vertex positions
    parent = list(range(n_polys))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    def union(a, b):
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[rb] = ra

    v_owner = {}
    verts = me.vertices
    for pi, poly in enumerate(me.polygons):
        for vi in poly.vertices:
            co = verts[vi].co
            key = (round(co.x * 200), round(co.y * 200), round(co.z * 200))
            if key in v_owner:
                union(pi, v_owner[key])
            else:
                v_owner[key] = pi

    comps = {}
    for pi in range(n_polys):
        comps.setdefault(find(pi), []).append(pi)
    cards = list(comps.values())
    orig_lo, orig_hi = mesh_bounds(ob)
    orig_size = orig_hi - orig_lo

    if len(cards) <= target_cards:
        # Just return single-card metadata without deleting
        card_scales = np.ones(len(cards), np.float32)
        kept = cards
    else:
        centers = np.array([
            np.mean([[verts[vi].co.x, verts[vi].co.y, verts[vi].co.z]
                     for pi in c for vi in me.polygons[pi].vertices], axis=0)
            for c in cards
        ], np.float32)
        lo = centers.min(axis=0)
        hi = centers.max(axis=0)
        span = np.maximum(hi - lo, 1e-3)

        # Binary search grid cell size to land close to target_cards
        cell_lo, cell_hi = 0.05, float(span.max())
        best_groups = None
        for _ in range(18):
            mid = 0.5 * (cell_lo + cell_hi)
            g = {}
            for ci, c in enumerate(centers):
                k = (int((c[0] - lo[0]) / mid), int((c[1] - lo[1]) / mid), int((c[2] - lo[2]) / mid))
                g.setdefault(k, []).append(ci)
            if len(g) > target_cards:
                cell_lo = mid
            else:
                cell_hi = mid
                best_groups = g
        if best_groups is None:
            best_groups = {0: list(range(len(cards)))}

        kept = []
        scales = []
        for g_idxs in best_groups.values():
            pts = centers[g_idxs]
            gc = pts.mean(axis=0)
            dists = np.linalg.norm(pts - gc, axis=1)
            pick = g_idxs[int(np.argmin(dists))]
            kept.append(cards[pick])
            scales.append(min(max_scale, math.sqrt(float(len(g_idxs)))))
        card_scales = np.array(scales, np.float32)

    # Rebuild from original mesh data directly to avoid shared-vert double scaling
    uv_src = me.uv_layers.active.data
    new_verts = []
    new_faces = []
    new_uvs = []
    new_cols = []
    rng = np.random.default_rng(seed)

    # Crown center for outward normals and AO
    crown_center = 0.5 * (orig_lo + orig_hi)
    crown_rad = np.maximum(0.5 * orig_size, 0.5)

    for ki, c_polys in enumerate(kept):
        pts_list = [np.array(verts[vi].co[:], np.float32) for pi in c_polys for vi in me.polygons[pi].vertices]
        cc = np.mean(pts_list, axis=0)
        sc = float(card_scales[ki])
        card_tint = float(rng.uniform(0.15, 0.85))
        v_map = {}
        for pi in c_polys:
            poly = me.polygons[pi]
            f_verts = []
            for li in poly.loop_indices:
                vi = me.loops[li].vertex_index
                if vi not in v_map:
                    raw = np.array(verts[vi].co[:], np.float32)
                    moved = cc + (raw - cc) * sc
                    moved[2] = max(0.35, float(moved[2]))
                    v_map[vi] = len(new_verts)
                    new_verts.append(tuple(moved.tolist()))
                f_verts.append(v_map[vi])
                uv = uv_src[li].uv
                new_uvs.append((float(uv[0]), float(uv[1])))
                # Compute vertex sway / AO / tint from moved position
                mp = np.array(new_verts[v_map[vi]], np.float32)
                rel = (mp - crown_center) / crown_rad
                radial = min(1.0, float(np.linalg.norm(rel)))
                h_frac = max(0.0, min(1.0, (mp[2] - orig_lo[2]) / max(0.5, orig_size[2])))
                sway = max(0.12, min(1.0, 0.25 + 0.55 * h_frac + 0.35 * radial))
                ao = max(0.35, min(1.0, 0.38 + 0.42 * radial + 0.25 * h_frac))
                new_cols.append((sway, ao, card_tint, 1.0))
            new_faces.append(tuple(f_verts))

    # Build new mesh
    new_me = bpy.data.meshes.new(me.name + "_clust")
    new_me.from_pydata(new_verts, [], new_faces)
    new_me.uv_layers.new(name="UVMap")
    uv_dst = new_me.uv_layers.active.data
    for i, uv in enumerate(new_uvs):
        uv_dst[i].uv = uv
    ca = new_me.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    ca.data.foreach_set("color", np.array(new_cols, np.float32).ravel())
    new_me.color_attributes.active_color = ca
    new_me.color_attributes.default_color_name = "Col"

    # Spherical outward normals so leaf clusters shade softly like a full crown
    norms = []
    for f in new_me.polygons:
        for li in f.loop_indices:
            p = np.array(new_me.vertices[new_me.loops[li].vertex_index].co[:], np.float32)
            d = (p - crown_center) / crown_rad
            d[2] += 0.28
            ln = float(np.linalg.norm(d))
            norms.append(tuple((d / max(ln, 1e-4)).tolist()))
    new_me.normals_split_custom_set(norms)
    new_me.update()

    # Check bounds parity (keep within 10% of original outline if needed)
    ob.data = new_me
    bpy.data.meshes.remove(me)


def paint_pine_bough_colors(ob):
    me = ob.data
    lo, hi = mesh_bounds(ob)
    span = np.maximum(hi - lo, 0.5)
    cols = np.empty((len(me.loops), 4), np.float32)
    for li, lp in enumerate(me.loops):
        p = np.array(me.vertices[lp.vertex_index].co[:], np.float32)
        h_frac = max(0.0, min(1.0, (p[2] - lo[2]) / span[2]))
        r = min(1.0, math.hypot(p[0], p[1]) / max(0.5, 0.5 * max(span[0], span[1])))
        sway = max(0.05, min(0.85, 0.08 + 0.55 * r + 0.25 * h_frac))
        ao = max(0.38, min(1.0, 0.42 + 0.38 * r + 0.22 * h_frac))
        tint = 0.35 + 0.30 * (math.sin(p[0] * 1.7 + p[1] * 2.3 + p[2] * 1.1) * 0.5 + 0.5)
        cols[li] = (sway, ao, tint, 1.0)
    set_corner_colors(ob, cols)


def paint_plant_colors(ob, seed=11):
    me = ob.data
    lo, hi = mesh_bounds(ob)
    h_span = max(0.1, hi[2] - lo[2])
    cols = np.empty((len(me.loops), 4), np.float32)
    for li, lp in enumerate(me.loops):
        p = me.vertices[lp.vertex_index].co
        hf = max(0.0, min(1.0, (p.z - lo[2]) / h_span))
        ao = 0.55 + 0.45 * hf
        tint = 0.30 + 0.40 * (math.sin(p.x * 5.0 + p.y * 7.0 + seed) * 0.5 + 0.5)
        cols[li] = (hf, ao, tint, 1.0)
    set_corner_colors(ob, cols)


def paint_rock_colors(ob):
    me = ob.data
    lo, hi = mesh_bounds(ob)
    h_span = max(0.5, hi[2] - lo[2])
    cols = np.empty((len(me.loops), 4), np.float32)
    for poly in me.polygons:
        nz = poly.normal.z
        for li in poly.loop_indices:
            p = me.vertices[me.loops[li].vertex_index].co
            hf = max(0.0, min(1.0, (p.z - lo[2]) / h_span))
            ao = max(0.82, min(1.0, 0.84 + 0.10 * hf + 0.06 * max(0.0, nz)))
            cols[li] = (ao, ao, ao, 1.0)
    set_corner_colors(ob, cols)


def close_and_skirt_rock(ob, skirt_z=-0.8):
    """Weld UV seam duplicates, strip debris/vertical scan spikes, remesh solid, and skirt to skirt_z."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.005)
    bm.faces.ensure_lookup_table()
    # Keep only the largest connected component (drops floating photogrammetry shards).
    seen = set()
    best = []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack = [f]
        seen.add(f.index)
        comp = []
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf.index not in seen:
                        seen.add(nf.index)
                        stack.append(nf)
        if len(comp) > len(best):
            best = comp
    keep = {f.index for f in best}
    drop_faces = [f for f in bm.faces if f.index not in keep]
    if drop_faces:
        bmesh.ops.delete(bm, geom=drop_faces, context="FACES")

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if sum(f.normal.z for f in bm.faces) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)

    # Strip narrow vertical scanned poles/tree trunks rising abruptly above surrounding rock bins.
    vpts = np.array([v.co[:] for v in bm.verts], np.float32)
    bin_sz = 0.55
    gx = np.floor(vpts[:, 0] / bin_sz).astype(np.int32)
    gy = np.floor(vpts[:, 1] / bin_sz).astype(np.int32)
    bins = {}
    for i, (bx, by) in enumerate(zip(gx, gy)):
        bins.setdefault((int(bx), int(by)), []).append(float(vpts[i, 2]))
    bin_base = {k: float(np.percentile(vs, 35)) for k, vs in bins.items()}
    bad_verts = []
    for i, v in enumerate(bm.verts):
        bx, by = int(gx[i]), int(gy[i])
        nbs = [bin_base[(bx + dx, by + dy)] for dx in (-1, 0, 1) for dy in (-1, 0, 1) if (bx + dx, by + dy) in bin_base]
        ref = float(np.median(nbs))
        if v.co.z > ref + 0.38:
            bad_verts.append(v)
    if bad_verts:
        bmesh.ops.delete(bm, geom=bad_verts, context="VERTS")
    bm.to_mesh(me)
    bm.free()
    me.update()

    # Solidify + voxel remesh converts the open photogrammetry sheet into a watertight boulder.
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    sol = ob.modifiers.new("Sol", "SOLIDIFY")
    sol.thickness = 0.55
    sol.offset = -1.0
    sol.use_rim = True
    bpy.ops.object.modifier_apply(modifier=sol.name)

    lo_z = float(mesh_bounds(ob)[0][2])
    transform_mesh(ob, Matrix.Scale(1.45, 4, (0.0, 0.0, 1.0)) @ Matrix.Translation((0.0, 0.0, -lo_z)))

    rem = ob.modifiers.new("Rem", "REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = 0.16
    rem.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=rem.name)

    bm2 = bmesh.new()
    bm2.from_mesh(ob.data)
    bm2.normal_update()
    z_lo = min(v.co.z for v in bm2.verts)
    shift = z_lo + 0.35
    for v in bm2.verts:
        v.co.z -= shift
    z_mid = 0.5 * (min(v.co.z for v in bm2.verts) + max(v.co.z for v in bm2.verts))
    for v in bm2.verts:
        if v.normal.z < -0.20 and v.co.z < z_mid:
            v.co.z = min(v.co.z, skirt_z)
    bm2.to_mesh(ob.data)
    bm2.free()
    ob.data.update()

    rem2 = ob.modifiers.new("Rem2", "REMESH")
    rem2.mode = "VOXEL"
    rem2.voxel_size = 0.16
    rem2.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=rem2.name)
    ob.select_set(False)


def join_preserving_colors(obs, name):
    """Join objects while keeping a single unified UVMap and FLOAT_COLOR 'Col' intact."""
    for ob in obs:
        me = ob.data
        if not me.uv_layers:
            me.uv_layers.new(name="UVMap")
        while len(me.uv_layers) > 1:
            me.uv_layers.remove(me.uv_layers[1])
        me.uv_layers[0].name = "UVMap"
        me.uv_layers.active = me.uv_layers[0]
        if me.color_attributes:
            me.color_attributes[0].name = "Col"
            me.color_attributes.active_color = me.color_attributes[0]
            me.color_attributes.default_color_name = "Col"
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    if joined.data.color_attributes:
        joined.data.color_attributes.active_color = joined.data.color_attributes[0]
    return joined


def apply_placeholder_mat(ob, mat_name):
    mat = bpy.data.materials.new(mat_name)
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    for p in ob.data.polygons:
        p.material_index = 0


def export_glb(ob, name, mat_name):
    out_path = os.path.join(PROPS_WORLD, name + ".glb")
    if os.path.exists(out_path) and not FORCE:
        print(f"SKIP {name}.glb (exists)")
        return mesh_tri_count(ob), mesh_bounds(ob)

    apply_placeholder_mat(ob, mat_name)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    os.makedirs(PROPS_WORLD, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_normals=True,
        export_texcoords=True,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
        export_materials="PLACEHOLDER",
        export_animations=False,
    )
    tris = mesh_tri_count(ob)
    lo, hi = mesh_bounds(ob)
    sz = hi - lo
    surfs = len(ob.data.materials)
    max_tris = int(TRI_TARGETS[name] * 1.10)
    print(f"OUT {name}.glb tris={tris} (target {TRI_TARGETS[name]}, max {max_tris}) surfs={surfs} sz=({sz[0]:.2f}, {sz[1]:.2f}, {sz[2]:.2f}) z=[{lo[2]:.2f}, {hi[2]:.2f}]")
    if tris > max_tris or surfs != 1:
        print(f"ERROR: {name} failed limit check!")
        sys.exit(1)
    return tris, (lo, hi)


def make_far_cross_mesh(name, height, width, cell_name):
    """4 crossed vertical quads (8 tris) mapped to a silhouette atlas cell."""
    u0, v0, u1, v1 = cell_uv_rect(cell_name, pad_px=4.0)
    hw = width * 0.5
    verts = []
    faces = []
    uvs = []
    cols = []
    for k in range(4):
        ang = math.pi * k / 4.0
        dx = math.cos(ang) * hw
        dy = math.sin(ang) * hw
        base = len(verts)
        verts.extend([(-dx, -dy, 0.0), (dx, dy, 0.0), (dx, dy, height), (-dx, -dy, height)])
        faces.extend([(base, base + 1, base + 2), (base, base + 2, base + 3)])
        uvs.extend([(u0, v0), (u1, v0), (u1, v1), (u0, v0), (u1, v1), (u0, v1)])
        cols.extend([
            (0.0, 0.72, 0.5, 1.0), (0.0, 0.72, 0.5, 1.0), (0.45, 0.96, 0.5, 1.0),
            (0.0, 0.72, 0.5, 1.0), (0.45, 0.96, 0.5, 1.0), (0.45, 0.96, 0.5, 1.0),
        ])
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.uv_layers.new(name="UVMap")
    uv_dst = me.uv_layers.active.data
    for i, uv in enumerate(uvs):
        uv_dst[i].uv = uv
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    set_corner_colors(ob, cols)
    me.update()
    return ob


def build_spiral_pine(name, trunk_sides, trunk_segs, n_boughs, bough_w_scale, seed=404):
    """Build procedural 13.0 m continuous golden-angle spiral alpine spruce with V-fronds & spire fins."""
    rng = np.random.default_rng(seed)
    verts = []
    faces = []
    uvs = []
    cols = []
    norms = []

    def push_tri(p0, p1, p2, uv0, uv1, uv2, c0, c1, c2, n0, n1, n2):
        b = len(verts)
        verts.extend([p0, p1, p2])
        faces.append((b, b + 1, b + 2))
        uvs.extend([uv0, uv1, uv2])
        cols.extend([c0, c1, c2])
        norms.extend([n0, n1, n2])

    def unit_vec(v):
        ln = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
        if ln < 1e-6:
            return (0.0, 0.0, 1.0)
        return (v[0] / ln, v[1] / ln, v[2] / ln)

    def conical_normal(px, py, pz, up_bias=0.38):
        r = math.hypot(px, py)
        if r < 1e-4:
            return (0.0, 0.0, 1.0)
        return unit_vec((px, py, r * up_bias + 0.18))

    # 1. Tapered cylindrical trunk (z = 0.00 -> 12.70 m, r = 0.32 -> 0.03 m, R sway = 0.0)
    bu0, bv0, bu1, bv1 = cell_uv_rect("bark", pad_px=2.0)
    z_rings = np.linspace(0.0, 12.7, trunk_segs + 1)
    r_rings = [0.32 * (1.0 - (z / 12.7)) ** 1.15 + 0.03 * (z / 12.7) for z in z_rings]
    for si in range(trunk_segs):
        z0, z1 = float(z_rings[si]), float(z_rings[si + 1])
        r0, r1 = float(r_rings[si]), float(r_rings[si + 1])
        ao0 = 0.42 + 0.25 * (1.0 - z0 / 12.7)
        ao1 = 0.42 + 0.25 * (1.0 - z1 / 12.7)
        if z0 < 0.8:
            ao0 *= 0.82 + 0.18 * (z0 / 0.8)
        v_base = (z0 / 3.0) % 0.85
        v_span = min(0.96 - v_base, (z1 - z0) / 3.0)
        v_t0 = bv0 + v_base * (bv1 - bv0)
        v_t1 = bv0 + (v_base + max(0.08, v_span)) * (bv1 - bv0)
        for k in range(trunk_sides):
            a0 = 2.0 * math.pi * k / trunk_sides
            a1 = 2.0 * math.pi * (k + 1) / trunk_sides
            p00 = (math.cos(a0) * r0, math.sin(a0) * r0, z0)
            p10 = (math.cos(a1) * r0, math.sin(a1) * r0, z0)
            p11 = (math.cos(a1) * r1, math.sin(a1) * r1, z1)
            p01 = (math.cos(a0) * r1, math.sin(a0) * r1, z1)
            u_a = bu0 + (k / trunk_sides) * (bu1 - bu0)
            u_b = bu0 + ((k + 1) / trunk_sides) * (bu1 - bu0)
            n0 = (math.cos(a0), math.sin(a0), 0.08)
            n1 = (math.cos(a1), math.sin(a1), 0.08)
            n0 = unit_vec(n0)
            n1 = unit_vec(n1)
            c0 = (0.0, ao0, 0.5, 1.0)
            c1 = (0.0, ao1, 0.5, 1.0)
            push_tri(p00, p10, p11, (u_a, v_t0), (u_b, v_t0), (u_b, v_t1), c0, c0, c1, n0, n1, n1)
            push_tri(p00, p11, p01, (u_a, v_t0), (u_b, v_t1), (u_a, v_t1), c0, c1, c1, n0, n1, n0)

    # 2. Continuous golden-angle spiral V-frond boughs (z = 1.40 .. 12.80 m)
    pu0, pv0, pu1, pv1 = cell_uv_rect("pine", pad_px=4.0)
    pu_mid = 0.5 * (pu0 + pu1)
    golden = 2.39996323
    z_lo, z_hi = 1.40, 12.80
    for i in range(n_boughs):
        # Slightly denser near lower-mid where circumference is larger
        s = (i + 0.35) / float(n_boughs)
        t = s ** 1.12
        zb = z_lo + t * (z_hi - z_lo) + float(rng.uniform(-0.07, 0.07))
        zb = max(z_lo, min(z_hi, zb))
        az = i * golden + float(rng.uniform(-0.10, 0.10))
        # Conical alpine spruce taper: reach ~3.6 m near bottom -> 0.45 m near top
        reach_base = 0.45 + (3.60 - 0.45) * ((1.0 - t) ** 0.88)
        reach = reach_base * float(rng.uniform(0.86, 1.14))
        # Droop: steeply drooping (-18..-38 deg) lower/mid, lifting smoothly to +15 deg upper
        if t < 0.10:
            droop_deg = float(rng.uniform(-19.0, -14.5))
        elif t < 0.68:
            droop_deg = float(rng.uniform(-38.0, -21.0))
        else:
            u_top = (t - 0.68) / 0.32
            droop_deg = -22.0 * (1.0 - u_top) + 16.0 * u_top + float(rng.uniform(-5.0, 5.0))
        pitch = math.radians(droop_deg)
        # Keep lowest bough tips safely above ground z = 0.10 m
        if zb + reach * math.sin(pitch) < 0.24:
            sin_lim = max(-0.95, min(0.95, (0.24 - zb) / max(reach, 0.2)))
            pitch = math.asin(sin_lim)

        # Alternating ±28 deg roll for strong 3D volume from all viewing angles
        roll_sign = 1.0 if (i % 2 == 0) else -1.0
        roll = math.radians(roll_sign * float(rng.uniform(22.0, 34.0)))
        cr, sr = math.cos(roll), math.sin(roll)

        ca, sa = math.cos(az), math.sin(az)
        fwd = Vector((ca * math.cos(pitch), sa * math.cos(pitch), math.sin(pitch))).normalized()
        side0 = Vector((-sa, ca, 0.0))
        up0 = side0.cross(fwd).normalized()
        side = (side0 * cr + up0 * sr).normalized()
        up = (up0 * cr - side0 * sr).normalized()

        # Stem starts right at the trunk axis (slightly recessed) and sweeps out
        r_trk = 0.32 * (1.0 - (zb / 12.7)) ** 1.15 + 0.03 * (zb / 12.7)
        root = Vector((ca * max(0.0, r_trk * 0.35), sa * max(0.0, r_trk * 0.35), zb))
        half_w = reach * bough_w_scale * float(rng.uniform(0.46, 0.56))
        # Arched chevron V-dihedral: center spine arches higher than left/right wing edges
        v_drop = half_w * float(rng.uniform(0.46, 0.62))
        arch_z = Vector((0.0, 0.0, reach * 0.06))

        p_base_c = root + arch_z * 0.35
        p_tip_c = root + fwd * reach
        p_base_l = root - side * half_w * 0.42 - up * v_drop * 0.35
        p_base_r = root + side * half_w * 0.42 - up * v_drop * 0.35
        p_tip_l = root + fwd * (reach * 0.90) - side * half_w - up * v_drop
        p_tip_r = root + fwd * (reach * 0.90) + side * half_w - up * v_drop

        # Clamp every vertex cleanly above ground
        def clamp_pt(v):
            return (float(v.x), float(v.y), max(0.08, float(v.z)))

        bl = clamp_pt(p_base_l)
        bc = clamp_pt(p_base_c)
        br = clamp_pt(p_base_r)
        tl = clamp_pt(p_tip_l)
        tc = clamp_pt(p_tip_c)
        tr = clamp_pt(p_tip_r)

        h_frac = max(0.0, min(1.0, (zb - 1.0) / 11.8))
        sw_in = max(0.06, min(0.85, 0.06 + 0.14 * h_frac))
        sw_out = max(0.14, min(0.85, 0.48 + 0.37 * h_frac))
        ao_in = max(0.35, min(1.0, 0.35 + 0.18 * h_frac))
        ao_out = max(0.75, min(1.0, 0.86 + 0.14 * h_frac))
        tint = float(rng.uniform(0.15, 0.90))

        c_in = (sw_in, ao_in, tint, 1.0)
        c_out = (sw_out, ao_out, tint, 1.0)
        # Left wing quad (2 tris) mapped u in [pu0, pu_mid], central twig along V-ridge
        push_tri(bl, bc, tc, (pu0, pv0), (pu_mid, pv0), (pu_mid, pv1),
                 c_in, c_in, c_out, conical_normal(*bl), conical_normal(*bc), conical_normal(*tc))
        push_tri(bl, tc, tl, (pu0, pv0), (pu_mid, pv1), (pu0, pv1),
                 c_in, c_out, c_out, conical_normal(*bl), conical_normal(*tc), conical_normal(*tl))
        # Right wing quad (2 tris) mapped u in [pu_mid, pu1]
        push_tri(bc, br, tr, (pu_mid, pv0), (pu1, pv0), (pu1, pv1),
                 c_in, c_in, c_out, conical_normal(*bc), conical_normal(*br), conical_normal(*tr))
        push_tri(bc, tr, tc, (pu_mid, pv0), (pu1, pv1), (pu_mid, pv1),
                 c_in, c_out, c_out, conical_normal(*bc), conical_normal(*tr), conical_normal(*tc))

    # 3. 3 crossed vertical crown-core / leader spire fins up upper half (5.50 .. 13.00 m, 6 tris)
    for k in range(3):
        ang = math.pi * k / 3.0 + 0.18
        dx, dy = math.cos(ang), math.sin(ang)
        hw_b = 1.65
        hw_t = 0.72
        z0, z1 = 5.50, 13.00
        p0 = (-dx * hw_b, -dy * hw_b, z0)
        p1 = (dx * hw_b, dy * hw_b, z0)
        p2 = (dx * hw_t, dy * hw_t, z1)
        p3 = (-dx * hw_t, -dy * hw_t, z1)
        tint = 0.35 + 0.25 * k
        c_lo = (0.14, 0.56, tint, 1.0)
        c_hi = (0.82, 1.00, tint, 1.0)
        push_tri(p0, p1, p2, (pu0, pv0), (pu1, pv0), (pu1, pv1),
                 c_lo, c_lo, c_hi, conical_normal(*p0, 0.55), conical_normal(*p1, 0.55), (0.0, 0.0, 1.0))
        push_tri(p0, p2, p3, (pu0, pv0), (pu1, pv1), (pu0, pv1),
                 c_lo, c_hi, c_hi, conical_normal(*p0, 0.55), (0.0, 0.0, 1.0), (0.0, 0.0, 1.0))

    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.uv_layers.new(name="UVMap")
    uv_dst = me.uv_layers.active.data
    for i, uv in enumerate(uvs):
        uv_dst[i].uv = uv
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    set_corner_colors(ob, cols)
    me.normals_split_custom_set(norms)
    me.update()
    return ob


def _add_beveled_hedge_prism(verts, faces, uvs, cols, norms, hx, hy, z_top, cell_name, top_sway, repeat_m=0.85):
    """Add a 7-sided flat-bottom rounded-top beveled prism (24 tris) mapped to cell_name."""
    u0, v0, u1, v1 = cell_uv_rect(cell_name, pad_px=3.0)
    du, dv = u1 - u0, v1 - v0
    # 7-vertex symmetrical hedge cross-section in (Y, Z)
    prof = [
        (-hy, 0.0),
        (-hy, z_top * 0.71),
        (-hy * 0.66, z_top * 0.93),
        (0.0, z_top),
        (hy * 0.66, z_top * 0.93),
        (hy, z_top * 0.71),
        (hy, 0.0),
    ]
    n_p = len(prof)
    tuck = min(0.08, hx * 0.08)

    def x_at(side_sign, py, pz):
        # Slightly tuck upper crown along X for soft beveled ends while keeping max extent = ±hx
        return side_sign * (hx - tuck * max(0.0, (pz / max(z_top, 0.1)) - 0.65) / 0.35)

    def norm_of(px, py, pz):
        cx = max(-hx * 0.65, min(hx * 0.65, px))
        dx, dy, dz = px - cx, py, pz - z_top * 0.40
        ln = math.sqrt(dx * dx + dy * dy + dz * dz)
        return (dx / ln, dy / ln, dz / ln) if ln > 1e-5 else (0.0, 0.0, 1.0)

    def col_of(pz):
        hf = max(0.0, min(1.0, pz / max(z_top, 0.1)))
        return (top_sway * hf, 0.46 + 0.46 * hf, 0.5, 1.0)

    def push_tri(p0, p1, p2, uv0, uv1, uv2):
        b = len(verts)
        verts.extend([p0, p1, p2])
        faces.append((b, b + 1, b + 2))
        uvs.extend([uv0, uv1, uv2])
        cols.extend([col_of(p0[2]), col_of(p1[2]), col_of(p2[2])])
        norms.extend([norm_of(*p0), norm_of(*p1), norm_of(*p2)])

    def map_uv(u_raw, v_raw):
        uf = 0.04 + 0.92 * (u_raw - math.floor(u_raw))
        vf = 0.04 + 0.92 * (v_raw - math.floor(v_raw))
        return (u0 + uf * du, v0 + vf * dv)

    # Track perimeter arc length for continuous side wrapping
    s_arc = [0.0]
    for i in range(1, n_p + 1):
        p_a = prof[i - 1]
        p_b = prof[i % n_p]
        s_arc.append(s_arc[-1] + math.hypot(p_b[0] - p_a[0], p_b[1] - p_a[1]))

    left_pts = [(x_at(-1.0, py, pz), py, pz) for py, pz in prof]
    right_pts = [(x_at(1.0, py, pz), py, pz) for py, pz in prof]

    # 7 side quads = 14 tris (avoid modulo wrap inside single face UV)
    for i in range(n_p):
        j = (i + 1) % n_p
        p00 = left_pts[i]
        p10 = right_pts[i]
        p11 = right_pts[j]
        p01 = left_pts[j]
        va = (s_arc[i] / repeat_m) % 0.90
        vb = va + min(0.90 - va, (s_arc[i + 1] - s_arc[i]) / repeat_m)
        if vb <= va + 0.02:
            va, vb = 0.05, 0.85
        u_lo, u_hi = u0 + 0.04 * du, u0 + 0.96 * du
        v_lo, v_hi = v0 + (0.04 + 0.92 * va) * dv, v0 + (0.04 + 0.92 * vb) * dv
        push_tri(p00, p10, p11, (u_lo, v_lo), (u_hi, v_lo), (u_hi, v_hi))
        push_tri(p00, p11, p01, (u_lo, v_lo), (u_hi, v_hi), (u_lo, v_hi))

    # 2 heptagon end caps = 5 tris each = 10 tris (total 24 tris)
    for side_sign, pts in [(-1.0, left_pts), (1.0, right_pts)]:
        p_uvs = [(u0 + (0.06 + 0.88 * ((py + hy) / max(2.0 * hy, 0.1))) * du,
                  v0 + (0.06 + 0.88 * (pz / max(z_top, 0.1))) * dv) for _, py, pz in pts]
        for k in range(1, n_p - 1):
            if side_sign < 0.0:
                push_tri(pts[0], pts[k], pts[k + 1], p_uvs[0], p_uvs[k], p_uvs[k + 1])
            else:
                push_tri(pts[0], pts[k + 1], pts[k], p_uvs[0], p_uvs[k + 1], p_uvs[k])


def build_hedge_2m_near(name="veg_hedge_2m_near"):
    """2.0 x 0.7 x 1.1 m hedge: 24-tri opaque beveled core (R=0) + 66 outer leafy cards (132 tris) = 156 tris."""
    verts, faces, uvs, cols, norms = [], [], [], [], []
    # Inner core inset slightly so outer leafy cards create a natural 2.0 x 0.7 x 1.1 m silhouette
    _add_beveled_hedge_prism(verts, faces, uvs, cols, norms, 0.86, 0.24, 0.97, "hedge_core", top_sway=0.0, repeat_m=0.82)

    # Dense lush green sub-patches inside "leaves" cell (verified high alpha coverage!)
    lu0, lv0, lu1, lv1 = cell_uv_rect("leaves", pad_px=4.0)
    ldu, ldv = lu1 - lu0, lv1 - lv0
    leaf_patches = [
        (0.14, 0.30, 0.39, 0.56),
        (0.50, 0.26, 0.77, 0.54),
        (0.52, 0.44, 0.78, 0.73),
        (0.16, 0.34, 0.36, 0.53),
        (0.53, 0.33, 0.75, 0.55),
    ]
    rng = np.random.default_rng(512)

    def push_card(center, u_axis, v_axis, hw, hh, patch, sway, ao, tint):
        c = Vector(center)
        ua = Vector(u_axis).normalized() * hw
        va = Vector(v_axis).normalized() * hh
        raw_pts = [c - ua - va, c + ua - va, c + ua + va, c - ua + va]
        # Only floor-clamp z >= 0.0 so outer leaf cards never shear into flat rectangular walls
        pts = [(float(p.x), float(p.y), max(0.0, float(p.z))) for p in raw_pts]
        p0, p1, p2, p3 = pts
        # Outward rounded normal relative to hedge centerline
        cx = max(-0.62, min(0.62, float(c.x)))
        n_v = Vector((c.x - cx, c.y, c.z - 0.42))
        n = tuple(n_v.normalized()) if n_v.length > 1e-4 else (0.0, 0.0, 1.0)
        su0, sv0, su1, sv1 = patch
        uv_a = (lu0 + su0 * ldu, lv0 + sv0 * ldv)
        uv_b = (lu0 + su1 * ldu, lv0 + sv0 * ldv)
        uv_c = (lu0 + su1 * ldu, lv0 + sv1 * ldv)
        uv_d = (lu0 + su0 * ldu, lv0 + sv1 * ldv)
        col = (sway, ao, tint, 1.0)
        b = len(verts)
        verts.extend([p0, p1, p2, p3])
        faces.extend([(b, b + 1, b + 2), (b, b + 2, b + 3)])
        uvs.extend([uv_a, uv_b, uv_c, uv_a, uv_c, uv_d])
        cols.extend([col, col, col, col, col, col])
        norms.extend([n, n, n, n, n, n])

    def add_oriented_card(pos, outward, hw, hh, idx):
        out_v = Vector(outward).normalized()
        ref = Vector((0.0, 0.0, 1.0)) if abs(out_v.z) < 0.85 else Vector((1.0, 0.0, 0.0))
        t1 = ref.cross(out_v).normalized()
        t2 = out_v.cross(t1).normalized()
        ang = float(rng.uniform(0.0, math.pi * 2.0))
        tilt = float(rng.uniform(0.32, 0.72))
        u_ax = t1 * math.cos(ang) + t2 * math.sin(ang) + out_v * float(rng.uniform(-0.28, 0.28))
        v_ax = (-t1 * math.sin(ang) + t2 * math.cos(ang)) * math.cos(tilt) + out_v * math.sin(tilt)
        hf = max(0.0, min(1.0, pos[2] / 1.10))
        sway = max(0.12, min(0.38, 0.12 + 0.26 * hf + float(rng.uniform(-0.02, 0.04))))
        ao = max(0.46, min(0.95, 0.48 + 0.36 * hf + float(rng.uniform(-0.05, 0.05))))
        tint = float(rng.uniform(0.18, 0.78))
        push_card(pos, u_ax, v_ax, hw, hh, leaf_patches[idx % len(leaf_patches)], sway, ao, tint)

    idx = 0
    # Front & back sides: 2 x 18 = 36 cards
    for side_y in (-1.0, 1.0):
        for r in range(2):
            for c_i in range(9):
                px = -0.82 + (c_i + float(rng.uniform(0.12, 0.88))) * (1.64 / 9.0)
                pz = 0.21 + r * 0.44 + float(rng.uniform(-0.06, 0.08))
                py = side_y * float(rng.uniform(0.21, 0.26))
                add_oriented_card((px, py, pz), (0.0, side_y, 0.24), float(rng.uniform(0.18, 0.24)), float(rng.uniform(0.18, 0.24)), idx)
                idx += 1
    # Top crown: 18 cards
    for r in range(2):
        for c_i in range(9):
            px = -0.80 + (c_i + float(rng.uniform(0.10, 0.90))) * (1.60 / 9.0)
            py = -0.14 + r * 0.28 + float(rng.uniform(-0.05, 0.05))
            pz = float(rng.uniform(0.90, 0.99))
            add_oriented_card((px, py, pz), (float(rng.uniform(-0.18, 0.18)), py * 1.4, 1.0), float(rng.uniform(0.18, 0.23)), float(rng.uniform(0.18, 0.23)), idx)
            idx += 1
    # Left & right end caps: 2 x 6 = 12 cards (total 36 + 18 + 12 = 66 cards = 132 tris; +24 core = 156 tris)
    for side_x in (-1.0, 1.0):
        for r in range(3):
            for k in range(2):
                px = side_x * float(rng.uniform(0.82, 0.89))
                py = -0.14 + k * 0.28 + float(rng.uniform(-0.05, 0.05))
                pz = 0.21 + r * 0.30 + float(rng.uniform(-0.05, 0.05))
                add_oriented_card((px, py, pz), (side_x, py * 0.8, 0.25), float(rng.uniform(0.17, 0.22)), float(rng.uniform(0.17, 0.22)), idx)
                idx += 1

    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.uv_layers.new(name="UVMap")
    uv_dst = me.uv_layers.active.data
    for i, uv in enumerate(uvs):
        uv_dst[i].uv = uv
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    set_corner_colors(ob, cols)
    me.normals_split_custom_set(norms)
    me.update()
    return ob


def build_hedge_2m_mid(name="veg_hedge_2m_mid"):
    """2.0 x 0.7 x 1.1 m beveled prism (24 tris) mapped to hedge_core, R=0.04 on top."""
    verts, faces, uvs, cols, norms = [], [], [], [], []
    _add_beveled_hedge_prism(verts, faces, uvs, cols, norms, 1.0, 0.35, 1.10, "hedge_core", top_sway=0.04, repeat_m=0.85)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.uv_layers.new(name="UVMap")
    uv_dst = me.uv_layers.active.data
    for i, uv in enumerate(uvs):
        uv_dst[i].uv = uv
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    set_corner_colors(ob, cols)
    me.normals_split_custom_set(norms)
    me.update()
    return ob


def build_ivy_panel(name="veg_ivy_panel"):
    """2.0 m wide x 3.0 m tall climbing ivy panel (16 tris), relief 0.00..0.07 m in -Y (+Z in glTF)."""
    u0, v0, u1, v1 = cell_uv_rect("ivy", pad_px=4.0)
    du, dv = u1 - u0, v1 - v0
    verts, faces, uvs, cols, norms = [], [], [], [], []

    def push_quad(p0, p1, p2, p3, uv_rect, r_lo, r_hi, ao_lo, ao_hi, tint):
        su0, sv0, su1, sv1 = uv_rect
        q_uv = [
            (u0 + su0 * du, v0 + sv0 * dv),
            (u0 + su1 * du, v0 + sv0 * dv),
            (u0 + su1 * du, v0 + sv1 * dv),
            (u0 + su0 * du, v0 + sv1 * dv),
        ]
        # Face normal points toward -Y in Blender, which exports to +Z forward in glTF +Y-up
        e1 = Vector(p1) - Vector(p0)
        e2 = Vector(p3) - Vector(p0)
        n_v = e1.cross(e2)
        if n_v.y > 0:
            n_v = -n_v
        n = tuple(n_v.normalized()) if n_v.length > 1e-5 else (0.0, -1.0, 0.0)
        b = len(verts)
        verts.extend([p0, p1, p2, p3])
        # Winding counter-clockwise when viewed from -Y
        faces.extend([(b, b + 1, b + 2), (b, b + 2, b + 3)])
        uvs.extend([q_uv[0], q_uv[1], q_uv[2], q_uv[0], q_uv[2], q_uv[3]])
        c_lo = (r_lo, ao_lo, tint, 1.0)
        c_hi = (r_hi, ao_hi, tint, 1.0)
        cols.extend([c_lo, c_lo, c_hi, c_lo, c_hi, c_hi])
        norms.extend([n, n, n, n, n, n])

    # Layer 1: 2x2 base climbing sheet hugging wall (y in [-0.032, 0.000], 8 tris)
    xs = [-1.0, 0.0, 1.0]
    zs = [0.0, 1.5, 3.0]
    ys = [
        [0.000, -0.018, -0.004],
        [-0.012, -0.030, -0.016],
        [-0.008, -0.024, -0.010],
    ]
    for rz in range(2):
        for cx in range(2):
            p0 = (xs[cx], ys[rz][cx], zs[rz])
            p1 = (xs[cx + 1], ys[rz][cx + 1], zs[rz])
            p2 = (xs[cx + 1], ys[rz + 1][cx + 1], zs[rz + 1])
            p3 = (xs[cx], ys[rz + 1][cx], zs[rz + 1])
            push_quad(p0, p1, p2, p3,
                      (cx * 0.5, rz * 0.5, (cx + 1) * 0.5, (rz + 1) * 0.5),
                      0.04 * rz, 0.10 + 0.08 * rz,
                      0.48 + 0.20 * rz, 0.68 + 0.22 * rz,
                      0.42 + 0.12 * (rz + cx))

    # Layer 2: 4 protruding angled relief quads (y in [-0.070, -0.022], 8 tris -> total 16 tris)
    relief_specs = [
        ((-0.94, -0.026, 0.18), (-0.06, -0.042, 0.22), (-0.10, -0.068, 1.48), (-0.90, -0.056, 1.44), (0.04, 0.02, 0.62, 0.62), 0.30),
        ((0.02, -0.030, 0.42), (0.94, -0.024, 0.38), (0.90, -0.064, 1.78), (0.06, -0.070, 1.82), (0.38, 0.08, 0.96, 0.68), 0.58),
        ((-0.82, -0.032, 1.32), (0.14, -0.028, 1.36), (0.10, -0.068, 2.74), (-0.78, -0.060, 2.78), (0.02, 0.32, 0.66, 0.96), 0.72),
        ((0.04, -0.028, 1.56), (0.92, -0.034, 1.52), (0.86, -0.070, 2.96), (0.08, -0.062, 3.00), (0.36, 0.36, 0.98, 1.00), 0.48),
    ]
    for p0, p1, p2, p3, uv_r, tint in relief_specs:
        r_lo = 0.06 + 0.08 * (p0[2] / 3.0)
        r_hi = min(0.28, 0.14 + 0.14 * (p2[2] / 3.0))
        push_quad(p0, p1, p2, p3, uv_r, r_lo, r_hi, 0.72, 1.00, tint)

    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.uv_layers.new(name="UVMap")
    uv_dst = me.uv_layers.active.data
    for i, uv in enumerate(uvs):
        uv_dst[i].uv = uv
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    set_corner_colors(ob, cols)
    me.normals_split_custom_set(norms)
    me.update()
    return ob


def build_weed_tuft(name, cell_name, width=0.85, height=0.70, seed=606):
    """6 fanned/crossed quads (12 tris), ~0.85 m wide x 0.70 m tall, base z=0.00, R=height_frac."""
    u0, v0, u1, v1 = cell_uv_rect(cell_name, pad_px=4.0)
    rng = np.random.default_rng(seed)
    verts, faces, uvs, cols, norms = [], [], [], [], []
    n_quads = 6
    for k in range(n_quads):
        ang = (math.pi * k / n_quads) + float(rng.uniform(-0.14, 0.14))
        dx, dy = math.cos(ang), math.sin(ang)
        nx_p, ny_p = -dy, dx
        hw = width * 0.5 * float(rng.uniform(0.84, 1.00))
        hh = height * float(rng.uniform(0.82, 1.00))
        lean = float(rng.uniform(-0.16, 0.16))
        ox = nx_p * float(rng.uniform(-0.07, 0.07))
        oy = ny_p * float(rng.uniform(-0.07, 0.07))
        tx = ox + nx_p * lean * hh
        ty = oy + ny_p * lean * hh
        p0 = (ox - dx * hw, oy - dy * hw, 0.0)
        p1 = (ox + dx * hw, oy + dy * hw, 0.0)
        p2 = (tx + dx * hw, ty + dy * hw, hh)
        p3 = (tx - dx * hw, ty - dy * hw, hh)
        tint = float(rng.uniform(0.22, 0.85))
        n0 = Vector((p0[0] * 0.45, p0[1] * 0.45, 0.90)).normalized()
        n1 = Vector((p1[0] * 0.45, p1[1] * 0.45, 0.90)).normalized()
        n2 = Vector((p2[0] * 0.45, p2[1] * 0.45, 0.90)).normalized()
        n3 = Vector((p3[0] * 0.45, p3[1] * 0.45, 0.90)).normalized()
        hf_top = min(1.0, hh / height)
        b = len(verts)
        verts.extend([p0, p1, p2, p3])
        faces.extend([(b, b + 1, b + 2), (b, b + 2, b + 3)])
        uvs.extend([(u0, v0), (u1, v0), (u1, v1), (u0, v0), (u1, v1), (u0, v1)])
        cols.extend([
            (0.0, 0.48, tint, 1.0),
            (0.0, 0.48, tint, 1.0),
            (hf_top, 0.98, tint, 1.0),
            (0.0, 0.48, tint, 1.0),
            (hf_top, 0.98, tint, 1.0),
            (hf_top, 0.98, tint, 1.0),
        ])
        norms.extend([tuple(n0), tuple(n1), tuple(n2), tuple(n0), tuple(n2), tuple(n3)])

    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.uv_layers.new(name="UVMap")
    uv_dst = me.uv_layers.active.data
    for i, uv in enumerate(uvs):
        uv_dst[i].uv = uv
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    set_corner_colors(ob, cols)
    me.normals_split_custom_set(norms)
    me.update()
    return ob


# ---------- fast numpy z-buffered ortho rasterizer (silhouettes & previews) ----------

def rasterize_mesh_ortho(ob, tex_arr, out_sz=512, view="front", alpha_thresh=0.45, bg_rgba=(0, 0, 0, 0), pad_frac=0.06, forced_bounds=None):
    """Render an object orthographically using pure numpy z-buffer + alpha-tested texture."""
    me = ob.data
    me.calc_loop_triangles()
    th, tw = tex_arr.shape[:2]
    uv_lay = me.uv_layers.active.data if me.uv_layers.active else None

    verts = np.array([v.co[:] for v in me.vertices], np.float32)
    if view == "side":
        verts = verts[:, [1, 0, 2]]
    elif view == "elev_3q":
        # Rotate around Z (35 deg) and pitch camera down (~36 deg elevation)
        cz, sz_r = math.cos(0.61), math.sin(0.61)
        rx = verts[:, 0] * cz - verts[:, 1] * sz_r
        ry = verts[:, 0] * sz_r + verts[:, 1] * cz
        cp, sp = math.cos(0.62), math.sin(0.62)
        y_cam = ry * cp - verts[:, 2] * sp
        z_cam = ry * sp + verts[:, 2] * cp
        verts = np.stack([rx, y_cam, z_cam], axis=1)
    elif view == "top":
        verts = np.stack([verts[:, 0], -verts[:, 2], verts[:, 1]], axis=1)
    elif view == "iso":
        c, s = math.cos(0.6), math.sin(0.6)
        rx = verts[:, 0] * c - verts[:, 1] * s
        ry = verts[:, 0] * s + verts[:, 1] * c
        rz = verts[:, 2] * 0.92 + ry * 0.35
        verts = np.stack([rx, ry, rz], axis=1)

    if forced_bounds is not None:
        lo, hi = forced_bounds
    else:
        lo = verts.min(axis=0)
        hi = verts.max(axis=0)
    span_x = max(hi[0] - lo[0], 0.1)
    span_z = max(hi[2] - lo[2], 0.1)
    span = max(span_x, span_z) * (1.0 + 2.0 * pad_frac)
    cx = 0.5 * (lo[0] + hi[0])
    cz = 0.5 * (lo[2] + hi[2])

    canvas = np.zeros((out_sz, out_sz, 4), np.float32)
    canvas[...] = bg_rgba
    zbuf = np.full((out_sz, out_sz), 1e9, np.float32)

    light_dir = np.array([0.45, -0.65, 0.62], np.float32)
    light_dir /= np.linalg.norm(light_dir)

    sx = ((verts[:, 0] - cx) / span + 0.5) * (out_sz - 1)
    sy = (1.0 - ((verts[:, 2] - cz) / span + 0.5)) * (out_sz - 1)
    sz = verts[:, 1]  # smaller Y is closer to camera at -Y

    for tri in me.loop_triangles:
        i0, i1, i2 = tri.vertices
        l0, l1, l2 = tri.loops
        x0, y0, z0 = sx[i0], sy[i0], sz[i0]
        x1, y1, z1 = sx[i1], sy[i1], sz[i1]
        x2, y2, z2 = sx[i2], sy[i2], sz[i2]
        denom = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
        if abs(denom) < 1e-4:
            continue
        bx0 = max(0, int(math.floor(min(x0, x1, x2))))
        bx1 = min(out_sz - 1, int(math.ceil(max(x0, x1, x2))))
        by0 = max(0, int(math.floor(min(y0, y1, y2))))
        by1 = min(out_sz - 1, int(math.ceil(max(y0, y1, y2))))
        if bx1 < bx0 or by1 < by0:
            continue
        xs = np.arange(bx0, bx1 + 1, dtype=np.float32)[None, :]
        ys = np.arange(by0, by1 + 1, dtype=np.float32)[:, None]
        w0 = ((y1 - y2) * (xs - x2) + (x2 - x1) * (ys - y2)) / denom
        w1 = ((y2 - y0) * (xs - x2) + (x0 - x2) * (ys - y2)) / denom
        w2 = 1.0 - w0 - w1
        inside = (w0 >= -0.001) & (w1 >= -0.001) & (w2 >= -0.001)
        if not np.any(inside):
            continue
        zt = w0 * z0 + w1 * z1 + w2 * z2
        sub_z = zbuf[by0:by1 + 1, bx0:bx1 + 1]
        mask = inside & (zt < sub_z)
        if not np.any(mask):
            continue

        if uv_lay is not None:
            uv0 = uv_lay[l0].uv
            uv1 = uv_lay[l1].uv
            uv2 = uv_lay[l2].uv
            u = w0 * uv0[0] + w1 * uv1[0] + w2 * uv2[0]
            v = w0 * uv0[1] + w1 * uv1[1] + w2 * uv2[1]
            px = np.clip((u * (tw - 1)).astype(np.int32), 0, tw - 1)
            py = np.clip(((1.0 - v) * (th - 1)).astype(np.int32), 0, th - 1)
            samp = tex_arr[py, px]
            mask = mask & (samp[..., 3] >= alpha_thresh)
            if not np.any(mask):
                continue
            col_rgb = samp[..., :3]
        else:
            col_rgb = np.full((by1 - by0 + 1, bx1 - bx0 + 1, 3), 0.55, np.float32)

        n = np.array(tri.normal[:], np.float32)
        ndotl = 0.65 + 0.35 * abs(float(np.dot(n, light_dir)))
        sub_z[mask] = zt[mask]
        sub_c = canvas[by0:by1 + 1, bx0:bx1 + 1]
        sub_c[mask, :3] = np.clip(col_rgb[mask] * ndotl, 0.0, 1.0)
        sub_c[mask, 3] = 1.0
    return canvas


# ---------- main build ----------

def center_tree(bark_ob, leaf_ob, target_h):
    b_coords = mesh_coords(bark_ob)
    lo_z = float(b_coords[:, 2].min())
    hi_all = float(max(mesh_bounds(bark_ob)[1][2], mesh_bounds(leaf_ob)[1][2]))
    h_cur = max(0.5, hi_all - lo_z)
    foot_pts = b_coords[b_coords[:, 2] <= lo_z + h_cur * 0.08]
    if len(foot_pts) == 0:
        foot_pts = b_coords
    fx, fy = float(foot_pts[:, 0].mean()), float(foot_pts[:, 1].mean())
    sc = target_h / h_cur
    m = Matrix.Scale(sc, 4) @ Matrix.Translation((-fx, -fy, -lo_z))
    transform_mesh(bark_ob, m)
    transform_mesh(leaf_ob, m)
    return sc


def extract_tree_atlas_and_build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    atlas = np.zeros((ATLAS_SZ, ATLAS_SZ, 4), np.float32)
    atlas[..., :3] = (0.20, 0.24, 0.14)

    # 1. Load env_lowpoly_trees.glb and extract textures + exact source meshes
    kit = load_kit(os.path.join(PROPS_ENV, "env_lowpoly_trees.glb"))
    leaves_src_img = find_basecolor_image(kit["Object_5354"].data.materials[0])
    bark_src_img = find_basecolor_image(kit["Object_5352"].data.materials[0])
    grass_src_img = find_basecolor_image(kit["Object_8"].data.materials[0])

    leaves_arr = clean_cutout(img_to_array(leaves_src_img, (1024, 1024)), 0.50)
    bark_256 = img_to_array(bark_src_img, (256, 256))
    bark_256[..., 3] = 1.0
    bark_tile = np.tile(bark_256, (2, 2, 1))
    grass_arr = clean_cutout(img_to_array(grass_src_img, (512, 512)), 0.50)
    pine_raw = load_png(os.path.join(TEX_DIR, "pine_bough_albedo.png"), (512, 512))
    pine_arr = clean_cutout(enhance_pine_spruce_green(pine_raw), 0.45)

    # Fill top half of atlas
    for cname, arr in [("leaves", leaves_arr), ("bark", bark_tile), ("pine", pine_arr), ("grass_c", grass_arr)]:
        y0, x0, y1, x1 = CELLS[cname]
        atlas[y0:y1, x0:x1] = arr

    # Save references to source meshes inside this scene before clearing
    ta_bark_raw = copy_world_mesh(kit["Object_5352"], "ta_bark_raw")
    ta_leaf_raw = copy_world_mesh(kit["Object_5354"], "ta_leaf_raw")
    tb_bark_raw = copy_world_mesh(kit["Object_5384"], "tb_bark_raw")
    tb_leaf_raw = copy_world_mesh(kit["Object_5386"], "tb_leaf_raw")
    ug_a_raw = copy_world_mesh(kit["Object_8"], "ug_a_raw")
    ug_b_raw = copy_world_mesh(kit["Object_6"], "ug_b_raw")

    # Drop the rest of the 2,700-object kit to keep memory light
    for o in list(kit.values()):
        bpy.data.objects.remove(o, do_unlink=True)

    # 2. Load env_grass_chunks.glb (rostlinka_07c)
    gkit = load_kit(os.path.join(PROPS_ENV, "env_grass_chunks.glb"))
    rost_src = gkit["rostlinka_07c_rostlinka_07c_0"]
    rost_img = find_basecolor_image(rost_src.data.materials[0])
    rost_arr = clean_cutout(img_to_array(rost_img, (512, 512)), 0.45)
    y0, x0, y1, x1 = CELLS["rostlinka"]
    atlas[y0:y1, x0:x1] = rost_arr
    clump_raw = copy_world_mesh(rost_src, "clump_raw")
    for o in list(gkit.values()):
        bpy.data.objects.remove(o, do_unlink=True)

    # 3. Extract 4 new cells from building_autumn_wooden_house.glb (weeds, ivy, hedge_core)
    hkit = load_kit(os.path.join(ROOT, "assets", "buildings", "building_autumn_wooden_house.glb"))
    planten1_arr = img_to_array(bpy.data.images["PLANTEN_1_diffuse"], (1024, 1024))
    plant2_arr = img_to_array(bpy.data.images["PLANT_2_diffuse"], (1024, 1024))
    huis_leafs_arr = img_to_array(bpy.data.images["huis_plus_leafsleafs_diffuse"], (1024, 1024))
    ivy_branches_arr = img_to_array(bpy.data.images["ivy_branches_diffuse"], (1024, 1024))
    for o in list(hkit.values()):
        bpy.data.objects.remove(o, do_unlink=True)

    weed_a_arr = build_weed_a_cell(planten1_arr)
    weed_b_arr = build_weed_b_cell(plant2_arr)
    ivy_arr = build_ivy_cell(huis_leafs_arr, ivy_branches_arr)
    hedge_core_arr = build_hedge_core_cell(leaves_arr, ivy_branches_arr)
    for cname, arr in [("weed_a", weed_a_arr), ("weed_b", weed_b_arr), ("ivy", ivy_arr), ("hedge_core", hedge_core_arr)]:
        cy0, cx0, cy1, cx1 = CELLS[cname]
        atlas[cy0:cy1, cx0:cx1] = arr

    # Center & scale Tree A (14.0 m) and Tree B (8.8 m)
    center_tree(ta_bark_raw, ta_leaf_raw, 14.0)
    center_tree(tb_bark_raw, tb_leaf_raw, 8.8)

    # Helper to copy mesh object
    def clone_ob(src, name):
        ob = bpy.data.objects.new(name, src.data.copy())
        bpy.context.scene.collection.objects.link(ob)
        return ob

    built_previews = []

    def build_broadleaf(prefix, bark_src, leaf_src, near_bark_t, near_cards, mid_bark_t, mid_cards, far_cell, seed):
        # NEAR
        b = clone_ob(bark_src, prefix + "_b_near")
        l = clone_ob(leaf_src, prefix + "_l_near")
        decimate_object(b, near_bark_t)
        b_lo = float(mesh_bounds(b)[0][2])
        if abs(b_lo) > 1e-4:
            transform_mesh(b, Matrix.Translation((0.0, 0.0, -b_lo)))
            transform_mesh(l, Matrix.Translation((0.0, 0.0, -b_lo)))
        set_uvs_rect(b, "bark", pad_px=2.0, tile_2x2=True)
        clo, chi = mesh_bounds(l)
        paint_bark_colors(b, float(clo[2]), float(chi[2]))
        cluster_leaf_cards(l, near_cards, max_scale=1.55, seed=seed)
        set_uvs_rect(l, "leaves", pad_px=4.0, clamp_only=True)
        near_ob = join_preserving_colors([b, l], prefix + "_near")
        # Rasterize orthographic silhouette from finished near mesh into atlas
        lo, hi = mesh_bounds(near_ob)
        h = float(hi[2])
        span_w = float(max(hi[0] - lo[0], hi[1] - lo[1]))
        half = max(span_w * 0.5, h * 0.5)
        fbounds = (np.array([-half, lo[1], 0.0], np.float32), np.array([half, hi[1], h], np.float32))
        sil = rasterize_mesh_ortho(near_ob, atlas, out_sz=512, view="front", alpha_thresh=0.45, pad_frac=0.04, forced_bounds=fbounds)
        sil = clean_cutout(sil, 0.5)
        cy0, cx0, cy1, cx1 = CELLS[far_cell]
        atlas[cy0:cy1, cx0:cx1] = sil
        export_glb(near_ob, prefix + "_near", "veg_atlas")
        built_previews.append((prefix + "_near", rasterize_mesh_ortho(near_ob, atlas, 256, "front", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
        bpy.data.objects.remove(near_ob, do_unlink=True)

        # MID
        bm = clone_ob(bark_src, prefix + "_b_mid")
        lm = clone_ob(leaf_src, prefix + "_l_mid")
        decimate_object(bm, mid_bark_t)
        bm_lo = float(mesh_bounds(bm)[0][2])
        if abs(bm_lo) > 1e-4:
            transform_mesh(bm, Matrix.Translation((0.0, 0.0, -bm_lo)))
            transform_mesh(lm, Matrix.Translation((0.0, 0.0, -bm_lo)))
        set_uvs_rect(bm, "bark", pad_px=2.0, tile_2x2=True)
        paint_bark_colors(bm, float(clo[2]), float(chi[2]))
        cluster_leaf_cards(lm, mid_cards, max_scale=1.95, seed=seed + 1)
        set_uvs_rect(lm, "leaves", pad_px=4.0, clamp_only=True)
        mid_ob = join_preserving_colors([bm, lm], prefix + "_mid")
        export_glb(mid_ob, prefix + "_mid", "veg_atlas")
        built_previews.append((prefix + "_mid", rasterize_mesh_ortho(mid_ob, atlas, 256, "front", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
        bpy.data.objects.remove(mid_ob, do_unlink=True)

        # FAR (8 tris crossed quads matching exact silhouette frame)
        far_w = half * 2.0 * 1.08
        far_h = h * 1.08
        far_ob = make_far_cross_mesh(prefix + "_far", far_h, far_w, far_cell)
        export_glb(far_ob, prefix + "_far", "veg_atlas")
        built_previews.append((prefix + "_far", rasterize_mesh_ortho(far_ob, atlas, 256, "front", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
        bpy.data.objects.remove(far_ob, do_unlink=True)

    build_broadleaf("veg_tree_a", ta_bark_raw, ta_leaf_raw, 220, 280, 100, 145, "far_tree_a", 101)
    build_broadleaf("veg_tree_b", tb_bark_raw, tb_leaf_raw, 140, 220, 75, 110, "far_tree_b", 202)

    # Procedural spiral 3D alpine spruce/pine: near (574 tris), mid (228 tris), far (8 tris)
    pine_near = build_spiral_pine("veg_pine_near", trunk_sides=7, trunk_segs=4, n_boughs=128, bough_w_scale=0.92, seed=404)
    plo2, phi2 = mesh_bounds(pine_near)
    ph = float(phi2[2])
    phalf = max(float(max(phi2[0] - plo2[0], phi2[1] - plo2[1])) * 0.5, ph * 0.5)
    pbounds = (np.array([-phalf, plo2[1], 0.0], np.float32), np.array([phalf, phi2[1], ph], np.float32))
    psil = clean_cutout(rasterize_mesh_ortho(pine_near, atlas, 512, "front", alpha_thresh=0.45, pad_frac=0.04, forced_bounds=pbounds), 0.5)
    cy0, cx0, cy1, cx1 = CELLS["far_pine"]
    atlas[cy0:cy1, cx0:cx1] = psil
    export_glb(pine_near, "veg_pine_near", "veg_atlas")
    built_previews.append(("veg_pine_near", rasterize_mesh_ortho(pine_near, atlas, 256, "front", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    built_previews.append(("veg_pine_near_3q", rasterize_mesh_ortho(pine_near, atlas, 256, "elev_3q", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    built_previews.append(("veg_pine_near_top", rasterize_mesh_ortho(pine_near, atlas, 256, "top", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    bpy.data.objects.remove(pine_near, do_unlink=True)

    pine_mid = build_spiral_pine("veg_pine_mid", trunk_sides=5, trunk_segs=3, n_boughs=50, bough_w_scale=1.34, seed=405)
    export_glb(pine_mid, "veg_pine_mid", "veg_atlas")
    built_previews.append(("veg_pine_mid", rasterize_mesh_ortho(pine_mid, atlas, 256, "front", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    built_previews.append(("veg_pine_mid_3q", rasterize_mesh_ortho(pine_mid, atlas, 256, "elev_3q", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    bpy.data.objects.remove(pine_mid, do_unlink=True)

    pine_far = make_far_cross_mesh("alpine_pine_tree_far", ph * 1.08, phalf * 2.0 * 1.08, "far_pine")
    export_glb(pine_far, "alpine_pine_tree_far", "veg_atlas")
    built_previews.append(("alpine_pine_tree_far", rasterize_mesh_ortho(pine_far, atlas, 256, "front", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    bpy.data.objects.remove(pine_far, do_unlink=True)

    # New garden / ivy / weed GLBs
    hedge_near = build_hedge_2m_near("veg_hedge_2m_near")
    export_glb(hedge_near, "veg_hedge_2m_near", "veg_atlas")
    built_previews.append(("veg_hedge_2m_near", rasterize_mesh_ortho(hedge_near, atlas, 256, "elev_3q", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    built_previews.append(("veg_hedge_2m_near_front", rasterize_mesh_ortho(hedge_near, atlas, 256, "front", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    bpy.data.objects.remove(hedge_near, do_unlink=True)

    hedge_mid = build_hedge_2m_mid("veg_hedge_2m_mid")
    export_glb(hedge_mid, "veg_hedge_2m_mid", "veg_atlas")
    built_previews.append(("veg_hedge_2m_mid", rasterize_mesh_ortho(hedge_mid, atlas, 256, "elev_3q", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    bpy.data.objects.remove(hedge_mid, do_unlink=True)

    ivy_ob = build_ivy_panel("veg_ivy_panel")
    export_glb(ivy_ob, "veg_ivy_panel", "veg_atlas")
    built_previews.append(("veg_ivy_panel", rasterize_mesh_ortho(ivy_ob, atlas, 256, "front", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    bpy.data.objects.remove(ivy_ob, do_unlink=True)

    weed_a = build_weed_tuft("veg_weed_a", "weed_a", width=0.85, height=0.70, seed=606)
    export_glb(weed_a, "veg_weed_a", "veg_atlas")
    built_previews.append(("veg_weed_a", rasterize_mesh_ortho(weed_a, atlas, 256, "front", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    built_previews.append(("veg_weed_a_3q", rasterize_mesh_ortho(weed_a, atlas, 256, "elev_3q", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    bpy.data.objects.remove(weed_a, do_unlink=True)

    weed_b = build_weed_tuft("veg_weed_b", "weed_b", width=0.85, height=0.70, seed=607)
    export_glb(weed_b, "veg_weed_b", "veg_atlas")
    built_previews.append(("veg_weed_b", rasterize_mesh_ortho(weed_b, atlas, 256, "front", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    built_previews.append(("veg_weed_b_3q", rasterize_mesh_ortho(weed_b, atlas, 256, "elev_3q", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
    bpy.data.objects.remove(weed_b, do_unlink=True)

    # Undergrowth A & B, Grass Clump
    def build_plant(raw_ob, name, target_w, cell_name, seed):
        ob = clone_ob(raw_ob, name)
        lo, hi = mesh_bounds(ob)
        cur_w = max(0.05, float(max(hi[0] - lo[0], hi[1] - lo[1])))
        sc = target_w / cur_w
        cx, cy = 0.5 * (lo[0] + hi[0]), 0.5 * (lo[1] + hi[1])
        transform_mesh(ob, Matrix.Scale(sc, 4) @ Matrix.Translation((-cx, -cy, -lo[2])))
        set_uvs_rect(ob, cell_name, pad_px=4.0, clamp_only=True)
        paint_plant_colors(ob, seed=seed)
        export_glb(ob, name, "veg_atlas")
        built_previews.append((name, rasterize_mesh_ortho(ob, atlas, 256, "front", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
        bpy.data.objects.remove(ob, do_unlink=True)

    build_plant(ug_a_raw, "veg_undergrowth_a", 1.60, "grass_c", 11)
    build_plant(ug_b_raw, "veg_undergrowth_b", 0.95, "grass_c", 22)
    # Grass clump scaled 1.25x from original 0.28x0.34x0.56 m
    lo_c, hi_c = mesh_bounds(clump_raw)
    clump_w = float(max(hi_c[0] - lo_c[0], hi_c[1] - lo_c[1])) * 1.25
    build_plant(clump_raw, "veg_grass_clump", clump_w, "rostlinka", 33)

    # Save shared 2048 atlas
    if not os.path.exists(ATLAS_PATH) or FORCE:
        save_png(atlas, ATLAS_PATH)
        print(f"OUT veg_atlas.png {ATLAS_SZ}x{ATLAS_SZ}")
    else:
        print("SKIP veg_atlas.png (exists)")

    # 4. Rocks (separate scene read so memory stays low)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rkit = load_kit(os.path.join(PROPS_ENV, "env_rock_terrain_snow.glb"))
    rock_specs = [
        ("veg_rock_a", "Object_4", 5.2),
        ("veg_rock_b", "Object_5", 6.4),
        ("veg_rock_c", "Object_7", 7.4),
    ]
    rock_tex = np.full((64, 64, 4), (0.48, 0.46, 0.43, 1.0), np.float32)
    for rname, src_key, target_w in rock_specs:
        src_ob = rkit[src_key]
        for suffix, target_t in [("_near", 660), ("_mid", 185)]:
            ob = copy_world_mesh(src_ob, rname + suffix)
            lo, hi = mesh_bounds(ob)
            cur_w = max(0.5, float(max(hi[0] - lo[0], hi[1] - lo[1])))
            sc = target_w / cur_w
            cx, cy = 0.5 * (lo[0] + hi[0]), 0.5 * (lo[1] + hi[1])
            transform_mesh(ob, Matrix.Scale(sc, 4) @ Matrix.Translation((-cx, -cy, -lo[2])))
            close_and_skirt_rock(ob, skirt_z=-0.8)
            decimate_object(ob, target_t)
            zmin = min(v.co.z for v in ob.data.vertices)
            if zmin < -0.8:
                for v in ob.data.vertices:
                    if v.co.z < -0.8:
                        v.co.z = -0.8
            elif zmin > -0.8:
                for v in ob.data.vertices:
                    if v.co.z <= zmin + 0.12:
                        v.co.z = -0.8
            ob.data.update()
            bm_chk = bmesh.new()
            bm_chk.from_mesh(ob.data)
            b_cnt = sum(1 for e in bm_chk.edges if len(e.link_faces) == 1)
            nm_cnt = sum(1 for e in bm_chk.edges if len(e.link_faces) > 2)
            bm_chk.free()
            print(f"ROCK {rname}{suffix} boundary={b_cnt} nonman={nm_cnt}")
            paint_rock_colors(ob)
            export_glb(ob, rname + suffix, "cliff_rock")
            built_previews.append((rname + suffix, rasterize_mesh_ortho(ob, rock_tex, 256, "iso", bg_rgba=(0.55, 0.66, 0.78, 1.0))))
            bpy.data.objects.remove(ob, do_unlink=True)

    # Save preview contact sheet if requested
    if PREVIEW_DIR and built_previews:
        os.makedirs(PREVIEW_DIR, exist_ok=True)
        cols = 6
        rows = math.ceil(len(built_previews) / cols)
        sheet = np.full((rows * 256, cols * 256, 4), (0.18, 0.20, 0.24, 1.0), np.float32)
        print("PREVIEW_GRID:")
        for idx, (lbl, img) in enumerate(built_previews):
            r = idx // cols
            c = idx % cols
            sheet[r * 256:(r + 1) * 256, c * 256:(c + 1) * 256] = img
            print(f"  ({r},{c}) {lbl}")
        sheet_path = os.path.join(PREVIEW_DIR, "veg_pilot_preview.png")
        save_png(sheet, sheet_path)
        print("PREVIEW", sheet_path)


if __name__ == "__main__":
    extract_tree_atlas_and_build()
