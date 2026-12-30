"""Build VRAM-efficient 1K PBR sets and packed atlases from Banana 3 AI originals.

Read-only sources in the sibling nta-look/Inputs/Textures/step3 directory.
Outputs go under the game assets/textures directory (git-ignored).
"""
from __future__ import annotations

import json
import os
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

GAME_ROOT = Path(__file__).resolve().parents[2]
ORIG_DIR = GAME_ROOT.parent / "nta-look" / "Inputs" / "Textures" / "step3"
TEX_ROOT = GAME_ROOT / "assets" / "textures"

PBR_SPECS = [
    # (src_name, dst_rel_dir, normal_strength, rough_min, rough_max, metallic_tint, invert_height)
    ("barn_red_boards.png", "architecture/barn_red_boards", 2.6, 0.72, 0.96, False, False),
    ("cabin_wood_siding.png", "architecture/cabin_wood_siding", 2.4, 0.68, 0.94, False, False),
    ("trailer_siding.png", "architecture/trailer_siding", 2.0, 0.42, 0.72, False, False),
    ("rusted_tin_roof.png", "architecture/rusted_tin_roof", 3.0, 0.36, 0.88, True, False),
    ("bridge_planks.png", "architecture/bridge_planks", 2.8, 0.70, 0.96, False, False),
    ("rural_concrete_pad.png", "architecture/rural_concrete_pad", 1.8, 0.72, 0.95, False, False),
    ("rural_gravel_drive.png", "terrain/rural_gravel_drive", 3.2, 0.80, 0.98, False, False),
]


def _luma_01(rgb: np.ndarray) -> np.ndarray:
    return (0.2126 * rgb[..., 0] + 0.7152 * rgb[..., 1] + 0.0722 * rgb[..., 2]) / 255.0


def _tileable_sobel_normal(height: np.ndarray, strength: float) -> Image.Image:
    # Wrap-padded finite differences so normals tile seamlessly.
    h_r = np.roll(height, -1, axis=1)
    h_l = np.roll(height, 1, axis=1)
    h_d = np.roll(height, -1, axis=0)
    h_u = np.roll(height, 1, axis=0)

    dx = (h_r - h_l) * strength
    dy = (h_d - h_u) * strength

    # OpenGL +Y up normal map (Godot NormalGL)
    nx = -dx
    ny = dy
    nz = np.ones_like(height)
    length = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-8
    nx /= length
    ny /= length
    nz /= length

    n_rgb = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5], axis=-1)
    n_u8 = np.clip(n_rgb * 255.0, 0, 255).astype(np.uint8)
    return Image.fromarray(n_u8, mode="RGB")


def _make_roughness(rgb: np.ndarray, r_min: float, r_max: float, metal_rust: bool) -> Image.Image:
    luma = _luma_01(rgb)
    # Darker crevices & weathered paint are rougher; lighter dry peaks slightly smoother within [r_min, r_max]
    r = r_max - (r_max - r_min) * np.clip((luma - 0.12) / 0.76, 0.0, 1.0)
    if metal_rust:
        # Push orange-brown rust patches & pale lichen to rough matte
        red_dom = (rgb[..., 0] - rgb[..., 2]) / 255.0
        rust_mask = np.clip((red_dom - 0.08) * 5.0, 0.0, 1.0)
        r = r * (1.0 - rust_mask) + 0.90 * rust_mask
        # Low-saturation bright spots (lichen)
        sat = (rgb.max(axis=-1) - rgb.min(axis=-1)) / (rgb.max(axis=-1) + 1.0)
        lichen_mask = np.clip((luma - 0.52) * 4.0, 0.0, 1.0) * np.clip((0.25 - sat) * 5.0, 0.0, 1.0)
        r = r * (1.0 - lichen_mask) + 0.92 * lichen_mask
    r_u8 = np.clip(r * 255.0, 0, 255).astype(np.uint8)
    return Image.fromarray(r_u8, mode="L")


