# Jobs for Will's PC

Lead dev's file. Version 7, 2026-12-23 08:40Z (SND-A sounds, V1 voices, D5 streets added; new order. Will said "Yes, take new jobs" at 2:35 AM his time). In the repo as docs/PC_JOBS.md; the newest one is always on main. For the PC agent (P3 is for the session "Game quality with DX12 fix"), in this order. Each job stands on its own.
Jobs P1 to P5 only look and measure, so they may run before Will approves the plan. The build jobs (B1 on) are added when the three helpers' lists are checked, and none of them starts before his yes.

## House rules for every job

- Folder: `C:\Dev\Neon-theft-auto`, branch `main`. Read AGENTS.md, then the top of HANDOFF.md, then tools\TOOLKIT.md.
- **Will's model maker (Antigravity, another AI tool) is at work on the Edge of the World waterfall and may have unsaved changes in this folder.** Never stash, reset, switch branch, clean or overwrite. Run `git status -sb` and `git log -1 --oneline` first and write both down. Pull only when the folder has no changes and the maker isn't running; otherwise measure what is there and say so.
- One Godot at a time, no Godot editor open, laptop on its charger, nothing heavy running. If the maker is running Godot or Blender, don't take timings: tell the main chat and do a job that needs no timing.
- Never close Will's programs. Ask him.
- Python 3.15.3 works only by its full path (under `AppData\Roaming\uv\python`); Pillow and ffmpeg are not installed. Make the .jpg copies with PowerShell's System.Drawing or with Godot, and install nothing.
- Use the `.cmd` tools. Set the engine first: `$env:GODOT = (Resolve-Path '.\.godot\bin\Godot_v4.7.2-stable_win64_console.exe').Path`
- P1 to P5 change nothing: no commits, no imports, no settings, no asset files. If a run touches `assets\*.import`, put only those files back with `git checkout -- <that file>`, after checking the maker didn't change them.
- Read-only jobs may also use the throwaway copy `C:\Dev\nta-before-1cc1280`, never the game folder, for test edits.
- Results go in `C:\Dev\nta-look\<job>\`, then a copy to `G:\My Drive\Neon-theft-auto-reviews\<job>\`. **Not** into `Neon-theft-auto-assets`: `sync_assets Pull` would copy pictures from there into the game.
- For every picture folder also make `.jpg` copies (quality 85, same size), because the cloud reads those faster.
- Report in five lines or fewer: what ran, pass or fail, the numbers, what looked wrong, where the files are.

## Tonight (both PC sessions may take these without asking, Will's yes 2026-12-23 2:35 AM)

Read this file again with `git fetch` and `git show origin/main:docs/PC_JOBS.md` after each job, because more will be added.

**Limits on every job below:** no installing, no deleting, no pushing, no pulling, no sign-ups or paying, nothing in the waterfall files, and the PC agent changes no game files. If a job needs a choice from Will, write it in your report and go on with the next one.

**One at a time on the machine.** Timed tests are worthless while Blender or another Godot runs. Before you start Godot, Blender or a download, read `C:\Dev\nta-look\TURN.txt`:
- If it says `FREE`, or its time is more than 60 minutes old, write `BUSY <your session name> <job> <time>` and start.
- When you finish, write `FREE <your session name> <time>`. The speed session goes first when both wait.
- If the file isn't there, make it.

**Taking a file out of `main` without pulling:** from `C:\Dev\Neon-theft-auto`, run `git fetch`, then `cmd /c "git show origin/main:<path> > <target>"`. PowerShell's own `>` changes the file's encoding and breaks it.

| Job | Who | What | Uses the machine | Needs Will |
|---|---|---|---|---|
| D1 | DX12 session | What each of the 17 cars costs, the 12 kept out of traffic first | about 5 min, timed | no |
| D2 | DX12 session | Two quick tests: walkers, and what freezes the chase | timed | no |
| D4 | DX12 session | What the walls' and ground's three-way picture reading costs | about 10 min, timed | no |
| D3 | DX12 session | The light traffic cars: speed with and without, and pictures side by side | about 20 min, timed, after A1 | no |
| D5 | DX12 session | The new streets: speed with and without, and pictures in the real game | about 25 min, timed | no |
| SND-A | PC agent | Fetch about 220 free recordings | download only, no game | no |
| V1 | PC agent | Speak the characters' lines in the new made-up voices | long, keeps the processor busy, not timed | he said yes at 3:27 AM to this one install |
| A1 | PC agent | Light traffic versions of Will's own cars, made with Blender into a separate folder | about 8 min, not timed | no |
| A2 | PC agent | Free ground pictures from ambientCG and Poly Haven | download only | no |
| A3 | PC agent | Free wall pictures from the same two sites | download only | no |

**Order.** One line at a time from the top; skip a line whose turn hasn't come and come back to it.
1. DX12 session: finish timing sky reflections, glow, sharpening and edge smoothing.
2. PC agent: the backup of Will's 38 models, then SND-A, then A1 (8 minutes). A2 and A3 only download, so they may run beside anything that isn't timed.
3. DX12 session: D5 (streets), then D4, then D3.
4. PC agent: V1. It takes hours, so write `BUSY` again every 30 minutes. When the DX12 session has a timed job waiting, stop V1 after the line it's speaking, write `FREE`, and start it again after: it goes on where it stopped.
5. DX12 session: D1, D2 in between.
If something in lines 1 to 3 is stuck for more than 20 minutes, V1 goes first.

### D1. What each car costs (DX12 session)

Will wants more traffic and parked cars. Traffic uses 4 of his cars today. The other 12 are kept out by `TEXTURE_HEAVY_IDS` in `modules/traffic/traffic_director.gd`. In the cloud one BMW E34 cost 138 draws with its sun shadow and a Celica 219, so draws are the suspect, not only picture memory.

1. In your throwaway copy (`C:\Dev\nta-before-1cc1280`), take `tests/traffic_cost.gd` and `tests/traffic_cost.tscn` out of `origin/main`.
2. `$env:COST_OUT='C:\Dev\nta-look\D1'; & $env:GODOT --windowed --resolution 1600x900 --path C:\Dev\nta-before-1cc1280 res://tests/traffic_cost.tscn 2>&1 | Tee-Object C:\Dev\nta-look\D1.log`
3. Run it twice. The second run has warm shaders and counts.

