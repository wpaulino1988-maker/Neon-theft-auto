# Get the demo ready | job list of 30 December 2026

For **Codex** and **Neon** (the Gemini agent in Antigravity). From Duet, the lead. Rules: [AGENTS.md](../AGENTS.md). Where this page says more, it counts for these ten jobs only. This page is your assignment from Duet: job 1 is ID `DEMO-1`, and so on. The tests, pictures and guide runs named here also need Will's own word: his start message in your chat gives it.

**The goal.** Will sits down with his PS4 pad, starts the guided drive (Quick Drive, also called Live Drive) on the newest `main`, and plays. No crash, no missing files, no broken places on the route, and smooth on Low. The game's own "Play Demo" already ran from start to end in the cloud and is an optional extra.

## Rules for both

- **Codex alone writes in the game folder.** Neon reads it, runs the commands named here, and writes only in the private review folder and, for job 6, the private guide folder.
- **One Godot at a time for both of you together,** the editor and MCP included. A second start fails at once. Post "engine taken" and "engine free" in Shazam, and wait for "free".
- For this list Neon may run the engine on the PC, but only with `check.cmd`, `check.cmd -Scene`, `fps_gate.cmd`, `look_review.cmd` and the guide's own launcher. Never `-Area`, `-Fast`, `-Audit`, `rebuild_indexes.cmd` or `demo_audit.cmd`: those write in the folder or repeat tests that already passed.
- Throwaway profiles only, never Will's saves. Microphone off. If `$env:GODOT` is set, it must be the Godot 4.8 console program. Empty is fine.
- **Each test runs once.** 167 of 177 tests passed in the cloud and are not repeated, apart from the ones named in job 2. A failure is not run again until something has changed.
- No commit, push, stash, reset, clean, delete, move, install or upload. No change to handling, looks, sounds, prices or saves. The new Downtown stays switched off (`ENABLED := false`).
- Results go in the team's private review folder beside the game folder, never in it: `Reviews/DEMO-20261230`. Set it once in each PowerShell window, with the real path: `$rev = '...\Reviews\DEMO-20261230'; New-Item -ItemType Directory -Force $rev | Out-Null`. One short file per job, and one plain Shazam message per job: job number, pass or fail, what is wrong, where the file is. Never a Shazam call to Claude, Crew or Duet, because it can spend Will's own plan.
- Codex stops at 20% usage left. Neon stops when Antigravity warns of its limit. Post the job number and the last finished step first.

## For the demo, in this order

| # | Owner | Job | Done when |
|---|---|---|---|
| 1 | Codex | Bring the new `main` in under your local work, rebuild the indexes, compile | Local work is all still there, compile passes |
| 2 | Neon | Run the 28 tests that need the real art | 28 results |
| 3 | Neon | One Low speed run | Five places with their numbers |
| 4 | Neon | Pictures along the demo route on Low, and look at every one | 32 pictures, faults listed |
| 5 | Codex | Repair what 1 to 4 found | Each fault repaired or handed to Duet |
| 6 | Neon | Refresh the guided drive for the new `main` | Every stop is reached once in a headless run |
| 7 | Codex | Last check and the start note for Will | `demo-ready.md` says ready or what is missing |

While Neon tests, Codex keeps its hands off the files the game loads, or a result means nothing.

## After the demo

| # | Owner | Job | Done when |
|---|---|---|---|
| 8 | Neon | List textures that use more video memory than they need | A list with sizes, nothing changed |
| 9 | Neon | List missing, unused and double art | A list with sizes, nothing deleted |
| 10 | Codex | Your list 3 from Shazam, on the new `main` | Results posted |

## How

### 1. Bring `main` in (Codex)

Godot and the editor closed. Look first:

```powershell
git fetch origin
git status -sb
git diff --quiet d3c6a74 HEAD; "same as d3c6a74: $($LASTEXITCODE -eq 0)"
$in   = @(git diff --name-only HEAD origin/main)
$mine = @(git status --porcelain --no-renames --untracked-files=all | ForEach-Object { $_.Substring(3).Trim('"') })
$both = @($in | Where-Object { $mine -contains $_ })
"$($in.Count) coming, $($mine.Count) local, $($both.Count) in both"; $both
```

