#!/usr/bin/env python3
"""Automated World Texture Installer for Neon-theft-auto (Godot 4.7).

Turns raw Quixel Megascans/Fab, Poly Haven, or AmbientCG texture packs (.zip or
loose files) in `_texture_inbox/<slot>/` into properly named, resized,
OpenGL-normal-corrected, BPTC-imported assets under `assets/textures/`.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Tuple

try:
    from PIL import Image
except ImportError:
    print(
        "ERROR: Pillow is required. Install it with:\n  pip install pillow",
        file=sys.stderr,
    )
    sys.exit(1)


@dataclass(frozen=True)
class SlotSpec:
    slot: str
    kind: str  # "pbr" or "sky"
    max_edge: Optional[int]
    outputs: Dict[str, str]  # role -> relative path under assets/textures/


SLOTS: List[SlotSpec] = [
    # 1. Roads
    SlotSpec(
        "roads/asphalt_worn",
        "pbr",
        2048,
        {
            "albedo": "roads/asphalt_worn/albedo.png",
            "normal": "roads/asphalt_worn/normal.png",
            "roughness": "roads/asphalt_worn/roughness.png",
        },
    ),
    SlotSpec(
        "roads/concrete_sidewalk",
        "pbr",
        1024,
        {
            "albedo": "roads/concrete_sidewalk/albedo.png",
            "normal": "roads/concrete_sidewalk/normal.png",
            "roughness": "roads/concrete_sidewalk/roughness.png",
        },
    ),
    # 2. Terrain
    SlotSpec(
        "terrain/grass_lush",
        "pbr",
        1024,
        {
            "albedo": "terrain/grass_lush/albedo.png",
            "normal": "terrain/grass_lush/normal.png",
            "roughness": "terrain/grass_lush/roughness.png",
        },
    ),
    SlotSpec(
        "terrain/sand_coastal",
        "pbr",
        1024,
        {
            "albedo": "terrain/sand_coastal/albedo.png",
            "normal": "terrain/sand_coastal/normal.png",
            "roughness": "terrain/sand_coastal/roughness.png",
        },
    ),
    SlotSpec(
        "terrain/gravel_dirt",
        "pbr",
        1024,
        {
            "albedo": "terrain/gravel_dirt/albedo.png",
            "normal": "terrain/gravel_dirt/normal.png",
            "roughness": "terrain/gravel_dirt/roughness.png",
        },
    ),
    SlotSpec(
        "terrain/sand_black",
        "pbr",
        1024,
        {
            "albedo": "terrain/sand_black/albedo.png",
            "normal": "terrain/sand_black/normal.png",
            "roughness": "terrain/sand_black/roughness.png",
        },
    ),
    SlotSpec(
        "terrain/cliff_rock",
        "pbr",
        1024,
        {
            "albedo": "terrain/cliff_rock/albedo.png",
            "normal": "terrain/cliff_rock/normal.png",
            "roughness": "terrain/cliff_rock/roughness.png",
        },
    ),
    # 3. Architecture
    SlotSpec(
        "architecture/Concrete034",
        "pbr",
        1024,
        {
            "albedo": "architecture/Concrete034_1K-JPG_Color.jpg",
            "normal": "architecture/Concrete034_1K-JPG_NormalGL.jpg",
            "roughness": "architecture/Concrete034_1K-JPG_Roughness.jpg",
        },
    ),
    SlotSpec(
        "architecture/Bricks051",
        "pbr",
        1024,
        {
            "albedo": "architecture/Bricks051_1K-JPG_Color.jpg",
            "normal": "architecture/Bricks051_1K-JPG_NormalGL.jpg",
            "roughness": "architecture/Bricks051_1K-JPG_Roughness.jpg",
        },
    ),
    SlotSpec(
        "architecture/RoofingTiles010",
        "pbr",
        1024,
        {
            "albedo": "architecture/RoofingTiles010_1K-JPG_Color.jpg",
            "normal": "architecture/RoofingTiles010_1K-JPG_NormalGL.jpg",
            "roughness": "architecture/RoofingTiles010_1K-JPG_Roughness.jpg",
        },
    ),
    SlotSpec(
        "architecture/stucco_plaster",
        "pbr",
        1024,
        {
            "albedo": "architecture/stucco_plaster/albedo.png",
            "normal": "architecture/stucco_plaster/normal.png",
            "roughness": "architecture/stucco_plaster/roughness.png",
        },
    ),
    SlotSpec(
        "architecture/metal_corrugated",
        "pbr",
        1024,
        {
            "albedo": "architecture/metal_corrugated/albedo.png",
            "normal": "architecture/metal_corrugated/normal.png",
            "roughness": "architecture/metal_corrugated/roughness.png",
        },
    ),
    # 4. Landmarks
    SlotSpec(
        "landmarks/wood_weathered",
        "pbr",
        1024,
        {
            "albedo": "landmarks/wood_weathered_albedo.png",
            "normal": "landmarks/wood_weathered_normal.png",
            "roughness": "landmarks/wood_weathered_roughness.png",
        },
    ),
    SlotSpec(
        "landmarks/rust_hull",
        "pbr",
        1024,
        {
            "albedo": "landmarks/rust_hull_albedo.png",
            "normal": "landmarks/rust_hull_normal.png",
            "roughness": "landmarks/rust_hull_roughness.png",
        },
    ),
    SlotSpec(
        "landmarks/cliff_rock",
        "pbr",
        1024,
        {
            "albedo": "landmarks/cliff_rock_albedo.png",
            "normal": "landmarks/cliff_rock_normal.png",
            "roughness": "landmarks/cliff_rock_roughness.png",
        },
    ),
    SlotSpec(
        "landmarks/basalt_rock",
        "pbr",
        1024,
        {
            "albedo": "landmarks/basalt_rock_albedo.png",
            "normal": "landmarks/basalt_rock_normal.png",
            "roughness": "landmarks/basalt_rock_roughness.png",
        },
    ),
    SlotSpec(
        "landmarks/moss_rock",
        "pbr",
        1024,
        {
            "albedo": "landmarks/moss_rock_albedo.png",
            "normal": "landmarks/moss_rock_normal.png",
            "roughness": "landmarks/moss_rock_roughness.png",
        },
    ),
    # 5. Sky
    SlotSpec(
        "sky/coastal_day_4k",
        "sky",
        None,
        {"sky": "sky/coastal_day_4k.exr"},
    ),
    SlotSpec(
        "sky/coastal_night_4k",
        "sky",
        None,
        {"sky": "sky/coastal_night_4k.exr"},
    ),
]

SLOT_BY_NAME: Dict[str, SlotSpec] = {s.slot: s for s in SLOTS}
PBR_EXTS = {".png", ".jpg", ".jpeg", ".tga", ".tif", ".tiff", ".webp", ".bmp"}

INBOX_README = """Neon-theft-auto World Texture Inbox
===================================

