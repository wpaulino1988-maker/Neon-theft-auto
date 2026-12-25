"""Extract the 6 unique textured person textures from character_lowpoly_people.glb into one shared atlas."""
from __future__ import annotations

import json
import struct
from io import BytesIO
from pathlib import Path

from PIL import Image

GLB = Path(r"C:\Dev\Neon-theft-auto\assets\wildlife\character_lowpoly_people.glb")
OUT = Path(r"C:\Dev\Neon-theft-auto\assets\textures\npc\distant_crowd_atlas.png")
MAT_NAMES = ["01_person", "02_person", "03_person", "04_person", "05_person", "06_person"]


def main() -> None:
    data = GLB.read_bytes()
    jlen = struct.unpack("<I", data[12:16])[0]
    g = json.loads(data[20:20 + jlen])
    bin_off = 28 + jlen
    bvs = g["bufferViews"]
    texs = g["textures"]
    imgs = g["images"]
    mats = g["materials"]

    tw, th = 512, 512
    atlas = Image.new("RGB", (tw * 3, th * 2), (128, 128, 128))
    for i, mn in enumerate(MAT_NAMES):
        m = next(x for x in mats if x.get("name") == mn)
        ti = m["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        ii = texs[ti]["source"]
        bv = bvs[imgs[ii]["bufferView"]]
        off = bin_off + bv.get("byteOffset", 0)
        im = Image.open(BytesIO(data[off:off + bv["byteLength"]])).convert("RGB").resize((tw, th), Image.Resampling.LANCZOS)
        atlas.paste(im, ((i % 3) * tw, (i // 3) * th))
        print(f"  tile {i}: {mn} (img {ii}) -> ({(i % 3) * tw}, {(i // 3) * th})")

    OUT.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT, "PNG", optimize=True)
    print(f"ATLAS: {OUT} ({atlas.size[0]}x{atlas.size[1]})")


if __name__ == "__main__":
    main()
