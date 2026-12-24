"""Records Neon Theft Auto spoken lines by cloning each voice from its picked test take.

Uses Qwen/Qwen3-TTS-12Hz-1.7B-Base via qwen_tts on CPU (float32, 6 threads), local cache only.
Never downloads, never sends telemetry, and never deletes anything outside OUT_FOLDER.

Usage:
    python record_lines.py picks.json OUT_FOLDER [--takes 1] [--only voice,voice] [--limit-min 12] [--dry-run]
"""

from __future__ import annotations

import argparse
import json
import math
import os
import pathlib
import re
import sys
import time
import zipfile
from typing import Any, Callable

# Block all Hugging Face network calls and telemetry before any library is imported.
os.environ.setdefault("HF_HUB_OFFLINE", "1")
os.environ.setdefault("TRANSFORMERS_OFFLINE", "1")
os.environ.setdefault("HF_HUB_DISABLE_TELEMETRY", "1")
os.environ.setdefault("DISABLE_TELEMETRY", "1")
os.environ.setdefault("HF_HUB_DISABLE_PROGRESS_BARS", "1")

import numpy as np
import soundfile as sf

MODEL_ID = "Qwen/Qwen3-TTS-12Hz-1.7B-Base"
MODEL_SIZE_HINT = "about 4.5 GB"
MODEL_DIR_NAME = "models--Qwen--Qwen3-TTS-12Hz-1.7B-Base"
TARGET_LUFS = -16.0
PEAK_LIMIT_DB = -1.5
PEAK_LIMIT = 10.0 ** (PEAK_LIMIT_DB / 20.0)
LEAD_SILENCE_S = 0.05
TRAIL_SILENCE_S = 0.15
FADE_S = 0.01
MAX_RETRIES = 2  # at most 2 retries => up to 3 total tries per line

SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent
DEFAULT_SPOKEN_LINES = REPO_ROOT / "data" / "voice" / "spoken_lines.json"
REPORT_HEADER = "voice\tline_id\ttake\tspeech_s\tmake_s\ttries\tlufs\tproblems"


_BASSLINE_RE = re.compile(r"\bbassline\b", re.IGNORECASE)
_BASS_MUSIC_RE = re.compile(r"\bbass\b(?!\s+Pro\b)", re.IGNORECASE)


def _tts_text(text: str) -> str:
    """Adjusts homographs for TTS pronunciation without altering game subtitles."""
    out = _BASSLINE_RE.sub("base-line", text)
    return _BASS_MUSIC_RE.sub("base", out)


def _voice_group(voice: str) -> int:
    if voice.startswith("street_cop_") or voice.startswith("dispatcher_"):
        return 0
    if (
        voice.startswith("shop_")
        or voice.startswith("speed_shop_")
        or voice.startswith("stop_")
        or voice == "boat_shop"
    ):
        return 1
    if voice in ("job_contact", "job_contact_man", "desk_sergeant"):
        return 2
    if voice.startswith("host_"):
        return 3
    return 4


def _load_cast_lines(voice_lab_dir: pathlib.Path | None = None) -> dict[str, str]:
    base = voice_lab_dir if voice_lab_dir is not None else SCRIPT_DIR
    lines: dict[str, str] = {}
    for name in ("cast.json", "cast_2.json", "cast_3.json"):
        p = base / name
        if not p.is_file():
            continue
        data = json.loads(p.read_text(encoding="utf-8"))
        for entry in data:
            vid = entry.get("id")
            line = entry.get("line")
            if vid and line and vid not in lines:
                lines[vid] = line
    return lines


def load_picks(
    picks_path: pathlib.Path,
    cast_lines: dict[str, str] | None = None,
) -> dict[str, dict[str, Any]]:
    picks_path = pathlib.Path(picks_path)
    raw = json.loads(picks_path.read_text(encoding="utf-8"))
    fallback = cast_lines if cast_lines is not None else _load_cast_lines()
    resolved: dict[str, dict[str, Any]] = {}
    base_dir = picks_path.resolve().parent
    for voice, info in raw.items():
        wav_rel = info["wav"]
        wav_path = pathlib.Path(wav_rel)
        if not wav_path.is_absolute():
            wav_path = base_dir / wav_path
        text = info.get("text")
        if text is None or not str(text).strip():
            text = fallback.get(voice, "")
        resolved[voice] = {"wav": wav_path, "text": str(text)}
    return resolved


