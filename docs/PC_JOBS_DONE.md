# PC jobs, the old list (closed 2026-12-23)

Kept as a record. **Nothing here is open:** what was left of D7, D8 and D9 is one job now, F1 in [PC_JOBS.md](PC_JOBS.md).


Lead dev's file. Version 26, 2026-12-23 12:32Z. The newest one is always on `main`. Each job stands on its own.

**Now: one session on the PC, the speed session ("Game quality with DX12 fix"). Will, 6:27 AM: three agents in total.** It takes every open job below, also where a job still says PC agent. The PC agent has finished its list (SAFE1, CAR-A, V1, V2, A4, SND-E), thank you, and stands down: it looks at this page no more.
1. **D7 go**, as soon as the game is closed and nothing else runs. Will said yes to the pictures at 6:32 AM. `B2-city.patch` is new since 7 AM: the paving is solid now and slopes down to the roads. **Then D8 in the same sitting,** if D7 passes, **with the `B3-traffic.patch` of 12:30Z or newer:** the one before could stop the game when the sun cast a badged car's shadow.
2. **CAR-B** (a minute of copying) together with D7, not before. If the PC agent did it already, skip it.
3. **CRED1** later, when there's usage to spare. No batch waits for it.
No looking at this page in between: Will or the main chat says when.

**After D7:** one batch at a time, listed in `docs/BATCHES.md` with patches, art and tests. None starts before its own "go" here.

Every speed run uses full traffic: take the newest `tests/fps_gate.gd` from `main`, it forces 100% and prints the number of cars at each spot. Will's settings file is never touched. Nobody starts a speed run beside the voices.

## House rules for every job

- Folder: `C:\Dev\Neon-theft-auto`, branch `main`. Read AGENTS.md, then the top of HANDOFF.md, then tools\TOOLKIT.md.
- **Will's model maker (Antigravity, another AI tool) is at work on the Edge of the World waterfall and may have unsaved changes in this folder.** Never stash, reset, switch branch, clean or overwrite. Run `git status -sb` and `git log -1 --oneline` first and write both down. Pull only when the folder has no changes and the maker isn't running; otherwise measure what is there and say so.
- One Godot at a time, no Godot editor open, laptop on its charger, nothing heavy running. If the maker is running Godot or Blender, don't take timings: tell the main chat and do a job that needs no timing.
- Never close Will's programs. Ask him.
- **Nobody empties, cleans or tidies `build\`.** The player's model reads its 13 pictures from `build\peter_backup\textures\` until batch 2 is in. Without them he turns white.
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

**New speed law (Will, 3:37 to 3:40 AM; LEAD_DEV.md):** Low on his laptop is the only speed pass or fail. Medium and up are never a reason to stop or to run again. So: one Low run per batch, no with-and-without pairs, nothing twice unless Low fails.

| Job | Who | What | Uses the machine | Needs Will |
|---|---|---|---|---|
| D8 | Speed session | **Right after D7, once it has passed.** Traffic, parked cars, funny names and plates: one Low run, pictures, tests | about 40 min, 10 of them Blender | he said yes at 6:32 AM |
| CAR-B | Speed session | **With D7.** Copy two of the game's car files to Drive in small parts, so the cloud can look at their raised badge letters. Copies only | a minute, not timed | no |
| CRED1 | Speed session | **Later.** Write down where Will's downloaded models came from and who made them. Reads only | about 3 minutes, not timed | no |
| SAFE1 | PC agent | Done 6:18 AM: all 13 pictures the same in all three places | | |
| CAR-A | PC agent | Done 6:18 AM: all four originals are 4 to 17 times bigger than the game's files | | |
| D7 | Speed session | **Go.** Will said yes to the pictures. Everything it needs is on `main`. The city batch: one Low run, pictures, tests | about 20 min | he said yes at 6:32 AM |
| V1 | PC agent | Done 6:18 AM: 86 recordings, both takes of all 43 | | Will listens |
| A4 | PC agent | Done 5:19 AM: 16 made, 0 failed. They're made once more in batch 3, with our own badges and the four repaired cars | | |
| SND-E | PC agent | Done 6:18 AM: 7 of 7 | | |
| V2 | PC agent | Done 6:20 AM: both takes | | Will listens |

**Done:** D2, D3, D5, D6, TT1, AUD1, SND-A1, SND-D, P1, P2, P3, P4, P5, the backup of Will's 38 models, A1, A2, A3, SND-A, D4 (reading pictures three times costs only about 0.25 ms Downtown). **Closed:** D1, because the light copies answer it.

**Order:** see the top of this file. Pictures for Will come before every number.

**Every job uses the new `tests/fps_gate.gd`:** take it out of `origin/main` into the throwaway copy first.

### D8. Traffic, parked cars, funny names and plates (speed session, right after "D7 passed", same sitting)

**Will said yes to both batches at 6:32 AM.** Batch 3 is one file too, `docs/superpowers/patches/B3-traffic.patch`, on top of D7's: more cars on the road for less work, 40 parked cars, street colours, funny names on the screen, our own badges and plates. Real burnouts aren't in it, they wait until he has driven one. Only the throwaway copy, never the game folder.

1. **Before you put it in:** `godot --path . res://tests/traffic_load.tscn` with `$env:LOAD_LEVEL = "low"`. Keep the lines.
2. `git apply --3way` the file.
3. **Badges.** `docs/superpowers/patches/art/b3/vehicle_badges.png` from `origin/main` to `assets\vehicles\badges\` in the throwaway copy (a picture: `git show` through `cmd /c`). The other 48 are painted from the cars' own pictures, so they aren't in the repo. Make them there, with the voice program's Python, which only reads the cars:
   `& C:\Dev\nta-voice-lab\.venv\Scripts\python.exe tools\vehicles\make_badges.py` in the throwaway copy. It needs Pillow and numpy. **If one is missing, install nothing:** stop here and say so. Good: 49 `.png` files. Then `git diff --stat assets/vehicles/badges/vehicle_badges.json`: write down whether it changed, and put it back with `git checkout`.
4. **Light cars,** about 10 minutes, with the maker from this patch: `& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup -P tools\blender\make_traffic_cars.py -- --all . C:\Dev\nta-look\A5\traffic`. Good: `16 made, 0 failed`. In the throwaway copy take the old `.glb` and `.png` out of `assets\vehicles\traffic\`, put these in, leave every `.import` file. Import twice.
5. **First, in a window:** `godot --path . res://tests/badge_shadow_draw.tscn`. It draws every badged vehicle in the sun with its shadow, from 2 to 120 m, under a minute. It must end with `PASS badge_shadow_draw`. If the game stops instead, the last line names the vehicle: end D8 there and report it. Then `.\tools\check.cmd -Area cars,traffic`. `traffic_light_car_audit` and `vehicle_badges_audit` must run and pass, not SKIP.
6. `traffic_load` again, as in step 1. Scripts and physics with 10 and with 24 cars must not cost more than before.
7. **One Low run,** as in D7, same pass mark, memory and long frames written down.
8. **Pictures,** Low and Medium, 1 PM and 9:30 PM: South Beach and Downtown with cars on the road and at the kerb, and the back of two parked cars from 3 m, so the plate can be read. Then `light_car_picture` with `$env:LC_CARS = "bmw_e34,porsche_911_930,toyota_ae86"`: is the light E34's headlight glass plain white in the game too? Are there raised letters with a real name left on the 930 and the AE86?
9. Two minutes by hand on Low: take a parked car, take one out of traffic. It keeps its colour, the screen shows the funny name, nothing jumps or stutters when a light car turns into the full one, nobody is stuck at a red light for good.

The Hilux, E30, Tesla and Maybach still wear real names and stay out of the light traffic: their repaired bodies come later as a small extra.

