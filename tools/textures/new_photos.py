"""Real photos for roads, pavements, lawns and walls, in the place of today's (plan Tasks 1.2, 1.5, 5.9).

    blender -b --factory-startup -P tools/textures/new_photos.py -- <downloads folder> <game folder> <backup folder>

Every new picture takes the file name and size of the one it replaces, so nothing gets heavier, and its average colour,
so every wall and street keeps the colour Will said yes to: only the detail is new. The first run copies the old
pictures to the backup folder and always works from those copies; running it again changes nothing.
Downloads: CC0, from ambientCG and Poly Haven (docs/IMMERSION_CREDITS.md). Only the plaza's pavers are a new file.
"""
import os
import shutil
import sys

from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from mounted_backup import mounted_backup_path

import bpy
import numpy as np

A, T, R = "assets/textures/architecture/", "assets/textures/terrain/", "assets/textures/roads/"
# id, (colour, normal, roughness) it replaces, how much of the old colour it takes, how much of its own contrast it keeps
JOBS = [
    ("T01", (R + "asphalt_worn/albedo.png", R + "asphalt_worn/normal.png", R + "asphalt_worn/roughness.png"), 1.0, 1.15),
    ("T02", (R + "concrete_sidewalk/albedo.png", R + "concrete_sidewalk/normal.png", R + "concrete_sidewalk/roughness.png"), 1.0, 0.8),
    ("T03", (R + "plaza_pavers/albedo.png", R + "plaza_pavers/normal.png", R + "plaza_pavers/roughness.png"), 1.0, 0.75),
    ("T04", (T + "grass_lush/albedo.png", T + "grass_lush/normal.png", T + "grass_lush/roughness.png"), 1.0, 0.85),
    ("T10", (T + "gravel_dirt/albedo.png", T + "gravel_dirt/normal.png", T + "gravel_dirt/roughness.png"), 0.6, 1.0),
    ("T05", (A + "stucco_plaster/albedo.png", A + "stucco_plaster/normal.png", A + "stucco_plaster/roughness.png"), 1.0, 0.8),
    ("T06", (A + "Concrete034_1K-JPG_Color.jpg", A + "Concrete034_1K-JPG_NormalGL.jpg", A + "Concrete034_1K-JPG_Roughness.jpg"), 1.0, 1.0),
    ("T07", (A + "Bricks051_1K-JPG_Color.jpg", A + "Bricks051_1K-JPG_NormalGL.jpg", A + "Bricks051_1K-JPG_Roughness.jpg"), 1.0, 1.0),
    ("T08", (None, A + "metal_corrugated/normal.png", A + "metal_corrugated/roughness.png"), 1.0, 1.0),
    ("T14", (A + "RoofingTiles010_1K-JPG_Color.jpg", A + "RoofingTiles010_1K-JPG_NormalGL.jpg", A + "RoofingTiles010_1K-JPG_Roughness.jpg"), 1.0, 0.8),
]
LIKE = {R + "plaza_pavers/": R + "concrete_sidewalk/"}  # a new file: the average and size of this one
ENDINGS = (("_Color.", "_diff_"), ("_NormalGL.", "_nor_gl_"), ("_Roughness.", "_rough_"))



def read(path):
    im = bpy.data.images.load(path, check_existing=False)
    im.colorspace_settings.name = "Non-Color"  # the stored values, as they are
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    return a.reshape(h, w, 4)[..., :3]


def fit(a, w, h):
    """Whole-number shrinking by averaging, else the nearest pixels."""
    H, W = a.shape[:2]
    k = min(W // w, H // h)
    if k > 1:
        a = a[:H // k * k, :W // k * k].reshape(H // k, k, W // k, k, 3).mean((1, 3))
        H, W = a.shape[:2]
    if (W, H) != (w, h):
        a = a[(np.arange(h) * H // h)][:, (np.arange(w) * W // w)]
    return a


def write(a, path):
    h, w = a.shape[:2]
    im = bpy.data.images.new("out", w, h, alpha=False, float_buffer=False)
    im.colorspace_settings.name = "Non-Color"
    full = np.ones((h, w, 4), np.float32)
    full[..., :3] = np.clip(a, 0, 1)
    im.pixels.foreach_set(full.ravel())
    im.file_format = "PNG" if path.endswith(".png") else "JPEG"
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(filepath=path, quality=92)
    bpy.data.images.remove(im)


def lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((np.maximum(c, 0) + 0.055) / 1.055) ** 2.4)


def srgb(c):
    c = np.maximum(c, 0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def find(folder, endings):
    for d, _, files in os.walk(folder):
        for f in sorted(files):
            if any(e.lower() in f.lower() for e in endings) and f.lower().endswith((".jpg", ".png")):
                return os.path.join(d, f)
    return None


def main(downloads, game, backup):
    backup = mounted_backup_path(backup)
    ok = True
    for tid, targets, own, contrast in JOBS:
        for kind, target in enumerate(targets):
            if target is None:
                continue
            src = find(os.path.join(downloads, tid), ENDINGS[kind])
            like = next((target.replace(k, v) for k, v in LIKE.items() if target.startswith(k)), target)
            now, old = os.path.join(game, target), mounted_backup_path(os.path.join(backup, like))
            if src is None or not (os.path.isfile(old) or os.path.isfile(os.path.join(game, like))):
                print("MISSING", tid, ENDINGS[kind][1].strip("_"), target); ok = False
                continue
            if not os.path.isfile(old):
                os.makedirs(os.path.dirname(old), exist_ok=True)
                shutil.copy2(os.path.join(game, like), old)
            was = read(old)
            new = fit(read(src), was.shape[1], was.shape[0])
            if kind == 0:
                new, was = lin(new), lin(was)
                mean, goal = new.mean((0, 1)), was.mean((0, 1))
                level = goal.mean() / mean.mean()               # as bright as the old one, in its own colour
                new = new * (goal / mean * own + level * (1 - own))
                mid = new.mean((0, 1))
                new = srgb(mid + (new - mid) * contrast)
            write(new, now)
            print("%-4s %4d x %4d  %s" % (tid, new.shape[1], new.shape[0], target))
    print("new_photos:", "OK" if ok else "SOMETHING IS MISSING")
    return ok


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    sys.exit(0 if main(*args[:3]) else 1)