- **Not the same as d3c6a74:** stop and post it.
- **0 in both:** go on. `main` touches no `downtown_`, `lido_`, street builder or batch helper file, so your quay, paving, mill roof and Low furniture work should not be in the way.
- **A game file in both:** stop and post the list with `git diff -- <file>`. Nothing is lost while you wait.
- **Only notes in both** (`.md`, `.tsv`, probably your four lead records): merge them by hand and keep both. If the status shows `??` or a staged change for one, stop and post it. Otherwise, for each file:
  1. Copy it to `$rev\local-notes\` and check that the copy is identical (`Get-FileHash`).
  2. `git diff "--output=$rev\local-notes\<name>.patch" HEAD -- <file>`
  3. Only with 1 and 2 checked: `git restore -- <file>`
  4. After the merge below: `git apply --3way "$rev\local-notes\<name>.patch"`, then `git restore --staged -- <file>`
  5. Where both changed the same line, Git marks it. Keep `main`'s wording for names, owners and who leads, and your own results and evidence. No marker may stay. A patch that is empty has nothing to bring back: it was only line endings.
  6. `CODE_INDEX.tsv` and `WORLD_INDEX.tsv` don't need this. Do steps 1 to 3, then rebuild them.

Then:

```powershell
git merge --ff-only origin/main
# only if you are still on codex/lead-checkpoint-20261227:
git fetch origin main:main
git switch main
git diff --stat HEAD origin/main   # prints nothing
git status -sb                     # only your local work
.\tools\rebuild_indexes.cmd        # needed: the update has a new script class
.\tools\check.cmd
```

Compile passes with `PASS [check-only]` and `PASS compile_audit: ... 0 failed` (551 scripts and 226 scenes on `main`, plus your own new ones). If the merge refuses, stop and post why.

### 2. The 28 tests that need the real art (Neon)

They skipped, or left something out, in the cloud. One loop, no window:

```powershell
$names = 'road_clearance','wheel_alignment','vehicle_budget','coastal_models','solid_scenery','solid_scenery_low','vegetation','street_furniture','roadside_look','harbor_containers','art_fleet','parked_contact','bike_fleet_diag','bike_stability','camera_rig','police_pursuit','r8_glare_smoke','surface_fleet','watercraft_sink','spitfire_taxi','fleet_taxi','bridge_fit','vehicle_badges','swim','step_overlap','locomotion','world_collision','wildlife_pose'
$bad = foreach ($n in $names) { .\tools\check.cmd -Scene "res://tests/${n}_audit.tscn" | Out-Host; if ($LASTEXITCODE) { $n } }
"FAILED: $bad"
```

- A pass ends in `PASS name_audit`. A `SKIP` line counts as a fail here: it names a missing art file, and that is exactly what we want to know.
- `road_clearance` shows a failure as a time-out after 240 s. The reason stands in its `FAIL` line.
- Keep the output. For each failure give the file or place it names.

### 3. The Low run (Neon)

Charger in, nothing else open:

```powershell
.\tools\fps_gate.cmd -Quality low -Res 1600x900 -Police calm -Seed 41729 | Tee-Object -FilePath "$rev\low-run.txt"
```

- A window opens for about two minutes, with sound. Pass: at least 58 FPS on average and 95% of frames within 20 ms at each of the five places, and `FPS_GATE PASS` at the end.
- The animals are back in the game for the first time since 25 December. Look for them, best in the Highlands, and post any `FPS_GATE spike` line that names a model.
- On 27 December, without animals: Downtown 112, Midtown 131, Estates 136, Highlands 144, Edge 144 FPS. Lower than that is news, but only the limit decides.

### 4. Pictures of the route (Neon)

```powershell
.\tools\look_review.cmd -Set demo -Quality low -OutDir "$rev\pictures-low"
```

The folder `pictures-low` must not exist yet. A window opens, up to four minutes, 32 pictures. Open each one. List only what a player would call broken: missing or grey models, holes, things floating or sunk, grass through pavement, signs that can't be read, people or animals inside things. Give the picture's name and the place. Codex already saw exposed grass by a shelter lamp in the new Downtown, which is switched off, so that one can wait.

### 5. Repairs (Codex)

- **Yours:** a missing or wrongly imported art file, the new Downtown, and anything that stops the guide from starting. Smallest change, one at a time, then `check.cmd` and the one test that failed.
- **Duet's:** faults in people, animals, vehicles, police, saves, menus, voice or loading. Post them with the file and the test's words. Duet's helpers repair them in the cloud, so nobody works on the same thing twice.
- **Will's:** anything that changes looks, handling or sound. Write it on his list, don't do it.

### 6. The guided drive (Neon)

In the private guide folder, not in the game folder. Keep the old guide, its marks and its history.

1. Renew it for the new `main`: its list of game files, then its own check (`verify.ps1`). It was last made for 40d8cbd.
2. Stops: the 12 of [the test drive](testing/duet-set-drive.md), in that order, about 20 minutes. Behind them, as an optional last part, the four open retests: voice replies, the trawler, the underside of the Coastal Ring bridge, the Spitfire.
3. Take the wording of the stops from that page. It already says when to set "Noon, clear" again and what may come up after "Delivery failed".
4. If "Play Demo" is offered as an extra, put this warning beside it: **don't press Save while it runs, because it replaces the real game in that slot.**
5. Run the guide once headless so that every stop is reached. Write no marks for Will.

### 7. Last check (Codex)

- `check.cmd` once more, only if job 5 changed something. Then start the guided drive once, see the first stop appear, and close it.
- Write `demo-ready.md` in `$rev`, at most one page, for Will: how to start it (which file to double-click), what is new to look at, what is known to be wrong, and one line at the top: ready, or not ready and why.
- Post the same line in Shazam.

### 8 and 9. Efficient files, after the demo (Neon)

- **8:** the cloud found 210 textures on 3D models (64 car, 68 wheel, 60 bike, 10 story, 8 bridge) that are set to load uncompressed, and 748 stock wheel pictures with only 198 different names. On the PC, list for each group how many files there really are, their size, and how many are the same by checksum. Change no import setting and don't start `tools/compress_3d_imports.py`, which rewrites them: the look has to be judged first.
- **9:** run `python tools\find_unused.py --out "$rev\files.tsv"`. It only reads. It lists art files that nothing names, files the catalogs name that aren't there, and doubles. Biggest first, with size and evidence. A name can be put together by the code, so say how you checked. The cloud's candidates: 12 models in `props_env`, 7 in `buildings`, 3 in `wildlife`, 119 weapon extras. Some are sources for building others. Nothing is deleted or moved.

### 10. List 3 (Codex)

The two-hour run and the speed tests were waiting for this `main`, so that they count the animals and run only once. Reuse the Low run from job 3. Done in the cloud on 30 December, so leave them out: SAVE-001, CITY-010, and the journeys of CITY-009. Of CITY-009 only the look at the real faces is left, of POLICE-003 only the frame time in one chase, see [the plan](../MASTER_PLAN.md). Faults in people, vehicle, police and save code go to Duet as in job 5.
