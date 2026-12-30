"""Build VRAM-efficient 1K PBR sets and packed atlases for Step 4 Harbor & Industrial.

Read-only sources in the sibling nta-look/Inputs/Textures/step4 directory.
Outputs go under the game assets/textures directory (git-ignored).
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

GAME_ROOT = Path(__file__).resolve().parents[2]
ORIG_DIR = GAME_ROOT.parent / "nta-look" / "Inputs" / "Textures" / "step4"
TEX_ROOT = GAME_ROOT / "assets" / "textures"

PBR_SPECS = [
    # (src_name, dst_rel_dir, normal_strength, rough_min, rough_max, metal_mode)
    ("harbor_asphalt_dock.png", "architecture/harbor_asphalt_dock", 2.4, 0.72, 0.96, False),
    ("painted_steel_industrial.png", "architecture/painted_steel_industrial", 2.0, 0.42, 0.82, True),
    ("hazard_stripes_concrete.png", "architecture/hazard_stripes_concrete", 1.8, 0.68, 0.94, False),
    ("canvas_tarp_olive.png", "architecture/canvas_tarp_olive", 2.2, 0.82, 0.97, False),
    ("steel_diamond_plate.png", "architecture/steel_diamond_plate", 3.4, 0.34, 0.72, True),
    ("shipping_crate_wood.png", "architecture/shipping_crate_wood", 2.4, 0.74, 0.95, False),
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
    for src_name, rel_dir, n_strength, r_min, r_max, metal_rust in PBR_SPECS:
        dst_dir = TEX_ROOT / rel_dir
        dst_dir.mkdir(parents=True, exist_ok=True)
        im = Image.open(ORIG_DIR / src_name).convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS)
        rgb = np.asarray(im, dtype=np.float32)
        h_im = Image.fromarray(np.clip(_luma_01(rgb) * 255.0, 0, 255).astype(np.uint8), mode="L")
        height = np.asarray(h_im.filter(ImageFilter.GaussianBlur(radius=0.7)), dtype=np.float32) / 255.0
        im.save(dst_dir / "albedo.png", "PNG", optimize=True)
        _tileable_sobel_normal(height, n_strength).save(dst_dir / "normal.png", "PNG", optimize=True)
        _make_roughness(rgb, r_min, r_max, metal_rust).save(dst_dir / "roughness.png", "PNG", optimize=True)
        print(f"PBR 1K: {rel_dir}")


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
    dst_dir = TEX_ROOT / "signs"
    dst_dir.mkdir(parents=True, exist_ok=True)
    im = Image.open(ORIG_DIR / "harbor_signs_atlas.png").convert("RGB")
    arr = np.asarray(im, dtype=np.float32)
    h, w, _ = arr.shape
    bg = np.median(np.concatenate([arr[:20, :20].reshape(-1, 3), arr[-20:, -20:].reshape(-1, 3)], axis=0), axis=0)
    fg = np.linalg.norm(arr - bg[None, None, :], axis=-1) > 18.0

    names = [
        ("berth_4", 0, 0),
        ("flammable", 1, 0),
        ("port_authority", 2, 0),
        ("loading_bay_2", 0, 1),
        ("hard_hat_area", 1, 1),
        ("danger_deep_water", 2, 1),
    ]
    cell_w, cell_h = w // 3, h // 2
    out_w, out_h = 2048, 1024
    slot_w, slot_h, pad = out_w // 3, out_h // 2, 16
    atlas = Image.new("RGBA", (out_w, out_h), (0, 0, 0, 0))
    manifest: dict[str, dict[str, float]] = {}

    for key, col, row in names:
        x0, y0 = col * cell_w, row * cell_h
        sub_fg = fg[y0:y0 + cell_h, x0:x0 + cell_w]
        # Filter out sparse stray noise rows/cols (< 12% filled) so bbox hugs the actual sign plate cleanly.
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
        edge = np.zeros((bh, bw), dtype=bool)
        edge[:12, :] = edge[-12:, :] = edge[:, :12] = edge[:, -12:] = True
        alpha[(c_dist < 16.0) & edge] = 0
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
        print(f"  sign {key:20s}: src={crop.size} -> ({px},{py},{nw}x{nh})")

    atlas.save(dst_dir / "harbor_signs_atlas.png", "PNG", optimize=True)
    with open(dst_dir / "harbor_signs_atlas.json", "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(f"ATLAS: signs/harbor_signs_atlas.png ({out_w}x{out_h})")


def _white_to_rgba(src_name: str, dst_rel: str, ramp_lo: float = 6.0, ramp_hi: float = 42.0) -> None:
    im = Image.open(ORIG_DIR / src_name).convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS)
    arr = np.asarray(im, dtype=np.float32)
    dist = 255.0 - arr.min(axis=-1)
    alpha = np.clip((dist - ramp_lo) / ramp_hi, 0.0, 1.0)
    alpha_u8 = np.clip(np.power(alpha, 0.72) * 255.0, 0, 255).astype(np.uint8)
    a_safe = np.maximum(alpha[..., None], 0.15)
    rgb_clean = np.clip((arr - 255.0 * (1.0 - alpha[..., None])) / a_safe, 0, 255).astype(np.uint8)
    out = TEX_ROOT / dst_rel
    out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.dstack([rgb_clean, alpha_u8]), mode="RGBA").save(out, "PNG", optimize=True)
    print(f"ATLAS RGBA: {dst_rel} (1024x1024)")


def main() -> None:
    if not ORIG_DIR.exists():
        raise SystemExit(f"Missing originals dir: {ORIG_DIR}")
    build_pbr_sets()
    build_signs_atlas()
    _white_to_rgba("cargo_stencils_atlas.png", "architecture/cargo_stencils_atlas.png", 8.0, 48.0)
    _white_to_rgba("harbor_decals.png", "architecture/harbor_decals.png", 5.0, 38.0)
    print("DONE.")


if __name__ == "__main__":
    main()
