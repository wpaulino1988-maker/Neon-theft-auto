# What is left for the baseline

Lead dev's file, 2026-12-24. **For an agent who knows nothing yet:** this page tells you what is left, who does it and when it's done. Rules: [LEAD_DEV.md](../LEAD_DEV.md). How the game is built: [HANDOFF.md](../HANDOFF.md).

**The goal (Will, 24 December, 10:39 AM): "I need this all done to get a base line of the game down."** The baseline is one version of the game with everything he approved in it: on `main`, in his game folder, full test passed once. After that he starts fresh. Nothing gets added and nothing gets polished before then.

**His rule on testing, same message: "Stop with all the over and over testing."** For everybody:

- A change gets the one or few tests that cover it, once. What passed is never run again, not by the next agent and not on the PC.
- No extra measuring. What Astra or Codex tested isn't tested again: read the code, run its one test once.
- No speed run for code that draws nothing new.
- The full set runs **one** time, at the very end (step 8).
- Saves stay safe: old files are copied before anything is replaced.

"Project files" is the shared folder of Will's Claude project, `neon-theft-auto/look-plan/`. It isn't in this public repo. The PC can't open it: what the PC needs from there goes through Will's Drive, the main chat arranges it.

## The steps, in order

| # | What | Who | Waits on | State |
|---|---|---|---|---|
| 1 | F2: everything built since 23 December into his game folder | PC agent | | **Done, 24 December** |
| 2 | F3: the practice save for Steve's boats, with the newest `main` | PC agent | Nothing | Running |
| 3 | Burnouts onto `main` | Lead dev | Will's yes | Built, not on `main` |
| 4 | The program that records the lines | Astra, then lead dev | Astra's patch | Prompt is with Will |
| 5 | Seven voices made again | PC agent | Will's yes | Ready, no download |
| 6 | The voice model, 4.5 GB, and the recordings | PC agent | 4, 5, Will's picks and his yes to the download | Written down |
| 7 | Voices for the 33 walkers | Lead dev, PC agent | Will: now, or after the baseline | Not begun |
| 8 | The one full test, then the baseline | PC agent, lead dev | Everything above that Will wants in | Written down |

Steps 2 to 5 don't wait for each other. One Godot at a time on the laptop.

### 1. F2 into the game folder: done

Passed on Low at all four spots and in his game folder on `1d1c596`. Result and steps: [PC_JOBS_DONE.md](PC_JOBS_DONE.md), at the end. Steve's sets and the code for the spoken lines came to `main` after it: F3 brings them in.

### 2. F3, the practice save

- **Where:** PC_JOBS.md, section F3; files in `docs/superpowers/patches/practice/`.
- **Done when:** **Practice boats** starts on the dock and his own saves are as they were. Then Will drives the boats.

### 3. Burnouts

- **What:** gas and brake together at a stop: the driven wheels spin and smoke. Built and tested in the cloud. It changes how cars pull away, so Will drives one before it stays.
- **File:** project files, `patches/batches/B7-burnout.patch`. It fits `main` as it is (checked 24 December). No art, no sounds.
- **Steps, after Will's yes:** lead dev: `git apply --index --3way`, run `compile_audit` and `car_burnout_audit` once, commit, push. PC agent: `git pull --ff-only` and one import, with the game closed. Will drives one.
- **Done when:** he says it stays. If not: `git revert` that one commit.

### 4. The recorder program

- **What:** `tools/voice_lab/record_lines.py`, speaks every line of `data/voice/spoken_lines.json` in the voices Will picked.
- **Files:** prompt in project files, `work/voice2-astra-prompt.md`. Comes back as `voice_recorder.patch`.
- **Steps for the lead dev:** read it as outside code (it may not download, delete outside its own folder, or touch the game), run `python -m unittest tools/voice_lab/test_record_lines.py` once, push. Compare its `picks.json` form with `tools/voice_lab/picks.json` here, which is written already.
- **Done when:** it is on `main`.

### 5. Seven voices again

