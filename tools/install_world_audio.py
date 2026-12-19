#!/usr/bin/env python3
"""Auto-unpack world ambience, wildlife, cave, and vehicle surface audio .zip
packs into assets/audio/world/.

Usage:
    python tools/install_world_audio.py [zip_path ...]

If no CLI arguments are passed, scans `_audio_inbox/*.zip` in the project root.
Extracts .wav and .ogg files (ignoring __MACOSX and AppleDouble ._ files).
"""

from __future__ import annotations

import argparse
import shutil
import sys
import tempfile
import zipfile
from pathlib import Path

VALID_EXTS = {".wav", ".ogg"}

LOOP_RULES: list[tuple[str, tuple[str, ...]]] = [
    ("urban_loop", ("urban", "city", "traffic")),
    ("beach_loop", ("beach", "ocean", "surf", "wave")),
    ("rural_day_loop", ("rural", "forest", "woods")),
    ("rural_night_loop", ("cricket", "night")),
    ("waterfall_loop", ("waterfall", "river", "stream")),
    ("cave_interior_loop", ("cave", "drip", "hollow", "tunnel")),
    ("wet_tire_loop", ("wet_tire", "wet_road", "asphalt", "tire", "tyre")),
    ("gravel_tire_loop", ("gravel", "sand", "dirt", "offroad")),
    ("wind_rush_loop", ("wind_rush", "aero", "whoosh", "highway_wind")),
]

ONESHOT_RULES: list[tuple[str, int, tuple[str, ...]]] = [
    ("bird", 4, ("bird", "crow", "songbird")),
    ("owl", 2, ("owl",)),
    ("frog", 2, ("frog",)),
    ("seagull", 3, ("seagull", "gull")),
    ("siren", 2, ("siren",)),
    ("horn", 2, ("horn", "honk")),
    ("splash", 3, ("splash", "puddle")),
]


def all_slots() -> list[str]:
    slots = [slot for slot, _kws in LOOP_RULES]
    for prefix, count, _kws in ONESHOT_RULES:
        for i in range(1, count + 1):
            slots.append(f"{prefix}_{i:02d}")
    return slots


def is_junk_member(member_path: str) -> bool:
    parts = Path(member_path).parts
    if any(p == "__MACOSX" or p.startswith(".") for p in parts):
        return True
    return Path(member_path).name.startswith("._")


def score_match(path: Path, keywords: tuple[str, ...], prefer_loop: bool) -> int:
    name = path.stem.lower().replace("-", "_").replace(" ", "_")
    best = -1
    for kw in keywords:
        if kw in name:
            best = max(best, 10 + len(kw))
    if best < 0:
        return -1
    if prefer_loop and "loop" in name:
        best += 25
    if not prefer_loop and "loop" in name:
        best -= 5
    if path.suffix.lower() == ".ogg":
        best += 2
    return best


def extract_audio_candidates(zip_paths: list[Path], tmp_dir: Path) -> list[Path]:
    candidates: list[Path] = []
    for idx, zp in enumerate(zip_paths):
        if not zp.is_file() or not zipfile.is_zipfile(zp):
            print(f"[WARN] Skipping invalid zip: {zp}")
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
                dest = pack_dir / f"{idx}_{Path(info.filename).name}"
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
        description="Install biome, wildlife, cave, and vehicle surface audio from .zip packs."
    )
    parser.add_argument(
        "zips",
        nargs="*",
        help="Optional .zip file paths (defaults to _audio_inbox/*.zip).",
    )
    parser.add_argument(
        "--dest",
        default=str(repo_root / "assets" / "audio" / "world"),
        help="Destination directory (default: assets/audio/world).",
    )
    args = parser.parse_args(argv)

    dest_dir = Path(args.dest)
    dest_dir.mkdir(parents=True, exist_ok=True)

    if args.zips:
        zip_paths = [Path(p).expanduser().resolve() for p in args.zips]
    else:
        inbox = repo_root / "_audio_inbox"
        zip_paths = sorted(inbox.glob("*.zip")) if inbox.is_dir() else []

    installed_now: dict[str, tuple[str, str]] = {}

    if zip_paths:
        with tempfile.TemporaryDirectory(prefix="world_audio_") as tmp:
            candidates = extract_audio_candidates(zip_paths, Path(tmp))
            used: set[Path] = set()

            for slot_stem, keywords in LOOP_RULES:
                scored = sorted(
                    (
                        (score_match(p, keywords, True), p)
                        for p in candidates
                        if p not in used and score_match(p, keywords, True) >= 0
                    ),
                    key=lambda item: (-item[0], item[1].name.lower()),
                )
                if scored:
                    best = scored[0][1]
                    out = install_slot(best, dest_dir, slot_stem)
                    used.add(best)
                    installed_now[slot_stem] = (out.name, best.name)

            for prefix, count, keywords in ONESHOT_RULES:
                scored = sorted(
                    (
                        (score_match(p, keywords, False), p)
                        for p in candidates
                        if p not in used and score_match(p, keywords, False) >= 0
                    ),
                    key=lambda item: (-item[0], item[1].name.lower()),
                )
                seen_stems: set[str] = set()
                slot_idx = 1
                for _score, path in scored:
                    if slot_idx > count:
                        break
                    norm_stem = path.stem.split("_", 1)[-1].lower()
                    if norm_stem in seen_stems:
                        continue
                    seen_stems.add(norm_stem)
                    slot_stem = f"{prefix}_{slot_idx:02d}"
                    out = install_slot(path, dest_dir, slot_stem)
                    used.add(path)
                    installed_now[slot_stem] = (out.name, path.name)
                    slot_idx += 1
    else:
        print("No .zip packs provided or found in _audio_inbox/.")

    slots = all_slots()
    print(f"\nWorld Audio Manifest ({dest_dir}):")
    installed_count = 0
    missing_slots: list[str] = []
    for slot in slots:
        found = existing_slot_file(dest_dir, slot)
        if found is not None:
            installed_count += 1
            src_note = f" <- {installed_now[slot][1]}" if slot in installed_now else " (existing)"
            print(f"  [OK]      {found.name}{src_note}")
        else:
            missing_slots.append(slot)
            print(f"  [MISSING] {slot}.<ogg|wav>")

    print(f"\nSummary: {installed_count}/{len(slots)} slots installed.")
    if missing_slots:
        print("Missing: " + ", ".join(missing_slots))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