Drop downloaded texture packs (.zip archives or loose .png/.jpg/.exr files)
into the matching folder below, then run from the repo root:

  .\\tools\\install_textures.cmd                 # Install & convert textures
  .\\tools\\install_textures.cmd --dry-run       # Preview without writing
  .\\tools\\install_textures.cmd --flip-normal <slot>
  .\\tools\\install_textures.cmd --apply-import  # BPTC/normal import (close Godot first)

Tips:
- Supported sources: Poly Haven, AmbientCG, Quixel Megascans / Fab.
- NormalDX maps are automatically converted to OpenGL (+Y) by flipping Green.
- Packed ARM / ORM maps automatically extract the Green channel as roughness.
- Glossiness maps are automatically inverted to roughness.
- Tip: The same rock texture pack can be dropped in both
  `terrain/cliff_rock/` and `landmarks/cliff_rock/`.
- Sky slots (`sky/coastal_day_4k/`, `sky/coastal_night_4k/`) require `.exr`
  files (do NOT rename `.hdr` to `.exr`).
"""


def _tokens(stem: str) -> List[str]:
    lowered = stem.lower()
    return [t for t in re.split(r"[^a-z0-9]+", lowered) if t]


def _classify_pbr_candidates(files: List[Path]) -> Dict[str, Tuple[Path, str]]:
    """Classify candidate image files into albedo, normal, roughness with mode."""
    albedo: Optional[Tuple[Path, str]] = None
    normal_gl: Optional[Tuple[Path, str]] = None
    normal_dx: Optional[Tuple[Path, str]] = None
    normal_gen: Optional[Tuple[Path, str]] = None
    rough_ded: Optional[Tuple[Path, str]] = None
    rough_arm: Optional[Tuple[Path, str]] = None
    rough_gloss: Optional[Tuple[Path, str]] = None

    for p in sorted(files):
        stem = p.stem.lower()
        toks = set(_tokens(stem))

        # Albedo
        if albedo is None and (
            toks & {"albedo", "color", "col", "diff", "diffuse", "basecolor"}
            or "base_color" in stem
        ):
            albedo = (p, "albedo")

        # Normal
        if toks & {"normalgl"} or "nor_gl" in stem or "normal_gl" in stem:
            if normal_gl is None:
                normal_gl = (p, "gl")
        elif toks & {"normaldx"} or "nor_dx" in stem or "normal_dx" in stem:
            if normal_dx is None:
                normal_dx = (p, "dx")
        elif toks & {"normal", "nor", "nrm"}:
            if normal_gen is None:
                normal_gen = (p, "generic")

        # Roughness
        if toks & {"roughness", "rough", "rgh"}:
            if rough_ded is None:
                rough_ded = (p, "direct")
        elif toks & {"arm", "orm"}:
            if rough_arm is None:
                rough_arm = (p, "arm")
        elif toks & {"gloss", "glossiness"}:
            if rough_gloss is None:
                rough_gloss = (p, "gloss")

    result: Dict[str, Tuple[Path, str]] = {}
    if albedo:
        result["albedo"] = albedo
    if normal_gl:
        result["normal"] = normal_gl
    elif normal_dx:
        result["normal"] = normal_dx
    elif normal_gen:
        result["normal"] = normal_gen

    if rough_ded:
        result["roughness"] = rough_ded
    elif rough_arm:
        result["roughness"] = rough_arm
    elif rough_gloss:
        result["roughness"] = rough_gloss
    return result


def _to_8bit_grayscale(img: Image.Image) -> Image.Image:
    if img.mode.startswith("I;16") or img.mode == "I":
        return img.point(lambda x: x * (1.0 / 256.0)).convert("L")
    if img.mode == "F":
        return img.point(lambda x: x * 255.0).convert("L")
    return img.convert("L")


def _to_8bit_rgb(img: Image.Image) -> Image.Image:
    if img.mode.startswith("I;16") or img.mode == "I":
        return _to_8bit_grayscale(img).convert("RGB")
    if img.mode == "F":
        return _to_8bit_grayscale(img).convert("RGB")
    if img.mode != "RGB":
        return img.convert("RGB")
    return img


def _flip_green(img: Image.Image) -> Image.Image:
    rgb = _to_8bit_rgb(img)
    r, g, b = rgb.split()
    g_inv = g.point(lambda v: 255 - v)
    return Image.merge("RGB", (r, g_inv, b))


def _resize_max_edge(img: Image.Image, max_edge: Optional[int]) -> Tuple[Image.Image, bool]:
    if not max_edge:
        return img, False
    w, h = img.size
    cur = max(w, h)
    if cur <= max_edge:
        return img, False
    scale = max_edge / float(cur)
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    return img.resize((nw, nh), Image.Resampling.LANCZOS), True


def _save_image(img: Image.Image, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    ext = dest.suffix.lower()
    if ext in (".jpg", ".jpeg"):
        _to_8bit_rgb(img).save(dest, quality=92)
    else:
        img.save(dest)


def _gather_inbox_files(slot_dir: Path, tmp_dir: Path) -> List[Path]:
    """Gather loose files and extract any .zip archives in slot_dir into tmp_dir."""
    if not slot_dir.exists():
        return []
    collected: List[Path] = []
    for item in sorted(slot_dir.rglob("*")):
        if not item.is_file():
            continue
        if item.name.startswith("._") or "__MACOSX" in item.parts:
            continue
        if item.suffix.lower() == ".zip":
            extract_dir = tmp_dir / item.stem
            extract_dir.mkdir(parents=True, exist_ok=True)
            with zipfile.ZipFile(item, "r") as zf:
                for member in zf.infolist():
                    if member.is_dir():
                        continue
                    if "__MACOSX" in member.filename or Path(member.filename).name.startswith("._"):
                        continue
                    zf.extract(member, extract_dir)
            for ex in sorted(extract_dir.rglob("*")):
                if ex.is_file() and not ex.name.startswith("._") and "__MACOSX" not in ex.parts:
                    collected.append(ex)
        else:
            collected.append(item)
    return collected


def cmd_init(inbox_root: Path) -> None:
    inbox_root.mkdir(parents=True, exist_ok=True)
    for spec in SLOTS:
        (inbox_root / spec.slot).mkdir(parents=True, exist_ok=True)
    (inbox_root / "README.txt").write_text(INBOX_README, encoding="utf-8")
    print(f"Initialized {len(SLOTS)} inbox folders under {inbox_root}")


def cmd_flip_normal(slot_name: str, tex_root: Path) -> int:
    spec = SLOT_BY_NAME.get(slot_name)
    if not spec or "normal" not in spec.outputs:
        print(f"ERROR: Unknown PBR slot '{slot_name}'.", file=sys.stderr)
        return 1
    nrm_path = tex_root / spec.outputs["normal"]
    if not nrm_path.exists():
        print(f"ERROR: Normal map not found: {nrm_path}", file=sys.stderr)
        return 1
    with Image.open(nrm_path) as img:
        flipped = _flip_green(img)
    _save_image(flipped, nrm_path)
    print(f"Flipped Green channel (DX <-> GL) in-place: {nrm_path}")
    return 0


def cmd_install(inbox_root: Path, tex_root: Path, dry_run: bool) -> Tuple[Dict[str, str], int]:
    """Process all inbox folders. Returns (slot -> status, error_count)."""
    statuses: Dict[str, str] = {}
    errors = 0

    with tempfile.TemporaryDirectory(prefix="neon_tex_") as tmp_str:
        tmp_root = Path(tmp_str)
        for spec in SLOTS:
            slot_inbox = inbox_root / spec.slot
            slot_tmp = tmp_root / spec.slot.replace("/", "_")
            files = _gather_inbox_files(slot_inbox, slot_tmp)

            if not files:
                all_exist = all((tex_root / rel).exists() for rel in spec.outputs.values())
                statuses[spec.slot] = "OK" if all_exist else "MISSING"
                continue

            if spec.kind == "sky":
                exrs = [f for f in files if f.suffix.lower() == ".exr"]
                hdrs = [f for f in files if f.suffix.lower() == ".hdr"]
                if not exrs:
                    if hdrs:
                        print(
                            f"ERROR [{spec.slot}]: Found .hdr ({hdrs[0].name}), but sky slot "
                            "requires .exr. Do not rename .hdr to .exr; download the .exr file instead.",
                            file=sys.stderr,
                        )
                    else:
                        print(f"ERROR [{spec.slot}]: No .exr file found in inbox.", file=sys.stderr)
                    errors += 1
                    statuses[spec.slot] = "OK" if (tex_root / spec.outputs["sky"]).exists() else "MISSING"
                    continue
                src = exrs[0]
                dest = tex_root / spec.outputs["sky"]
                if dry_run:
                    print(f"[DRY-RUN] {spec.slot}: copy {src.name} -> {dest}")
                    statuses[spec.slot] = "WOULD_INSTALL"
                else:
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(src, dest)
                    print(f"INSTALLED [{spec.slot}] sky: {src.name} -> {dest}")
                    statuses[spec.slot] = "INSTALLED"
                continue

            # PBR slot
            img_files = [f for f in files if f.suffix.lower() in PBR_EXTS]
            matched = _classify_pbr_candidates(img_files)
            if not matched:
                print(f"WARN [{spec.slot}]: Files present in inbox but no PBR maps recognized.")
                all_exist = all((tex_root / rel).exists() for rel in spec.outputs.values())
                statuses[spec.slot] = "OK" if all_exist else "MISSING"
                continue

            installed_any = False
            for role, rel_out in spec.outputs.items():
                if role not in matched:
                    print(f"WARN [{spec.slot}]: Missing '{role}' map in inbox pack.")
                    continue
                src_path, mode = matched[role]
                dest = tex_root / rel_out

                with Image.open(src_path) as raw_img:
                    orig_size = raw_img.size
                    actions: List[str] = []

                    if role == "albedo":
                        out_img = _to_8bit_rgb(raw_img) if dest.suffix.lower() in (".jpg", ".jpeg") else raw_img.copy()
                        if out_img.mode.startswith("I;16") or out_img.mode in ("I", "F"):
                            out_img = _to_8bit_rgb(out_img)
                    elif role == "normal":
                        if mode == "dx":
                            out_img = _flip_green(raw_img)
                            actions.append("DX->GL(flip-G)")
                        elif mode == "generic":
                            out_img = _to_8bit_rgb(raw_img)
                            print(
                                f"WARN [{spec.slot}]: Generic normal '{src_path.name}' assumed OpenGL (+Y). "
                                f"Run `--flip-normal {spec.slot}` if lighting looks inverted."
                            )
                        else:
                            out_img = _to_8bit_rgb(raw_img)
                    elif role == "roughness":
                        if mode == "arm":
                            rgb = _to_8bit_rgb(raw_img)
                            _, g, _ = rgb.split()
                            out_img = g
                            actions.append("ARM->G")
                        elif mode == "gloss":
                            gray = _to_8bit_grayscale(raw_img)
                            out_img = gray.point(lambda v: 255 - v)
                            actions.append("Gloss->Rough(255-x)")
                        else:
                            out_img = _to_8bit_grayscale(raw_img)
                    else:
                        out_img = raw_img.copy()

                    out_img, resized = _resize_max_edge(out_img, spec.max_edge)
                    if resized:
                        actions.append(f"resize({orig_size[0]}x{orig_size[1]}->{out_img.size[0]}x{out_img.size[1]})")

                    action_str = ", ".join(actions) if actions else "direct"
                    if dry_run:
                        print(f"[DRY-RUN] {spec.slot} [{role}]: {src_path.name} ({action_str}) -> {dest}")
                    else:
                        _save_image(out_img, dest)
                        print(f"INSTALLED [{spec.slot}] {role}: {src_path.name} ({action_str}) -> {dest}")
                    installed_any = True

            if dry_run:
                statuses[spec.slot] = "WOULD_INSTALL" if installed_any else "MISSING"
            else:
                all_exist = all((tex_root / rel).exists() for rel in spec.outputs.values())
                statuses[spec.slot] = "INSTALLED" if (installed_any and all_exist) else ("OK" if all_exist else "MISSING")

    return statuses, errors


def _godot_running_windows() -> bool:
    if os.name != "nt":
        return False
    try:
        res = subprocess.run(
            ["tasklist", "/FI", "IMAGENAME eq Godot*.exe", "/NH"],
            capture_output=True,
            text=True,
            check=False,
        )
        for line in res.stdout.splitlines():
            if "godot" in line.lower() and ".exe" in line.lower():
                return True
    except OSError:
        pass
    return False


def _patch_import_file(imp_path: Path, is_normal: bool) -> bool:
    text = imp_path.read_text(encoding="utf-8")
    lines = text.splitlines()
    desired = {
        "compress/mode": "2",
        "mipmaps/generate": "true",
    }
    if is_normal:
        desired["compress/normal_map"] = "1"
        desired["compress/high_quality"] = "true"

    found_keys = set()
    new_lines: List[str] = []
    in_params = False
    params_idx = -1

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("["):
            in_params = stripped == "[params]"
            new_lines.append(line)
            if in_params:
                params_idx = len(new_lines) - 1
            continue
        if in_params and "=" in stripped:
            k = stripped.split("=", 1)[0].strip()
            if k in desired:
                new_lines.append(f"{k}={desired[k]}")
                found_keys.add(k)
                continue
        new_lines.append(line)

    missing = [f"{k}={v}" for k, v in desired.items() if k not in found_keys]
    if missing:
        if params_idx >= 0:
            for offset, m in enumerate(missing, start=1):
                new_lines.insert(params_idx + offset, m)
        else:
            new_lines.append("[params]")
            new_lines.extend(missing)

    updated = "\n".join(new_lines) + "\n"
    if updated != text:
        imp_path.write_text(updated, encoding="utf-8")
        return True
    return False


def cmd_apply_import(repo_root: Path, tex_root: Path, godot_exe: Optional[str]) -> int:
    if _godot_running_windows():
        print(
            "ERROR: A Godot*.exe process is currently running. Close the Godot editor "
            "before running --apply-import.",
            file=sys.stderr,
        )
        return 1
    exe = godot_exe or os.environ.get("GODOT", "")
    if not exe or not Path(exe).exists():
        print(
            "ERROR: Godot console executable not found. Pass via install_textures.cmd "
            "or set GODOT env var.",
            file=sys.stderr,
        )
        return 1

    print(f"Running Godot --import (pass 1) with {exe}...")
    r1 = subprocess.run([exe, "--headless", "--path", str(repo_root), "--import"], check=False)
    if r1.returncode != 0:
        print(f"ERROR: Godot --import pass 1 exited with {r1.returncode}", file=sys.stderr)
        return r1.returncode

    patched = 0
    for imp in sorted(tex_root.rglob("*.import")):
        name_lower = imp.name.lower()
        if not (name_lower.endswith(".png.import") or name_lower.endswith(".jpg.import") or name_lower.endswith(".jpeg.import")):
            continue
        is_normal = "normal" in name_lower
        if _patch_import_file(imp, is_normal=is_normal):
            patched += 1

    print(f"Patched {patched} .png.import/.jpg.import files for BPTC + mipmaps (+ normal_map).")
    print("Running Godot --import (pass 2) to finalize...")
    r2 = subprocess.run([exe, "--headless", "--path", str(repo_root), "--import"], check=False)
    if r2.returncode != 0:
        print(f"ERROR: Godot --import pass 2 exited with {r2.returncode}", file=sys.stderr)
        return r2.returncode
    return 0


def print_coverage_table(tex_root: Path, statuses: Optional[Dict[str, str]] = None) -> None:
    print("\n=== World Texture Coverage Report ===")
    counts = {"OK": 0, "INSTALLED": 0, "WOULD_INSTALL": 0, "MISSING": 0}
    for spec in SLOTS:
        if statuses and spec.slot in statuses:
            st = statuses[spec.slot]
        else:
            all_exist = all((tex_root / rel).exists() for rel in spec.outputs.values())
            st = "OK" if all_exist else "MISSING"
        counts[st] = counts.get(st, 0) + 1
        res_label = f"{spec.max_edge}px" if spec.max_edge else "native"
        print(f"  {st:<13} {spec.slot:<32} ({res_label}, {len(spec.outputs)} files)")
    total_files = sum(len(s.outputs) for s in SLOTS)
    print(
        f"Summary: {len(SLOTS)} slots ({total_files} files) | "
        f"OK={counts['OK']} INSTALLED={counts['INSTALLED']} "
        f"WOULD_INSTALL={counts['WOULD_INSTALL']} MISSING={counts['MISSING']}"
    )


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Automated World Texture Installer")
    parser.add_argument("--init", action="store_true", help="Create _texture_inbox/<slot>/ folders")
    parser.add_argument("--dry-run", action="store_true", help="Preview conversions without writing")
    parser.add_argument("--flip-normal", metavar="SLOT", help="Flip Green channel in-place on installed slot normal")
    parser.add_argument("--apply-import", action="store_true", help="Run Godot --import & patch BPTC/normal .import files")
    parser.add_argument("--repo-root", default=str(Path(__file__).resolve().parent.parent), help="Override repo root")
    parser.add_argument("--godot", default="", help="Path to Godot console executable")
    args = parser.parse_args(argv)

    repo_root = Path(args.repo_root).resolve()
    inbox_root = repo_root / "_texture_inbox"
    tex_root = repo_root / "assets" / "textures"

    if args.init:
        cmd_init(inbox_root)
        print_coverage_table(tex_root)
        return 0

    if args.flip_normal:
        rc = cmd_flip_normal(args.flip_normal, tex_root)
        print_coverage_table(tex_root)
        return rc

    if args.apply_import:
        rc = cmd_apply_import(repo_root, tex_root, args.godot or None)
        print_coverage_table(tex_root)
        return rc

    statuses, errors = cmd_install(inbox_root, tex_root, dry_run=args.dry_run)
    print_coverage_table(tex_root, statuses)
    return 1 if errors > 0 else 0


if __name__ == "__main__":
    sys.exit(main())
