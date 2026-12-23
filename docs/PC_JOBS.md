# Jobs for Will's PC

Lead dev's file. Version 3, 2026-12-23 07:40Z. In the repo as docs/PC_JOBS.md; the newest one is always on main. For the PC agent (P3 is for the session "Game quality with DX12 fix"), handed out one at a time by the main chat, in this order. Each job stands on its own.
Jobs P1 to P5 only look and measure, so they may run before Will approves the plan. The build jobs (B1 on) are added when the three helpers' lists are checked, and none of them starts before his yes.

## House rules for every job

- Folder: `C:\Dev\Neon-theft-auto`, branch `main`. Read AGENTS.md, then the top of HANDOFF.md, then tools\TOOLKIT.md.
- **Will's model maker (Antigravity, another AI tool) is at work on the Edge of the World waterfall and may have unsaved changes in this folder.** Never stash, reset, switch branch, clean or overwrite. Run `git status -sb` and `git log -1 --oneline` first and write both down. Pull only when the folder has no changes and the maker isn't running; otherwise measure what is there and say so.
- One Godot at a time, no Godot editor open, laptop on its charger, nothing heavy running. If the maker is running Godot or Blender, don't take timings: tell the main chat and do a job that needs no timing.
- Never close Will's programs. Ask him.
- Python 3.15.3 works only by its full path (under `AppData\Roaming\uv\python`); Pillow and ffmpeg are not installed. Make the .jpg copies with PowerShell's System.Drawing or with Godot, and install nothing.
- Use the `.cmd` tools. Set the engine first: `$env:GODOT = (Resolve-Path '.\.godot\bin\Godot_v4.7.2-stable_win64_console.exe').Path`
- P1 to P5 change nothing: no commits, no imports, no settings, no asset files. If a run touches `assets\*.import`, put only those files back with `git checkout -- <that file>`, after checking the maker didn't change them.
- Results go in `C:\Dev\nta-look\<job>\`, then a copy to `G:\My Drive\Neon-theft-auto-reviews\<job>\`. **Not** into `Neon-theft-auto-assets`: `sync_assets Pull` would copy pictures from there into the game.
- For every picture folder also make `.jpg` copies (quality 85, same size), because the cloud reads those faster.
- Report in five lines or fewer: what ran, pass or fail, the numbers, what looked wrong, where the files are.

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

5. Two quick tests that name Downtown's cost, in the throwaway copy `C:\Dev\nta-before-1cc1280` only, chase on Medium, each once with and once without:
   - Walkers: in `core/ai/pedestrian_manager.gd` set `CITY_MODELS` to `{"nathan": 1.0}`. The `vip_suit` walker costs 78,492 triangles and 11 draws, `nathan` 21,506 and 1.
   - Freezes: read `pipeline compiles` on each `FPS_GATE spike` line. If draw or specialization goes up in that frame, a material is being compiled, and it belongs in `shader_prewarmer.gd`. If not, it is the police car or officer being built, and it belongs in the pool that fills while loading.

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