Proof: `TRAFFIC_COST PASS: 17 cars` and a picture of each car. Report the table, and which cars look broken in their picture. No car goes into traffic from this job: a light version comes first (A1).

### D2. Two tests that name Downtown's cost (DX12 session)

In the throwaway copy, chase on Medium (`tools\fps_gate.cmd -Quality medium -Police chase`), each twice with and twice without, taken in turn:

1. **Walkers:** in `core/ai/pedestrian_manager.gd` set `CITY_MODELS` to `{"nathan": 1.0}`. `vip_suit` costs 78,492 triangles and 11 draws, `nathan` 21,506 and 1.
2. **Traffic:** in `core/autoload/settings_manager.gd` line 30, set `traffic_density` to `0.0` against today's `0.30` (the gate uses that default, about 7 cars). Report the difference in draws, average and slowest 5%.
3. **Freezes:** read `pipeline compiles` on each `FPS_GATE spike` line. If draw or specialization goes up in that frame, a material is being compiled and belongs in `shader_prewarmer.gd`. If not, it is the police car being built and belongs in the pool that fills while loading.

Proof: every `FPS_GATE` line saved in `C:\Dev\nta-look\D2\`. Put the throwaway copy back as it was afterwards.

### D4. Walls and ground: what reading each picture three times costs (DX12 session)

Most world materials read every picture three times (`uv1_triplanar`, "triplanar"), nine reads per pixel. Task 1.3 of the look plan replaces that with three. Before anyone builds on it, we need to know what there is to win.

1. In the throwaway copy only: find them with `grep -rn "uv1_triplanar = true" scripts core modules`, note the files, and set those lines to `false`. The picture will look wrong. That's fine, only the time counts.
2. Same view and settings as your four timings (Downtown, Medium, 1080p, calm), graphics card ms, twice with and twice without, in turn.
3. Put the files back.

Proof: graphics ms with and without, both runs. This is the most Task 1.3 could ever save, not what it will save.

### D3. Light traffic cars: speed and looks (DX12 session, after A1)

1. In the throwaway copy: `cmd /c "git show origin/main:docs/superpowers/patches/T1-light-traffic.patch > C:\Dev\nta-look\T1.patch"`, then `git apply --3way C:\Dev\nta-look\T1.patch`.
2. Without the light files the game looks as before, so take the "without" runs first: Medium, traffic at 100% (`traffic_density` 1.0 in `settings_manager.gd` line 30), calm and chase, Downtown and Midtown, twice each.
3. Copy everything from `C:\Dev\nta-look\A1\traffic\` except `.log` files into the throwaway copy's `assets\vehicles\traffic\`, import once (`& $env:GODOT --headless --path C:\Dev\nta-before-1cc1280 --import`), and take the same runs again, in turn with the files moved out and in if there's time.
4. `$env:LC_OUT='C:\Dev\nta-look\D3'; & $env:GODOT --windowed --path C:\Dev\nta-before-1cc1280 res://tests/light_car_picture.tscn`, then once more with `$env:LC_NIGHT='1'` and another folder.