def load_spoken_lines(path: pathlib.Path | None = None) -> list[dict[str, Any]]:
    target = path if path is not None else DEFAULT_SPOKEN_LINES
    return json.loads(pathlib.Path(target).read_text(encoding="utf-8"))


def find_local_model_dir(hf_home: str | os.PathLike[str] | None = None) -> pathlib.Path | None:
    """Checks local Hugging Face cache for Qwen/Qwen3-TTS-12Hz-1.7B-Base without any network access."""
    candidates: list[pathlib.Path] = []
    if hf_home is not None:
        base = pathlib.Path(hf_home)
        candidates.extend([base / "hub" / MODEL_DIR_NAME, base / MODEL_DIR_NAME])
    else:
        env_hub = os.environ.get("HF_HUB_CACHE") or os.environ.get("HUGGINGFACE_HUB_CACHE")
        if env_hub:
            candidates.append(pathlib.Path(env_hub) / MODEL_DIR_NAME)
        env_home = os.environ.get("HF_HOME")
        if env_home:
            eh = pathlib.Path(env_home)
            candidates.extend([eh / "hub" / MODEL_DIR_NAME, eh / MODEL_DIR_NAME])
        xdg = os.environ.get("XDG_CACHE_HOME")
        if xdg:
            candidates.append(pathlib.Path(xdg) / "huggingface" / "hub" / MODEL_DIR_NAME)
        candidates.append(pathlib.Path.home() / ".cache" / "huggingface" / "hub" / MODEL_DIR_NAME)

    for repo_dir in candidates:
        snaps = repo_dir / "snapshots"
        if not snaps.is_dir():
            continue
        for snap in sorted(snaps.iterdir()):
            if not snap.is_dir():
                continue
            if (snap / "config.json").is_file():
                # Ensure weights exist in snapshot too (either safetensors or bin).
                has_weights = any(snap.glob("*.safetensors")) or any(snap.glob("*.bin"))
                if has_weights:
                    return snap
    return None


def missing_model_message() -> str:
    return (
        f"Missing local voice model {MODEL_ID} ({MODEL_SIZE_HINT}); "
        "download it into HF_HOME first because this program never downloads."
    )


def load_real_model(hf_home: str | os.PathLike[str] | None = None) -> Any:
    """Loads Qwen3-TTS Base model from local cache only (CPU, float32, 6 threads)."""
    model_dir = find_local_model_dir(hf_home)
    if model_dir is None:
        raise FileNotFoundError(missing_model_message())
    os.environ["HF_HUB_OFFLINE"] = "1"
    os.environ["TRANSFORMERS_OFFLINE"] = "1"
    os.environ["HF_HUB_DISABLE_TELEMETRY"] = "1"
    import torch
    from qwen_tts import Qwen3TTSModel

    torch.set_num_threads(6)
    return Qwen3TTSModel.from_pretrained(
        str(model_dir),
        device_map="cpu",
        dtype=torch.float32,
        local_files_only=True,
    )


def _to_mono_float32(samples: np.ndarray) -> np.ndarray:
    arr = np.asarray(samples, dtype=np.float32)
    if arr.ndim == 2:
        arr = arr.mean(axis=1, dtype=np.float32)
    elif arr.ndim > 2:
        arr = arr.reshape(-1).astype(np.float32, copy=False)
    return np.ascontiguousarray(arr, dtype=np.float32)


def _biquad_process(
    x: np.ndarray,
    b0: float,
    b1: float,
    b2: float,
    a1: float,
    a2: float,
) -> np.ndarray:
    """Direct Form II transposed biquad filter in pure Python (no scipy needed)."""
    y = [0.0] * len(x)
    z1 = 0.0
    z2 = 0.0
    for i, xi in enumerate(x.tolist()):
        yi = b0 * xi + z1
        z1 = b1 * xi - a1 * yi + z2
        z2 = b2 * xi - a2 * yi
        y[i] = yi
    return np.asarray(y, dtype=np.float64)


