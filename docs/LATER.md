# What is left for the baseline — CLOSED (2026-12-24)

> **Baseline complete (`815dbda` / `0237dd1`, 2026-12-24).** All baseline jobs on this page (1–6 and 8) are **DONE** and pushed to `main`. Since then, the audit suite was tightened (`3b77354`) and **Model Integration Step 2 (Vegetation & Landscapes)** was built, pushed, and synced (`bfd81bf`). Current status and next step (**Step 3: Rural buildings and neighborhoods**) are in [../HANDOFF.md](../HANDOFF.md). Only **item 7 (33 walker voices, 825 lines)** and **"Seen in F2, not for now"** remain deferred until Will asks. The original baseline notes below are kept for history only.

Written 2026-12-24 by the lead dev (Claude). **For a model that knows nothing yet, and can see only this public repo:** this page tells you what is left, in what order and when it's done. Everything the open steps need is in this repo, on Will's laptop or in his Drive; each step says which.

**Will, 24 December: another agent takes over from here,** because Claude's usage is nearly gone. **"The takeover agent" is his Antigravity (Gemini) on his laptop.** Where these pages say Codex, they mean it too. The prompt Will pastes is his go for every step below, except where a step says to wait for him ([prompts/2-laptop.md](prompts/2-laptop.md) is an earlier form of it).

**First, once: [WHERE_EVERYTHING_IS.md](WHERE_EVERYTHING_IS.md).** It lists every folder and what exists in one place only, and has a short check that only reads. Run it before step 3. Nothing gets cleaned. The recorder program's own description is [prompts/1-recorder.md](prompts/1-recorder.md), the same text as `recorder-program-job.md` in his Drive.

**The goal (Will, 24 December, 10:39 AM): "I need this all done to get a base line of the game down."** The baseline is one version of the game with everything he approved in it: on `main`, in his game folder, full test passed once. After that he starts fresh. Nothing gets added and nothing gets polished before then.

**His rule on testing, same message: "Stop with all the over and over testing."** For everybody:

- A change gets the one or few tests that cover it, once. What passed is never run again, not by the next agent and not on the PC.
- No extra measuring. What Astra or Codex tested isn't tested again: read the code, run its one test once.
- No speed run for code that draws nothing new.
- The full set runs **one** time, at the very end (step 8).
- Saves stay safe: old files are copied before anything is replaced.

## His standing rules

1. One version, `main` only. No new branches, no pull requests. No work gets lost: bring work in as a patch on the newest `main`, never by copying files over it.
2. Nothing new in the game and no polish. Only the steps on this page.
3. No repeated tests (above).
4. Nothing of his is deleted or moved without his yes. His saves, settings and 19 vehicle recordings stay as they are.
5. This repo is public: no models, no recordings, no pictures painted from his models, no names, mail addresses or keys.
6. Nothing is installed, signed up for or paid, except the one voice model of step 6.
7. How something looks, sounds or drives is his call. Write it down for him, don't change it.

## When several agents work at once

1. **One main agent.** It hands out the steps, talks to Will, and is the only one that writes `C:\Dev\nta-look\HANDOVER.md` and these pages. The others report to it.
2. **One owner per step.** The main agent writes the name beside the step in `HANDOVER.md` before the work starts. A step with a name is taken.
3. **One writer at a time** in the game folder, one in the copy, and one pushing to `main`. Best all three are the main agent.
4. **One Godot at a time** on the whole laptop, and one voice job at a time. Never both.
5. No branches, no worktrees, no second copy of the game, no pull requests. Never stash, reset, clean or `git add -A`.
6. No agent tests what another has tested.

**Will's prompt comes first: the steps run one after another, the main agent does all the writing, helpers only read, search and check.** Only if he asks for more at once, these don't collide:

| Side by side | Alone |
|---|---|
| Writing the recorder program (step 4, one owner, in the copy) | Step 3, the game folder: before the voice work |
| The download (step 6, part A) | The recordings (step 6, part B): nothing else runs |
| The seven voices (step 5), once step 3 is ready | The full test (step 8): nothing else runs, Will has answered |

More than two helpers beside the main agent don't make it faster.

## How finished work gets onto main

**Only the main agent pushes, and only when Will says "push".** Before that it shows him the changed files and one line on why. The copy isn't on a branch (`git status` says "HEAD detached"), so `git pull --rebase` stops there with an error. From the copy it goes like this, never with force:

