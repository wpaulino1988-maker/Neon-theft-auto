#!/usr/bin/env python3
"""Auto-unpack live-recorded CC0 vehicle audio files (.zip, .wav, .ogg, .flac, .mp3)
into assets/audio/vehicles/ for Neon-theft-auto.

Usage:
    python tools/install_vehicle_audio.py [path ...]
    python tools/install_vehicle_audio.py --status

If no CLI arguments are passed, scans `_audio_inbox/` in the project root.
Supports raw .wav/.ogg files or .zip packs directly; if `ffmpeg` is on PATH,
also converts .flac/.mp3 drops to .ogg automatically.
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

NATIVE_EXTS = {".wav", ".ogg"}
CONVERT_EXTS = {".flac", ".mp3"}
ALL_AUDIO_EXTS = NATIVE_EXTS | CONVERT_EXTS

# Slot names match the stems AudioManager._load_vehicle_audio() looks for (v3 per-vehicle set).
LOOP_RULES: list[tuple[str, tuple[str, ...]]] = [
    ("car_ev_loop", ("car_ev", "electric", "inverter", "tesla", "ev_motor")),
    ("car_truck_diesel_loop", ("car_truck_diesel", "diesel_truck", "truck", "bus", "lorry")),
    ("car_v8_muscle_loop", ("car_v8_muscle", "v8", "muscle", "rumble")),
    ("car_exotic_loop", ("car_exotic", "exotic", "lambo", "huracan", "v10", "supercar")),
    ("car_turbo_loop", ("car_turbo", "wrx", "subaru", "turbo_exhaust", "turbo_back")),
    ("car_sports_loop", ("car_sports", "sports_car", "race_car", "loop_4", "loop_5")),
    ("car_stock_loop", ("car_stock", "stock_car", "car_engine", "sedan", "loop_0", "loop_1", "loop_2")),
    ("turbo_spool_loop", ("turbo_spool", "spool", "whine", "supercharger", "boost_loop")),
    ("bike_scooter_loop", ("bike_scooter", "scooter", "moped", "2t", "two_stroke")),
    ("bike_cruiser_loop", ("bike_cruiser", "cruiser", "enfield", "harley", "twin")),
    ("bike_sport_loop", ("bike_sport", "sportbike", "ducati", "panigale", "motorcycle", "moto", "bike")),
    ("boat_diesel_loop", ("boat_diesel", "trawler", "marine_diesel")),
    ("boat_quiet_loop", ("boat_quiet", "rowboat", "paddle", "submarine")),
    ("boat_outboard_loop", ("boat_outboard", "outboard", "motorboat", "speedboat", "boat")),
    ("plane_hover_loop", ("plane_hover", "hover", "anti_grav", "antigrav")),
    ("plane_prop_loop", ("plane_prop", "propeller", "prop", "spitfire", "cessna")),
    ("plane_jet_loop", ("plane_jet", "jet", "turbine", "aircraft")),
    ("heli_rotor_loop", ("heli", "helicopter", "rotor", "chopper")),
]

ONESHOT_RULES: list[tuple[str, int, tuple[str, ...]]] = [
    ("turbo_bov", 2, ("bov", "blow_off", "blowoff", "blow off", "flutter", "stututu", "wastegate", "turbo")),
    ("exhaust_pop", 3, ("backfire", "afterfire", "crackle", "exhaust_pop", "pop", "antilag", "anti_lag")),
]

RECOMMENDED_CC0_SOURCES: list[tuple[str, str, str]] = [
    ("car_stock_loop", "OpenGameArt CC0 (domasx2) / Freesound CC0 (ReadeOnly)", "https://opengameart.org/content/racing-car-engine-sound-loops | https://freesound.org/people/ReadeOnly/sounds/186935/"),
    ("car_turbo_loop", "Freesound CC0 — 2003 Subaru WRX 3\" turbo-back (ulose2piranha)", "https://freesound.org/people/ulose2piranha/sounds/273334/"),
    ("turbo_spool_loop / turbo_bov", "Freesound CC0 — Turbo Spooling & Blow Off (EwanPenman11)", "https://freesound.org/s/659544/"),
    ("exhaust_pop", "Freesound CC0 — BACKFIRE.ogg (CeebFrack) or crackle-tune", "https://freesound.org/search/?q=backfire+exhaust&f=license:%22Creative+Commons+0%22"),
    ("bike_sport_loop", "Freesound CC0 — Motorcycle engine loop search", "https://freesound.org/search/?q=motorcycle+engine+loop&f=license:%22Creative+Commons+0%22"),
    ("boat_outboard_loop", "Freesound CC0 — Outboard / motorboat engine loop search", "https://freesound.org/search/?q=outboard+boat+engine&f=license:%22Creative+Commons+0%22"),
    ("plane_prop_loop", "Freesound CC0 — Double Prop plane (Mozfoo) / 75 Hz Plane Loop", "https://freesound.org/people/Mozfoo/sounds/440164/ | https://freesound.org/people/TheRandomSoundByte2637/sounds/607776/"),
    ("heli_rotor_loop", "Freesound CC0 / US Gov PD — Helicopter Rotor Loop (qubodup)", "https://freesound.org/people/qubodup/sounds/187681/"),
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
        kw_norm = kw.replace(" ", "_")
        if kw_norm in name:
            best = max(best, 10 + len(kw_norm))
    if best < 0:
        return -1
    if prefer_loop and "loop" in name:
        best += 20
    if not prefer_loop and "loop" in name:
        best -= 8
    if path.suffix.lower() == ".ogg":
        best += 2
    return best


def collect_candidates(inputs: list[Path], tmp_dir: Path) -> list[Path]:
    candidates: list[Path] = []
    for idx, inp in enumerate(inputs):
        if inp.is_file() and zipfile.is_zipfile(inp):
            pack_dir = tmp_dir / f"pack_{idx}"
            pack_dir.mkdir(parents=True, exist_ok=True)
            with zipfile.ZipFile(inp, "r") as zf:
                for info in zf.infolist():
                    if info.is_dir() or is_junk_member(info.filename):
                        continue
                    suffix = Path(info.filename).suffix.lower()
                    if suffix not in ALL_AUDIO_EXTS:
                        continue
                    dest = pack_dir / f"{idx}_{Path(info.filename).name}"
                    with zf.open(info, "r") as src, dest.open("wb") as dst:
                        shutil.copyfileobj(src, dst)
                    candidates.append(dest)
        elif inp.is_file() and inp.suffix.lower() in ALL_AUDIO_EXTS and not is_junk_member(inp.name):
            candidates.append(inp)
    return candidates


def install_slot(src: Path, dest_dir: Path, slot_stem: str) -> Path | None:
    for ext in NATIVE_EXTS:
        stale = dest_dir / f"{slot_stem}{ext}"
        if stale.exists():
            stale.unlink()
    suf = src.suffix.lower()
    if suf in NATIVE_EXTS:
        out = dest_dir / f"{slot_stem}{suf}"
        shutil.copy2(src, out)
        return out
    ffmpeg = shutil.which("ffmpeg")
    if ffmpeg is None:
        print(f"[WARN] Cannot convert {src.name} ({suf}) to .ogg without ffmpeg on PATH; skipping.")
        return None
    out = dest_dir / f"{slot_stem}.ogg"
    proc = subprocess.run(
        [ffmpeg, "-y", "-i", str(src), "-c:a", "libvorbis", "-q:a", "5", str(out)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    if proc.returncode != 0 or not out.is_file():
        print(f"[WARN] ffmpeg conversion failed for {src.name}")
        return None
    return out


def existing_slot_file(dest_dir: Path, slot_stem: str) -> Path | None:
    for ext in (".ogg", ".wav"):
        cand = dest_dir / f"{slot_stem}{ext}"
        if cand.is_file():
            return cand
    return None


def print_status(dest_dir: Path) -> None:
    print(f"Vehicle audio folder: {dest_dir}")
    print("-" * 64)
    installed = 0
    slots = all_slots()
    for slot in slots:
        found = existing_slot_file(dest_dir, slot)
        if found is not None:
            installed += 1
            print(f"  [LIVE]     {slot:<22} -> {found.name}")
        else:
            print(f"  [FALLBACK] {slot:<22} (procedural synth active)")
    print("-" * 64)
    print(f"Installed live recordings: {installed}/{len(slots)}")
    if installed < len(slots):
        print("\nVerified CC0 / Public Domain live recording sources:")
        for slot, label, url in RECOMMENDED_CC0_SOURCES:
            print(f"  - {slot}: {label}\n    {url}")


def main(argv: list[str]) -> int:
    repo_root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description="Install live CC0 vehicle audio into assets/audio/vehicles/.")
    parser.add_argument("inputs", nargs="*", help="Audio files or .zip packs (default: _audio_inbox/*)")
    parser.add_argument("--status", action="store_true", help="Show installed vs. fallback slots and CC0 links.")
    args = parser.parse_args(argv)

    dest_dir = repo_root / "assets" / "audio" / "vehicles"
    dest_dir.mkdir(parents=True, exist_ok=True)

    if args.status:
        print_status(dest_dir)
        return 0

    if args.inputs:
        input_paths = [Path(p).resolve() for p in args.inputs]
    else:
        inbox = repo_root / "_audio_inbox"
        if not inbox.is_dir():
            print(f"[INFO] No _audio_inbox folder found at {inbox}. Create it and drop CC0 .zip/.wav/.ogg/.flac files in.")
            print_status(dest_dir)
            return 0
        input_paths = sorted(p for p in inbox.iterdir() if p.is_file())

    with tempfile.TemporaryDirectory(prefix="nta_veh_audio_") as tmp:
        candidates = collect_candidates(input_paths, Path(tmp))
        if not candidates:
            print("[INFO] No audio candidates found.")
            print_status(dest_dir)
            return 0

        used: set[Path] = set()
        for slot, kws in LOOP_RULES:
            scored = [(score_match(c, kws, True), c) for c in candidates if c not in used]
            scored = [pair for pair in scored if pair[0] >= 0]
            if not scored:
                continue
            scored.sort(key=lambda x: x[0], reverse=True)
            best_path = scored[0][1]
            out = install_slot(best_path, dest_dir, slot)
            if out is not None:
                used.add(best_path)
                print(f"[OK] {slot} <- {best_path.name}")

        for prefix, count, kws in ONESHOT_RULES:
            scored = [(score_match(c, kws, False), c) for c in candidates if c not in used]
            scored = [pair for pair in scored if pair[0] >= 0]
            scored.sort(key=lambda x: x[0], reverse=True)
            for idx in range(min(count, len(scored))):
                best_path = scored[idx][1]
                slot = f"{prefix}_{idx + 1:02d}"
                out = install_slot(best_path, dest_dir, slot)
                if out is not None:
                    used.add(best_path)
                    print(f"[OK] {slot} <- {best_path.name}")

    print_status(dest_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
