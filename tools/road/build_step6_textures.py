"""Build VRAM-efficient 1K PBR sets and packed atlases for Step 6 Road Details.

Read-only sources in the sibling nta-look/Inputs/Textures/step6 directory.
Outputs go under the game assets/textures directory (git-ignored).
"""
from __future__ import annotations

import json
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

GAME_ROOT = Path(__file__).resolve().parents[2]
ORIG_DIR = GAME_ROOT.parent / "nta-look" / "Inputs" / "Textures" / "step6"
TEX_ROOT = GAME_ROOT / "assets" / "textures" / "road_step6"

PBR_SPECS = [
    # (src_name, dst_subdir, normal_strength, rough_min, rough_max, metal_mode)
    ("galvanized_sign_pole.webp", "galvanized_sign_pole", 1.5, 0.32, 0.58, True),
    ("parking_lot_asphalt.webp", "parking_lot_asphalt", 2.6, 0.72, 0.94, False),
    ("road_shoulder_shell.webp", "road_shoulder_shell", 2.8, 0.78, 0.96, False),
    ("service_road_concrete.webp", "service_road_concrete", 2.2, 0.68, 0.92, False),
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


def _make_roughness(rgb: np.ndarray, r_min: float, r_max: float, metal_mode: bool) -> Image.Image:
    luma = _luma_01(rgb)
    r = r_max - (r_max - r_min) * np.clip((luma - 0.12) / 0.76, 0.0, 1.0)
    if metal_mode:
        red_dom = (rgb[..., 0] - rgb[..., 2]) / 255.0
        rust_mask = np.clip((red_dom - 0.08) * 5.0, 0.0, 1.0)
        r = r * (1.0 - rust_mask) + 0.88 * rust_mask
    return Image.fromarray(np.clip(r * 255.0, 0, 255).astype(np.uint8), mode="L")


def build_pbr_sets() -> None:
    for src_name, dst_subdir, n_strength, r_min, r_max, metal_mode in PBR_SPECS:
        dst_dir = TEX_ROOT / dst_subdir
        dst_dir.mkdir(parents=True, exist_ok=True)
        im = Image.open(ORIG_DIR / src_name).convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS)
        rgb = np.asarray(im, dtype=np.float32)
        h_im = Image.fromarray(np.clip(_luma_01(rgb) * 255.0, 0, 255).astype(np.uint8), mode="L")
        height = np.asarray(h_im.filter(ImageFilter.GaussianBlur(radius=0.7)), dtype=np.float32) / 255.0
        im.save(dst_dir / "albedo.png", "PNG", optimize=True)
        _tileable_sobel_normal(height, n_strength).save(dst_dir / "normal.png", "PNG", optimize=True)
        _make_roughness(rgb, r_min, r_max, metal_mode).save(dst_dir / "roughness.png", "PNG", optimize=True)
        print(f"PBR 1K: road_step6/{dst_subdir}")


