#!/usr/bin/env python3
"""One-click installer for Neon Theft Auto's local CPU-only Voice AI models.

Downloads & installs:
  1. Python venv + useful-moonshine-onnx (STT, MIT English) + kokoro-onnx (TTS, Apache 2.0)
  2. Kokoro-82M int8 ONNX (~114 MB) + voices-v1.0.bin (~28 MB) into tools/voice_sidecar/models/
  3. Checks llama-server availability for Qwen3.5-2B (Q4_K_M, ~1.28 GB, Apache 2.0)
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
VENV_DIR = HERE / ".venv"
MODELS_DIR = HERE / "models"

KOKORO_FILES = {
    "kokoro-v1.0.int8.onnx": "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.1/kokoro-v1.0.int8.onnx",
    "voices-v1.0.bin": "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.1/voices-v1.0.bin",
}


def download_file(url: str, dest: Path) -> None:
    if dest.exists() and dest.stat().st_size > 1024 * 1024:
        print(f"[setup] Already present: {dest.name}")
        return
    dest.parent.mkdir(parents=True, exist_ok=True)
    print(f"[setup] Downloading {dest.name} ...")
    req = urllib.request.Request(url, headers={"User-Agent": "NeonTheftAuto-Setup/1.0"})
    with urllib.request.urlopen(req, timeout=120) as resp, open(dest, "wb") as out:
        shutil.copyfileobj(resp, out)
    print(f"[setup] Saved {dest.name} ({dest.stat().st_size / (1024 * 1024):.1f} MB)")


def main() -> int:
    if not VENV_DIR.exists():
        print("[setup] Creating Python virtual environment in .venv ...")
        subprocess.run([sys.executable, "-m", "venv", str(VENV_DIR)], check=True)

    pip_exe = VENV_DIR / ("Scripts/pip.exe" if os.name == "nt" else "bin/pip")
    print("[setup] Installing useful-moonshine-onnx and kokoro-onnx ...")
    subprocess.run([str(pip_exe), "install", "-U", "pip"], check=True)
    subprocess.run([str(pip_exe), "install", "-r", str(HERE / "requirements.txt")], check=True)

    for fname, url in KOKORO_FILES.items():
        download_file(url, MODELS_DIR / fname)

    if shutil.which("llama-server"):
        print("[setup] llama-server found on PATH! Qwen3.5-2B-Q4_K_M (~1.28 GB) will auto-download on first run.")
    else:
        print("\n[setup] ACTION NEEDED: llama-server is not installed yet.")
        print("        Run this once in PowerShell:")
        print("          winget install llama.cpp")
        print("        Then restart your terminal and run start_voice_sidecar.cmd")

    print("\n[setup] Done! Start the AI stack with: tools\\voice_sidecar\\start_voice_sidecar.cmd")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