def build_pbr_sets() -> None:
    for src_name, rel_dir, n_strength, r_min, r_max, metal_rust, inv in PBR_SPECS:
        src = ORIG_DIR / src_name
        dst_dir = TEX_ROOT / rel_dir
        dst_dir.mkdir(parents=True, exist_ok=True)
        im = Image.open(src).convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS)
        rgb = np.asarray(im, dtype=np.float32)

        # Gentle blur before Sobel reduces single-pixel noise while keeping plank/gravel relief.
        height_im = Image.fromarray(np.clip(_luma_01(rgb) * 255.0, 0, 255).astype(np.uint8), mode="L")
        height = np.asarray(height_im.filter(ImageFilter.GaussianBlur(radius=0.7)), dtype=np.float32) / 255.0
        if inv:
            height = 1.0 - height

        normal_im = _tileable_sobel_normal(height, n_strength)
        rough_im = _make_roughness(rgb, r_min, r_max, metal_rust)

        im.save(dst_dir / "albedo.png", "PNG", optimize=True)
        normal_im.save(dst_dir / "normal.png", "PNG", optimize=True)
        rough_im.save(dst_dir / "roughness.png", "PNG", optimize=True)
        print(f"PBR 1K: {rel_dir} (n={n_strength}, r=[{r_min:.2f},{r_max:.2f}])")


def _find_bbox(mask: np.ndarray, pad: int = 4) -> tuple[int, int, int, int]:
    ys, xs = np.where(mask)
    h, w = mask.shape
    return (
        max(0, int(xs.min()) - pad),
        max(0, int(ys.min()) - pad),
        min(w, int(xs.max()) + 1 + pad),
        min(h, int(ys.max()) + 1 + pad),
    )