def _border_flood_bg_mask(is_bg_candidate: np.ndarray) -> np.ndarray:
    """Flood-fill background candidates from the 4 edges so interior matching colors stay opaque."""
    h, w = is_bg_candidate.shape
    bg = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        if is_bg_candidate[0, x] and not bg[0, x]:
            bg[0, x] = True
            q.append((0, x))
        if is_bg_candidate[h - 1, x] and not bg[h - 1, x]:
            bg[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if is_bg_candidate[y, 0] and not bg[y, 0]:
            bg[y, 0] = True
            q.append((y, 0))
        if is_bg_candidate[y, w - 1] and not bg[y, w - 1]:
            bg[y, w - 1] = True
            q.append((y, w - 1))
    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not bg[ny, nx] and is_bg_candidate[ny, nx]:
                bg[ny, nx] = True
                q.append((ny, nx))
    return bg


def _bbox_from_mask(mask: np.ndarray, pad: int = 2) -> tuple[int, int, int, int]:
    ys, xs = np.where(mask)
    if ys.size == 0:
        return (0, 0, mask.shape[1], mask.shape[0])
    h, w = mask.shape
    return (
        max(0, int(xs.min()) - pad),
        max(0, int(ys.min()) - pad),
        min(w, int(xs.max()) + 1 + pad),
        min(h, int(ys.max()) + 1 + pad),
    )


def _feather_alpha_and_defringe(rgb_u8: np.ndarray, bg_mask: np.ndarray, bg_color: np.ndarray) -> Image.Image:
    """Create clean RGBA with 1px feathered border edge and defringed background bleed."""
    fg_mask = ~bg_mask
    # Soft 1px alpha feather on foreground boundary.
    alpha_im = Image.fromarray((fg_mask.astype(np.uint8) * 255), mode="L")
    alpha_blur = np.asarray(alpha_im.filter(ImageFilter.GaussianBlur(radius=0.6)), dtype=np.float32)
    alpha = np.where(bg_mask, 0.0, np.clip(alpha_blur, 0.0, 255.0))
    # Keep deep interior fully opaque.
    eroded = np.asarray(alpha_im.filter(ImageFilter.MinFilter(size=3)), dtype=np.uint8) > 0
    alpha[eroded] = 255.0

    out_rgb = rgb_u8.astype(np.float32).copy()
    # Mild edge defringe where partially transparent.
    edge = (~bg_mask) & (~eroded)
    if edge.any():
        a_norm = np.maximum(alpha[edge] / 255.0, 0.25)[:, None]
        cleaned = (out_rgb[edge] - bg_color[None, :] * (1.0 - a_norm)) / a_norm
        out_rgb[edge] = np.clip(cleaned, 0.0, 255.0)
    rgba = np.dstack([np.clip(out_rgb, 0.0, 255.0).astype(np.uint8), alpha.astype(np.uint8)])
    return Image.fromarray(rgba, mode="RGBA")


def build_road_signs_atlas() -> None:
    """Pack 6 signs from dark-background 3x2 grid into 2048x1024 RGBA atlas + UV JSON."""
    dst_dir = TEX_ROOT
    dst_dir.mkdir(parents=True, exist_ok=True)
    im = Image.open(ORIG_DIR / "road_signs_atlas.webp").convert("RGB")
    arr = np.asarray(im, dtype=np.float32)
    h, w, _ = arr.shape
    # Sample dark neutral background from corners.
    corners = np.concatenate([
        arr[:16, :16].reshape(-1, 3),
        arr[:16, -16:].reshape(-1, 3),
        arr[-16:, :16].reshape(-1, 3),
        arr[-16:, -16:].reshape(-1, 3),
    ], axis=0)
    bg_color = np.median(corners, axis=0)

    specs = [
        ("stop", 0, 0),
        ("yield", 1, 0),
        ("winding_road", 2, 0),
        ("ped_crossing", 0, 1),
        ("speed_limit_35", 1, 1),
        ("palm_ave", 2, 1),
    ]
    cell_w, cell_h = w // 3, h // 2
    out_w, out_h = 2048, 1024
    slot_w, slot_h, pad = out_w // 3, out_h // 2, 24
    atlas = Image.new("RGBA", (out_w, out_h), (0, 0, 0, 0))
    manifest: dict[str, dict[str, float]] = {}

    for key, col, row in specs:
        x0, y0 = col * cell_w, row * cell_h
        x1 = (col + 1) * cell_w if col < 2 else w
        y1 = (row + 1) * cell_h if row < 1 else h
        sub_rgb = arr[y0:y1, x0:x1]
        dist = np.linalg.norm(sub_rgb - bg_color[None, None, :], axis=-1)
        bg_mask = _border_flood_bg_mask(dist < 28.0)
        fg_mask = ~bg_mask
        bx0, by0, bx1, by1 = _bbox_from_mask(fg_mask, pad=4)
        crop_rgb = np.clip(sub_rgb[by0:by1, bx0:bx1], 0, 255).astype(np.uint8)
        crop_bg = bg_mask[by0:by1, bx0:bx1]
        crop_rgba = _feather_alpha_and_defringe(crop_rgb, crop_bg, bg_color)

        scale = min((slot_w - pad * 2) / crop_rgba.width, (slot_h - pad * 2) / crop_rgba.height)
        nw = max(1, int(round(crop_rgba.width * scale)))
        nh = max(1, int(round(crop_rgba.height * scale)))
        resized = crop_rgba.resize((nw, nh), Image.Resampling.LANCZOS)
        px = col * slot_w + (slot_w - nw) // 2
        py = row * slot_h + (slot_h - nh) // 2
        atlas.paste(resized, (px, py), resized)
        manifest[key] = {
            "u0": round(px / out_w, 5),
            "v0": round(py / out_h, 5),
            "u1": round((px + nw) / out_w, 5),
            "v1": round((py + nh) / out_h, 5),
            "aspect": round(crop_rgba.width / max(crop_rgba.height, 1), 4),
        }
        print(f"  sign {key:16s}: crop={crop_rgba.size} -> slot=({px},{py},{nw}x{nh})")

    atlas.save(dst_dir / "road_signs_atlas.png", "PNG", optimize=True)
    with open(dst_dir / "road_signs_atlas.json", "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(f"ATLAS RGBA: road_step6/road_signs_atlas.png ({out_w}x{out_h})")


def build_road_markings_decals() -> None:
    """Pack 4 weathered white markings from white-background 2x2 grid into 1024x1024 RGBA + UV JSON.

    Uses exterior border flood-fill so interior cracked/scuffed white road paint stays opaque.
    """
    dst_dir = TEX_ROOT
    dst_dir.mkdir(parents=True, exist_ok=True)
    im = Image.open(ORIG_DIR / "road_markings_decals.webp").convert("RGB")
    arr = np.asarray(im, dtype=np.float32)
    h, w, _ = arr.shape
    bg_color = np.array([255.0, 255.0, 255.0], dtype=np.float32)

    specs = [
        ("parking_t", 0, 0),
        ("turn_arrow", 1, 0),
        ("crosswalk_bars", 0, 1),
        ("stop_text", 1, 1),
    ]
    cell_w, cell_h = w // 2, h // 2
    out_w, out_h = 1024, 1024
    slot_w, slot_h, pad = out_w // 2, out_h // 2, 20
    atlas = Image.new("RGBA", (out_w, out_h), (0, 0, 0, 0))
    manifest: dict[str, dict[str, float]] = {}

    for key, col, row in specs:
        x0, y0 = col * cell_w, row * cell_h
        sub_rgb = arr[y0:y0 + cell_h, x0:x0 + cell_w]
        # Background is very near pure white (all channels high, very low saturation).
        # The markings have a crisp yellow outline that cleanly seals interior white paint.
        dist_white = np.linalg.norm(sub_rgb - bg_color[None, None, :], axis=-1)
        bg_mask = _border_flood_bg_mask(dist_white < 24.0)
        # Also remove enclosed white counters inside the letters of STOP (pure bright white > 248)
        # only if not surrounded by crack gray; for STOP the yellow outline surrounds every hole cleanly.
        if key == "stop_text":
            # Interior bright white pixels inside STOP holes (like inside O and P) are clean white
            # while the painted letters have subtle warm gray cracks/scuffs & texture variance.
            # Keep it simple: check pure-white connected regions enclosed inside yellow border?
            # Actually let's detect large low-variance pure white islands (> 250 min channel) separately.
            pure_white = sub_rgb.min(axis=-1) > 250.0
            bg_mask = bg_mask | (pure_white & _is_interior_hole(pure_white, min_area=400))

        # Desaturate the thin yellow selection guide outline (including anti-aliased edge)
        # so markings read purely as weathered white/gray painted road lines.
        clean_rgb = sub_rgb.copy()
        yellow_diff = clean_rgb[..., 0] - clean_rgb[..., 2]
        yellow_mask = (~bg_mask) & (clean_rgb[..., 0] > 140.0) & (clean_rgb[..., 1] > 130.0) & (yellow_diff > 10.0)
        if yellow_mask.any():
            luma = _luma_01(clean_rgb)[yellow_mask]
            # Convert yellow hue to neutral slightly weathered off-white paint luma.
            neutral = np.clip(luma * 255.0 * 0.96, 175.0, 232.0)
            clean_rgb[yellow_mask, 0] = neutral
            clean_rgb[yellow_mask, 1] = neutral * 0.99
            clean_rgb[yellow_mask, 2] = neutral * 0.95

        fg_mask = ~bg_mask
        bx0, by0, bx1, by1 = _bbox_from_mask(fg_mask, pad=4)
        crop_rgb = np.clip(clean_rgb[by0:by1, bx0:bx1], 0, 255).astype(np.uint8)
        crop_bg = bg_mask[by0:by1, bx0:bx1]
        crop_rgba = _feather_alpha_and_defringe(crop_rgb, crop_bg, bg_color)

        scale = min((slot_w - pad * 2) / crop_rgba.width, (slot_h - pad * 2) / crop_rgba.height)
        nw = max(1, int(round(crop_rgba.width * scale)))
        nh = max(1, int(round(crop_rgba.height * scale)))
        resized = crop_rgba.resize((nw, nh), Image.Resampling.LANCZOS)
        px = col * slot_w + (slot_w - nw) // 2
        py = row * slot_h + (slot_h - nh) // 2
        atlas.paste(resized, (px, py), resized)
        manifest[key] = {
            "u0": round(px / out_w, 5),
            "v0": round(py / out_h, 5),
            "u1": round((px + nw) / out_w, 5),
            "v1": round((py + nh) / out_h, 5),
            "aspect": round(crop_rgba.width / max(crop_rgba.height, 1), 4),
        }
        print(f"  decal {key:15s}: crop={crop_rgba.size} -> slot=({px},{py},{nw}x{nh})")

    atlas.save(dst_dir / "road_markings_decals.png", "PNG", optimize=True)
    with open(dst_dir / "road_markings_decals.json", "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(f"ATLAS RGBA: road_step6/road_markings_decals.png ({out_w}x{out_h})")


def _is_interior_hole(mask: np.ndarray, min_area: int) -> np.ndarray:
    """Return True for connected components of mask with area >= min_area (used for letter counters)."""
    h, w = mask.shape
    visited = np.zeros((h, w), dtype=bool)
    keep = np.zeros((h, w), dtype=bool)
    for sy in range(h):
        for sx in range(w):
            if not mask[sy, sx] or visited[sy, sx]:
                continue
            comp: list[tuple[int, int]] = []
            q: deque[tuple[int, int]] = deque([(sy, sx)])
            visited[sy, sx] = True
            while q:
                cy, cx = q.popleft()
                comp.append((cy, cx))
                for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                    if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and mask[ny, nx]:
                        visited[ny, nx] = True
                        q.append((ny, nx))
            if len(comp) >= min_area:
                for py, px in comp:
                    keep[py, px] = True
    return keep


def main() -> None:
    if not ORIG_DIR.exists():
        raise SystemExit(f"Missing originals dir: {ORIG_DIR}")
    build_pbr_sets()
    build_road_signs_atlas()
    build_road_markings_decals()
    print("DONE.")


if __name__ == "__main__":
    main()