def _k_weight(samples: np.ndarray, sr: int) -> np.ndarray:
    """Applies ITU-R BS.1770-4 K-weighting (high-shelf + RLB high-pass) at any sample rate."""
    x = np.asarray(samples, dtype=np.float64)
    if x.size == 0:
        return x

    # Stage 1: pre-filter high shelf (ITU-R BS.1770-4 / De Man 2018 coefficients)
    f0 = 1681.974450955533
    gain_db = 3.999843853973347
    q = 0.7071752369554196
    k = math.tan(math.pi * f0 / float(sr))
    vh = 10.0 ** (gain_db / 20.0)
    vb = vh ** 0.4996667741545416
    a0 = 1.0 + k / q + k * k
    b0 = (vh + vb * k / q + k * k) / a0
    b1 = 2.0 * (k * k - vh) / a0
    b2 = (vh - vb * k / q + k * k) / a0
    a1 = 2.0 * (k * k - 1.0) / a0
    a2 = (1.0 - k / q + k * k) / a0
    y = _biquad_process(x, b0, b1, b2, a1, a2)

    # Stage 2: revised low-frequency B-weighting (RLB) high-pass
    f0_hp = 38.13547087602444
    q_hp = 0.5003270373238773
    k_hp = math.tan(math.pi * f0_hp / float(sr))
    a0_hp = 1.0 + k_hp / q_hp + k_hp * k_hp
    b0_hp = 1.0
    b1_hp = -2.0
    b2_hp = 1.0
    a1_hp = 2.0 * (k_hp * k_hp - 1.0) / a0_hp
    a2_hp = (1.0 - k_hp / q_hp + k_hp * k_hp) / a0_hp
    return _biquad_process(y, b0_hp, b1_hp, b2_hp, a1_hp, a2_hp)


def measure_lufs(samples: np.ndarray, sr: int) -> float:
    """Computes ITU-R BS.1770-4 integrated loudness (mono) with absolute and relative gating."""
    mono = _to_mono_float32(samples)
    if mono.size == 0:
        return float("-inf")
    y = _k_weight(mono, sr)
    block_len = max(1, int(round(0.400 * sr)))
    step_len = max(1, int(round(0.100 * sr)))

    if y.size < block_len:
        z = float(np.mean(y * y))
        if z <= 1e-12:
            return float("-inf")
        return -0.691 + 10.0 * math.log10(z)

    energies: list[float] = []
    for start in range(0, y.size - block_len + 1, step_len):
        blk = y[start : start + block_len]
        energies.append(float(np.mean(blk * blk)))
    if not energies:
        return float("-inf")

    z_arr = np.asarray(energies, dtype=np.float64)
    # Absolute gate at -70 LUFS
    l_arr = np.where(z_arr > 1e-12, -0.691 + 10.0 * np.log10(np.maximum(z_arr, 1e-12)), -999.0)
    abs_mask = l_arr > -70.0
    if not np.any(abs_mask):
        return float("-inf")

    mean_abs = float(np.mean(z_arr[abs_mask]))
    gamma_r = -0.691 + 10.0 * math.log10(mean_abs) - 10.0

    # Relative gate
    rel_mask = abs_mask & (l_arr > gamma_r)
    if not np.any(rel_mask):
        return -0.691 + 10.0 * math.log10(mean_abs)

    mean_rel = float(np.mean(z_arr[rel_mask]))
    return -0.691 + 10.0 * math.log10(mean_rel)


