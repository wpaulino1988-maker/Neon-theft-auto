#!/usr/bin/env python3
"""Auto-unpack weather audio .zip packs into assets/audio/weather/.

Usage:
    python tools/install_weather_audio.py [zip_path ...]

If no CLI arguments are passed, scans `_audio_inbox/*.zip` in the project root.
Extracts .wav and .ogg files (ignoring __MACOSX and AppleDouble ._ files) and
installs matched slots:
    rain_loop.<ext>
    wind_loop.<ext>
    thunder_01.<ext> .. thunder_04.<ext>
"""

from __future__ import annotations

import argparse
import shutil
import sys
import tempfile
import zipfile
from pathlib import Path

VALID_EXTS = {".wav", ".ogg"}
ALL_SLOTS = [
    "rain_loop",
    "rain_light_loop",
    "rain_inside_loop",
    "wind_loop",
    "wind_light_loop",
    "thunder_01",
    "thunder_02",
    "thunder_03",
    "thunder_04",
    "thunder_05",
    "thunder_06",
    "thunder_07",
    "thunder_08",
]


def is_junk_member(member_path: str) -> bool:
    parts = Path(member_path).parts
    if any(p == "__MACOSX" or p.startswith(".") for p in parts):
        return True
    name = Path(member_path).name
    return name.startswith("._")


def score_rain(path: Path) -> int:
    name = path.stem.lower()
    if "rain" not in name:
        return -1
    score = 10
    if "loop" in name:
        score += 30
    if "outdoor" in name or "outside" in name or "exterior" in name:
        score += 20
    if "heavy" in name or "storm" in name or "downpour" in name:
        score += 15
    if "indoor" in name or "inside" in name or "roof" in name or "car" in name or "umbrella" in name:
        score -= 10
    if "thunder" in name:
        score -= 12
    if path.suffix.lower() == ".ogg":
        score += 2
    return score


def score_wind(path: Path) -> int:
    name = path.stem.lower()
    if "wind" not in name:
        return -1
    score = 10
    if "loop" in name:
        score += 30
    if "storm" in name or "howl" in name or "gust" in name:
        score += 20
    if path.suffix.lower() == ".ogg":
        score += 2
    return score


def score_thunder(path: Path) -> int:
    name = path.stem.lower()
    if "thunder" not in name and "lightning" not in name:
        return -1
    score = 10
    if "crack" in name or "clap" in name or "strike" in name or "boom" in name:
        score += 15
    if "distant" in name or "rumble" in name:
        score += 10
    if "loop" in name:
        score -= 5
    if path.suffix.lower() == ".ogg":
        score += 2
    return score


def extract_audio_candidates(zip_paths: list[Path], tmp_dir: Path) -> list[Path]:
    candidates: list[Path] = []
    for idx, zp in enumerate(zip_paths):
        if not zp.is_file():
            print(f"[WARN] Zip not found: {zp}")
            continue
        if not zipfile.is_zipfile(zp):
            print(f"[WARN] Not a valid zip: {zp}")
            continue
        pack_dir = tmp_dir / f"pack_{idx}"
        pack_dir.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(zp, "r") as zf:
            for info in zf.infolist():
                if info.is_dir() or is_junk_member(info.filename):
                    continue
                suffix = Path(info.filename).suffix.lower()
                if suffix not in VALID_EXTS:
                    continue
                target_name = f"{idx}_{Path(info.filename).name}"
                dest = pack_dir / target_name
                with zf.open(info, "r") as src, dest.open("wb") as dst:
                    shutil.copyfileobj(src, dst)
                candidates.append(dest)
    return candidates


def install_slot(src: Path, dest_dir: Path, slot_stem: str) -> Path:
    for ext in VALID_EXTS:
        stale = dest_dir / f"{slot_stem}{ext}"
        if stale.exists():
            stale.unlink()
    out = dest_dir / f"{slot_stem}{src.suffix.lower()}"
    shutil.copy2(src, out)
    return out


