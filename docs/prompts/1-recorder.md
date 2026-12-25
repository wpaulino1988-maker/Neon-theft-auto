> **Used up, 24 December 2026: this job is done.** Kept as a record. What is open: [LATER.md](../LATER.md).

You are finishing one approved job for a Godot 4.7.2 game: the Python program that speaks the game's lines. No game code this time.
Repo: https://github.com/wpaulino1988-maker/Neon-theft-auto (public). Start from the newest main and tell me its commit.
Deliver ONE file, voice_recorder.patch, that `git apply --check` accepts on that commit. Don't push, branch or open a PR.

WHAT IS THERE
- data/voice/spoken_lines.json: every line to record, one row each: voice, line_id, text, file. modules/voice_npc/spoken_lines.gd plays the files.
- tools/voice_lab/voice_lab.py, cast.json, cast_2.json: the program that made 44 voices on my PC, one or two test takes each, as <voice>_<take>.wav. Keep them as they are.
- That program makes a new person on every run. The lines must be spoken by the SAME person as the take I pick, so this one copies a voice from its take.

THE JOB: tools/voice_lab/record_lines.py
1. Command: `python record_lines.py picks.json OUT_FOLDER [--takes 1] [--only voice,voice] [--limit-min 12] [--dry-run]`.
2. picks.json is mine, one entry per voice: {"street_cop_1": {"wav": "V1/street_cop_1_1.wav", "text": "the exact words in that take"}}. Paths are relative to picks.json. If "text" is missing, use that voice's "line" from cast.json or cast_2.json. Add tools/voice_lab/picks_example.json with three entries.
3. Speak only the rows whose voice is in picks.json. A voice without a pick is skipped and listed at the end, never given another person's voice. Today that is 296 of the 1,121 lines; the 33 walkers have no voice yet.
4. Model: Qwen/Qwen3-TTS-12Hz-1.7B-Base through the qwen_tts package, on the processor only, float32, 6 threads, like voice_lab.py. Use its voice cloning with the take AND its text, and prepare each voice once, not per line. Check the exact function names in the official Qwen3-TTS repo and tell me the page you used; don't guess.
5. It must NEVER download. Load from the local cache only. If the model isn't there, stop before any work with one plain sentence that says which model is missing and how big it is.
6. Order: all police voices and dispatchers, then the shops, then job_contact and desk_sergeant, then the hosts. First take of everything before any second take.
7. Safe to stop and start again: a finished file is never made twice, and a half-written one never counts as finished (write to a temporary name, then rename). If the first line takes longer than --limit-min, stop. After each line print done/total and the time left, worked out from the lines made so far.

EACH FILE
- OUT_FOLDER/voices/<voice>/<line_id>_<take, two digits>.ogg, exactly the names in spoken_lines.json, so the folder "voices" can be copied to assets/audio/voices.
- Mono, the model's own sample rate. Silence cut to about 0.05 s before and 0.15 s after, with short fades so nothing clicks. Speech at about -16 LUFS, peaks at most -1.5 dB. No radio, megaphone or room sound: the game adds that.
- Use only numpy, soundfile and Python's own library beside qwen_tts and torch. Nothing else may be installed on my PC. Write the loudness measure yourself (ITU-R BS.1770, K-weighting and gating).
- Check each file and speak the line again, at most twice, if it is silent, clipped, cut off (still loud at the very end), or far too long or short for its text (outside about 6 to 25 letters a second; lines under 12 letters only need 0.3 to 4 s). Keep the best try, and list what still fails.
- report.tsv: voice, line_id, take, seconds of speech, seconds to make, tries, loudness, problems. voices.zip with the .ogg files and the report at the end.

HARD RULES
- Don't touch any .gd file, spoken_lines.json or its texts, and add no recordings, models or takes to the repo.
- No network use, no telemetry, nothing deleted outside OUT_FOLDER. Windows paths with spaces must work, and the texts have accents and long dashes: read and write UTF-8.
- Change as little as possible. One program, one example file, one test file.

TEST: tools/voice_lab/test_record_lines.py, plain unittest, run with `python -m unittest tools/voice_lab/test_record_lines.py`
- Uses a stand-in model that returns tones, so it needs neither torch nor qwen_tts: import those only when the real model is loaded.
- Cover: the exact file names against spoken_lines.json; voices without a pick skipped and listed; stop and start again; a half-written file; trimming, loudness within 1 LU of -16 and the peak limit; a silent, a clipped and a cut-off try spoken again and at most twice; first takes before second takes; missing model gives the plain sentence and no download; accents and spaces in paths; --only and --dry-run.
- Then one check with the game, Godot 4.7.2 headless: `python3 tools/cloud_art.py`, `godot --headless --path . --import` twice, put the stand-in run's "voices" folder in assets/audio/voices, run tests/spoken_lines_audit.tscn, and remove the folder again. It passes only if it prints PASS with no "SCRIPT ERROR" or "Assertion failed". Don't change that test.

AT THE END give me voice_recorder.patch, the starting commit, the exact command I run on Windows, how many lines each voice gets, each test's result line, and anything unfinished, not run or uncertain. The real model won't be on your machine: say plainly what you could therefore not try.