def build_signs_atlas() -> None:
    src = ORIG_DIR / "rural_signs_atlas.png"
    dst_dir = TEX_ROOT / "signs"
    dst_dir.mkdir(parents=True, exist_ok=True)

    im = Image.open(src).convert("RGB")
    arr = np.asarray(im, dtype=np.float32)
    h, w, _ = arr.shape

    # Background is solid dark charcoal (~26,26,26). Detect sign pixels vs corner background median.
    bg = np.median(np.concatenate([arr[:20, :20].reshape(-1, 3), arr[-20:, -20:].reshape(-1, 3)], axis=0), axis=0)
    dist = np.linalg.norm(arr - bg[None, None, :], axis=-1)
    fg = dist > 18.0

    # 3 columns x 2 rows
    names = [
        ("flightline_diner", 0, 0),
        ("shady_pines", 1, 0),
        ("last_chance_general", 2, 0),
        ("one_lane_bridge", 0, 1),
        ("no_trespassing", 1, 1),
        ("caution_high_voltage", 2, 1),
    ]
    cell_w = w // 3
    cell_h = h // 2

    # Pack cleanly into 2048x1024 (3x2 grid with 16px margin per cell)
    out_w, out_h = 2048, 1024
    atlas = Image.new("RGBA", (out_w, out_h), (0, 0, 0, 0))
    slot_w = out_w // 3
    slot_h = out_h // 2
    pad = 16
    manifest: dict[str, dict[str, float]] = {}

    for key, col, row in names:
        x0, y0 = col * cell_w, row * cell_h
        x1, y1 = x0 + cell_w, y0 + cell_h
        sub_mask = fg[y0:y1, x0:x1]
        bx0, by0, bx1, by1 = _find_bbox(sub_mask, pad=2)
        crop = im.crop((x0 + bx0, y0 + by0, x0 + bx1, y0 + by1)).convert("RGBA")

        # Softly trim exact outer charcoal corner bg if any
        c_arr = np.asarray(crop, dtype=np.float32)
        c_dist = np.linalg.norm(c_arr[..., :3] - bg[None, None, :], axis=-1)
        # Only key dark charcoal connected to border (keep dark text inside signs!)
        bw, bh = crop.size
        alpha = np.full((bh, bw), 255, dtype=np.uint8)
        border_bg = c_dist < 16.0
        # Quick 6px edge strip cleanup for rounded corners
        edge = np.zeros_like(border_bg)
        edge[:12, :] = True
        edge[-12:, :] = True
        edge[:, :12] = True
        edge[:, -12:] = True
        alpha[border_bg & edge] = 0
        c_arr[..., 3] = alpha
        crop = Image.fromarray(c_arr.astype(np.uint8), mode="RGBA")

        # Fit preserving aspect into slot minus padding
        avail_w = slot_w - pad * 2
        avail_h = slot_h - pad * 2
        scale = min(avail_w / crop.width, avail_h / crop.height)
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
            "w": nw,
            "h": nh,
        }
        print(f"  sign {key:22s}: src={crop.size} -> slot=({px},{py},{nw}x{nh}) aspect={manifest[key]['aspect']}")

    atlas.save(dst_dir / "rural_signs_atlas.png", "PNG", optimize=True)
    with open(dst_dir / "rural_signs_atlas.json", "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(f"ATLAS: signs/rural_signs_atlas.png ({out_w}x{out_h})")


def build_windows_atlas() -> None:
    src = ORIG_DIR / "rural_windows.png"
    dst_dir = TEX_ROOT / "architecture"
    dst_dir.mkdir(parents=True, exist_ok=True)
    im = Image.open(src).convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS)
    im.save(dst_dir / "rural_windows.png", "PNG", optimize=True)
    # Approximate UV rects inside the 2x2 frame
    manifest = {
        "diner_booths": {"u0": 0.03, "v0": 0.03, "u1": 0.47, "v1": 0.47},
        "diner_open": {"u0": 0.53, "v0": 0.03, "u1": 0.97, "v1": 0.47},
        "general_store": {"u0": 0.03, "v0": 0.53, "u1": 0.47, "v1": 0.97},
        "cabin_curtain": {"u0": 0.53, "v0": 0.53, "u1": 0.97, "v1": 0.97},
    }
    with open(dst_dir / "rural_windows.json", "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print("ATLAS: architecture/rural_windows.png (1024x1024)")


def build_decals_atlas() -> None:
    src = ORIG_DIR / "rural_decals.png"
    dst_dir = TEX_ROOT / "architecture"
    dst_dir.mkdir(parents=True, exist_ok=True)
    im = Image.open(src).convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS)
    arr = np.asarray(im, dtype=np.float32)

    # Convert near-white background to smooth transparent alpha.
    dist = 255.0 - arr.min(axis=-1)
    # Note: bottom-right is pale peeling paint, so keep gentle ramp down to 6.
    alpha = np.clip((dist - 5.0) / 38.0, 0.0, 1.0)
    # Boost core density slightly for crisp decals without white haloing
    alpha_u8 = np.clip(np.power(alpha, 0.72) * 255.0, 0, 255).astype(np.uint8)

    # Un-premultiply RGB slightly against white so edges don't glow white on dark walls
    a_safe = np.maximum(alpha[..., None], 0.15)
    rgb_clean = np.clip((arr - 255.0 * (1.0 - alpha[..., None])) / a_safe, 0, 255).astype(np.uint8)

    rgba = np.dstack([rgb_clean, alpha_u8])
    Image.fromarray(rgba, mode="RGBA").save(dst_dir / "rural_decals.png", "PNG", optimize=True)
    print("ATLAS: architecture/rural_decals.png (1024x1024 RGBA)")


def main() -> None:
    if not ORIG_DIR.exists():
        raise SystemExit(f"Missing originals dir: {ORIG_DIR}")
    build_pbr_sets()
    build_signs_atlas()
    build_windows_atlas()
    build_decals_atlas()
    print("DONE.")


if __name__ == "__main__":
    main()