Proof: the `FPS_GATE` lines with and without, the `LIGHT_CAR_PICTURE` lines, and the pictures copied to `Neon-theft-auto-reviews\D3\`. The copies' looks are still being improved, so judge only speed.

### D5. The new streets: speed and pictures (DX12 session)

Two patches are ready: S1 (ground that is as bright as real ground, shade you can see into, street lamps from about 5:45 PM) and S3 (walls and pavements that read each picture once, not three times; meant to look the same and save graphics time).

1. In the throwaway copy: take `docs/superpowers/patches/S1-ground-tone.patch` and `S3-surface-box.patch` out of `origin/main` into `C:\Dev\nta-look\`, then `git apply --3way` S1 first, S3 second. If one doesn't fit, say which file and go on with D4.
2. Speed, Medium, 1080p, calm and chase: with S1 only, then with S1 and S3, in turn, twice each. Graphics card ms Downtown is the number that counts.
3. If `S4-facade.patch` is there too (windows with depth and shop fronts), apply it third and take one more pair of runs with it. Put `signs-menus` boards in only if they're already on the PC; without them the boards are plain.
4. Pictures with all of them, the same sets as P2: `look_review` demo set on Medium, standard set on Medium, and the wet set. Folder `C:\Dev\nta-look\D5\`, copies as `.jpg` to `Neon-theft-auto-reviews\D5\`. These are what Will looks at in the morning, so they matter most: do them even if the timings are late.

Proof: the `FPS_GATE` lines and the picture folders. Report anything that is still nearly black at midday (the PC agent found the coast buildings nearly black).

### SND-A. Fetch the free recordings (PC agent)

About 220 small files, 200 MB. No account, nothing to install, never the game folder. Not timed, so it may run beside other work that isn't timed.

1. Take `tools/sounds/get_sounds.ps1` and `tools/sounds/sound_sources.tsv` out of `origin/main` into `C:\Dev\nta-look\sounds\`.
2. `powershell -NoProfile -ExecutionPolicy Bypass -File C:\Dev\nta-look\sounds\get_sounds.ps1`
3. If it stops halfway, run the same line again: it skips what it has. If a site refuses, the script leaves that site alone; do the same.

It reads each page's licence before downloading and skips the file if the licence changed. Proof: the last line says `SOUNDS: 21x here, x missing`, and `Neon-theft-auto-reviews\audio\` holds `sounds_01.zip` onward and `report.txt`. S132 and S137 have no free copy and are listed as missing.

### V1. The new voices (PC agent)

Will said yes to this at 3:27 AM: Python 3.12 through uv, `qwen-tts` and `soundfile` in their own folder, and one voice model, about 5.5 GB in all. Nothing beyond that. The tool's second model (about 4.5 GB more) is **not** covered.

1. Make `C:\Dev\nta-voice-lab`. Check 12 GB free on C:. Take `tools/voice_lab/voice_lab.py` and `tools/voice_lab/cast.json` out of `origin/main` into it. Take `cast.json` again each time you start: characters may be added.
2. `uv venv --python 3.12 C:\Dev\nta-voice-lab\.venv`, then `uv pip install --python C:\Dev\nta-voice-lab\.venv\Scripts\python.exe qwen-tts soundfile`.
3. `$env:HF_HOME='C:\Dev\nta-voice-lab\models'`, then run `voice_lab.py cast.json C:\Dev\nta-look\V1` with that python.
4. It speaks every character once, then a second take of each, and stops by itself if the first line takes more than 12 minutes. It skips lines it has already made.
5. Copy `V1_all.zip` (small, holds everything so far) to `Neon-theft-auto-reviews\V1\` after the first take, whenever you stop it, and at the end. The wav files too, at the end.

Proof: the number of wav files and `times.tsv`.

### A1. Light versions of Will's own cars (PC agent)

The game draws a traffic car with its full showroom model: seats, engine bay and 4 to 57 materials. This job makes a second, light copy of each car next to the original. Tested in the cloud on 10 of the cars: 6 or 7 draws instead of 21 to 171, and any paint colour.

1. `cmd /c "git show origin/main:tools/blender/make_traffic_cars.py > C:\Dev\nta-look\make_traffic_cars.py"`
2. `& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup -P C:\Dev\nta-look\make_traffic_cars.py -- --all C:\Dev\Neon-theft-auto C:\Dev\nta-look\A1\traffic`
3. It only reads the game folder. Everything it writes goes to `A1\traffic`: four `.glb`, two `.png` and a `.log` per car.
4. Copy `A1\traffic` to `G:\My Drive\Neon-theft-auto-reviews\A1\traffic\`.

Proof: `TRAFFIC CARS: 16 made, 0 failed`. If one fails, copy the last ten lines of its `.log` into the report and go on.

### A2. Ground pictures (PC agent)

All CC0 (public domain), no account needed. Only from these pages, with the page's own download button or link. On each page read the licence line first: if it no longer says CC0, skip it and say so. If a site refuses, skip it and say so, and don't look for the file anywhere else.

| ID | Page | Take |
|---|---|---|
| T01 | https://ambientcg.com/view?id=Asphalt020L | 2K-JPG zip |
| T02 | https://polyhaven.com/a/asphalt_04 | JPG 2K: Diffuse, nor_gl, Rough |
| T03 | https://ambientcg.com/view?id=PavingStones128 | 2K-JPG zip |
| T04 | https://ambientcg.com/view?id=Grass005 | 2K-JPG zip |
| T10 | https://polyhaven.com/a/shell_floor_01 | JPG 1K: Diffuse, nor_gl, Rough |
| T11 | https://ambientcg.com/view?id=AsphaltDamageSet001 | 2K-JPG zip |
| T12 | https://ambientcg.com/view?id=ManholeCover009 | 1K-JPG zip |

Save each in `C:\Dev\nta-look\downloads\<ID>\`, unzip it there, and add `source.txt` with the page address, the licence words and today's date. Then copy only the colour, OpenGL normal (`NormalGL` or `nor_gl`), roughness, opacity and AO pictures to `G:\My Drive\Neon-theft-auto-reviews\A2\<ID>\`.

Proof: a list of file names, sizes in pixels, and the licence line of each page.

### A3. Wall pictures (PC agent)

Same rules and folders as A2, copies to `...\A3\<ID>\`.

| ID | Page | Take |
|---|---|---|
| T05 | https://polyhaven.com/a/white_stucco_02 | JPG 2K: Diffuse, nor_gl, Rough |
| T06 | https://polyhaven.com/a/concrete_wall_008 | JPG 1K: Diffuse, nor_gl, Rough |
| T07 | https://polyhaven.com/a/brick_wall_09 | JPG 1K: Diffuse, nor_gl, Rough |
| T08 | https://polyhaven.com/a/corrugated_iron_02 | JPG 1K: nor_gl, Rough, AO |
| T09 | https://ambientcg.com/view?id=Facade023B | 2K-JPG zip |
| T09 | https://ambientcg.com/view?id=OfficeCeiling002 | 1K-JPG zip |
| T09 | https://ambientcg.com/view?id=Carpet012 | 1K-JPG zip |
| T13 | https://ambientcg.com/view?id=Leaking003 | 1K-JPG zip |
| T14 | https://polyhaven.com/a/clay_roof_tiles_02 | JPG 1K: Diffuse, nor_gl, Rough |
| T15 | https://ambientcg.com/view?id=Gravel023 | 1K-JPG zip |
| T16 | https://polyhaven.com/a/wood_planks_grey | JPG 1K: Diffuse, nor_gl, Rough |
| T17 | https://ambientcg.com/view?id=Terrazzo019L | 1K-JPG zip |

Proof: as A2.

## Before approval: look and measure

| Job | What | Game window | Needs Will | Before his yes |
|---|---|---|---|---|
| P1 | Which tools work there | no | no | yes |
| P2 | "Before" pictures | yes | only to leave the PC alone | yes |
| P3 | Speed today | yes | only to leave the PC alone | yes |
| P4 | Close-ups of people, player and every vehicle | yes | no | yes |
| P5 | Lists of what art is really there | no | no | yes |

### P1. Which tools work there

1. `git status -sb`, `git log -1 --oneline`, and whether any Godot or Blender is running (`Get-Process *godot*,*blender* -ErrorAction SilentlyContinue`).
2. `.\tools\check.cmd` (skip if the maker is running Godot).
3. Versions: Godot, Blender (`& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --version`), Python, Node, Git.
4. Graphics chip by exact name: `Get-CimInstance Win32_VideoController | Select Name, DriverVersion, AdapterRAM`. The speed rule needs it.
5. Free space on C:, and whether `G:\My Drive` is there.
6. Can PowerShell reach these addresses? Only test, download nothing: `polyhaven.com`, `ambientcg.com`, `sketchfab.com`, `freesound.org`, `github.com`.

Proof: a short text file `P1\tools.txt`.

### P2. "Before" pictures

These exact views are the ones used for every "after" picture, so don't change them.

1. The demo route, eight views, four lights each (5:30 PM, 5:54 PM, 6:18 PM, haze). The camera positions are in `tests/look_review.gd` (`DEMO_VIEWS`) and are also written to `review.json`:
   - `.\tools\look_review.cmd -Quality medium -Set demo -OutDir C:\Dev\nta-look\P2\medium-demo`
   - `.\tools\look_review.cmd -Quality low -Set demo -OutDir C:\Dev\nta-look\P2\low-demo`
2. The city by day, dusk, night and wet night:
   - `.\tools\look_review.cmd -Quality medium -Set standard -OutDir C:\Dev\nta-look\P2\medium-standard`
   - `.\tools\look_review.cmd -Quality low -Set standard -OutDir C:\Dev\nta-look\P2\low-standard`
3. The demo route at night, dry and wet, plus walls, shops and ground close up. This one has no `.cmd` yet:

```powershell
$env:SNAP_DIR = 'C:\Dev\nta-look\P2\medium-night-close'; New-Item -ItemType Directory -Force $env:SNAP_DIR | Out-Null
$env:LOOK_QUALITY = 'medium'
$views = @(
 @('plaza','13,2.2,21','1,1.2,4','55'), @('avenue','4,3,40','3,1.5,130','58'),
 @('boulevard','6,3,220','5,1.5,320','58'), @('crossroads','140,4,322','170,0.5,345','58'),
 @('carwash','150,4,590','175,1,548','55'), @('coast','390,4,670','475,0.5,720','55'),
 @('jetty','455,3,735','480,0.3,752','55'))