def _trim_and_fade(samples: np.ndarray, sr: int) -> np.ndarray:
    if samples.size == 0:
        return samples
    win = max(1, int(round(0.010 * sr)))
    peak = float(np.max(np.abs(samples)))
    if peak < 1e-5:
        return samples

    # Threshold: -45 dB relative to peak, floored so near-digital silence is trimmed
    thresh = max(peak * (10.0 ** (-45.0 / 20.0)), 1e-4)
    active = np.where(np.abs(samples) >= thresh)[0]
    if active.size == 0:
        return samples

    lead_pad = int(round(LEAD_SILENCE_S * sr))
    trail_pad = int(round(TRAIL_SILENCE_S * sr))
    start = max(0, int(active[0]) - lead_pad)
    end = min(samples.size, int(active[-1]) + 1 + trail_pad)
    trimmed = samples[start:end].copy()

    # If the clip started/ended flush with active audio, pad silence so spacing is consistent.
    need_lead = max(0, lead_pad - int(active[0]))
    need_trail = max(0, trail_pad - (samples.size - 1 - int(active[-1])))
    if need_lead > 0 or need_trail > 0:
        trimmed = np.concatenate(
            [
                np.zeros(need_lead, dtype=np.float32),
                trimmed,
                np.zeros(need_trail, dtype=np.float32),
            ]
        )

    fade_n = min(int(round(FADE_S * sr)), trimmed.size // 2)
    if fade_n > 1:
        ramp = np.linspace(0.0, 1.0, fade_n, dtype=np.float32)
        trimmed[:fade_n] *= ramp
        trimmed[-fade_n:] *= ramp[::-1]
    return np.ascontiguousarray(trimmed, dtype=np.float32)


def _soft_limit(x: np.ndarray, limit: float) -> np.ndarray:
    """Smoothly compresses peaks above 85% of limit so peaks never exceed limit."""
    knee = 0.85 * limit
    headroom = limit - knee
    ax = np.abs(x)
    over = ax > knee
    if not np.any(over):
        return x
    out = x.copy()
    excess = (ax[over] - knee) / headroom
    compressed = knee + headroom * np.tanh(excess)
    out[over] = np.sign(x[over]) * np.minimum(compressed, limit)
    return out


def _normalize_loudness(samples: np.ndarray, sr: int) -> tuple[np.ndarray, float]:
    lufs = measure_lufs(samples, sr)
    if not math.isfinite(lufs):
        return np.ascontiguousarray(samples, dtype=np.float32), lufs

    cur = samples.astype(np.float32, copy=True)
    for _ in range(4):
        cur_lufs = measure_lufs(cur, sr)
        if not math.isfinite(cur_lufs):
            break
        diff = TARGET_LUFS - cur_lufs
        if abs(diff) <= 0.15 and float(np.max(np.abs(cur))) <= PEAK_LIMIT:
            break
        gain = 10.0 ** (diff / 20.0)
        cur = cur * np.float32(gain)
        if float(np.max(np.abs(cur))) > PEAK_LIMIT:
            cur = _soft_limit(cur, PEAK_LIMIT)

    # Guarantee hard ceiling never exceeded by float rounding
    peak = float(np.max(np.abs(cur))) if cur.size else 0.0
    if peak > PEAK_LIMIT:
        cur = np.clip(cur, -PEAK_LIMIT, PEAK_LIMIT).astype(np.float32, copy=False)
    final_lufs = measure_lufs(cur, sr)
    return np.ascontiguousarray(cur, dtype=np.float32), final_lufs


def check_raw_and_processed(
    raw: np.ndarray,
    processed: np.ndarray,
    sr: int,
    text: str,
) -> list[str]:
    problems: list[str] = []
    if raw.size == 0 or processed.size == 0:
        return ["silent"]

    raw_peak = float(np.max(np.abs(raw)))
    raw_rms = float(np.sqrt(np.mean(raw.astype(np.float64) ** 2)))
    if raw_peak < 1e-3 or raw_rms < 1e-4:
        problems.append("silent")
    else:
        # Clipped: >= 3 samples hitting >= 0.999
        clipped_count = int(np.sum(np.abs(raw) >= 0.999))
        if clipped_count >= 3 or clipped_count > max(2, int(0.001 * raw.size)):
            problems.append("clipped")

        # Cut off: still loud at the very end of the raw audio
        tail_n = max(1, int(round(0.020 * sr)))
        tail = raw[-tail_n:]
        tail_rms = float(np.sqrt(np.mean(tail.astype(np.float64) ** 2)))
        # Compute active RMS over non-silent windows
        frame_n = max(1, int(round(0.020 * sr)))
        active_thresh = max(raw_peak * 0.05, 1e-3)
        active_samples = raw[np.abs(raw) >= active_thresh]
        active_rms = (
            float(np.sqrt(np.mean(active_samples.astype(np.float64) ** 2)))
            if active_samples.size >= frame_n
            else raw_rms
        )
        if tail_rms > 0.25 * max(active_rms, 1e-6) and tail_rms > 0.02:
            problems.append("cut_off")

    # Duration vs text length
    dur = processed.size / float(sr)
    letters = sum(1 for ch in text if ch.isalpha())
    if letters < 12:
        if dur < 0.3 or dur > 4.0:
            problems.append("bad_length")
    else:
        rate = letters / max(dur, 1e-6)
        if rate < 6.0 or rate > 25.0:
            problems.append("bad_length")

    return problems


def _process_take(
    raw_audio: np.ndarray,
    sr: int,
    text: str,
) -> tuple[np.ndarray, float, float, list[str]]:
    raw = _to_mono_float32(raw_audio)
    trimmed = _trim_and_fade(raw, sr)
    processed, lufs = _normalize_loudness(trimmed, sr)
    dur = processed.size / float(sr)
    problems = check_raw_and_processed(raw, processed, sr, text)
    if math.isfinite(lufs) and "silent" not in problems and abs(lufs - TARGET_LUFS) > 1.0:
        problems.append("loudness")
    return processed, dur, lufs, problems


def _score_candidate(problems: list[str], lufs: float) -> tuple[int, int, float]:
    # Prefer zero problems; treat silent/clipped as worst.
    severe = sum(1 for p in problems if p in ("silent", "clipped", "cut_off"))
    lufs_err = abs(lufs - TARGET_LUFS) if math.isfinite(lufs) else 999.0
    return (len(problems), severe, lufs_err)


def _output_rel_path(row: dict[str, Any], take: int) -> pathlib.Path:
    voice = row["voice"]
    line_id = row["line_id"]
    if take == 1 and "file" in row:
        rel_file = str(row["file"])
        prefix = "res://assets/audio/"
        if rel_file.startswith(prefix):
            return pathlib.Path(rel_file[len(prefix) :])
    return pathlib.Path("voices") / voice / f"{line_id}_{take:02d}.ogg"


def _write_ogg_atomic(path: pathlib.Path, audio: np.ndarray, sr: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.with_name(f".{path.name}.tmp")
    with open(tmp_path, "wb") as f:
        sf.write(f, audio, sr, format="OGG", subtype="VORBIS")
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp_path, path)


def _load_existing_report(report_path: pathlib.Path) -> dict[tuple[str, str, int], str]:
    rows: dict[tuple[str, str, int], str] = {}
    if not report_path.is_file():
        return rows
    for line in report_path.read_text(encoding="utf-8").splitlines():
        if not line or line.startswith("voice\t"):
            continue
        parts = line.split("\t")
        if len(parts) >= 3:
            try:
                key = (parts[0], parts[1], int(parts[2]))
                rows[key] = line
            except ValueError:
                continue
    return rows


def _write_report(report_path: pathlib.Path, rows: dict[tuple[str, str, int], str]) -> None:
    report_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = report_path.with_name(f".{report_path.name}.tmp")
    lines = [REPORT_HEADER] + [rows[k] for k in sorted(rows.keys())]
    tmp_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    os.replace(tmp_path, report_path)


def _write_zip(out_dir: pathlib.Path) -> pathlib.Path:
    zip_path = out_dir / "voices.zip"
    tmp_zip = out_dir / ".voices.zip.tmp"
    voices_dir = out_dir / "voices"
    with zipfile.ZipFile(tmp_zip, "w", zipfile.ZIP_STORED) as zf:
        if voices_dir.is_dir():
            for ogg in sorted(voices_dir.rglob("*.ogg")):
                zf.write(ogg, ogg.relative_to(out_dir).as_posix())
        report_path = out_dir / "report.tsv"
        if report_path.is_file():
            zf.write(report_path, "report.tsv")
    os.replace(tmp_zip, zip_path)
    return zip_path


def build_jobs(
    spoken_lines: list[dict[str, Any]],
    picks: dict[str, dict[str, Any]],
    takes: int,
    only: set[str] | None = None,
) -> tuple[list[tuple[int, dict[str, Any]]], list[str]]:
    all_voices = sorted({str(r["voice"]) for r in spoken_lines})
    skipped = [v for v in all_voices if v not in picks]
    selected = [
        r
        for r in spoken_lines
        if r["voice"] in picks and (only is None or r["voice"] in only)
    ]
    selected.sort(key=lambda r: (_voice_group(str(r["voice"])), str(r["voice"]), str(r["line_id"])))
    jobs: list[tuple[int, dict[str, Any]]] = []
    for take in range(1, takes + 1):  # all first takes before any second take
        for row in selected:
            jobs.append((take, row))
    return jobs, skipped


def _prepare_prompt(model: Any, wav_path: pathlib.Path, ref_text: str) -> Any:
    if not wav_path.is_file():
        raise FileNotFoundError(f"Missing reference take: {wav_path}")
    ref_audio, ref_sr = sf.read(str(wav_path), dtype="float32")
    ref_mono = _to_mono_float32(ref_audio)
    return model.create_voice_clone_prompt(
        ref_audio=(ref_mono, int(ref_sr)),
        ref_text=ref_text,
        x_vector_only_mode=False,
    )


def record_lines(
    picks_path: pathlib.Path,
    out_dir: pathlib.Path,
    takes: int = 1,
    only: set[str] | None = None,
    limit_min: float = 12.0,
    dry_run: bool = False,
    spoken_lines_path: pathlib.Path | None = None,
    model_loader: Callable[[], Any] | None = None,
    cast_lines: dict[str, str] | None = None,
    hf_home: str | os.PathLike[str] | None = None,
) -> dict[str, Any]:
    picks = load_picks(picks_path, cast_lines=cast_lines)
    spoken = load_spoken_lines(spoken_lines_path)
    jobs, skipped = build_jobs(spoken, picks, takes=takes, only=only)

    per_voice: dict[str, int] = {}
    for take, row in jobs:
        if take == 1:
            v = str(row["voice"])
            per_voice[v] = per_voice.get(v, 0) + 1

    print(
        f"Plan: {len(jobs)} recordings ({len(per_voice)} voices, takes={takes}); "
        f"skipped {len(skipped)} voices without a pick.",
        flush=True,
    )
    if skipped:
        print(f"Skipped voices: {', '.join(skipped)}", flush=True)

    if dry_run:
        for v in sorted(per_voice):
            print(f"  {v}: {per_voice[v]} lines", flush=True)
        return {
            "dry_run": True,
            "total": len(jobs),
            "voices": len(per_voice),
            "per_voice": per_voice,
            "skipped": skipped,
        }

    out_dir = pathlib.Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    report_path = out_dir / "report.tsv"
    report_rows = _load_existing_report(report_path)

    # Check local model BEFORE importing/loading anything when using the real model.
    if model_loader is None and find_local_model_dir(hf_home) is None:
        print(missing_model_message(), flush=True)
        raise FileNotFoundError(missing_model_message())

    prompts: dict[str, Any] = {}
    model: Any = None
    made = 0
    done = 0
    elapsed_synth = 0.0
    failed_lines: list[str] = []
    stopped_limit = False

    total = len(jobs)
    for take, row in jobs:
        voice = str(row["voice"])
        line_id = str(row["line_id"])
        text = str(row["text"])
        rel_out = _output_rel_path(row, take)
        out_path = out_dir / rel_out
        if out_path.is_file() and out_path.stat().st_size > 0:
            done += 1
            continue

        if model is None:
            model = model_loader() if model_loader is not None else load_real_model(hf_home)

        if voice not in prompts:
            pick = picks[voice]
            prompts[voice] = _prepare_prompt(model, pick["wav"], pick["text"])

        best: tuple[np.ndarray, int, float, float, list[str]] | None = None
        best_score: tuple[int, int, float] | None = None
        line_t0 = time.monotonic()
        tries = 0
        for _ in range(MAX_RETRIES + 1):
            tries += 1
            wavs, sr = model.generate_voice_clone(
                text=_tts_text(text),
                language="English",
                voice_clone_prompt=prompts[voice],
            )
            processed, dur, lufs, problems = _process_take(wavs[0], int(sr), text)
            score = _score_candidate(problems, lufs)
            if best_score is None or score < best_score:
                best = (processed, int(sr), dur, lufs, problems)
                best_score = score
            if not problems:
                break

        line_took = time.monotonic() - line_t0
        assert best is not None
        best_audio, best_sr, best_dur, best_lufs, best_problems = best
        _write_ogg_atomic(out_path, best_audio, best_sr)

        prob_str = ",".join(best_problems) if best_problems else ""
        lufs_str = f"{best_lufs:.1f}" if math.isfinite(best_lufs) else "-inf"
        report_rows[(voice, line_id, take)] = (
            f"{voice}\t{line_id}\t{take}\t{best_dur:.2f}\t{line_took:.1f}\t{tries}\t{lufs_str}\t{prob_str}"
        )
        _write_report(report_path, report_rows)
        if best_problems:
            failed_lines.append(f"{voice}/{line_id}_{take:02d}.ogg ({prob_str})")

        made += 1
        done += 1
        elapsed_synth += line_took
        eta_s = (elapsed_synth / made) * (total - done)
        eta_min = eta_s / 60.0
        print(
            f"[{done}/{total}] {rel_out.as_posix()}  "
            f"{best_dur:.2f}s speech  {line_took:.1f}s make  tries={tries}  "
            f"lufs={lufs_str}  {prob_str or 'ok'}  ETA {eta_min:.1f}m",
            flush=True,
        )

        if made == 1 and line_took > limit_min * 60.0:
            print(
                f"STOP: first line took {line_took / 60.0:.1f} min, over --limit-min {limit_min}.",
                flush=True,
            )
            stopped_limit = True
            break

    _write_report(report_path, report_rows)
    zip_path = _write_zip(out_dir)

    if failed_lines:
        print(f"Lines with remaining problems ({len(failed_lines)}):", flush=True)
        for item in failed_lines:
            print(f"  {item}", flush=True)

    return {
        "dry_run": False,
        "total": total,
        "done": done,
        "made": made,
        "voices": len(per_voice),
        "per_voice": per_voice,
        "skipped": skipped,
        "failed": failed_lines,
        "stopped_limit": stopped_limit,
        "report": str(report_path),
        "zip": str(zip_path),
    }


def _parse_only(values: list[str] | None) -> set[str] | None:
    if not values:
        return None
    out: set[str] = set()
    for val in values:
        for part in val.split(","):
            s = part.strip()
            if s:
                out.add(s)
    return out if out else None


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Record Neon Theft Auto lines by cloning each voice from its picked WAV take."
    )
    parser.add_argument("picks", help="Path to picks.json")
    parser.add_argument("out", help="Output folder (creates voices/, report.tsv, voices.zip)")
    parser.add_argument("--takes", type=int, default=1, help="Number of takes per line (default: 1)")
    parser.add_argument("--only", action="append", help="Comma-separated voice ids to record")
    parser.add_argument(
        "--limit-min",
        type=float,
        default=12.0,
        help="Stop if the first line takes longer than this many minutes (default: 12)",
    )
    parser.add_argument("--dry-run", action="store_true", help="Print plan without recording")
    args = parser.parse_args(argv)

    if args.takes < 1:
        print("ERROR: --takes must be >= 1", flush=True)
        return 2

    try:
        record_lines(
            picks_path=pathlib.Path(args.picks),
            out_dir=pathlib.Path(args.out),
            takes=args.takes,
            only=_parse_only(args.only),
            limit_min=args.limit_min,
            dry_run=args.dry_run,
        )
    except FileNotFoundError:
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