Proof as in D7, folder `Neon-theft-auto-reviews\D8\`. Then "D8 passed" or what failed.

**When both have passed:** the lead dev puts them on `main` one after the other, then "Into the game folder" below.

### Into the game folder (standing step, speed session)

**Will said yes at 7:29 AM, for every batch from now on: it goes in by itself once its Low run has passed. Nobody asks him again.** The lead dev puts the batch on `main` first and writes "Bring in: <batch>" in the line at the top.

1. The game and the Godot editor are closed. If not, wait; never close them for him.
2. Copy every file that will be replaced (art and settings, not the ones Git keeps) to `C:\Dev\nta-look\originals\<batch>\`, same folders, and compare the copies.
3. `git status` first: anything of his that isn't on `main` stays, stop and say what it is. Then `git pull --ff-only`.
4. The batch's art from the throwaway copy, exactly the files its job names. Import twice. `git checkout --` on `.import` files that the import changed.
5. `.\tools\check.cmd` with the batch's areas, then start the game once: he stands there in his clothes, the city is there, close it. His settings and saves are not touched.
6. Report: which files were replaced, where the copies are, what the tests said.

### CAR-B. Copies of two of the game's cars (speed session, with D7)

The Porsche 930 and the AE86 are too big to fetch whole from Drive. The cloud needs them once, to find raised letters with a real name on them. Copies only, nothing in the game folder changes.

```powershell
$out = 'G:\My Drive\Neon-theft-auto-reviews\M18\cars'
New-Item -ItemType Directory -Force $out | Out-Null
foreach ($id in 'porsche_911_930','toyota_ae86') {
  $f = "C:\Dev\Neon-theft-auto\assets\vehicles\cars\$id\body.glb"
  $b = [IO.File]::ReadAllBytes($f); $n = 8MB; $k = 0
  for ($i = 0; $i -lt $b.Length; $i += $n) {
    $len = [Math]::Min($n, $b.Length - $i); $p = New-Object byte[] $len
    [Array]::Copy($b, $i, $p, 0, $len)
    [IO.File]::WriteAllBytes(("{0}\{1}.part{2:d2}" -f $out, $id, $k), $p); $k++
  }
  "{0} : {1} bytes, {2} parts, sha256 {3}" -f $id, $b.Length, $k, (Get-FileHash -LiteralPath $f).Hash | Add-Content "$out\list.txt"
}
Get-Content "$out\list.txt"
```

Proof: `list.txt`, once Drive shows the parts as uploaded.

### CRED1. Who made the models (speed session, later)

The game's credits need the page, artist and licence of each model. They are often still in the files as they were downloaded. **Reads only the model library, no other folder, and opens no web page.**

```powershell
$lib = "$env:USERPROFILE\Desktop\Raw Game 3D models"
$out = 'G:\My Drive\Neon-theft-auto-reviews\CRED1'
New-Item -ItemType Directory -Force $out | Out-Null
$all = Get-ChildItem -LiteralPath $lib -Recurse -File -ErrorAction SilentlyContinue
$cut = $lib.Length + 1
$r = @('== papers in the library')
foreach ($f in $all | Where-Object { $_.Name -match 'licen|readme|credit|attrib|source|author|copyright' -and $_.Extension -match '^\.(txt|md|url|html?|rtf|json|pdf)$' }) {
  $r += '--- ' + $f.FullName.Substring($cut)
  if ($f.Extension -ne '.pdf' -and $f.Length -lt 20KB) { $r += (Get-Content -LiteralPath $f.FullName -Raw) }
}
$r += '== names written inside model files'
foreach ($f in $all | Where-Object { $_.Extension -match '^\.(glb|gltf)$' }) {
  try {
    if ($f.Extension -eq '.gltf') { $j = Get-Content -LiteralPath $f.FullName -Raw }
    else {
      $st = [IO.File]::OpenRead($f.FullName); $h = New-Object byte[] 20; [void]$st.Read($h, 0, 20)
      $n = [BitConverter]::ToInt32($h, 12); $b = New-Object byte[] $n; $got = 0
      while ($got -lt $n) { $x = $st.Read($b, $got, $n - $got); if ($x -le 0) { break }; $got += $x }
      $st.Close(); $j = [Text.Encoding]::UTF8.GetString($b)
    }
    if ($j -match '"asset"\s*:\s*(\{(?:[^{}]|\{[^{}]*\})*\})') { $a = $Matches[1]; if ($a -match 'extras|copyright') { $r += $f.FullName.Substring($cut) + ' ' + $a } }
  } catch { $r += $f.FullName.Substring($cut) + ' could not be read' }
}
$r += '== where Windows says a file was downloaded (address without what stands after ?)'
foreach ($f in $all) {
  $z = Get-Content -LiteralPath $f.FullName -Stream Zone.Identifier -ErrorAction SilentlyContinue
  if ($z) { $u = $z | Where-Object { $_ -match '^(HostUrl|ReferrerUrl)=' } | ForEach-Object { ($_ -split '\?')[0] }; if ($u) { $r += $f.FullName.Substring($cut) + ' ' + ($u -join ' ') } }
}
$r += '== every folder and packed file, by name'
$r += Get-ChildItem -LiteralPath $lib -Recurse -Directory | ForEach-Object { $_.FullName.Substring($cut) }
$r += $all | Where-Object { $_.Extension -match '^\.(zip|rar|7z|fbx|blend|obj|usdz)$' } | ForEach-Object { $_.FullName.Substring($cut) }
$r | Set-Content "$out\sources.txt" -Encoding utf8
"$($all.Count) files looked at, $($r.Count) lines"
```

Proof: the last line, and `sources.txt` in Drive. If a step stumbles, mend the script and say what you changed. Nothing in the library is moved, renamed or deleted.

### SAFE1. The player's pictures, copied to safety (PC agent, first)

Since commit `fa43df3` (2026-12-20) `assets\characters\peter\scene.gltf` reads its 13 pictures from `build\peter_backup\textures\`, and Git ignores `build\`. All 13 names are also in Drive (`Neon-theft-auto-assets\characters\peter\textures\`, from 2026-12-18), so nothing is lost today. This makes sure they're the same pictures. **Copy only: delete nothing, overwrite nothing, change nothing in Git.**

1. Copy the whole folder `build\peter_backup\` to `C:\Dev\nta-look\originals\peter_backup\` and to `G:\My Drive\Neon-theft-auto-backups\peter_backup\`. If a folder of that name is there already, use `peter_backup_2`.
2. SHA256 of the 13 `MI_1036510_*.png` in four places: `build\peter_backup\textures`, both copies, and `assets\characters\peter\textures`. The first three must match.
3. If a picture is missing in `assets\characters\peter\textures\`, copy it there from `build\peter_backup\textures\`. If one is there but different, leave both and write its name in the report.

Proof: `C:\Dev\nta-look\SAFE1\hashes.txt`, and one line: how many of 13 match in each place.

### CAR-A. Copies of four car originals (PC agent, right after SAFE1)

For the Hilux, E30, Tesla and Maybach, which our own shrinking step damaged (plan 6.1). Reads and copies only: no Godot, no Blender, nothing changed in the game folder or in Will's library, nothing installed or moved. The cutting, the checks and the pictures for Will are done in the cloud from these copies.

1. Paste this in PowerShell, whole:

```powershell
$lib = "$env:USERPROFILE\Desktop\Raw Game 3D models"
$out = 'G:\My Drive\Neon-theft-auto-reviews\M17'
New-Item -ItemType Directory -Force "$out\cars" | Out-Null
$ids = 'toyota_hilux','bmw_m3_e30','tesla_model_3','mercedes_maybach_2022'
# what there is: every model file with one of the names, anywhere in the library
Get-ChildItem -LiteralPath $lib -Recurse -File -ErrorAction SilentlyContinue |
  Where-Object { $_.FullName -match 'hilux|e30|tesla|maybach' -and $_.Extension -match 'glb|gltf|bin|fbx|obj|blend|zip|usdz' } |
  Select-Object FullName, Length, LastWriteTime | Format-Table -AutoSize -Wrap | Out-String -Width 300 |
  Set-Content "$out\list.txt" -Encoding utf8