def existing_slot_file(dest_dir: Path, slot_stem: str) -> Path | None:
    for ext in (".ogg", ".wav"):
        candidate = dest_dir / f"{slot_stem}{ext}"
        if candidate.is_file():
            return candidate
    return None


def main(argv: list[str]) -> int:
    repo_root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(
        description="Install weather audio loops & thunder SFX from .zip packs."
    )
    parser.add_argument(
        "zips",
        nargs="*",
        help="Optional .zip file paths (defaults to _audio_inbox/*.zip).",
    )
    parser.add_argument(
        "--dest",
        default=str(repo_root / "assets" / "audio" / "weather"),
        help="Destination directory (default: assets/audio/weather).",
    )
    args = parser.parse_args(argv)

    dest_dir = Path(args.dest)
    dest_dir.mkdir(parents=True, exist_ok=True)

    if args.zips:
        zip_paths = [Path(p).expanduser().resolve() for p in args.zips]
    else:
        inbox = repo_root / "_audio_inbox"
        zip_paths = sorted(inbox.glob("*.zip")) if inbox.is_dir() else []
        if not zip_paths:
            zip_paths = sorted(repo_root.glob("*.zip"))

    installed_now: dict[str, tuple[str, str]] = {}

    if zip_paths:
        with tempfile.TemporaryDirectory(prefix="weather_audio_") as tmp:
            candidates = extract_audio_candidates(zip_paths, Path(tmp))

            used: set[Path] = set()

            rain_scored = sorted(
                ((score_rain(p), p) for p in candidates if score_rain(p) >= 0),
                key=lambda item: (-item[0], item[1].name.lower()),
            )
            if rain_scored:
                best_rain = rain_scored[0][1]
                out = install_slot(best_rain, dest_dir, "rain_loop")
                used.add(best_rain)
                installed_now["rain_loop"] = (out.name, best_rain.name)

            wind_scored = sorted(
                (
                    (score_wind(p), p)
                    for p in candidates
                    if p not in used and score_wind(p) >= 0
                ),
                key=lambda item: (-item[0], item[1].name.lower()),
            )
            if wind_scored:
                best_wind = wind_scored[0][1]
                out = install_slot(best_wind, dest_dir, "wind_loop")
                used.add(best_wind)
                installed_now["wind_loop"] = (out.name, best_wind.name)

            thunder_scored = sorted(
                (
                    (score_thunder(p), p)
                    for p in candidates
                    if p not in used and score_thunder(p) >= 0
                ),
                key=lambda item: (-item[0], item[1].name.lower()),
            )
            seen_stems: set[str] = set()
            thunder_idx = 1
            for _score, path in thunder_scored:
                if thunder_idx > 4:
                    break
                norm_stem = path.stem.split("_", 1)[-1].lower()
                if norm_stem in seen_stems:
                    continue
                seen_stems.add(norm_stem)
                slot = f"thunder_{thunder_idx:02d}"
                out = install_slot(path, dest_dir, slot)
                used.add(path)
                installed_now[slot] = (out.name, path.name)
                thunder_idx += 1
    else:
        print("No .zip packs provided or found in _audio_inbox/.")

    print(f"\nWeather Audio Manifest ({dest_dir}):")
    installed_count = 0
    missing_slots: list[str] = []
    for slot in ALL_SLOTS:
        found = existing_slot_file(dest_dir, slot)
        if found is not None:
            installed_count += 1
            src_note = f" <- {installed_now[slot][1]}" if slot in installed_now else " (existing)"
            print(f"  [OK]      {found.name}{src_note}")
        else:
            missing_slots.append(slot)
            print(f"  [MISSING] {slot}.<ogg|wav>")

    print(f"\nSummary: {installed_count}/{len(ALL_SLOTS)} slots installed.")
    if missing_slots:
        print("Missing: " + ", ".join(missing_slots))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