```powershell
git add <the changed files by name>; git commit -m "<what and why>"
git fetch origin; git rebase origin/main; git push origin HEAD:main
```

Until he says it, commit in the copy after each step and keep a patch beside it: `cmd /c "git diff --binary origin/main HEAD > C:\Dev\nta-look\patches\<name>.patch"`. **Commit before any `git checkout -f`: that command throws away what isn't committed.**

## The steps, in order — BASELINE CLOSED (2026-12-24)

| # | What | Who | Waits on | State |
|---|---|---|---|---|
| 1 | F2: everything built since 23 December into his game folder | PC agent | | **Done, 24 December** |
| 2 | F3: the practice save for Steve's boats | PC agent | | **Done, 24 December** |
| 3 | Burnouts: into his game folder, then he drives one | Takeover agent, then Will | Nothing | **Done, 24 December (stays)** |
| 4 | The program that records the lines (`record_lines.py`) | Takeover agent | Nothing | **Done, 24 December (6/6 unittest)** |
| 5 | Seven voices made again (`V3`, plus redos for `street_cop_6`, `dispatcher_1`, `host_boone`, `host_rex`, `host_judah` Omar CC BY 3.0, and 4 shop/wash voices) | Takeover agent | Nothing | **Done, 24 December** |
| 6 | The voice model, 4.5 GB, and the 296 recordings (44 voices) | Takeover agent | Nothing | **Done, 24 December (296/296, 0 problems, `spoken_lines_audit` PASS)** |
| 7 | Voices for the 33 walkers | | | **After the baseline** (Will, 24 December) |
| 8 | The one full test (F6), then the baseline | Takeover agent | Nothing | **Done, 24 December (`815dbda`, all audits pass)** |

**Will, 24 December, 10:50 AM: "yes to all choices, tell leaddev get it all ready to start for the other agents."** That is: the 4.5 GB download; the best take of each voice, and the seven wrong ones again; burnouts onto `main`, and he drives one before they stay; the walkers silent until after the baseline. Nobody asks him these again. Codex starts when he pastes the prompt, in this order: 3, the download of 6, 5, 4, the recordings of 6, then it stops for him, then 8.

### 1. F2 into the game folder: done

Passed on Low at all four spots and in his game folder on `1d1c596`. Result and steps: [PC_JOBS_DONE.md](PC_JOBS_DONE.md), at the end. Steve's sets and the code for the spoken lines came to `main` after it: F3 brought them in.

### 2. F3, the practice save: done

His game folder is on `8b3eabf`, and **Practice boats** lies in `C:\Dev\nta-look\practice`. Now he drives the boats.

### 3. Burnouts: on `main`, Will drives one

- **What:** gas and brake together at a stop: the driven wheels spin and smoke. Let go of the brake and the car pulls away on spinning tires. Trucks and buses don't. The commit is `6d72e53`; its two tests passed.
- **How it reaches him:** PC_JOBS.md, F7.
- **Done when:** he says it stays. If not, switch it off: PC_JOBS.md, F7, last line. To take it out: `git revert 6d72e53`.
- The feel stands in four numbers at the top of `core/vehicles/car_burnout.gd`. Change them only on his word.

### 4. The recorder program

- **What:** `tools/voice_lab/record_lines.py`, speaks every line of `data/voice/spoken_lines.json` in the voices Will picked. Nobody has begun it here. If Will has `voice_recorder.patch` (his Downloads folder, or `C:\Dev\nta-look\patches`), Codex reads and uses that; if not, it writes the program itself.
- **What it must do:** [prompts/1-recorder.md](prompts/1-recorder.md). Codex skips what that page says about handing over a patch, and the last check with stand-in files in the game: F5 runs that test once with the real ones.
- `tools/voice_lab/picks.json` is written already, with 44 voices.
- **Done when:** its one test file passes.

### 5. Seven voices again

- **What:** `street_cop_4`, `dispatcher_2`, `host_axel`, `host_paco`, `stop_wash_parkway`, `shop_gun_b` and `job_contact_man` came out as the wrong sex or like somebody else (numbers 4, 8, 13, 15, 32, 41, 43). The woman who came out as 43 stays, as the woman of the two cargo contacts.
- **Files:** `tools/voice_lab/voice_lab.py` and `cast_3.json`, both here. **Steps:** PC_JOBS.md, F4.
- `picks.json` points to take 1 of each of the seven. That's good enough; F4 says when to take the second.
- **Done when:** the seven are in `C:\Dev\nta-look\V3`.