$shots = @()
foreach ($v in $views) {
  $shots += "$($v[0])_night|$($v[1])|$($v[2])|$($v[3])|22.5|clear|0.06"
  $shots += "$($v[0])_wet|$($v[1])|$($v[2])|$($v[3])|22.5|rain|0.88" }
$close = @(
 @('close_bank','-22,1.7,-6','-30,3,-22','50'), @('close_plaza_ground','6,1.6,20','4,0,14','55'),
 @('close_sidewalk','9.5,1.6,14','9.5,0.2,4','55'), @('close_garage','18,1.7,30','34,4,30','55'),
 @('close_apexi','-22,1.7,18','-36,3,26','55'), @('avenue_walls','8,1.7,60','20,8,80','60'),
 @('close_road','2,1.2,40','2,0,30','60'), @('skyline_day','9,5,22','16,20,-17','63'))
foreach ($v in $close) { $shots += "$($v[0])|$($v[1])|$($v[2])|$($v[3])|17.5|clear|0.0" }
$env:LOOK_SHOTS = $shots -join ';'
& $env:GODOT --windowed --resolution 1920x1080 --path $PWD res://tests/look_shot.tscn 2>&1 | Tee-Object "$env:SNAP_DIR\run.log"
```

   Then the same block once more with `low` in place of `medium` in both places.

Proof: `LOOK_REVIEW PASS` four times and `LOOK_SHOT PASS` twice, all PNGs present, `review.json` and `run.log` copied too. If a close-up looks at the inside of a wall, keep it, say which, and move the eye 3 m towards the road for one extra picture named `<name>_b`.

### P3. Speed today (owner: "Game quality with DX12 fix", the PC agent never runs this one)

The PC must be quiet: no other Godot or Blender, and the PC agent waits until this is done. Run each of the first three twice, alternating.

1. `.\tools\fps_gate.cmd -Quality low`
2. `.\tools\fps_gate.cmd -Quality medium`
3. `.\tools\fps_gate.cmd -Quality medium -Res 1920x1080 -Police chase`
4. Where Downtown's time goes, once: `& $env:GODOT --windowed --resolution 1920x1080 --path $PWD res://tests/fps_gate.tscn -- --gate-quality=medium --gate-res=1920x1080 --gate-breakdown 2>&1 | Tee-Object C:\Dev\nta-look\P3\breakdown.log`

