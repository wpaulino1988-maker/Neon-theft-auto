#!/usr/bin/env python3
"""Auto-slicer and Moonshine transcriber for METRO TALK 92.3 podcast clips.

Drop any funny podcast .mp3, .ogg, or .wav files into a folder (default:
%APPDATA%/Godot/app_userdata/FreeRoam Base World/radio/metro_talk or a custom path),
then run this script once:
  python prep_podcasts.py <podcast_folder>

It slices long episodes into 45-60s bite-sized segments (using ffmpeg if available,
or pure Python wave for .wav files), transcribes the final ~15s of each clip with
local Moonshine ONNX STT, and writes clip_index.json so Rex Calder can cut in and
roast what the podcasters just said!
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import wave
from pathlib import Path
from typing import Any

CLIP_SEC = 55
TRANSCRIBE_TAIL_SEC = 15


def _load_moonshine():
    try:
        import moonshine_onnx  # type: ignore

        model = None
        if hasattr(moonshine_onnx, "MoonshineOnnxModel"):
            model = moonshine_onnx.MoonshineOnnxModel(
                model_name="moonshine/base", model_precision="quantized"
            )
        return moonshine_onnx, model
    except Exception as exc:
        print(f"[prep_podcasts] Moonshine STT unavailable ({exc}); clips will still be indexed without transcripts.")
        return None, None


def _transcribe_wav(stt_mod: Any, stt_model: Any, wav_path: Path) -> str:
    if stt_mod is None or not wav_path.exists():
        return ""
    try:
        if stt_model is not None:
            out = stt_mod.transcribe(str(wav_path), stt_model)
        else:
            out = stt_mod.transcribe(str(wav_path), "moonshine/base")
        if isinstance(out, list):
            return " ".join(str(x) for x in out).strip()
        return str(out).strip()
    except Exception as exc:
        print(f"[prep_podcasts] Transcribe skipped for {wav_path.name}: {exc}")
        return ""


def _slice_with_ffmpeg(src: Path, clips_dir: Path, ffmpeg_exe: str, clip_sec: int) -> list[Path]:
    stem = src.stem.replace(" ", "_")
    pattern = str(clips_dir / f"{stem}_part%03d.ogg")
    cmd = [
        ffmpeg_exe,
        "-y",
        "-i",
        str(src),
        "-f",
        "segment",
        "-segment_time",
        str(clip_sec),
        "-c:a",
        "libvorbis",
        "-q:a",
        "4",
        pattern,
    ]
    res = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if res.returncode != 0:
        return []
    return sorted(clips_dir.glob(f"{stem}_part*.ogg"))


def _extract_tail_wav(clip: Path, ffmpeg_exe: str, tail_sec: int) -> Path | None:
    tmp = Path(tempfile.mktemp(suffix=".wav"))
    cmd = [
        ffmpeg_exe,
        "-y",
        "-sseof",
        f"-{tail_sec}",
        "-i",
        str(clip),
        "-ar",
        "16000",
        "-ac",
        "1",
        str(tmp),
    ]
    res = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if res.returncode != 0 or not tmp.exists():
        return None
    return tmp


def _slice_wav_pure_python(src: Path, clips_dir: Path, clip_sec: int) -> list[Path]:
    out_paths: list[Path] = []
    stem = src.stem.replace(" ", "_")
    with wave.open(str(src), "rb") as wf:
        params = wf.getparams()
        frames_per_clip = params.framerate * clip_sec
        idx = 0
        while True:
            raw = wf.readframes(frames_per_clip)
            if not raw:
                break
            if len(raw) < params.framerate * 8 * params.sampwidth * params.nchannels:
                break
            dst = clips_dir / f"{stem}_part{idx:03d}.wav"
            with wave.open(str(dst), "wb") as out_wf:
                out_wf.setparams(params)
                out_wf.writeframes(raw)
            out_paths.append(dst)
            idx += 1
    return out_paths


def prep_folder(folder: Path, clip_sec: int = CLIP_SEC) -> dict[str, Any]:
    folder.mkdir(parents=True, exist_ok=True)
    clips_dir = folder / "clips"
    clips_dir.mkdir(parents=True, exist_ok=True)

    ffmpeg_exe = shutil.which("ffmpeg") or ""
    stt_mod, stt_model = _load_moonshine()

    sources = sorted(
        p for p in folder.iterdir()
        if p.is_file() and p.suffix.lower() in (".mp3", ".ogg", ".wav")
    )
    entries: list[dict[str, str]] = []

    for src in sources:
        print(f"[prep_podcasts] Processing {src.name}...")
        clips: list[Path] = []
        if ffmpeg_exe:
            clips = _slice_with_ffmpeg(src, clips_dir, ffmpeg_exe, clip_sec)
        elif src.suffix.lower() == ".wav":
            clips = _slice_wav_pure_python(src, clips_dir, clip_sec)
        else:
            # No ffmpeg: keep whole file as a single playable entry
            clips = [src]

        for clip in clips:
            rel = clip.relative_to(folder).as_posix()
            transcript = ""
            if stt_mod is not None:
                if ffmpeg_exe:
                    tail_wav = _extract_tail_wav(clip, ffmpeg_exe, TRANSCRIBE_TAIL_SEC)
                    if tail_wav is not None:
                        transcript = _transcribe_wav(stt_mod, stt_model, tail_wav)
                        try:
                            tail_wav.unlink()
                        except OSError:
                            pass
                elif clip.suffix.lower() == ".wav":
                    transcript = _transcribe_wav(stt_mod, stt_model, clip)
            entries.append(
                {
                    "file": rel,
                    "source": src.stem,
                    "transcript_tail": transcript,
                }
            )

    index_path = folder / "clip_index.json"
    payload = {"clips": entries}
    index_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"[prep_podcasts] Wrote {len(entries)} clip(s) to {index_path}")
    return payload


def main() -> int:
    parser = argparse.ArgumentParser(description="Slice and transcribe podcasts for METRO TALK 92.3")
    parser.add_argument("folder", nargs="?", default="", help="Folder containing podcast .mp3/.ogg/.wav files")
    parser.add_argument("--clip-sec", type=int, default=CLIP_SEC, help="Seconds per podcast segment")
    args = parser.parse_args()

    target = Path(args.folder) if args.folder else Path.cwd()
    prep_folder(target, args.clip_sec)
    return 0


if __name__ == "__main__":
    sys.exit(main())