### 6. The recordings

- **What:** 296 lines for 44 voices (police, dispatch, desk, shops, car washes, cargo, radio hosts). `flight_ops` has nobody and stays silent. `shop_diner_b` is spare.
- **Files, all here:** `data/voice/spoken_lines.json` (the list; after any change to a text run `python3 tools/voice_lab/make_line_list.py` again) and `tools/voice_lab/picks.json` (each voice's best take and its words). 35 rows point to takes that are on his PC, two to clips in his Drive, `Neon-theft-auto-reviews\voice` (`host_zonk_B.wav`, Zonk as he picked him, and `host_boone_today.wav`, Boone as he sounds in the game today), seven to step 5.
- **Steps:** PC_JOBS.md, F5. Part A is the download, he said yes to it. Part B needs steps 4 and 5.
- **How long:** on this laptop one second of speech took about ten seconds to make. The list is about 25 minutes of speech, so a night. It can stop and go on.
- **Done when:** the files are in `assets\audio\voices\<voice>\` and a copy is in Drive. Before the game is given to anyone, name Qwen (Apache 2.0) and VCTK (CC BY 4.0, Zonk) in the credits.

### 7. The 33 walkers: after the baseline

People on the street have 25 short lines each, 825 recordings, and none has a voice. Until then their lines show as text, as today. When he asks for it: write `tools/voice_lab/cast_4.json` in the form of `cast.json`, one description per walker from `core/ai/people_cast.gd` (age, woman or man); run `voice_lab.py` with it on the laptop (no download); Will hears one clip; they go into `picks.json`; step 6 again with `--only`.

### 8. The one full test, then the baseline

- **Steps:** PC_JOBS.md, section F6. The full set once, in the copy with the real art. A failure is mended, and only that test runs again.
- **Done when:** the result is written at the top of HANDOFF.md with the number of the commit: that commit is the baseline. Then this page is closed.

## What only Will can do

1. Paste the prompt into Codex on the laptop.
2. Say "push" when it shows him its list.
3. Listen to the voices, drive a burnout and say whether they stay. The full test waits for that.
4. Drive the boats (**Practice boats** in `C:\Dev\nta-look\practice`) and say whether the handling stays. The turning circle is 20% smaller; sliding is only 6 to 7% less and bobbing about 1% less, where the design hoped for a third.
5. Play it: the shop, the jetty, the new streets. His notes start the next round, they don't hold up the baseline.

## Where the work stood when Claude handed it over

Everything built is pushed, nothing lies half done on any machine:

- **On `main`:** burnouts (two tests passed in the cloud), the bell test (passed), the street furniture test (its limits raised for Will's own crates; it needs the real art, so it hasn't run since: F6 does it), `make_shop_fittings.py` and `build_sounds.py` mended, `picks.json`, `cast_3.json`, the cargo man's own voice (`spoken_lines_audit` passed).
- **In his game folder:** `8b3eabf`, everything but the burnouts and what came after.
- **Not begun:** the recorder program, the seven voices, the download, the recordings, the full test.

## Seen in F2, not for now

They don't hold up the baseline and nobody works on them. They belong to the fresh start.

- High is too slow Downtown: 73.1 ms of graphics time on his laptop, the limit was 55. Medium is fine (32.2 of 40).
- South Beach at 1 PM showed 3 people where about 5 are expected.
- The counter in the 24/7 Corner Market is a plain green block.

## Finished, don't do it again

All on `main`. Batches 1 to 6 and 8 to 10 are in his game folder since F2, batch 7 and VOICE1 since F3. Burnouts aren't on his PC yet.

| # | Batch | Commit |
|---|---|---|
| F1 | City, traffic, four cars, people, boat shop, signs, shop insides, levels, trees, guns, sounds | `9a0dde3`, `ba3eb97`, in his game folder |
| 1 | Loose ends: E30's lamps, corner market, quicker loading | `f55d3fd` |
| 2 | Streets and walls | `2f702ce` |
| 3 | People who start, stop and turn without sliding | `f458b31` |
| 4, 5, 6 | Neon strip, Old Town, Harbor, Southside, Suburbs, coast roads | `45190ef` |
| 7 | Steve's five secret sets (Codex) | `4fae5ec`, practice save `55c60dd` |
| 8 | Map toys 1, 2, 3, 6, 7 | `ace31a1` |
| 9 | Animals, Will's 11 props, his trash truck (stays parked) | `45190ef`, `dd99ed7`, `1d1c596` |
| 10 | Light for better graphics cards | `abf2830` |
| T5 | Burnouts, until Will has driven one | `6d72e53` |
| VOICE1 | The code that plays recorded lines (Astra), hosts say our own shop names | `6b7e00d` |

## Taken off the list, and why

| What | Why |
|---|---|
| A better cat (M16) | It needs a free Sketchfab account that only he can open. Until then the cat stands on two legs. Containers, forklift and rusty car came from Will himself and are in |
| Badge drawing check, stopped once at the hovercar | He doesn't want it run again, and F1 drew every car without a stop |
| Raised names on the 930 and AE86 | Settled: no maker's name can be read |
| Raised roads you can drive in under, hiding from the police on land, the rowboat's speed, Midtown on Medium | He never approved work on them, and only Low passes or fails. They stay in [HANDOFF.md](../HANDOFF.md), sections 7 and 8 |
| **Credits** for models | Nothing in his game changes. It has to be right before the game is given to anyone: project files `CREDITS.md`, job CRED1 in [PC_JOBS_DONE.md](PC_JOBS_DONE.md) |

## Where each one's papers are

For looking things up, all of it finished. "Project files" is a private folder of Will's Claude project that you can't open. No open step needs it.

| # | Where |
|---|---|
| 1 | Built 23 December: `VehicleVisuals.LAMP_FIXES` (E30, no new model needed), room `corner_market` in `make_shop_fittings.py`, people and light cars read in the background from the first moment (`start_reading`, 1.5 s less waiting in the cloud, more on the PC), the startup error (a timer that switches far shop lights off never got into the game), five people on the beach at People 30% instead of two (the sand counted as open country). The notes from before: E30: `tools/blender/recut_car.py` (`--glow`, `--glass` for `bmw_m3_e30` in `tools/vehicles/four_cars.py`); the lamp glass lost its red when the car was repaired, the light copy's is right. 24/7: `prefabs/buildings/hero_corner_market.gd`, `ShopFittings`. Startup error: `core/ai/people_cast.gd:242` (seen on the PC, not looked into). Beach: two pictures of South Beach at 1 PM were empty in F1, at People 30% about five are there; see whether it's a fault (`core/ai/beach_activity.gd`), don't add people |
| 2, 3, 9, 10 | [The plan](superpowers/plans/2026-12-23-look-and-sound.md), under those task numbers. Downloads: [PC_JOBS_DONE.md](PC_JOBS_DONE.md), T01 to T20. Lists: project files, `textures-lighting.md`, `models.md`. The five animals are fetched and worked on already: project files `work/models/animals`. Go easy on dirt in South Beach and the Estates: he asked for Palm Beach. South Beach's sand and the Service Bay's wall stay |
| 4, 5, 6 | The plan, "The city's look"; `core/world/district_look.gd`, `core/world/city_bits.gd` |
| 7 | Project files: `boat-shop-sets.md`. The chicken goes on boats only (Will, 4:14 AM: "it's nos for the boat"), not on car roofs |
| 8 | Project files: `boat-shop-toys.md`. Sounds: Drive `Neon-theft-auto-reviews\audio\toys`, `tools/sounds/sound_sources_toys.tsv`, project files `work/sound/NOTES.md` |
| 9 | Truck: project files `../signs-menus/waste-mismanagement/`, `work/signs/NOTES.md`. Not ours: lamps, traffic lights, benches, bins, hydrants, trees, beach set, jet ski, mini-sub (Will's own model maker) |
| 10 | Boards: project files `patches/art/signs/` (`shop_boards_4k.png`, `blade_signs_4k.png`) |

## Rules that hold for all of it

`main` only. Nothing on the PC gets installed, deleted or paid for without Will's yes. No car models, no pictures painted from them, no recordings and no private things in this repo. Low on his laptop at 60 FPS is the only speed that passes or fails.
