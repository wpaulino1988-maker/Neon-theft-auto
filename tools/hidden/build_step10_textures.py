"""Build VRAM-efficient 1K PBR sets and packed atlases for Step 10 Hidden Locations.

Read-only sources in the sibling nta-look/Inputs/Textures/step10 directory.
Outputs go under the game assets/textures directory (git-ignored).
"""
from __future__ import annotations

import json
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

GAME_ROOT = Path(__file__).resolve().parents[2]
ORIG_DIR = GAME_ROOT.parent / "nta-look" / "Inputs" / "Textures" / "step10"
TEX_ROOT = GAME_ROOT / "assets" / "textures" / "hidden_step10"

PBR_SPECS = [
    # (src_name, dst_sub_dir, normal_strength, rough_min, rough_max, metal_rust)
    ("lakeside_shale_moss.webp", "lakeside_shale_moss", 2.6, 0.58, 0.94, False),
    ("restored_barn_floor.webp", "restored_barn_floor", 2.2, 0.55, 0.88, False),
    ("shipwreck_deck_timber.webp", "shipwreck_deck_timber", 2.5, 0.62, 0.94, False),
    ("shipwreck_hull_rust.webp", "shipwreck_hull_rust", 2.8, 0.38, 0.92, True),
    ("tunnel_concrete_wet.webp", "tunnel_concrete_wet", 2.6, 0.18, 0.72, False),
]


def _luma_01(rgb: np.ndarray) -> np.ndarray:
    return (0.2126 * rgb[..., 0] + 0.7152 * rgb[..., 1] + 0.0722 * rgb[..., 2]) / 255.0


def _tileable_sobel_normal(height: np.ndarray, strength: float) -> Image.Image:
    h_r = np.roll(height, -1, axis=1)
    h_l = np.roll(height, 1, axis=1)
    h_d = np.roll(height, -1, axis=0)
    h_u = np.roll(height, 1, axis=0)
    dx = (h_r - h_l) * strength
    dy = (h_d - h_u) * strength
    nx = -dx
    ny = dy
    nz = np.ones_like(height)
    length = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-8
    n_rgb = np.stack([(nx / length) * 0.5 + 0.5, (ny / length) * 0.5 + 0.5, (nz / length) * 0.5 + 0.5], axis=-1)
    return Image.fromarray(np.clip(n_rgb * 255.0, 0, 255).astype(np.uint8), mode="RGB")


def _make_roughness(rgb: np.ndarray, r_min: float, r_max: float, metal_rust: bool) -> Image.Image:
    luma = _luma_01(rgb)
    r = r_max - (r_max - r_min) * np.clip((luma - 0.12) / 0.76, 0.0, 1.0)
    if metal_rust:
        red_dom = (rgb[..., 0] - rgb[..., 2]) / 255.0
        rust_mask = np.clip((red_dom - 0.07) * 5.0, 0.0, 1.0)
        r = r * (1.0 - rust_mask) + 0.90 * rust_mask
    return Image.fromarray(np.clip(r * 255.0, 0, 255).astype(np.uint8), mode="L")


def build_pbr_sets() -> None:
    for src_name, sub_dir, n_strength, r_min, r_max, metal_rust in PBR_SPECS:
        dst_dir = TEX_ROOT / sub_dir
        dst_dir.mkdir(parents=True, exist_ok=True)
        im = Image.open(ORIG_DIR / src_name).convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS)
        rgb = np.asarray(im, dtype=np.float32)
        h_im = Image.fromarray(np.clip(_luma_01(rgb) * 255.0, 0, 255).astype(np.uint8), mode="L")
        height = np.asarray(h_im.filter(ImageFilter.GaussianBlur(radius=0.7)), dtype=np.float32) / 255.0
        im.save(dst_dir / "albedo.png", "PNG", optimize=True)
        _tileable_sobel_normal(height, n_strength).save(dst_dir / "normal.png", "PNG", optimize=True)
        _make_roughness(rgb, r_min, r_max, metal_rust).save(dst_dir / "roughness.png", "PNG", optimize=True)
        print(f"PBR 1K: hidden_step10/{sub_dir}")


