#!/usr/bin/env python3
"""Generate the Neon Theft Auto world-audio pack procedurally (no downloads).

Writes 22.05 kHz mono 16-bit WAV files named so tools/install_world_audio.py
sorts them into assets/audio/world/, plus CREDITS.txt, and zips them.

Covers every one-shot slot (bird, owl, frog, seagull, siren, horn, splash) and
the loops that have no other source in the project (waterfall, cave interior,
wet tire, gravel tire, wind rush). The urban / beach / rural beds are left out
on purpose: AmbientZoneDirector already falls back to the AJ Labs ambience
pack for those.

Usage:
    python tools/gen_world_audio.py [out_dir]      # needs numpy
Then drop the zip into _audio_inbox/ and run tools/install_world_audio.py.
"""

from __future__ import annotations

import sys
import wave
import zipfile
from pathlib import Path

import numpy as np

SR = 22050
RNG = np.random.default_rng(41729)


# ---------------------------------------------------------------- helpers
def t_axis(dur: float) -> np.ndarray:
    return np.arange(int(dur * SR)) / SR


def band(x: np.ndarray, lo: float, hi: float) -> np.ndarray:
    """Brick-wall-ish band filter with soft edges via FFT."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    edge = np.clip((f - lo) / max(lo * 0.3, 1.0), 0, 1) * np.clip((hi - f) / max(hi * 0.3, 1.0), 0, 1)
    return np.fft.irfft(spec * edge, len(x))


def pink(n: int) -> np.ndarray:
    spec = np.fft.rfft(RNG.standard_normal(n))
    f = np.fft.rfftfreq(n, 1.0 / SR)
    f[0] = 1.0
    return np.fft.irfft(spec / np.sqrt(f), n)


def env(n: int, attack: float, release: float) -> np.ndarray:
    e = np.ones(n)
    a = max(1, int(attack * SR))
    r = max(1, int(release * SR))
    e[:a] = np.linspace(0, 1, a)
    e[-r:] *= np.linspace(1, 0, r)
    return e


def sweep(f0: float, f1: float, dur: float, shape: float = 1.0) -> np.ndarray:
    t = t_axis(dur)
    k = (t / dur) ** shape
    freq = f0 + (f1 - f0) * k
    return 2 * np.pi * np.cumsum(freq) / SR


def norm(x: np.ndarray, peak: float = 0.85) -> np.ndarray:
    m = np.max(np.abs(x)) or 1.0
    return x / m * peak


def place(dst: np.ndarray, src: np.ndarray, at: float) -> None:
    i = int(at * SR)
    j = min(len(dst), i + len(src))
    if i < len(dst):
        dst[i:j] += src[: j - i]


def make_loop(x: np.ndarray, fade: float = 0.6) -> np.ndarray:
    """Crossfade the tail into the head so the file loops without a click."""
    n = int(fade * SR)
    head, body, tail = x[:n], x[n:-n] if n else x, x[-n:]
    ramp = np.linspace(0, 1, n)
    return np.concatenate([tail * (1 - ramp) + head * ramp, body])


def echo(x: np.ndarray, delay: float, gain: float, taps: int = 4) -> np.ndarray:
    out = x.copy()
    d = int(delay * SR)
    for k in range(1, taps + 1):
        if d * k >= len(x):
            break
        out[d * k:] += x[: len(x) - d * k] * (gain ** k)
    return out


def write_wav(path: Path, x: np.ndarray) -> None:
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


# ---------------------------------------------------------------- one-shots
def bird(variant: int) -> np.ndarray:
    out = np.zeros(int(1.6 * SR))
    at = 0.05
    notes = [5, 7, 4, 9][variant]
    base = [3200, 4100, 2600, 3700][variant]
    for i in range(notes):
        d = RNG.uniform(0.05, 0.12)
        f0 = base * RNG.uniform(0.85, 1.2)
        f1 = f0 * RNG.uniform(0.6, 1.5)
        ph = sweep(f0, f1, d, RNG.uniform(0.5, 2.0))
        trill = 1 + 0.35 * np.sin(2 * np.pi * RNG.uniform(25, 60) * t_axis(d))
        s = (np.sin(ph) + 0.25 * np.sin(2 * ph)) * trill * env(len(ph), 0.008, d * 0.5)
        place(out, s * RNG.uniform(0.6, 1.0), at)
        at += d + RNG.uniform(0.02, 0.09)
    return norm(out, 0.7)


def owl(variant: int) -> np.ndarray:
    out = np.zeros(int(2.4 * SR))
    hoots = [(0.0, 0.42), (0.55, 0.22), (0.85, 0.7)] if variant == 0 else [(0.0, 0.6), (0.9, 0.6)]
    f = 390 if variant == 0 else 330
    for at, d in hoots:
        ph = sweep(f * 1.04, f * 0.93, d)
        s = (np.sin(ph) + 0.15 * np.sin(2 * ph)) * env(len(ph), d * 0.3, d * 0.5)
        breath = band(RNG.standard_normal(len(ph)), 300, 1200) * 0.06 * env(len(ph), 0.05, 0.1)
        place(out, s + breath, at + 0.1)
    return norm(echo(out, 0.21, 0.25), 0.65)


def frog(variant: int) -> np.ndarray:
    out = np.zeros(int(1.6 * SR))
    pulse_hz = 38 if variant == 0 else 55
    res = 620 if variant == 0 else 900
    for k in range(3 if variant == 0 else 4):
        d = 0.28 if variant == 0 else 0.16
        t = t_axis(d)
        train = (np.sin(2 * np.pi * pulse_hz * t) > 0.6).astype(float)
        s = band(train + 0.02 * RNG.standard_normal(len(t)), res * 0.6, res * 1.6)
        s += 0.4 * np.sin(2 * np.pi * res * 0.5 * t) * train
        place(out, s * env(len(t), 0.01, 0.06), 0.05 + k * (d + 0.12))
    return norm(out, 0.75)


def seagull(variant: int) -> np.ndarray:
    out = np.zeros(int(2.0 * SR))
    calls = [2, 3, 1][variant]
    at = 0.05
    for _ in range(calls):
        d = RNG.uniform(0.32, 0.5)
        f0 = RNG.uniform(1300, 1600)
        t = t_axis(d)
        # "kee-ow": quick rise then a longer fall, with vibrato
        contour = f0 * (1 + 0.4 * np.sin(np.pi * np.clip(t / (d * 0.35), 0, 1) * 0.5)) * \
            (1 - 0.45 * np.clip((t - d * 0.35) / (d * 0.65), 0, 1))
        contour *= 1 + 0.03 * np.sin(2 * np.pi * 28 * t)
        ph = 2 * np.pi * np.cumsum(contour) / SR
        s = sum(np.sin(h * ph) / h for h in range(1, 7))
        s = band(s, 700, 4500) * env(len(t), 0.02, d * 0.4)
        place(out, s, at)
        at += d + RNG.uniform(0.08, 0.2)
    return norm(echo(out, 0.12, 0.15, 2), 0.7)


def siren(variant: int) -> np.ndarray:
    dur = 4.0
    t = t_axis(dur)
    if variant == 0:  # wail
        contour = 700 + 650 * (0.5 - 0.5 * np.cos(2 * np.pi * t / 4.0))
    else:  # yelp
        contour = 800 + 550 * (0.5 - 0.5 * np.cos(2 * np.pi * t * 3.2))
    ph = 2 * np.pi * np.cumsum(contour) / SR
    s = np.sin(ph) + 0.45 * np.sin(2 * ph) + 0.2 * np.sin(3 * ph)
    s = band(s, 400, 5000) * env(len(t), 0.15, 0.6)
    return norm(echo(s, 0.18, 0.3), 0.7)


def horn(variant: int) -> np.ndarray:
    d = 0.65 if variant == 0 else 1.1
    t = t_axis(d)
    pair = (415, 494) if variant == 0 else (220, 277)
    s = np.zeros(len(t))
    for f in pair:
        ph = 2 * np.pi * f * t
        s += np.sign(np.sin(ph)) * 0.5 + np.sin(ph) * 0.5
    s = band(s, 150, 3500) * env(len(t), 0.02, 0.08)
    return norm(echo(s, 0.15, 0.2, 2), 0.7)


def splash(variant: int) -> np.ndarray:
    d = [0.9, 0.6, 1.2][variant]
    n = int(d * SR)
    x = band(RNG.standard_normal(n), 300, 6000) * np.exp(-t_axis(d) * [7, 10, 5][variant])
    for _ in range([6, 4, 9][variant]):
        dd = RNG.uniform(0.02, 0.05)
        f0 = RNG.uniform(900, 2200)
        ph = sweep(f0, f0 * 1.8, dd)
        place(x, np.sin(ph) * env(len(ph), 0.002, dd * 0.7) * 0.4, RNG.uniform(0.05, d * 0.7))
    return norm(x, 0.8)


# ---------------------------------------------------------------- loops
def waterfall_loop() -> np.ndarray:
    n = int(10.6 * SR)
    x = band(pink(n), 60, 7000) * 0.7 + band(RNG.standard_normal(n), 1500, 8000) * 0.25
    x *= 1 + 0.08 * np.sin(2 * np.pi * 0.37 * t_axis(10.6))
    return norm(make_loop(x), 0.6)


def cave_interior_loop() -> np.ndarray:
    dur = 12.6
    n = int(dur * SR)
    x = band(pink(n), 30, 260) * 0.5
    for _ in range(14):
        dd = 0.03
        f0 = RNG.uniform(900, 1800)
        ph = sweep(f0, f0 * 1.6, dd)
        place(x, np.sin(ph) * env(len(ph), 0.001, 0.02) * RNG.uniform(0.3, 0.7), RNG.uniform(0.7, dur - 1.5))
    x = echo(x, 0.31, 0.45, 6)
    return norm(make_loop(x), 0.55)


def wet_tire_loop() -> np.ndarray:
    dur = 6.6
    n = int(dur * SR)
    x = band(RNG.standard_normal(n), 1200, 9000)
    x *= 1 + 0.15 * np.sin(2 * np.pi * 1.3 * t_axis(dur)) + 0.1 * band(RNG.standard_normal(n), 2, 12) * 3
    return norm(make_loop(x), 0.6)


def gravel_tire_loop() -> np.ndarray:
    dur = 6.6
    n = int(dur * SR)
    clicks = np.zeros(n)
    idx = RNG.integers(0, n, size=int(dur * 900))
    clicks[idx] = RNG.uniform(-1, 1, size=len(idx))
    x = band(clicks, 400, 6000) + band(pink(n), 40, 300) * 0.6
    return norm(make_loop(x), 0.6)


def wind_rush_loop() -> np.ndarray:
    dur = 8.6
    n = int(dur * SR)
    t = t_axis(dur)
    x = band(pink(n), 80, 2500)
    x *= 0.7 + 0.3 * np.sin(2 * np.pi * 0.21 * t) + 0.15 * np.sin(2 * np.pi * 0.67 * t)
    return norm(make_loop(x), 0.6)


SOUNDS = {
    "bird_songbird_a": lambda: bird(0),
    "bird_songbird_b": lambda: bird(1),
    "bird_songbird_c": lambda: bird(2),
    "bird_songbird_d": lambda: bird(3),
    "owl_hoot_a": lambda: owl(0),
    "owl_hoot_b": lambda: owl(1),
    "frog_croak_a": lambda: frog(0),
    "frog_croak_b": lambda: frog(1),
    "seagull_call_a": lambda: seagull(0),
    "seagull_call_b": lambda: seagull(1),
    "seagull_call_c": lambda: seagull(2),
    "siren_wail": lambda: siren(0),
    "siren_yelp": lambda: siren(1),
    "horn_car": lambda: horn(0),
    "horn_truck": lambda: horn(1),
    "splash_medium": lambda: splash(0),
    "splash_small": lambda: splash(1),
    "splash_large": lambda: splash(2),
    "waterfall_loop": waterfall_loop,
    "cave_interior_loop": cave_interior_loop,
    "wet_tire_loop": wet_tire_loop,
    "gravel_tire_loop": gravel_tire_loop,
    "wind_rush_loop": wind_rush_loop,
}

CREDITS = """Neon Theft Auto world audio pack (procedural)

Every sound in this pack was synthesised from code by tools/gen_world_audio.py
(seed 41729). No recordings or third-party samples are used, so there is no
licence or attribution requirement. Regenerate any time with:
    python tools/gen_world_audio.py

Install: drop NTA_world_audio_pack.zip into _audio_inbox/ in the game folder,
run  python tools/install_world_audio.py , then open the Godot editor once so
it imports assets/audio/world/.
"""


def main(argv: list[str]) -> int:
    out = Path(argv[1]) if len(argv) > 1 else Path(__file__).resolve().parent.parent / "build" / "world_audio_pack"
    out.mkdir(parents=True, exist_ok=True)
    names = []
    for name, fn in SOUNDS.items():
        path = out / f"{name}.wav"
        write_wav(path, fn())
        names.append(path)
    (out / "CREDITS.txt").write_text(CREDITS, encoding="utf-8")
    zpath = out / "NTA_world_audio_pack.zip"
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED) as z:
        for p in names:
            z.write(p, p.name)
        z.write(out / "CREDITS.txt", "CREDITS.txt")
    print(f"Wrote {len(names)} sounds and {zpath}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
