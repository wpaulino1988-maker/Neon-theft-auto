"""Build VRAM-efficient 1K PBR texture sets for Step 7 (Wildlife).

Read-only sources in the sibling nta-look/Inputs/Textures/step7 directory.
Outputs go under the game assets/textures directory (git-ignored).
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

GAME_ROOT = Path(__file__).resolve().parents[2]
ORIG_DIR = GAME_ROOT.parent / "nta-look" / "Inputs" / "Textures" / "step7"
TEX_ROOT = GAME_ROOT / "assets" / "textures" / "wildlife_step7"

# (src_name, dst_subdir, normal_strength, rough_min, rough_max, wet_highlights)
PBR_SPECS = [
    ("bear_fur_brown.webp", "bear_fur_brown", 2.2, 0.78, 0.96, False),
    ("crocodile_scales.webp", "crocodile_scales", 3.2, 0.34, 0.74, True),
    ("wetland_mud_bank.webp", "wetland_mud_bank", 2.8, 0.24, 0.88, True),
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
    n_rgb = np.stack(
        [(nx / length) * 0.5 + 0.5, (ny / length) * 0.5 + 0.5, (nz / length) * 0.5 + 0.5],
        axis=-1,
    )
    return Image.fromarray(np.clip(n_rgb * 255.0, 0, 255).astype(np.uint8), mode="RGB")


def _make_roughness(
    rgb: np.ndarray, r_min: float, r_max: float, wet_highlights: bool
) -> Image.Image:
    luma = _luma_01(rgb)
    # Raised ridges / brighter patches get smoother roughness; dark crevices stay rougher
    r = r_max - (r_max - r_min) * np.clip((luma - 0.12) / 0.76, 0.0, 1.0)
    if wet_highlights:
        # For wet mud & damp reptile scutes, low-saturation dark damp sheen pockets are smoother
        c_max = rgb.max(axis=-1) / 255.0
        c_min = rgb.min(axis=-1) / 255.0
        sat = (c_max - c_min) / (c_max + 1e-5)
        damp_mask = np.clip((0.36 - luma) * 3.0, 0.0, 1.0) * np.clip((0.32 - sat) * 3.5, 0.0, 1.0)
        r = r * (1.0 - 0.45 * damp_mask) + (r_min + 0.04) * (0.45 * damp_mask)
    return Image.fromarray(np.clip(r * 255.0, 0, 255).astype(np.uint8), mode="L")


def _check_seam_delta(rgb: np.ndarray) -> tuple[float, float]:
    h_diff = float(np.abs(rgb[:, 0, :] - rgb[:, -1, :]).mean())
    v_diff = float(np.abs(rgb[0, :, :] - rgb[-1, :, :]).mean())
    return (round(h_diff, 2), round(v_diff, 2))


def build_pbr_sets() -> None:
    TEX_ROOT.mkdir(parents=True, exist_ok=True)
    manifest: dict[str, dict[str, object]] = {}

    for src_name, subdir, n_strength, r_min, r_max, wet_highlights in PBR_SPECS:
        src_path = ORIG_DIR / src_name
        if not src_path.exists():
            raise SystemExit(f"Missing source texture: {src_path}")
        dst_dir = TEX_ROOT / subdir
        dst_dir.mkdir(parents=True, exist_ok=True)

        im = Image.open(src_path).convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS)
        rgb = np.asarray(im, dtype=np.float32)
        h_seam, v_seam = _check_seam_delta(rgb)

        h_im = Image.fromarray(np.clip(_luma_01(rgb) * 255.0, 0, 255).astype(np.uint8), mode="L")
        height = np.asarray(h_im.filter(ImageFilter.GaussianBlur(radius=0.7)), dtype=np.float32) / 255.0

        albedo_path = dst_dir / "albedo.png"
        normal_path = dst_dir / "normal.png"
        rough_path = dst_dir / "roughness.png"
        im.save(albedo_path, "PNG", optimize=True)
        _tileable_sobel_normal(height, n_strength).save(normal_path, "PNG", optimize=True)
        _make_roughness(rgb, r_min, r_max, wet_highlights).save(rough_path, "PNG", optimize=True)

        manifest[subdir] = {
            "source": str(src_path),
            "resolution": [1024, 1024],
            "normal_strength": n_strength,
            "roughness_range": [r_min, r_max],
            "wet_highlights": wet_highlights,
            "seam_delta_hv": [h_seam, v_seam],
            "files": ["albedo.png", "normal.png", "roughness.png"],
        }
        print(
            f"PBR 1K: wildlife_step7/{subdir} "
            f"(seam H={h_seam:.2f} V={v_seam:.2f}, rough={r_min:.2f}-{r_max:.2f})"
        )

    manifest_path = TEX_ROOT / "manifest.json"
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(f"Manifest: {manifest_path}")


if __name__ == "__main__":
    build_pbr_sets()