foreach ($id in $ids) {
  $f = "$lib\vehicles\cars\$id\body.glb"
  if (-not (Test-Path -LiteralPath $f)) { "$id : no body.glb in the library" | Add-Content "$out\list.txt"; continue }
  $b = [IO.File]::ReadAllBytes($f); $n = 8MB; $k = 0
  for ($i = 0; $i -lt $b.Length; $i += $n) {
    $len = [Math]::Min($n, $b.Length - $i); $p = New-Object byte[] $len
    [Array]::Copy($b, $i, $p, 0, $len)
    [IO.File]::WriteAllBytes(("{0}\cars\{1}.part{2:d2}" -f $out, $id, $k), $p); $k++
  }
  "{0} : {1} bytes, {2} parts, sha256 {3}" -f $id, $b.Length, $k, (Get-FileHash -LiteralPath $f).Hash | Add-Content "$out\list.txt"
}
Get-Content "$out\list.txt"
```

2. **Is it really the car from before the cut?** It is when `list.txt` shows a clearly bigger file than the game's:
   Hilux 6,278,416 bytes, E30 6,630,844, Tesla 2,692,860, Maybach 5,181,500. If a file has exactly the game's size, the
   library was overwritten too: then copy that car's biggest other file from the list instead (same loop, other `$f`; with a
   `.gltf`, its `.bin` and pictures too), most likely in `OG Models`.
3. Wait until Drive shows the files as uploaded. Report: the text of `list.txt`.

Spare way, no hurry: Drive still keeps the older `body.glb` of all four from December 2 (right click, Manage versions).
Drive drops old versions 30 days after a new one, so about January 18.

### TT1. Is there a trash truck on the PC? (done)

Will wants the dumpster to match "the trash truck". It isn't in the files on GitHub, and Drive seems to hold only the wheels of a model called `civil_garbage_truck`.

1. Look for files and folders whose name contains `garbage`, `trash`, `refuse`, `waste` or `dumpster` under `C:\Dev\Neon-theft-auto\assets`, `C:\Dev\Coastal-Models` and the model library listed in `C:\Dev\nta-models.tsv` (search that list as text too). Names only, change nothing.
2. For each model found: full path, size, date. If there is a picture beside it, or its own texture picture, copy that. Otherwise, when it's your turn on the machine, one picture of the model from the front corner with Blender in the background.
3. Everything to `C:\Dev\nta-look\TT1\` and `Neon-theft-auto-reviews\TT1\`.

Proof: `TT1\found.txt`, even if it only says that nothing was found and where you looked.

### D2. What freezes the chase (done)

A freeze is felt on every level, so this one still counts. In the throwaway copy: `tools\fps_gate.cmd -Quality low -Police chase`, once.

Read `pipeline compiles` on each `FPS_GATE spike` line. If draw or specialization goes up in that frame, a material is being compiled and belongs in `shader_prewarmer.gd`. If not, it is the police car being built and belongs in the pool that fills while loading.

Proof: the `FPS_GATE` lines, and one sentence on what each freeze over 33 ms was.

### D3. Light traffic cars: one Low run and pictures (done)

1. In the throwaway copy: take `docs/superpowers/patches/T1-light-traffic.patch` out of `origin/main`, `git apply --3way` it on top of D5's patches. Copy everything from `C:\Dev\nta-look\A1\traffic\` except `.log` files into its `assets\vehicles\traffic\`, and import once.
2. One Low run, calm, with traffic at 100% (`traffic_density` 1.0 in `settings_manager.gd` line 30). One Medium run the same way, for the record.
3. `$env:LC_OUT='C:\Dev\nta-look\D3'; & $env:GODOT --windowed --path C:\Dev\nta-before-1cc1280 res://tests/light_car_picture.tscn`, then once more with `$env:LC_NIGHT='1'` and another folder.

