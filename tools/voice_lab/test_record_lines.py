import io
import json
import math
import pathlib
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
import zipfile

import numpy as np
import soundfile as sf

THIS_DIR = pathlib.Path(__file__).resolve().parent
if str(THIS_DIR) not in sys.path:
    sys.path.insert(0, str(THIS_DIR))

import record_lines as rl


SR = 24000


def make_tone(duration_s: float = 1.6, amp: float = 0.25, freq: float = 220.0, lead_s: float = 0.3, trail_s: float = 0.3, fade_s: float = 0.05) -> np.ndarray:
    n = int(round(duration_s * SR))
    t = np.arange(n, dtype=np.float32) / SR
    body = (amp * np.sin(2.0 * math.pi * freq * t)).astype(np.float32)
    fade_n = min(int(round(fade_s * SR)), n // 2)
    if fade_n > 1:
        ramp = np.linspace(0.0, 1.0, fade_n, dtype=np.float32)
        body[:fade_n] *= ramp
        body[-fade_n:] *= ramp[::-1]
    lead = np.zeros(int(round(lead_s * SR)), dtype=np.float32)
    trail = np.zeros(int(round(trail_s * SR)), dtype=np.float32)
    return np.concatenate([lead, body, trail])


class FakeModel:
    def __init__(self, script_fn=None):
        self.prompt_calls = []
        self.gen_calls = []
        self.script_fn = script_fn

    def create_voice_clone_prompt(self, ref_audio, ref_text, x_vector_only_mode=False):
        self.prompt_calls.append((ref_text, x_vector_only_mode, len(ref_audio[0]), ref_audio[1]))
        return [{"ref_text": ref_text}]

    def generate_voice_clone(self, text, language="English", voice_clone_prompt=None):
        call_idx = len(self.gen_calls)
        self.gen_calls.append((text, language, voice_clone_prompt[0]["ref_text"]))
        if self.script_fn is not None:
            return self.script_fn(call_idx, text, voice_clone_prompt[0]["ref_text"])
        letters = sum(1 for ch in text if ch.isalpha())
        dur = max(1.0, letters / 12.0)
        return [make_tone(duration_s=dur, amp=0.25)], SR


class TestRecordLines(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def _write_ref(self, rel_path: str) -> pathlib.Path:
        p = self.root / rel_path
        p.parent.mkdir(parents=True, exist_ok=True)
        sf.write(str(p), make_tone(duration_s=1.0, amp=0.2, lead_s=0.05, trail_s=0.05), SR)
        return p

    def _write_spoken(self, rows) -> pathlib.Path:
        p = self.root / "spoken_lines.json"
        p.write_text(json.dumps(rows, ensure_ascii=False), encoding="utf-8")
        return p

    def _write_picks(self, data, rel_path: str = "picks.json") -> pathlib.Path:
        p = self.root / rel_path
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        return p

    def test_exact_filenames_order_and_skip_unpicked(self):
        spoken_path = rl.DEFAULT_SPOKEN_LINES
        spoken = rl.load_spoken_lines(spoken_path)
        self._write_ref("V1/cop.wav")
        self._write_ref("V1/shop.wav")
        self._write_ref("V1/job.wav")
        self._write_ref("V1/host.wav")
        picks_path = self._write_picks({
            "host_honey_b": {"wav": "V1/host.wav", "text": "host line"},
            "job_contact": {"wav": "V1/job.wav", "text": "job line"},
            "shop_mechanic": {"wav": "V1/shop.wav"},  # falls back to cast.json
            "street_cop_1": {"wav": "V1/cop.wav", "text": "cop line"},
        })
        out = self.root / "out"
        model = FakeModel()
        res = rl.record_lines(
            picks_path,
            out,
            takes=2,
            spoken_lines_path=spoken_path,
            model_loader=lambda: model,
        )
        # Only picked voices generated; unpicked voices skipped and listed.
        self.assertGreater(len(res["skipped"]), 30)
        self.assertNotIn("street_cop_1", res["skipped"])
        # Prepared once per voice, not per line.
        self.assertEqual(len(model.prompt_calls), 4)
        # shop_mechanic fell back to cast.json "line".
        cast_mech = rl._load_cast_lines()["shop_mechanic"]
        self.assertIn((cast_mech, False, mock_len := model.prompt_calls[1][2], SR), model.prompt_calls)
        # Exact file names match spoken_lines.json for take 1.
        for row in spoken:
            if row["voice"] in ("street_cop_1", "shop_mechanic", "job_contact", "host_honey_b"):
                rel = row["file"].removeprefix("res://assets/audio/")
                self.assertTrue((out / rel).is_file(), f"Missing {rel}")
                rel2 = rel.replace("_01.ogg", "_02.ogg")
                self.assertTrue((out / rel2).is_file(), f"Missing {rel2}")
        # Order: police -> shops -> job_contact -> hosts, and all take 1 before any take 2.
        report_lines = (out / "report.tsv").read_text(encoding="utf-8").splitlines()[1:]
        self.assertEqual(len(report_lines), len(model.gen_calls))
        # Check generation call order directly via ref_text.
        seen_first = []
        for _, _, ref in model.gen_calls:
            if not seen_first or seen_first[-1] != ref:
                seen_first.append(ref)
        first_half = [ref for _, _, ref in model.gen_calls[: res["total"] // 2]]
        self.assertEqual(
            [first_half[0], first_half[-1]],
            ["cop line", "host line"],
        )
        # Verify group ordering in first pass.
        group_seq = []
        for _, _, ref in model.gen_calls[: res["total"] // 2]:
            if not group_seq or group_seq[-1] != ref:
                group_seq.append(ref)
        self.assertEqual(group_seq, ["cop line", cast_mech, "job line", "host line"])
        # Verify voices.zip exists with .ogg files and report.tsv.
        with zipfile.ZipFile(out / "voices.zip", "r") as zf:
            names = zf.namelist()
            self.assertIn("report.tsv", names)
            self.assertTrue(any(n.startswith("voices/street_cop_1/") and n.endswith(".ogg") for n in names))

    def test_resume_and_half_written_temp_file(self):
        self._write_ref("ref.wav")
        rows = [
            {"voice": "street_cop_1", "line_id": "a_00", "text": "Pull over right now!", "file": "res://assets/audio/voices/street_cop_1/a_00_01.ogg"},
            {"voice": "street_cop_1", "line_id": "b_00", "text": "Stay inside the car!", "file": "res://assets/audio/voices/street_cop_1/b_00_01.ogg"},
        ]
        spoken_path = self._write_spoken(rows)
        picks_path = self._write_picks({"street_cop_1": {"wav": "ref.wav", "text": "ref"}})
        out = self.root / "out"
        # First file already done, second has a half-written temp file only.
        done_file = out / "voices" / "street_cop_1" / "a_00_01.ogg"
        done_file.parent.mkdir(parents=True, exist_ok=True)
        sf.write(str(done_file), make_tone(duration_s=1.2, amp=0.2), SR, format="OGG", subtype="VORBIS")
        half_tmp = out / "voices" / "street_cop_1" / ".b_00_01.ogg.tmp"
        half_tmp.write_bytes(b"half")

        model = FakeModel()
        res = rl.record_lines(picks_path, out, spoken_lines_path=spoken_path, model_loader=lambda: model)
        self.assertEqual(res["made"], 1)
        self.assertEqual(len(model.gen_calls), 1)
        self.assertEqual(model.gen_calls[0][0], "Stay inside the car!")
        self.assertTrue((out / "voices" / "street_cop_1" / "b_00_01.ogg").is_file())
        self.assertFalse(half_tmp.exists())

    def test_trimming_loudness_and_peak_limit(self):
        self._write_ref("ref.wav")
        rows = [
            {"voice": "street_cop_1", "line_id": "norm_00", "text": "Testing loudness and peak ceiling.", "file": "res://assets/audio/voices/street_cop_1/norm_00_01.ogg"},
        ]
        spoken_path = self._write_spoken(rows)
        picks_path = self._write_picks({"street_cop_1": {"wav": "ref.wav", "text": "ref"}})
        out = self.root / "out"
        # Quiet raw signal with long lead/trail silence.
        model = FakeModel(lambda i, t, r: ([make_tone(duration_s=2.0, amp=0.05, lead_s=0.8, trail_s=0.9)], SR))
        rl.record_lines(picks_path, out, spoken_lines_path=spoken_path, model_loader=lambda: model)
        x, sr = sf.read(str(out / "voices" / "street_cop_1" / "norm_00_01.ogg"), dtype="float32")
        self.assertEqual(sr, SR)
        self.assertEqual(x.ndim, 1)
        lufs = rl.measure_lufs(x, sr)
        self.assertAlmostEqual(lufs, -16.0, delta=1.0)
        peak_db = 20.0 * math.log10(float(np.max(np.abs(x))))
        self.assertLessEqual(peak_db, -1.5 + 0.05)  # allow tiny vorbis overshoot
        # Trimmed from ~3.7s down to ~2.2s (0.05 lead + 2.0 tone + 0.15 trail)
        dur = len(x) / sr
        self.assertGreater(dur, 2.0)
        self.assertLess(dur, 2.5)

    def test_retries_silent_clipped_cutoff_at_most_twice(self):
        self._write_ref("ref.wav")
        rows = [
            {"voice": "street_cop_1", "line_id": "bad_00", "text": "Hold your ground right there!", "file": "res://assets/audio/voices/street_cop_1/bad_00_01.ogg"},
            {"voice": "street_cop_1", "line_id": "ok_00", "text": "Hands up where I see them!", "file": "res://assets/audio/voices/street_cop_1/ok_00_01.ogg"},
        ]
        spoken_path = self._write_spoken(rows)
        picks_path = self._write_picks({"street_cop_1": {"wav": "ref.wav", "text": "ref"}})
        out = self.root / "out"

        def script(idx, text, ref):
            if "Hold your ground" in text:
                if idx == 0:
                    return [np.zeros(SR, dtype=np.float32)], SR  # silent
                if idx == 1:
                    y = np.full(SR * 2, 1.0, dtype=np.float32)  # clipped
                    return [y], SR
                # cut off at very end (no trailing silence, high end amplitude)
                t = np.arange(int(SR * 1.8), dtype=np.float32) / SR
                return [(0.3 * np.sin(2.0 * math.pi * 220.0 * t)).astype(np.float32)], SR
            return [make_tone(duration_s=1.8, amp=0.2)], SR

        model = FakeModel(script)
        res = rl.record_lines(picks_path, out, spoken_lines_path=spoken_path, model_loader=lambda: model)
        # 3 tries for bad_00 (max 2 retries), 1 try for ok_00 => 4 total calls
        self.assertEqual(len(model.gen_calls), 4)
        self.assertEqual(len(res["failed"]), 1)
        self.assertIn("cut_off", res["failed"][0])

    def test_missing_model_plain_sentence_no_download(self):
        self._write_ref("ref.wav")
        rows = [
            {"voice": "street_cop_1", "line_id": "m_00", "text": "Testing missing model.", "file": "res://assets/audio/voices/street_cop_1/m_00_01.ogg"},
        ]
        spoken_path = self._write_spoken(rows)
        picks_path = self._write_picks({"street_cop_1": {"wav": "ref.wav", "text": "ref"}})
        empty_hf = self.root / "empty_hf"
        empty_hf.mkdir()
        buf = io.StringIO()
        with redirect_stdout(buf):
            with self.assertRaises(FileNotFoundError) as ctx:
                rl.record_lines(
                    picks_path,
                    self.root / "out",
                    spoken_lines_path=spoken_path,
                    hf_home=empty_hf,
                )
        msg = str(ctx.exception)
        self.assertIn("Qwen/Qwen3-TTS-12Hz-1.7B-Base", msg)
        self.assertIn("4.5 GB", msg)
        self.assertIn("Missing local voice model", buf.getvalue())

    def test_accents_and_spaces_in_paths_and_only_and_dry_run(self):
        sub = "café résumé folder"
        self._write_ref(f"{sub}/voice take.wav")
        rows = [
            {"voice": "street_cop_1", "line_id": "acc_00", "text": "Café — résumé, hold it right there!", "file": "res://assets/audio/voices/street_cop_1/acc_00_01.ogg"},
            {"voice": "host_honey_b", "line_id": "skip_00", "text": "Should be skipped by --only.", "file": "res://assets/audio/voices/host_honey_b/skip_00_01.ogg"},
        ]
        spoken_path = self._write_spoken(rows)
        picks_path = self._write_picks(
            {
                "street_cop_1": {"wav": "voice take.wav", "text": "Café — résumé"},
                "host_honey_b": {"wav": "voice take.wav", "text": "Other"},
            },
            rel_path=f"{sub}/picks file.json",
        )
        out = self.root / "out with spaces — café"
        dry = rl.record_lines(
            picks_path,
            out,
            only={"street_cop_1"},
            dry_run=True,
            spoken_lines_path=spoken_path,
        )
        self.assertTrue(dry["dry_run"])
        self.assertEqual(dry["total"], 1)
        self.assertFalse(out.exists())

        model = FakeModel()
        res = rl.record_lines(
            picks_path,
            out,
            only={"street_cop_1"},
            spoken_lines_path=spoken_path,
            model_loader=lambda: model,
        )
        self.assertEqual(res["made"], 1)
        self.assertTrue((out / "voices" / "street_cop_1" / "acc_00_01.ogg").is_file())
        self.assertFalse((out / "voices" / "host_honey_b").exists())


if __name__ == "__main__":
    unittest.main()
