#!/usr/bin/env python3
"""Will's five moving signs (ChatGPT, GIFs of 12 pictures on flat green) on one sheet.

    python3 tools/signs/make_moving_signs.py <folder with the GIFs> <out folder>

Sheet: 8 x 8 cells of 256 x 384. Sign n has cells n * 12 to n * 12 + 11: 0 karaoke, 1 noodles,
2 tattoo, 3 the Napping Gator, 4 Sleepish Motel (lying on its side, because it is broad).
Writes moving_signs_4k.png (2048 x 3072, Medium and up) and moving_signs.png (half, Low), and prints each
sign's shape (wide / high) for CityBits.MOVING.
"""
import os
import sys

import numpy as np
from PIL import Image

sys.argv, args = [sys.argv[0], "", "", ""], sys.argv[1:]
NAMES = ["neon_karaoke", "neon_noodles", "neon_tattoo", "motel_gator", "motel_sleepish"]
CW, CH = 256, 384


def cut(im):
    from PIL import ImageFilter
    c = np.asarray(im.convert("RGB"), float) / 255
    green = np.clip((c[..., 1] - np.maximum(c[..., 0], c[..., 2]) - 0.12) * 2.6, 0, 1)
    seen = 1 - green
    c[..., 1] = np.where(green > 0.02, np.minimum(c[..., 1], (c[..., 0] + c[..., 2]) * 0.5), c[..., 1])
    k = Image.fromarray((np.dstack([c * seen[..., None], seen]) * 255).astype(np.uint8), "RGBA").filter(ImageFilter.GaussianBlur(9))
    k = np.asarray(k, float) / 255
    c = np.where((seen < 0.98)[..., None], k[..., :3] / np.maximum(k[..., 3:], 0.02), c)
    return np.dstack([np.clip(c, 0, 1), seen])


sheet = Image.new("RGBA", (CW * 8, CH * 8), (40, 36, 34, 10))
for n, name in enumerate(NAMES):
    gif = Image.open(os.path.join(args[0], name + ".gif"))
    frames = []
    for i in range(12):
        gif.seek(i)
        frames.append(cut(gif))
    ys, xs = np.nonzero(np.max([f[..., 3] for f in frames], 0) > 0.5)
    box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
    print("%s: %.3f" % (name, (box[2] - box[0]) / (box[3] - box[1])))
    for i, f in enumerate(frames):
        f[..., 3] = np.clip(f[..., 3], 0.04, 1)
        im = Image.fromarray((f * 255 + 0.5).astype(np.uint8), "RGBA").crop(box)
        if box[2] - box[0] > box[3] - box[1]:
            im = im.transpose(Image.ROTATE_90)
        c = n * 12 + i
        sheet.paste(im.resize((CW, CH), Image.LANCZOS), (c % 8 * CW, c // 8 * CH))
sheet.save(os.path.join(args[1], "moving_signs_4k.png"))
sheet.resize((CW * 4, CH * 4), Image.LANCZOS).save(os.path.join(args[1], "moving_signs.png"))
