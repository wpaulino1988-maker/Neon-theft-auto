> **Used up, 24 December 2026: this job is done.** Kept as a record. What is open: [LATER.md](../LATER.md).

You are taking over the last work on my game Neon Theft Auto (Godot 4.7.2) from another team of agents. You work on my Windows laptop, in C:\Dev. Finish what is listed here and nothing else. This prompt is my go for jobs F7, F4 and F5, also where the files still say they wait for me.

READ FIRST, from the newest main of https://github.com/wpaulino1988-maker/Neon-theft-auto (git fetch, then git show origin/main:<file>):
docs/LATER.md (what is left), docs/PC_JOBS.md (exact steps and folders), LEAD_DEV.md (rules).
Files for you are in my Google Drive, Neon-theft-auto-reviews\voice (on this laptop: G:\My Drive\Neon-theft-auto-reviews\voice).

FOLDERS
- C:\Dev\Neon-theft-auto = my game, with my settings and saves. Change it only where a step says so, with the game closed.
- C:\Dev\nta-before-1cc1280 = the throwaway copy. Try everything there first.
- C:\Dev\nta-voice-lab = the voice program with its own Python. C:\Dev\nta-look = voice takes and results.

DO THESE IN ORDER
1. Burnouts, job F7. Game closed: check git status in my game folder. If it shows changes you didn't make, stop and tell me. Then git pull --ff-only and one import. Tell me it's ready, then go on without waiting.
2. Download the voice model, job F5 part A: Qwen/Qwen3-TTS-12Hz-1.7B-Base, about 4.5 GB, into C:\Dev\nta-voice-lab\models. Only if 15 GB or more is free on C:. Copy host_zonk_B.wav and host_boone_today.wav from the Drive folder to C:\Dev\nta-look\kept.
3. The seven voices again, job F4. Use tools\voice_lab\cast_3.json from main.
4. The recorder program, step 4 of docs/LATER.md. If I already have voice_recorder.patch in Downloads, check that and use it. If not, write tools/voice_lab/record_lines.py yourself from recorder-program-job.md in the Drive folder. Run its one test file once. It must work with tools/voice_lab/picks.json from main.
5. The recordings, job F5 part B: 296 lines, 44 voices. First --dry-run, then the real run, overnight, laptop on its charger. It can stop and go on. Then put the voices in the copy and in my game folder as F5 says, and run its one test once, in the copy.
6. STOP. Tell me to drive a burnout (stand still, hold gas and brake together, let go of the brake) and to listen to the voices. Wait for my answer.
7. Only when I say the burnouts stay and to go on: the one full test, job F6, once, in the copy on newest main. If something fails, fix only that and run only that test again. The commit that passes is the baseline.

If one job is stuck, write down why and go on with the next one that doesn't need it.

RULES
- Voices and other heavy work only while my game is closed. Never close my programs: ask me.
- No repeated testing. Only the tests a job names, once each. Nothing that passed runs again. Never run badge_shadow_draw. No speed runs, no extra pictures.
- Nothing new and no polish. Don't start "Seen in F2, not for now" or the voices for the 33 walkers.
- Don't lose work: never delete, reset, stash or overwrite anything of mine. Don't touch my saves, my settings or my 19 vehicle recordings. Never start the game on my own saves.
- Install nothing beside that one voice model. Pay for nothing, sign up for nothing.
- One version, main only: no branches, no pull requests. Never commit recordings, models, voice takes or art: the repo is public.
- Don't push until I say "push". Before that, show me the list of changed files and one line on why. Then commit, git fetch origin, git rebase origin/main, git push origin HEAD:main. Never force.

KEEP A RECORD so another agent can take over: after each step add a few lines to C:\Dev\nta-look\HANDOVER.md: what is done, the commit, where the files are, what is next. Correct docs/LATER.md, docs/PC_JOBS.md and HANDOFF.md in the same change you'll push.

REPORT after each step in a few plain lines: done or not, what failed, what you need from me.