Proof: the `FPS_GATE` lines, the `LIGHT_CAR_PICTURE` lines, and the pictures in `Neon-theft-auto-reviews\D3\`. The traffic builder is making better copies tonight, so judge the speed, not yet the looks.

### D5. The new streets, walls and shop fronts, in the real game (done)

These are the pictures Will opens first in the morning. In the cloud they look like a different city, but only his PC has the real art. By 13:00Z (8 AM his time).

1. In the throwaway copy: take these out of `origin/main` (`docs/superpowers/patches/`) into `C:\Dev\nta-look\` and apply them in this order with `git apply --3way`: `S1-ground-tone.patch` (new since 08:40Z, don't use an older copy), `S3-surface-box.patch`, `S4-facade.patch`. If one doesn't fit, say which file, and take the pictures with the rest.
2. Make `assets\textures\signs\` in the throwaway copy and put `docs/superpowers/patches/art/shop_boards.png` and `shop_boards.json` in it (these are pictures: use `git show` through `cmd /c` as above, never PowerShell's own `>`). Import once.
3. New shaders for the prewarmer list, in the throwaway copy only: `shaders/surface_box.gdshader`, `surface_box_low.gdshader`, `facade.gdshader`, `facade_low.gdshader`.
4. **Pictures,** the same sets as P2: `look_review` demo set on Medium, standard set on Medium, and the wet set. Use the `_b` versions of `close_bank` and `avenue_walls`, where the player isn't in the way. Then three more by hand or with the same tool: a shop front on the avenue from the pavement at eye height at 6 PM, the same at 9 PM, and from across the street at 1 PM. Folder `C:\Dev\nta-look\D5\`, `.jpg` copies to `Neon-theft-auto-reviews\D5\`.
5. **Speed:** one Low run, calm. One Medium run at 1080p, for the record.

6. **New at 09:05Z.** The picture tool waited only 12 frames after jumping from night to noon, so buildings in a daylight picture right after a night one can come out black. That is the tool, not the game. Take `S1b-night-and-rain.patch` and `S1c-low-fronts-and-picture-tool.patch` out of `origin/main`, apply them on top (S1c repairs the tool: it waits 40 frames), and take these again: the daylight close-ups that followed a night picture, `shops_1pm_across`, and the standard set's noon views of the coast. No second speed run.
7. **Look at one thing on Low while you're there:** the bank front and the Salt-Spray car wash front from 25 m and 50 m. S1c keeps them whole up to 65 m; before, they swapped to a torn far version at 22 m. One picture of each. The Textures helper owns that repair, so don't make a second one.

Look for, and say if you see it: anything nearly black at midday; fine dots in the shadow on walls that the sun only grazes; signs upside down or cut; a pale stripe along the kerb in the rain.

Proof: the picture folders and the `FPS_GATE` lines.

### SND-A. Fetch the free recordings (PC agent)

About 220 small files, 200 MB. No account, nothing to install, never the game folder. Not timed, so it may run beside other work that isn't timed.

1. Take `tools/sounds/get_sounds.ps1` and `tools/sounds/sound_sources.tsv` out of `origin/main` into `C:\Dev\nta-look\sounds\`.
2. `powershell -NoProfile -ExecutionPolicy Bypass -File C:\Dev\nta-look\sounds\get_sounds.ps1`
3. If it stops halfway, run the same line again: it skips what it has. If a site refuses, the script leaves that site alone; do the same.

It reads each page's licence before downloading and skips the file if the licence changed. Proof: the last line says `SOUNDS: 21x here, x missing`, and `Neon-theft-auto-reviews\audio\` holds `sounds_01.zip` onward and `report.txt`. S132 and S137 have no free copy and are listed as missing.

### SND-A1. The recordings for Will's ten samples, first (PC agent, about a minute)

Will gets ten sounds to play this morning, and SND-A only copies to Drive when all 220 are in. This copies just these 33, most of them already on the PC; what is missing it fetches the usual way. Not while SND-A itself is running, and not during a speed run. It may run beside the voices.

`powershell -NoProfile -ExecutionPolicy Bypass -File C:\Dev\nta-look\sounds\get_sounds.ps1 -Only S007,S008,S009,S010,S047,S048,S049,S050,S051,S052,S053,S054,S055,S089,S090,S091,S092,S093,S094,S095,S096,S097,S098,S099,S100,S103,S104,S105,S106,S107,S108,S114,S115 -DriveOut "G:\My Drive\Neon-theft-auto-reviews\audio\first-ten"`

The separate Drive folder matters: SND-A's own zips stay as they are. Proof: the last line says `SOUNDS: 33 here, 0 missing`, and that folder holds `sounds_01.zip` and `report.txt`. Then go on with SND-A.

### D6. New menus and brighter streets, before they go on `main` (done)

Will, 4:17 AM: "Yes to all", to the new menus and the brighter streets. This is the one check in between.

1. Bring the throwaway copy to today's `main` (`4a9f1d3` or newer): copy code, scenes, shaders and tests over, leave its `assets` folder alone. Take the older patches off.
2. From `origin/main`, `docs/superpowers/patches/`, in this order with `git apply --3way`: `S1-ground-tone.patch`, `UI1-menus.patch`, `S1c-low-fronts-and-picture-tool.patch`. Nothing else. Import once.
3. `tools\check.cmd`, then `tools\check.cmd -Scene res://tests/menu_look_audit.tscn` and `-Scene res://tests/coastal_models_audit.tscn`.
4. **One Low run, calm.** Pass: 58 or more on average and 20 ms or less for the slowest 5%, all four spots.
5. **Pictures** with the real art, on Low and on Medium: the pause menu open at the plaza at 9:30 PM, settings, the map, the speed shop menu (`tests/ui_shot.tscn` takes them: set `SNAP_DIR` to the folder and `UI_BACK` to one of D5's plaza pictures), and `plaza_start` and `close_road` at 1 PM and 6:18 PM.
6. **Two minutes by hand,** with a pad if one is connected, otherwise the keyboard: pause, walk through every page, change the graphics quality and back, close, open the map, close. Say if anything sticks, jumps or can't be reached.

Proof: the `FPS_GATE` lines, the three test results, the pictures in `Neon-theft-auto-reviews\D6\`, one line on step 6. Then say **"D6 passed"** or what failed. Don't push it yourself: the lead dev puts both on `main`.

### D7. The city batch, before it goes on `main` (speed session)

Batch 2 is one file this time, `docs/superpowers/patches/B2-city.patch`: walls and shop fronts, Manhattan, South Beach, Palm Beach, fire escapes and clay roofs, brighter lamps, wet kerbs, shop fronts whole at any distance, the better button at shop counters, walkers who don't run back through traffic. Only the throwaway copy, never the game folder.

1. Bring the throwaway copy to today's `main` (its `assets` folder stays), then `git apply --3way` that one file. It also points the player's model at its own picture folder, so he must wear his clothes and not be white: look at him first.
2. Seven art files from `docs/superpowers/patches/art/b2/` in `origin/main` (pictures: `git show` through `cmd /c`, never PowerShell's own `>`):

| File there | Goes to, in the throwaway copy |
|---|---|
| `shop_boards.png`, `shop_letters.png`, `blade_signs.png` | `assets\textures\signs\` |
| `city_bits.glb` | `assets\props_world\` |
| `city_bits_albedo.png`, `city_bits_normal.png`, `city_bits_orm.png` | `assets\textures\city_bits\`, named `albedo.png`, `normal.png`, `orm.png` |

   Import once. The `.import` files come with the patch and must stay as they are.
3. `.\tools\check.cmd -Area city,graphics`, then `-Scene` for `interact_button_audit`, `pedestrian_crossing_audit` and the five that need the real art and could not run in the cloud: `coastal_models_audit`, `solid_scenery_audit`, `solid_scenery_low_audit`, `street_furniture_audit`, `roadside_look_audit`.
4. **One Low run, calm,** nothing else on the machine: `fps_gate` as in D6, full traffic. Pass: 58 or more on average, 20 ms or less for the slowest 5%, all four spots. Write down picture memory and all memory too, any frame over 33 ms, **and how long the game takes to load, before and after this patch:** the paving's new edges are about 1,800 more solid pieces (800 on Low) and cost 0.3 to 0.6 s of loading in the cloud.
5. **Pictures** with the real art, on Low and on Medium, with `tests/look_shot.tscn`. Set `$env:SNAP_DIR`, `$env:LOOK_QUALITY` and this, for each hour 13.0, 18.3 and 21.5 (write the hour where HH stands):

```
$env:LOOK_SHOTS = "midtown|-86.5,1.7,-368.5|-76.2,7,-387.9|66|HH|clear|0;midtown_2|1.7,1.7,-464.5|16,8,-448|66|HH|clear|0;downtown|33,1.7,-9.5|52,12,-18|66|HH|clear|0;downtown_2|-38,1.7,98.5|-58,9,99|66|HH|clear|0;palm_beach|-597,1.7,-49|-609,3.6,-37|66|HH|clear|0;south_beach|487,1.7,445|475,5.5,458|66|HH|clear|0;south_beach_2|476,1.7,524|467,6,536|66|HH|clear|0"
```

   If a wall fills a picture, step back and take it again. Then the bank from across the street with `look_review` (`close_road` at 1 PM and 9:30 PM): its front must be whole. And one wet kerb at 9:30 PM.
6. Two minutes by hand on Low: drive from Downtown to South Beach. **Downtown, roll slowly off the avenue onto the paving in three places, and walk along the paving close to the road:** the car must not stop or hop, the feet must stand on the paving. Say if a wall flickers, a piece pops in close by, or the game stutters. Then the Corner Market, with the pad if one is connected: on the shop side of the counter the button must offer browsing, at the till the robbery.

Proof: the `FPS_GATE` lines, the test results, the pictures in `Neon-theft-auto-reviews\D7\`. Then "D7 passed" or what failed. The lead dev puts it on `main`.

### AUD1. Try the faster test runner once (done)

Will asked for tests that don't waste time. In the cloud all 90 now take 3 minutes. The same change for `tools/check.ps1` is written but was never run on Windows.

1. In the throwaway copy: `git apply` the patch `docs/superpowers/patches/CHECK1-fast-tests.patch` from `origin/main`, on `main` 09:40Z or newer.
2. `.\tools\check.cmd -Area saves` (4 tests), then `.\tools\check.cmd -Area cars,traffic`. Write down the seconds of each and every line that isn't a pass.
3. The five tests that only work with the real art, because they were changed: `coastal_models_audit`, `street_furniture_audit`, `solid_scenery_audit`, `solid_scenery_low_audit`, `roadside_look_audit`, each with `-Scene`. They must say PASS there, not SKIP.
4. If a test fails, run that one alone with `-Scene` and say whether it still fails.

Proof: both commands end by themselves, and the save folder of the real game has not changed. Don't touch the real game folder.

### SND-D. Fetch the boat shop's recordings (done)

29 files (shop and fishing), about 20 MB, a few minutes. Download only: no account, no payment, nothing to install, no game file touched.

1. Take `tools/sounds/sound_sources_boat_shop.tsv` out of `origin/main` into `C:\Dev\nta-look\sounds\`.
2. `powershell -NoProfile -ExecutionPolicy Bypass -File C:\Dev\nta-look\sounds\get_sounds.ps1 -List C:\Dev\nta-look\sounds\sound_sources_boat_shop.tsv -DriveOut "G:\My Drive\Neon-theft-auto-reviews\audio\boat-shop"`

The separate Drive folder matters: without it the zips of SND-A would be replaced. Proof: the last line says `SOUNDS: 29 here, 0 missing`, and that folder holds `sounds_01.zip` and `report.txt`.

### SND-E. Fetch the toys' recordings (PC agent, tiny, any time)

7 files, about 3 MB, all CC0, for the toys Will picked. Same script and rules as SND-D.

1. `cmd /c "git show origin/main:docs/superpowers/patches/sound_sources_toys.tsv > C:\Dev\nta-look\sounds\sound_sources_toys.tsv"`
2. `powershell -NoProfile -ExecutionPolicy Bypass -File C:\Dev\nta-look\sounds\get_sounds.ps1 -List C:\Dev\nta-look\sounds\sound_sources_toys.tsv -DriveOut "G:\My Drive\Neon-theft-auto-reviews\audio\toys"`

Proof: the last line of the script and the number of files.

### V1. The new voices (PC agent)

Will said yes to this at 3:27 AM: Python 3.12 through uv, `qwen-tts` and `soundfile` in their own folder, and one voice model, about 5.5 GB in all. Nothing beyond that. The tool's second model (about 4.5 GB more) is **not** covered.

1. Make `C:\Dev\nta-voice-lab`. Check 12 GB free on C:. Take `tools/voice_lab/voice_lab.py` and `tools/voice_lab/cast.json` out of `origin/main` into it. Take `cast.json` again each time you start: characters may be added.
2. `uv venv --python 3.12 C:\Dev\nta-voice-lab\.venv`, then `uv pip install --python C:\Dev\nta-voice-lab\.venv\Scripts\python.exe qwen-tts soundfile`.
3. `$env:HF_HOME='C:\Dev\nta-voice-lab\models'`, then run `voice_lab.py cast.json C:\Dev\nta-look\V1` with that python.
4. It speaks every character once, then a second take of each, and stops by itself if the first line takes more than 12 minutes. It skips lines it has already made.
5. Copy `V1_all.zip` (small, holds everything so far) to `Neon-theft-auto-reviews\V1\` after the first take, whenever you stop it, and at the end. The wav files too, at the end.

Proof: the number of wav files and `times.tsv`.

### V2. One more voice, for the boat shop (PC agent, straight after V1)

Same program and same voice model as V1, nothing to install or download.

1. Take `tools/voice_lab/cast_2.json` out of `origin/main` into `C:\Dev\nta-voice-lab`.
2. With `HF_HOME` set as in V1: `voice_lab.py cast_2.json C:\Dev\nta-look\V2 --limit-min 40`. It needs its own `V2` folder, or it overwrites V1's times.
3. Copy `V1_all.zip` from the **V2** folder to `Neon-theft-auto-reviews\V1\` under the name `V2_all.zip`, so it doesn't land on V1's zip.

Proof: `boat_shop_1.wav`, `boat_shop_2.wav`, `times.tsv`.

### A4. The light cars once more, with the newest maker (PC agent)

A1 made them with the first maker. The new one keeps each car's own outline and colours, gives four cars a relief picture, and lets only paint take a new colour. The cars from A1 don't fit the new code (T1), so this comes before the speed run of the traffic batch.

1. `cmd /c "git show origin/main:docs/superpowers/patches/make_traffic_cars_new.py > C:\Dev\nta-look\make_traffic_cars_new.py"`
2. `& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup -P C:\Dev\nta-look\make_traffic_cars_new.py -- --all C:\Dev\Neon-theft-auto C:\Dev\nta-look\A4\traffic`
3. It only reads the game folder. A new folder, A1's stays as it is. Copy `A4\traffic` to `G:\My Drive\Neon-theft-auto-reviews\A4\traffic\`.

Proof: the last line, `TRAFFIC CARS: ... made, 0 failed`, and how many `_normal.png` files there are. If one car fails, copy the last ten lines of its `.log` into the report and go on.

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

---

# F1, closed 23 December, 8:08 PM

Kept as a record, nothing here is open. The steps for installing into the game folder stand below, F2.5.

**F1's result (23 December, 6:08 PM):** Low passes at all four spots, 59.9 to 60.0 FPS, slowest 5% at 17.5 to 17.7 ms, one frame over 33 ms. Memory 2,190 MB of 3,000. Loading 27.7 s, it was 24.7 s with the city alone. 121 of 125 tests passed. What the lead dev found in the rest:

| F1 said | What it was |
|---|---|
| Full Hilux and E30 without our names and plates | **A real fault, mended.** On Low the game leaves small parts out by name when a car has four or more of them, and `own_badges` has "badge" in it. New check in `vehicle_badges_audit`, seen failing first |
| `ped_hold_audit`: umbrella too low on 15 women and one man | The test was wrong. It wanted a man's height for everyone. The umbrella hangs as far above their heads as above a man's |
| `pedestrian_crossing_audit`: people cross mid-block | The test was wrong. The walker had run from a car and was on his way to the nearest kerb, as he should. The test now leaves him out and checks that he's off the road within 12 s |
| `roadside_look_audit`: no sign behind the car wash | The test was wrong. The sign hangs there; the test looked for it by name, and the engine renames the second of two |
| `traffic_light_car_audit`: the full model isn't let go | The test was too quick. A model still being read is let go once it has been read. The test now waits up to 5 s for that |

## F1. Everything Will approved, in one sitting

**Will has said yes to all of it.** The city (streets, walls, shop fronts; it passed its own Low run this morning), traffic with funny names, badges and plates, four repaired cars, new people, swimming, his own clothes, Knot My Boat and the fishing, road signs and billboards, shop insides, the graphics levels and tower offices, leafy trees Downtown, funny gun names, the sounds. Burnouts and voices are **not** in it.

Start every PowerShell with this:

```powershell
$game = 'C:\Dev\Neon-theft-auto'; $copy = 'C:\Dev\nta-before-1cc1280'; $out = 'C:\Dev\nta-look\F1'
$env:GODOT = "$game\.godot\bin\Godot_v4.7.2-stable_win64_console.exe"
$py = 'C:\Dev\nta-voice-lab\.venv\Scripts\python.exe'
$bl = 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe'
$drive = 'G:\My Drive\Neon-theft-auto-art-D9'
Set-Location $copy
```

### 1. Look, and save what is there

- `New-Item -ItemType Directory -Force $out, C:\Dev\nta-look\tools, C:\Dev\nta-look\originals`
- The session before you left its picture tools in a temp folder. Copy them out before Windows empties it: `Copy-Item "$env:LOCALAPPDATA\Temp\claude\s\211757512811\scratchpad\tools\*" C:\Dev\nta-look\tools -Recurse`. `shot2.sh` (Git Bash) takes pictures of the running game. If the folder is gone, use `tests/look_shot.tscn`, see step 10.
- In the game folder only: `git status -sb`, `git log -1 --oneline`. Write both down, change nothing.
- In the copy: `git remote -v` must show the Neon-theft-auto repo. Then keep its present state: `git status -sb`, and `cmd /c "git diff HEAD --binary > C:\Dev\nta-look\F1\copy-before.patch"`.
- The art: `$drive` must hold 50 pieces (`rest.00` to `rest.07`, `people.00` to `people.41`), `tars.txt` and `list.txt`. Not all there yet: do steps 2 to 4, then look again.

### 2. The copy on today's `main`, with the city and the traffic

```powershell
git fetch origin; git checkout -f --detach origin/main; git status -sb
function Add-Batch($n) { git apply --3way --whitespace=nowarn "docs\superpowers\patches\$n.patch"; if ($LASTEXITCODE) { "FAILED $n" } else { git add -A; git -c user.name=F1 -c user.email=f1@local commit -qm $n; "$n is in: $(git rev-parse --short HEAD)" } }
Add-Batch B2-city; Add-Batch B3-traffic
```

The copy's art stays where it is, Git doesn't know it. If `git status` lists files that nobody knows (`??`) after the checkout, move them to `$out\left-over\`, then add the batches. Write down the number behind each batch: with it you can go back to any point. A batch that doesn't fit: stop and report the line it names.

The city's own art is in the copy since this morning's job. Check that these seven are there, and take a missing one from `docs\superpowers\patches\art\b2\`: `shop_boards.png`, `shop_letters.png`, `blade_signs.png` in `assets\textures\signs\`; `city_bits.glb` in `assets\props_world\`; `albedo.png`, `normal.png`, `orm.png` in `assets\textures\city_bits\` (there they are called `city_bits_albedo.png` and so on).

### 3. Badges (a minute)

- `New-Item -ItemType Directory -Force assets\vehicles\badges; Copy-Item docs\superpowers\patches\art\b3\vehicle_badges.png assets\vehicles\badges\`
- `& $py tools\vehicles\make_badges.py`. It paints the other 48 from the cars' own pictures. Good: 49 `.png` files in that folder. If it lacks Pillow or numpy, install nothing: stop and report.
- `git diff --stat assets/vehicles/badges/vehicle_badges.json`: write down whether it changed, then `git checkout -- assets/vehicles/badges/vehicle_badges.json`.

### 4. Light cars for traffic (about 10 minutes)

- `& $bl -b --factory-startup -P tools\blender\make_traffic_cars.py -- --all . "$out\traffic" | Select-String 'FAILED|TRAFFIC CARS'`. Good: `16 made, 0 failed`.
- Move the old `.glb` and `.png` files of `assets\vehicles\traffic\` to `$out\traffic-old\` and copy the new ones in. Leave every `.import` file.

### 5. All the other batches

```powershell
'B3b-four-cars','B4-people','B4b-boat-shop','B5-signs','B8-shop-insides','B9-levels','B10-trees-guns','B6-sound' | ForEach-Object { Add-Batch $_ }
```

This order matters. Nothing is imported yet.

### 6. The art from Drive

```powershell
Copy-Item "$drive\*" $out; Set-Location $out
foreach ($t in 'rest','people') { $p = (Get-ChildItem "$t.??" | Sort-Object Name | ForEach-Object Name) -join '+'; cmd /c "copy /b $p $t.tgz" | Out-Null }
Get-Content tars.txt; Get-FileHash rest.tgz, people.tgz | Format-List Hash, Path
New-Item -ItemType Directory -Force art | Out-Null; tar -xzf rest.tgz -C art; tar -xzf people.tgz -C art
$bad = Get-Content list.txt | Where-Object { $h, $f = $_ -split '\s+\*?', 2; (Get-FileHash "art\$f").Hash -ne $h }; "wrong files: $(@($bad).Count) of 308"; Set-Location $copy
```

Both hashes must match `tars.txt` and no file may be wrong. Then:
- Five files replace older ones: `assets\textures\props\billboard_atlas.png`, `assets\props_world\rooftop_billboard.glb`, `assets\textures\buildings\interior_atlas.png`, and in `assets\props_env\` `prop_city_collection_vol1_Dumpster_shader_baseColor.png` and `street_dumpster_open_dumpster_body_baseColor.png`. Copy the old ones to `$out\copy-originals\` in the same folders.
- `Copy-Item "$out\art\assets\*" assets -Recurse -Force`. `sounds_built` stays where it is, for step 8.

### 7. The four repaired cars (4 to 8 minutes)

They're built from Will's own library, which is only read:

```powershell
$lib = "$env:USERPROFILE\Desktop\Raw Game 3D models\vehicles\cars"
& $py tools\vehicles\four_cars.py $lib "--blender=$bl" --check
& $py tools\vehicles\four_cars.py $lib "--blender=$bl"
```

Good: `FOUR CARS: 4 made, 0 failed`. What it replaces is kept in `C:\Dev\nta-before-1cc1280_before_four_cars`. If it says the badge table is NEW, that table fits the new bodies: keep it with `git add assets/vehicles/badges/vehicle_badges.json; git -c user.name=F1 -c user.email=f1@local commit -qm badge-table`, copy it to `$out` and say so in the report, because it has to go on `main` too. This command never ran on Windows before. **If it stops:** keep its log, go on without these four, and say so: `git revert --no-edit <number of B3b-four-cars>` (with the same `-c user.name=F1 -c user.email=f1@local`), put back any file it had already kept in that folder, and run step 3 again.

### 8. The sounds

200 files, cut and listened to already. First with `--dry-run` at the end, then without:

```powershell
& $bl -b --factory-startup -P tools\sounds\build_sounds.py -- --out "$out\art\sounds_built" --install . --backup "$out\sounds-before" --dry-run
```

Will's 19 vehicle recordings (car, bike, boat, heli and plane loops, exhaust pops, turbo) must not be in its list. If one is, stop.

### 9. Import and test

- `Remove-Item .godot\global_script_class_cache.cfg -ErrorAction SilentlyContinue`, then `& $env:GODOT --headless --path . --import` **twice**, then `git checkout -- "*.import"`, then once more. A crash in the first one is known with so many new files: run it again.
- In a window: `& $env:GODOT --path . res://tests/badge_shadow_draw.tscn`. It draws every badged vehicle in the sun and must end with `PASS badge_shadow_draw`. If the game stops instead, the last line names the vehicle: report that and stop.
- `.\tools\check.cmd -Audit`: all tests. In the cloud all pass except those that need the real art, so here those must say PASS, not SKIP: `street_furniture_audit` (it failed this morning because it didn't see the new paving, that is mended), `coastal_models_audit`, `solid_scenery_audit`, `solid_scenery_low_audit`, `roadside_look_audit`, `vehicle_badges_audit`, `traffic_light_car_audit`, `repaired_cars_audit`.
- Run a failed test once more alone: `.\tools\check.cmd -Scene res://tests/<name>.tscn -TimeoutSec 240`. `parked_spots_audit` can miss by one car that hasn't quite come to rest, and `npc_perf_audit` measures real time: both pass alone.

### 10. One Low run, then pictures

- **Speed:** `.\tools\fps_gate.cmd` (Low, 1600x900, full traffic, no police, four spots, about 2 minutes). **Pass: 58 or more on average and 20 ms or less for the slowest 5% (p95) at all four spots.** Keep every `FPS_GATE` line. Also write down frames over 33 ms, picture memory, all memory (3,000 MB at most) and how long the game takes to load.
- **If it fails,** find the batch that costs it, by halves. Go back with `git checkout -f --detach <number>` to the state after `B4-people`; if that passes, after `B5-signs` or `B9-levels`, and so on; if it fails, after `B3-traffic`. After each jump remove the class cache and import as in step 9. Going back below `B3b-four-cars` also needs the files back from `..._before_four_cars`. At most four runs. Name the batch, and take only what passes from there on. **The city stays in whatever happens: its own run passed.**
- **Pictures** on Low and on Medium, one per view: a clerk at a counter, Just Steve in Knot My Boat, Downtown at 1 PM with walkers, South Beach at 1 PM with the beach people, parked cars from behind so a plate can be read, a digital billboard at 9:30 PM, an old paper billboard at 3 PM, tower windows at 9:30 PM, the four repaired cars, the gun store's menu with a gun picked. `tests/look_shot.tscn` takes any view: `SNAP_DIR` is the folder, `LOOK_QUALITY` is `low` or `medium`, and `LOOK_SHOTS` is for example:

```powershell
$env:SNAP_DIR = "$out\pictures\low"; $env:LOOK_QUALITY = 'low'
$env:LOOK_SHOTS = 'downtown|33,1.7,-9.5|52,12,-18|66|13|clear|0;downtown_night|-38,1.7,98.5|-58,9,99|66|21.5|clear|0;south_beach|487,1.7,445|475,5.5,458|66|13|clear|0'
& $env:GODOT --path . res://tests/look_shot.tscn
```

  Each is `name|eye x,y,z|target x,y,z|angle|hour|weather|wetness`, heights in metres above the ground. If a wall fills it, step back.
- **Two cars with raised letters:** `$env:LC_CARS = 'bmw_e34,porsche_911_930,toyota_ae86'; $env:LC_OUT = "$out\pictures\cars"; & $env:GODOT --path . res://tests/light_car_picture.tscn`. Look only for this: is a real maker's name still readable on the 930 or the AE86, and where? Is the E34's headlight glass plain white?
- Make `.jpg` copies (quality 85, same size, with PowerShell's System.Drawing) and put them with the `FPS_GATE` lines and the list of tests in `G:\My Drive\Neon-theft-auto-reviews\F1\`. Never in `Neon-theft-auto-assets`.

### 11. Five minutes by hand, on Low

Say only what is wrong.
- Drive from Downtown to South Beach. Roll off the avenue onto the paving and walk along it near the road: no stop, no hop, feet on the ground.
- Take a parked car, take one out of traffic: it keeps its colour, the screen shows the funny name, nothing jumps.
- Drive into the Service Bay and out. Walk to the till in the pawn shop. Open the gun store: names and lines fit.
- Swim out and climb out of the water. In Knot My Boat, fish once, with the pad if one is connected: does the pull feel right?
- One billboard Downtown at night. Signs read the right way round from both sides. Nobody pops up close to you.

**Then report "F1 passed", or what failed,** in ten lines or fewer: the four Low results, tests that didn't pass, what looked wrong, what was left out, where the pictures are. Stop there. The lead dev puts what passed on `main`, and you're told when that is done.

### 11b. The mends, in the copy (done)

1. In the copy: `git status -sb` and keep anything of yours that isn't on `main`. Then `git fetch origin; git checkout -f --detach origin/main`. The art stays where it is. `Remove-Item .godot\global_script_class_cache.cfg -ErrorAction SilentlyContinue`, import once, `git checkout -- "*.import"`.
2. `git status -sb` must be clean: the badge table on `main` is yours. **Don't run `make_badges.py`, `four_cars.py` or `badge_shadow_draw` again.**
3. These five, each with `-Scene res://tests/<name>.tscn -TimeoutSec 240`: `ped_hold_audit`, `pedestrian_crossing_audit`, `roadside_look_audit`, `traffic_light_car_audit`, `vehicle_badges_audit`.
4. `$env:LC_CARS = 'toyota_hilux,bmw_m3_e30'` with `light_car_picture` as in step 10, on Low: the full cars on the left must wear our names and plates now. One look at the back picture of each.
5. If a test still fails or a plate is missing: say which, and go on with step 12 all the same. It spoils nothing in his game.

### 12. Into the game folder (done, 7:22 PM; kept as the steps for the next install)

Will's standing yes, 7:29 AM, and tonight, 6:22 PM: "have them finish this up on my PC". **Bring in** at the top of this page names the batches: go.

1. The game and the Godot editor are closed. If not, wait. Never close them for him.
2. **First** `git status -sb` in the game folder, before any art is touched. Anything there that isn't on `main` stays: stop and say what it is.
3. `$keep = 'C:\Dev\nta-look\originals\F1'` (a new folder name for every install). List every art file that is new or different in the copy: compare `$copy\assets` with `$game\assets` by hash, `.import` files left out. It may hold only what steps 2 to 8 made or brought: signs, city bits, badges (the 49 pictures and the four cars' own), traffic, the four cars and the Maybach's wheels, people, the player's own clothes, props, shop fittings, boat shop, tower rooms, sounds. **Anything else in that list stays out and goes into the report.** Will's own 19 vehicle recordings always stay out, the jet (`plane_jet_loop.ogg`) too: the names are in `KEEP` at the top of `tools\sounds\build_sounds.py`.
4. *Copy* every file of the game folder that will be replaced to `$keep`, same folders, and compare the copies by hash. The old `body_*.png` pictures of the four cars are copied too, not moved.
5. `git pull --ff-only`, then copy the files of the list from the copy. Before the first import, this block: the settings of his clothes aren't on `main`, and Godot makes a car's pictures again only when the checksum in their `.import` file doesn't fit.

```powershell
$game = 'C:\Dev\Neon-theft-auto'; $out = 'C:\Dev\nta-look\F1'; Set-Location $game
Copy-Item "$out\art\assets\characters\peter\scene_own.gltf.import" assets\characters\peter\
Copy-Item "$out\art\assets\characters\peter\textures_own\*.import" assets\characters\peter\textures_own\
foreach ($c in 'bmw_m3_e30','tesla_model_3','toyota_hilux','mercedes_maybach_2022') {
  Get-ChildItem "assets\vehicles\cars\$c\body_*.png.import" | ForEach-Object {
    $t = [IO.File]::ReadAllText($_.FullName)
    [IO.File]::WriteAllText($_.FullName, ($t -replace '"md5": "\w+"', ('"md5": "' + ('0' * 32) + '"')))
  }
}
```

6. Import twice, `git checkout -- "*.import"`, import once more. Then every `body_*.png.import` on `main` in those four folders has its `body_*.png` beside it: 14, 12, 8 and 2 of them.
7. `.\tools\check.cmd -Audit`. Then start the game once, **never on his own saves**: it goes on with his newest one and saves over it after 30 seconds and on closing. In that one PowerShell window first `$env:APPDATA = 'C:\Dev\nta-look\empty-appdata'` (a new, empty folder), and start the game from there. He stands there in his clothes, the city is there. Close it, close the window. Compare the date of his real `settings.json` and save files before and after: they must be the same.
8. Report which files were replaced, where the old ones are, and what the tests said.

When only code is new on `main` and no art: steps 1, 2, `git pull --ff-only`, one import, `git checkout -- "*.import"`, 7 and 8.

---

# F2, closed 24 December, 10:48 AM: passed

In his game folder on `1d1c596`. Nothing here is open; F2.1 and F2.5 are kept as the steps for bringing in art.

- **Low:** Downtown 115.8 FPS, Midtown 135.1, Estates 120.5, Edge 144.0; the slowest 5% at 12.0 ms or better, nothing over 17 ms. This run wasn't held to the screen's 60, F1's was. Loading 28 to 29 s. Memory 2,580 MB of 3,000, picture memory 1,467 MB.
- **Files:** 115 art files (70 new, 45 replaced); the old ones are in `C:\Dev\nta-look\originals\F2`. Saves, settings and his vehicle recordings unchanged.
- **Two tests failed, both were the tests:** `boat_shop_audit` looked for the bell once, now it looks for up to a second. `street_furniture_audit` counted Will's own stacked crates and boxes as faults, its two limits now allow them.
- **Two tools mended:** `make_shop_fittings.py` stopped on a missing `HIGH`; `build_sounds.py --install` now adds to the list of makers instead of replacing it.

## F2. Everything built since, in one sitting (go)

Will said yes to all of it on 24 December, 4:23 AM: "All in, truck parked" and "Finish all, truck parked". His game folder is at `ba3eb97`; this brings it to today's `main`. The copy first, one Low run, then the game folder. The game is closed for all of it.

```powershell
$game = 'C:\Dev\Neon-theft-auto'; $copy = 'C:\Dev\nta-before-1cc1280'; $out = 'C:\Dev\nta-look\F2'
$env:GODOT = "$game\.godot\bin\Godot_v4.7.2-stable_win64_console.exe"
$bl = 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe'
New-Item -ItemType Directory -Force $out, "$out\kept" | Out-Null
Set-Location $copy; git status -sb; git diff HEAD --binary --output="$out\copy-before.patch"
git fetch origin; git checkout -f --detach origin/main; git log -1 --oneline
```

### F2.1 The art, into the copy

Copy a file to `$out\kept` before it's replaced. Something `MISSING`: go on, and say so in the report.

1. **Corner market** (batch 1), made here: `& $bl -b --factory-startup -P tools\blender\make_shop_fittings.py -- --no-pictures $copy`. Replaces `assets\props_world\shop_fittings.glb`. Good: `corner_market 27400 triangles` and `shop_fittings: OK`.
2. **Streets and walls** (batch 2), from the pictures that are here since the look job: `& $bl -b --factory-startup -P tools\textures\new_photos.py -- C:\Dev\nta-look\downloads $copy "$out\kept\textures"`. It keeps the old ones itself. Good: 29 lines and `new_photos: OK`.
3. **Toy sounds** (batch 8), 12 small cuts from the seven recordings in `C:\Dev\nta-look\sounds` (also in Drive, `Neon-theft-auto-reviews\audio\toys`): `& $bl -b --factory-startup -P tools\sounds\build_sounds.py -- --src C:\Dev\nta-look\sounds --out "$out\sounds_built"`, then `... -- --out "$out\sounds_built" --install $copy --backup "$out\kept\sounds" --dry-run`. The list may name only `ball_bounce`, `vending_`, `drum_knock` and files that are the same already. Then the same without `--dry-run`.
4. **Sharper boards** (batch 10): `Copy-Item docs\superpowers\patches\art\b10\*_4k.png assets\textures\signs\` (two files). They must be there before the game starts.
5. **The other districts and the animals** (batches 4, 5, 6 and 9, 13 files) **and Will's own props with the parked trash truck** (13 files): `docs\superpowers\patches\art\b4\assets\*` and `...\b9\assets\*` over `assets\`. They must go in together with this code. The old ones are kept first. Good: 26 times `True`. Then the second block: Godot takes the pictures out of a new model only when the checksum in their `.import` file doesn't fit. Good: 44 names, or a few more. Without it the cow, the truck and all the props stay white.

```powershell
foreach ($b in 'b4','b9') { $from = "$copy\docs\superpowers\patches\art\$b"
  foreach ($l in Get-Content "$from\list.txt") { $h, $p = $l -split '\s+', 2; $to = Join-Path $copy $p
    if (Test-Path $to) { $k = Join-Path "$out\kept" $p; New-Item -ItemType Directory -Force (Split-Path $k) | Out-Null; Copy-Item $to $k }
    New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null; Copy-Item "$from\$p" $to -Force
    (Get-FileHash $to -Algorithm SHA256).Hash -eq $h } }
foreach ($d in 'immersion','props_world','props_env','wildlife') { Get-ChildItem "assets\$d\*.import" | ForEach-Object {
    $t = [IO.File]::ReadAllText($_.FullName); $src = $_.FullName -replace '\.import$', ''
    if ($t -match '"md5": "\w+"' -and -not (Test-Path $src)) { $_.Name
      [IO.File]::WriteAllText($_.FullName, ($t -replace '"md5": "\w+"', ('"md5": "' + ('0' * 32) + '"'))) } } }
```

Walking (batch 3) has no art.

### F2.2 Import, and the tests the cloud couldn't run

`Remove-Item .godot\global_script_class_cache.cfg -ErrorAction SilentlyContinue`; `& $env:GODOT --headless --path . --import` twice; `git checkout -- "*.import"`; import once more. Then these once: the ones that need the real art. The others passed in the cloud. **If you ran the longer list already, good: don't run anything again.**

```powershell
foreach ($t in 'compile_audit','shop_fittings_audit','vehicle_badges_audit','roadside_look_audit','road_sign_audit','wildlife_pose_audit','street_furniture_audit','solid_scenery_low_audit') {
  .\tools\check.cmd -Scene "res://tests/$t.tscn" -TimeoutSec 240 2>&1 | Select-String 'PASS|FAIL|Assertion failed|SCRIPT ERROR|timed out' }
```

### F2.3 One Low run

`.\tools\fps_gate.cmd` once, laptop on its charger, nothing else running. **Pass: 58 or more on average and 20 ms or less for the slowest 5% at all four spots.** Keep the `FPS_GATE` lines, frames over 33 ms, picture memory, all memory (3,000 MB at most) and the loading seconds.

If it fails, go back by halves with `git checkout -f --detach <number>`, clear the class cache, import, run again, three runs at most: `6893824` (without the other districts, with the old files of point 5 back from `kept`, and without Will's props), `ace31a1` (without the streets and the new light too), `f55d3fd` (without walking and toys too). If it's the districts, the Neon strip is the first place to look. Name the batch that costs it, and stop there.

No runs on Medium or High.

### F2.4 Eight pictures, on Low

One each, `.jpg`, into `G:\My Drive\Neon-theft-auto-reviews\F2\`, with the `FPS_GATE` lines. Say only what is wrong. **Pictures you made already count; make none twice.** What to look for: a prop or animal that is plain white, stands in the ground or hangs in the air, and letters that read backwards.

1. Downtown Plaza at noon. 2. Midtown at a crossing. 3. The Neon strip at 9:30 PM. 4. The harbor containers (32, 344). 5. Will's props by (-72, 416). 6. A cow and a chicken. 7. The trash truck (35.9, -50.4). 8. The full E30 from behind.

### F2.5 Into the game folder, only when F2.3 passed

1. The game and the Godot editor are closed. If not, wait. Never close them for him.
2. `git status -sb` in the game folder. Anything there that isn't on `main` stays: stop and say what it is.
3. `$keep = 'C:\Dev\nta-look\originals\F2'`. List the art that is new or different in the copy: `$copy\assets` against `$game\assets` by hash, without `.import` files. It may hold only what F2.1 made or brought. Anything else stays out and goes into the report. His 19 vehicle recordings and `plane_jet_loop.ogg` always stay out.
4. *Copy* every file that will be replaced to `$keep`, same folders. Copy his whole save folder there too: `$env:APPDATA\Godot\app_userdata\FreeRoam Base World` (only `saves`, `save_profile.json`, `settings.json`, `controls.json`).
5. `git pull --ff-only`, then copy the files of the list. Then the second block of F2.1 point 5 (the `md5` lines), in the game folder.
6. Import twice, `git checkout -- "*.import"`, import once more. **No tests here.**
7. Start the game once, **never on his own saves**: it goes on with the newest one and saves over it. In that one PowerShell window first `$env:APPDATA = 'C:\Dev\nta-look\empty-appdata'`. The city is there: close it.

**Then report "F2 passed", or what failed,** in ten lines or fewer.

---

# F3, closed 24 December, 10:51 AM: done

His game folder is on `8b3eabf`, with Steve's sets and the code for the spoken lines. The practice save lies in `C:\Dev\nta-look\practice`.

## F3. The practice save for Steve's boats (go)

Code only, no art, no tests: they passed in the cloud. If `core\vehicles\car_burnout.gd` isn't in the game folder yet: with the game closed, `git pull --ff-only` and one import.

A save with all five sets done, standing on the South Beach dock by the three boats at 11 AM, so he can try them at once. It isn't in the game: the game gets no new menu, and `docs/` is never part of what players get. It runs with its own `APPDATA`, because a second slot isn't enough: the game goes on with the newest save by itself, and `save_profile.json` is shared by all slots.

1. Make `C:\Dev\nta-look\practice`. Copy `slot_1.json` and `Practice boats.cmd` into it from `docs\superpowers\patches\practice`.
2. Make `C:\Dev\nta-look\practice\appdata\Godot\app_userdata\FreeRoam Base World` and copy his real `settings.json` and `controls.json` into it (copy, never move). In the copied `settings.json` set `module_voice_npc` to `false`.
3. Double-click `Practice boats.cmd` once: he stands on the dock. Close the game. That one start is the whole check.

To load it, Will double-clicks **Practice boats** in that folder. Every start puts the save back as it was. Playing his own game stays as it is. Only one of the two may run at a time.

**Then report "F3 done",** in three lines: also whether `assets\audio\world\cow_01.ogg` is there (it is the boat's horn).

---

# F4 to F7, closed 24 December 2026

## The copy first, once

Before any work of your own is in it: `cmd /c "git diff HEAD --binary > C:\Dev\nta-look\patches\copy-before.patch"` (make the folder), and `cmd /c "git log --oneline HEAD --not --remotes > C:\Dev\nta-look\patches\copy-commits.txt"`. If that second file isn't empty, stop and tell Will: those commits exist only there. Else `git fetch origin; git checkout -f --detach origin/main`. From then on never `checkout -f` there. After every import: `git checkout -- "*.import"`, or the rebase further down refuses to start.

## F7. The burnouts (ready, first)

Code only, no tests: they passed. With the game closed, in the game folder:

1. `git status -sb`. Something there that isn't on `main`: stop and tell Will what it is.
2. Copy `saves`, `save_profile.json`, `settings.json` and `controls.json` from `$env:APPDATA\Godot\app_userdata\FreeRoam Base World` to `C:\Dev\nta-look\originals\F7`.
3. `git pull --ff-only`, then one import: `.\.godot\bin\Godot_v4.7.2-stable_win64_console.exe --headless --path . --import`, then `git checkout -- "*.import"`.

Then Will drives one: stand still, hold gas and brake together, let go of the brake. He doesn't like it: `static var enabled := true` in `core\vehicles\car_burnout.gd` becomes `false`, one line, as a patch.

## F4. Seven voices again (ready)

No download, nothing goes into the game folder.

1. Copy `tools\voice_lab\cast_3.json` from `main` to `C:\Dev\nta-voice-lab`, beside `voice_lab.py` (made there for job V1: the folder has its own Python 3.12 with `qwen-tts`, and the model for this).
2. `$env:HF_HOME = 'C:\Dev\nta-voice-lab\models'`, then with `C:\Dev\nta-voice-lab\.venv\Scripts\python.exe`: `voice_lab.py cast_3.json C:\Dev\nta-look\V3 --limit-min 40`.
3. Copy `V1_all.zip` from the `V3` folder to Drive, `Neon-theft-auto-reviews\voice\V3_all.zip`.

**Done when** both takes of all seven lie in `C:\Dev\nta-look\V3` (14 `.wav` files). Seven voices, one short line each, twice. If a take is a woman where `who` says man, or the other way round, and you can tell, change `_1.wav` to `_2.wav` for it in the copy of `picks.json` you use in F5. If you can't tell, leave take 1.

## F5. The recordings (part A second, part B after F4 and the recorder program)

**Part A: the download.** Will said yes to it on 24 December.

1. Free space on C: at least 15 GB. Less: stop and say so, delete nothing.
2. The model `Qwen/Qwen3-TTS-12Hz-1.7B-Base` (about 4.5 GB, Apache 2.0) into `C:\Dev\nta-voice-lab\models`: `HF_HOME` as in F4, then with the voice program's own python `from huggingface_hub import snapshot_download; snapshot_download("Qwen/Qwen3-TTS-12Hz-1.7B-Base")`. Only this model, nothing else gets installed.
3. `host_zonk_B.wav` and `host_boone_today.wav` from his Drive, `G:\My Drive\Neon-theft-auto-reviews\voice`, into `C:\Dev\nta-look\kept`.

**Part B, when the recorder program is there:** `tools\voice_lab\record_lines.py`, written by Codex in the copy, or from Will's `voice_recorder.patch` (Downloads or `C:\Dev\nta-look\patches`). With the patch: read it first. It may write only in its output folder, delete nothing outside it, download nothing. Then `git apply` it in the copy, never in the game folder.

4. The copy has to be on the newest `main` with the recorder in it: commit there first, then `git fetch origin; git rebase origin/main`. Copy `tools\voice_lab\picks.json` to `C:\Dev\nta-look`, beside the folders `V1`, `V2`, `V3` and `kept`: its paths start there.
5. With `HF_HOME` and the voice folder's python as above, from the copy: `tools\voice_lab\record_lines.py C:\Dev\nta-look\picks.json C:\Dev\nta-look\voices --dry-run`. Good: 296 lines, 44 voices. Then without `--dry-run`, overnight, charger in, nothing else running. It can be stopped and started.
6. Look at `report.tsv`: only the lines with a problem go in your report. `voices.zip` to Drive, `Neon-theft-auto-reviews\voice`.
7. With the game closed: copy the folder `voices` that lies in `C:\Dev\nta-look\voices` to `C:\Dev\Neon-theft-auto\assets\audio\voices` and to the same place in the copy, one import each. Nothing there is replaced, the folder is new.
8. Once, in the copy: `.\tools\check.cmd -Scene res://tests/spoken_lines_audit.tscn`.

**Report** how many files, which lines failed, how long it took.

## F6. The one full test (last: only when Will says the burnouts stay and to go on)

1. The copy on the newest `main` with your own work on top: commit everything first, then `git fetch origin; git rebase origin/main`. Don't use `git checkout -f` here, it throws away what isn't committed. The art is the same as in the game folder since F2.
2. One import, then `.\tools\check.cmd -Audit` **once**. It's the only full run there will be. Never `badge_shadow_draw`.
3. A failure: find out whether the game or the test is wrong. Mend the smaller thing, never weaken a test to make it pass, and run **only that test** again. `street_furniture_audit` was mended on 24 December and needs the real art, so this is its first run since.
4. Commit the mends in the copy.
5. When all pass, Will has said "push" and everything is on `main`: `git pull --ff-only` and one import in the game folder.

**Report:** how many passed, what failed and why, the commit. That commit is the baseline: write it and the result at the top of HANDOFF.md, in the last push.
