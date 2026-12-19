#!/usr/bin/env python3
"""Report game assets that the code or scenes reference but that are missing.

Scans .gd, .tscn, .tres, .cfg and asset catalog .json/.tsv files for literal
res://assets/... paths and checks each one in two ways:

  MISSING ON DISK  the file itself is not in this folder (binary assets are
                   kept out of Git, so this is what to restore on a PC)
  NOT RECORDED     no Godot .import record is tracked for it either, so the
                   asset was probably never added to the project at all

Usage (from the game folder):
    python tools/check_assets.py            # summary + lists
    python tools/check_assets.py --all      # also list every OK path
Exit code 1 when anything is missing on disk.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCAN_EXT = {".gd", ".tscn", ".tres", ".cfg", ".json", ".tsv", ".godot"}
SKIP_DIRS = {".git", ".godot", "build", "addons", "_audio_inbox", "__pycache__"}
PATH_RE = re.compile(r"res://assets/[^\s\"'\]\)<>,;]+")
ASSET_EXT = {
    ".glb", ".gltf", ".bin", ".png", ".jpg", ".jpeg", ".webp", ".exr", ".hdr",
    ".wav", ".ogg", ".mp3", ".fbx", ".obj", ".ttf", ".otf", ".tscn", ".tres",
}


def scan() -> dict[str, set[str]]:
    refs: dict[str, set[str]] = {}
    for p in ROOT.rglob("*"):
        if not p.is_file() or p.suffix.lower() not in SCAN_EXT:
            continue
        if any(part in SKIP_DIRS for part in p.relative_to(ROOT).parts):
            continue
        try:
            text = p.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        for m in PATH_RE.findall(text):
            if "%" in m or "{" in m or m.endswith("/"):
                continue  # built at runtime from a pattern
            if Path(m).suffix.lower() not in ASSET_EXT:
                continue
            refs.setdefault(m, set()).add(str(p.relative_to(ROOT)))
    return refs


def main(argv: list[str]) -> int:
    show_all = "--all" in argv
    refs = scan()
    missing, unrecorded, ok = [], [], []
    for res in sorted(refs):
        local = ROOT / res.replace("res://", "", 1)
        recorded = local.with_name(local.name + ".import").exists() or local.suffix in (".tscn", ".tres")
        if not local.exists():
            missing.append(res)
            if not recorded:
                unrecorded.append(res)
        else:
            ok.append(res)
    print(f"Referenced assets: {len(refs)}  OK: {len(ok)}  missing on disk: {len(missing)}  never recorded: {len(unrecorded)}\n")
    if missing:
        print("MISSING ON DISK (restore these):")
        for r in missing:
            tag = "  [NOT RECORDED]" if r in unrecorded else ""
            print(f"  {r}{tag}  <- {sorted(refs[r])[0]}")
    if show_all:
        print("\nOK:")
        for r in ok:
            print(f"  {r}")
    return 1 if missing else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
