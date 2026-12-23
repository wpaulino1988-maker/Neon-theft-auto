"""Speaks each line in cast.json with Qwen3-TTS VoiceDesign (Apache 2.0) on the processor only.
Every voice is made up from its written description. No recording of a real person goes in.
Usage: python voice_lab.py cast.json OUT_FOLDER [--takes 2] [--limit-min 12]"""
import argparse, json, pathlib, time, zipfile


def load():
    import torch
    from qwen_tts import Qwen3TTSModel
    torch.set_num_threads(6)
    return Qwen3TTSModel.from_pretrained("Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign", device_map="cpu", dtype=torch.float32)


def bundle(out):
    """One small V1_all.zip (.ogg copies and the times), because the cloud reads one file far faster than 36."""
    import soundfile as sf
    with zipfile.ZipFile(out / "V1_all.zip", "w", zipfile.ZIP_STORED) as z:
        for w in sorted(out.glob("*.wav")):
            x, sr = sf.read(str(w)); o = w.with_suffix(".ogg"); sf.write(str(o), x, sr); z.write(o, o.name)
        if (out / "times.tsv").exists():
            z.write(out / "times.tsv", "times.tsv")


def run(cast, out, takes, limit_min, model, write):
    out = pathlib.Path(out); out.mkdir(parents=True, exist_ok=True)
    rows = []
    for take in range(1, takes + 1):            # every character once before any second take
        for c in cast:
            path = out / f"{c['id']}_{take}.wav"
            if path.exists():
                continue                         # safe to start again after a stop
            t = time.time()
            wavs, sr = model.generate_voice_design(text=c["line"], language="English", instruct=c["voice"])
            took, secs = time.time() - t, len(wavs[0]) / sr
            write(path, wavs[0], sr)
            rows.append(f"{path.name}\t{secs:.1f} s of speech\t{took:.0f} s to make")
            print(rows[-1], flush=True)
            (out / "times.tsv").write_text("\n".join(rows), encoding="utf-8")
            if len(rows) == 1 and took > limit_min * 60:
                print("STOP: one line took longer than the limit"); bundle(out); return rows
        bundle(out)
    return rows


if __name__ == "__main__":
    a = argparse.ArgumentParser(); a.add_argument("cast"); a.add_argument("out")
    a.add_argument("--takes", type=int, default=2); a.add_argument("--limit-min", type=float, default=12)
    a = a.parse_args()
    import soundfile as sf
    run(json.load(open(a.cast, encoding="utf-8")), a.out, a.takes, a.limit_min, load(), lambda p, x, sr: sf.write(str(p), x, sr))
