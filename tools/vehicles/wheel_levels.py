"""Create alternative LOD chains for imported panels and rims with fragmented seams.

Run with Blender's Python (numpy) and an explicit path to its meshoptimizer
library. Input streams are produced by bake_budget.gd. Keep these intermediate
files outside the game and only install the verified packed scenes.
"""
import argparse
import ctypes as c
import hashlib
import struct
from pathlib import Path

import numpy as np


def process(source, simplify):
    raw = source.read_bytes()
    if source.stem.split('-')[-1] != hashlib.sha256(raw).hexdigest():
        raise ValueError(source.name)
    n, size = struct.unpack_from("<II", raw)
    if len(raw) != 8 + n * 24 + size * 4 or size % 3 or not n:
        raise ValueError(source.name)
    pos = np.frombuffer(raw, "<f4", n * 3, 8).reshape(n, 3)
    norms = np.frombuffer(raw, "<f4", n * 3, 8 + n * 12)
    idx = np.frombuffer(raw, "<u4", size, 8 + n * 24)
    if idx.max() >= n or not (np.isfinite(pos).all() and np.isfinite(norms).all()):
        raise ValueError(source.name)
    shell = source.name.startswith("body-")
    weights = np.full(3, 0.014 if shell else 0.003, np.float32)
    out = np.empty_like(idx)
    # Keep the best error at a series of densities. Vertices are never moved.
    # The Godot bake chooses a near level per part to fit the entire wheel.
    count = size + 1
    edge = -1.
    bundle = bytearray()
    for ratio in (1., .72, .51, .36, .25, .18, .125, .09, .06, .04, .025):
        target = max(36, int(ratio * size / 3) * 3)
        error = c.c_float()
        if ratio == 1.:
            out[:] = idx
            length = size
        else:
            # Absolute error units, permit compatible normal seams to collapse.
            length = simplify(out.ctypes.data, idx.ctypes.data, size,
                              pos.ctypes.data, n, 12, norms.ctypes.data, 12,
                              weights.ctypes.data, 3, None, target, .018 if shell else .032, 4 | 32,
                              c.byref(error))
        if length >= count or length < 24:
            continue
        if length % 3 or out[:length].max() >= n:
            raise ValueError(source.name)
        edge = max(error.value, edge + .00025)
        bundle += struct.pack("<fI", edge, length)
        bundle += out[:length].tobytes()
        count = length
    print(source.name[:6], size // 3, count // 3, round(edge, 5))
    source.with_suffix(".idx").write_bytes(bundle)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("folder", type=Path)
    parser.add_argument("library", type=Path)
    args = parser.parse_args()
    files = sorted(args.folder.glob("*.bin"))
    if not files:
        raise SystemExit("No wheel geometry files")
    lib = c.CDLL(str(args.library.resolve(strict=True)))
    p, s, f = c.c_void_p, c.c_size_t, c.c_float
    simplify = lib.meshopt_simplifyWithAttributes
    simplify.restype = s
    simplify.argtypes = [p, p, s, p, s, s, p, s, p, s, p, s, f, c.c_uint, p]
    for file in files:
        process(file, simplify)


if __name__ == "__main__":
    main()
