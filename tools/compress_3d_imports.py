"""Force VRAM Compression (S3TC/BPTC, compress/mode=2) + size limits on 3D texture .import files.

Usage:
  python tools/compress_3d_imports.py
Then re-import with:
  .godot/bin/Godot_v4.7.2-stable_win64_console.exe --headless --import --path .
"""

import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
ASSETS_DIR = REPO_ROOT / "assets"

EXCLUDE_SUBDIRS = {"ui", "icons", "fonts", "hud"}
SIZE_LIMIT_512_PREFIXES = (
    "vehicles/wheels/",
)
SIZE_LIMIT_1024_PREFIXES = (
    "vehicles/",
    "buildings/",
    "props_env/",
    "wildlife/",
    "weapons/",
    "characters/",
)


def desired_size_limit(rel_posix: str) -> int:
    for pfx in SIZE_LIMIT_512_PREFIXES:
        if rel_posix.startswith(pfx):
            return 512
    for pfx in SIZE_LIMIT_1024_PREFIXES:
        if rel_posix.startswith(pfx):
            return 1024
    return 0


def patch_import(p: Path) -> bool:
    rel_posix = p.relative_to(ASSETS_DIR).as_posix().lower()
    top = rel_posix.split("/", 1)[0]
    if top in EXCLUDE_SUBDIRS:
        return False
    text = p.read_text(encoding="utf-8", errors="ignore")
    if 'importer="texture"' not in text:
        return False
    orig = text

    def set_param(t: str, key: str, val: str) -> str:
        pat = re.compile(rf"^{re.escape(key)}=.*$", re.MULTILINE)
        if pat.search(t):
            return pat.sub(f"{key}={val}", t, count=1)
        return t

    text = set_param(text, "compress/mode", "2")
    text = set_param(text, "detect_3d/compress_to", "0")
    text = set_param(text, "mipmaps/generate", "true")

    limit = desired_size_limit(rel_posix)
    if limit > 0:
        m = re.search(r"^process/size_limit=(\d+)$", text, re.MULTILINE)
        cur = int(m.group(1)) if m else 0
        if cur == 0 or cur > limit:
            text = set_param(text, "process/size_limit", str(limit))

    if text != orig:
        p.write_text(text, encoding="utf-8")
        return True
    return False


def main() -> None:
    scanned = 0
    updated = 0
    for ext in ("*.png.import", "*.jpg.import", "*.jpeg.import"):
        for p in sorted(ASSETS_DIR.rglob(ext)):
            scanned += 1
            if patch_import(p):
                updated += 1
    print(f"compress_3d_imports: scanned={scanned} updated={updated}")


if __name__ == "__main__":
    main()