- **What:** numbers 4, 8, 13, 15, 32, 41 and the man of the two cargo contacts (43) came out as the wrong sex or like somebody else. New descriptions are written. The model for this is on his PC already.
- **Files:** `tools/voice_lab/voice_lab.py` in this repo; `cast_3.json` in project files, `work/voices/pc-job/`, goes to the PC through Drive.
- **Steps:** PC_JOBS.md, section F4. Then the lead dev makes one short clip of the seven for Will.
- **Done when:** he has heard them. The ones he takes: change their line in `tools/voice_lab/picks.json` from `V1/` to `V3/`.
- **If he doesn't want to wait:** skip this step and record without those seven people. They stay silent, the text shows as it does today.

### 6. The recordings

- **What:** 286 lines for 43 voices (police, dispatch, desk, shops, car washes, cargo, radio hosts). `flight_ops` has nobody and stays silent. `shop_diner_b` is spare.
- **Files:** `data/voice/spoken_lines.json` (the list; after any change to a text run `python3 tools/voice_lab/make_line_list.py` again), `tools/voice_lab/picks.json` (the best take of each, Will's own Zonk and Boone; he may change any), the takes in `C:\Dev\nta-look\V1` and `V2` on the PC.
- **Still to do for it, lead dev:** put two clips into Drive for the PC. Zonk is `work/voices/kept/heard/host_zonk_B.wav`. For Boone make one clip of the voice he has today (Kokoro `am_michael`, pitch 0.91, the words are in `picks.json`) and name it `host_boone_today.wav`.
- **Steps:** PC_JOBS.md, section F5.
- **How long:** on this laptop one second of speech took about ten seconds to make. The list is about 25 minutes of speech, so a night. It can stop and go on.
- **Done when:** the files are in `assets\audio\voices\<voice>\`, a copy is in Drive, and Will has heard them in the game. Before the game is given to anyone, name Qwen (Apache 2.0) and VCTK (CC BY 4.0, Zonk) in the credits.

### 7. The 33 walkers

- **What:** people on the street have 25 short lines each, 825 recordings. None has a voice. Until then their lines show as text, as today.
- **Lead dev's advice:** after the baseline. It is three times the work of step 6.
- **Steps if he wants it now:** lead dev writes `cast_4.json`, one description per walker from `core/ai/people_cast.gd` (age, woman or man); PC agent runs `voice_lab.py` with it (no download); Will hears one clip; they go into `picks.json`; step 6 again with `--only`.
- **Done when:** the files are in the game folder.

### 8. The one full test, then the baseline

- **Steps:** PC_JOBS.md, section F6. The full set once, in the copy with the real art. A failure: the lead dev mends it, and only that test runs again.
- **Done when:** the result is written at the top of HANDOFF.md with the number of the commit: that commit is the baseline. The lead dev closes this page.

## What only Will can do

1. Say yes or no to the 4.5 GB voice download.
2. Pick the voices by number (clips: `morning/voices/` in the project files), or say "take the best ones".
3. Say whether the seven voices get made again.
4. Say yes to burnouts, then drive one.
5. Drive the boats from the practice save, and say whether the handling stays. The turning circle is 20% smaller; sliding is only 6 to 7% less and bobbing about 1% less, where the design hoped for a third.
6. Say whether the walkers get voices now or after the baseline. Until he says otherwise: after.
7. Play it: the shop, the jetty, the new streets. His notes start the next round, they don't hold up the baseline.

## Seen in F2, not for now

They don't hold up the baseline and nobody works on them. They belong to the fresh start.

- High is too slow Downtown: 73.1 ms of graphics time on his laptop, the limit was 55. Medium is fine (32.2 of 40).
- South Beach at 1 PM showed 3 people where about 5 are expected.
- The counter in the 24/7 Corner Market is a plain green block.

## Finished, don't do it again

All on `main`. Batches 1 to 6 and 8 to 10 are in his game folder since F2, batch 7 and VOICE1 come with F3.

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