def _find_bbox(mask: np.ndarray, pad: int = 2) -> tuple[int, int, int, int]:
    ys, xs = np.where(mask)
    h, w = mask.shape
    return (
        max(0, int(xs.min()) - pad),
        max(0, int(ys.min()) - pad),
        min(w, int(xs.max()) + 1 + pad),
        min(h, int(ys.max()) + 1 + pad),
    )


def build_signs_atlas() -> None:
    TEX_ROOT.mkdir(parents=True, exist_ok=True)
    im = Image.open(ORIG_DIR / "hidden_locations_signs_atlas.webp").convert("RGB")
    arr = np.asarray(im, dtype=np.float32)
    h, w, _ = arr.shape
    bg = np.median(
        np.concatenate([arr[:20, :20].reshape(-1, 3), arr[-20:, -20:].reshape(-1, 3)], axis=0),
        axis=0,
    )
    fg = np.linalg.norm(arr - bg[None, None, :], axis=-1) > 18.0

    names = [
        ("tunnel_closed", 0, 0),
        ("danger_unstable", 1, 0),
        ("shipwreck_cove", 2, 0),
        ("old_barn", 0, 1),
        ("lakeside_trail", 1, 1),
        ("hazard_barricade", 2, 1),
    ]
    cell_w, cell_h = w // 3, h // 2
    out_w, out_h = 2048, 1024
    slot_w, slot_h, pad = out_w // 3, out_h // 2, 16
    atlas = Image.new("RGBA", (out_w, out_h), (0, 0, 0, 0))
    manifest: dict[str, dict[str, float]] = {}

    for key, col, row in names:
        x0, y0 = col * cell_w, row * cell_h
        sub_fg = fg[y0:y0 + cell_h, x0:x0 + cell_w]
        row_ok = sub_fg.mean(axis=1) > 0.12
        col_ok = sub_fg.mean(axis=0) > 0.12
        if row_ok.any() and col_ok.any():
            ys_ok = np.where(row_ok)[0]
            xs_ok = np.where(col_ok)[0]
            bx0, by0, bx1, by1 = int(xs_ok[0]), int(ys_ok[0]), int(xs_ok[-1]) + 1, int(ys_ok[-1]) + 1
        else:
            bx0, by0, bx1, by1 = _find_bbox(sub_fg, pad=2)
        crop = im.crop((x0 + bx0, y0 + by0, x0 + bx1, y0 + by1)).convert("RGBA")
        c_arr = np.asarray(crop, dtype=np.float32)
        c_dist = np.linalg.norm(c_arr[..., :3] - bg[None, None, :], axis=-1)
        bw, bh = crop.size
        alpha = np.full((bh, bw), 255, dtype=np.uint8)
        # Only knock out background pixels touching the outer 8px frame so dark stripes inside
        # hazard_barricade and dark lettering stay completely opaque.
        edge = np.zeros((bh, bw), dtype=bool)
        edge[:8, :] = edge[-8:, :] = edge[:, :8] = edge[:, -8:] = True
        alpha[(c_dist < 14.0) & edge] = 0
        c_arr[..., 3] = alpha
        crop = Image.fromarray(c_arr.astype(np.uint8), mode="RGBA")
        scale = min((slot_w - pad * 2) / crop.width, (slot_h - pad * 2) / crop.height)
        nw, nh = max(1, int(round(crop.width * scale))), max(1, int(round(crop.height * scale)))
        resized = crop.resize((nw, nh), Image.Resampling.LANCZOS)
        px = col * slot_w + (slot_w - nw) // 2
        py = row * slot_h + (slot_h - nh) // 2
        atlas.paste(resized, (px, py), resized)
        manifest[key] = {
            "u0": round(px / out_w, 5),
            "v0": round(py / out_h, 5),
            "u1": round((px + nw) / out_w, 5),
            "v1": round((py + nh) / out_h, 5),
            "aspect": round(crop.width / max(crop.height, 1), 4),
        }
        print(f"  sign {key:18s}: src={crop.size} -> ({px},{py},{nw}x{nh})")

    atlas.save(TEX_ROOT / "hidden_locations_signs_atlas.png", "PNG", optimize=True)
    with open(TEX_ROOT / "hidden_locations_signs_atlas.json", "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(f"ATLAS: hidden_step10/hidden_locations_signs_atlas.png ({out_w}x{out_h})")


def _soft_white_to_rgba(cell: np.ndarray, ramp_lo: float = 6.0, ramp_hi: float = 42.0) -> np.ndarray:
    dist = 255.0 - cell.min(axis=-1)
    alpha = np.clip((dist - ramp_lo) / ramp_hi, 0.0, 1.0)
    alpha_u8 = np.clip(np.power(alpha, 0.72) * 255.0, 0, 255).astype(np.uint8)
    a_safe = np.maximum(alpha[..., None], 0.15)
    rgb_clean = np.clip((cell - 255.0 * (1.0 - alpha[..., None])) / a_safe, 0, 255).astype(np.uint8)
    return np.dstack([rgb_clean, alpha_u8])


def _flood_bg_to_rgba(cell: np.ndarray, white_thresh: float = 240.0) -> np.ndarray:
    """Remove exterior white background by flood-fill so bright interior barnacle shells stay opaque."""
    h, w, _ = cell.shape
    is_bg_cand = (cell[..., 0] >= white_thresh) & (cell[..., 1] >= white_thresh) & (cell[..., 2] >= white_thresh)
    visited = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        if is_bg_cand[0, x]:
            visited[0, x] = True
            q.append((0, x))
        if is_bg_cand[h - 1, x]:
            visited[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if is_bg_cand[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            q.append((y, 0))
        if is_bg_cand[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            q.append((y, w - 1))
    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and is_bg_cand[ny, nx]:
                visited[ny, nx] = True
                q.append((ny, nx))
    alpha = np.where(visited, 0.0, 1.0).astype(np.float32)
    # Feather 1px along the silhouette boundary for anti-aliased blending.
    a_im = Image.fromarray((alpha * 255.0).astype(np.uint8), mode="L").filter(ImageFilter.GaussianBlur(radius=0.8))
    alpha_u8 = np.where(visited, 0, np.asarray(a_im, dtype=np.uint8))
    # Brighten/un-premultiply semi-edge pixels mildly against white.
    rgb = np.clip(cell, 0, 255).astype(np.uint8)
    return np.dstack([rgb, alpha_u8])


def build_decals_atlas() -> None:
    TEX_ROOT.mkdir(parents=True, exist_ok=True)
    im = Image.open(ORIG_DIR / "hidden_locations_decals.webp").convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS)
    arr = np.asarray(im, dtype=np.float32)
    out = np.zeros((1024, 1024, 4), dtype=np.uint8)

    # 2x2 quadrants
    out[:512, :512] = _soft_white_to_rgba(arr[:512, :512], 6.0, 38.0)     # oil_splatter
    out[:512, 512:] = _soft_white_to_rgba(arr[:512, 512:], 5.0, 40.0)     # soot_drip
    out[512:, :512] = _flood_bg_to_rgba(arr[512:, :512], 238.0)           # barnacles (keep pale shells solid)
    out[512:, 512:] = _soft_white_to_rgba(arr[512:, 512:], 6.0, 40.0)     # red_arrow

    Image.fromarray(out, mode="RGBA").save(TEX_ROOT / "hidden_locations_decals.png", "PNG", optimize=True)
    manifest = {
        "oil_splatter": {"u0": 0.0, "v0": 0.0, "u1": 0.5, "v1": 0.5},
        "soot_drip": {"u0": 0.5, "v0": 0.0, "u1": 1.0, "v1": 0.5},
        "barnacles": {"u0": 0.0, "v0": 0.5, "u1": 0.5, "v1": 1.0},
        "red_arrow": {"u0": 0.5, "v0": 0.5, "u1": 1.0, "v1": 1.0},
    }
    with open(TEX_ROOT / "hidden_locations_decals.json", "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print("ATLAS RGBA: hidden_step10/hidden_locations_decals.png (1024x1024)")


def main() -> None:
    if not ORIG_DIR.exists():
        raise SystemExit(f"Missing originals dir: {ORIG_DIR}")
    build_pbr_sets()
    build_signs_atlas()
    build_decals_atlas()
    print("DONE STEP 10 TEXTURES.")


if __name__ == "__main__":
    main()