Proof: every `FPS_GATE` line saved per run. Report the four spots as average, slowest 5% and draws, and the five most expensive parts from the breakdown.

### P4. Close-ups of people, player and vehicles

1. `$env:SNAP_DIR='C:\Dev\nta-look\P4'; New-Item -ItemType Directory -Force $env:SNAP_DIR; & $env:GODOT --windowed --path $PWD res://tests/character_review.tscn` gives `player.png` and `motions.png`.
2. `$env:MODEL_SHOTS='C:\Dev\nta-look\P4\vehicles'; New-Item -ItemType Directory -Force $env:MODEL_SHOTS; & $env:GODOT --windowed --path $PWD res://tests/model_check.tscn` gives a picture of every vehicle. Clear the variable afterwards: `Remove-Item Env:MODEL_SHOTS`.

Proof: both commands end with exit code 0 (say so if not), and list any vehicle that looks broken, with one line each.

### P5. Lists of what art is really there

1. `python tools\check_assets.py > C:\Dev\nta-look\P5\check_assets.txt`
2. Size of each folder two levels under `assets`, biggest first, to `P5\sizes.txt`.
3. Copy `C:\Dev\nta-models.tsv` (the list of his own model library) to `P5\`. It may already hold better versions of things we would download.
4. File list with sizes and dates of `C:\Dev\Coastal-Models`, two levels deep, to `P5\coastal.txt`.
5. `.\tools\sync_assets.cmd Push -DryRun > C:\Dev\nta-look\P5\not_in_drive.txt` to see which art has no copy in Drive. Only the dry run. If anything is listed, tell the main chat: Will decides on the real push.

Proof: five files in `P5\`.

## After approval: build jobs

Added once the lists are checked. The cloud does the model cutting, skeleton work and code; the PC does downloads from sites the cloud can't reach, imports, pictures and speed runs.
