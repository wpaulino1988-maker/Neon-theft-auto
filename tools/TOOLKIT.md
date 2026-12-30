# NTA | Windows tools and recovery

Start with the [master plan](../MASTER_PLAN.md). Follow [AGENTS.md](../AGENTS.md) and [asset rules](../.agents/rules/asset-import.md). Use PowerShell in the project root, one agent and one run at a time. Close the interactive Godot editor before checks, import or resource writes. Stop any MCP runtime before starting a wrapper. Run the `.cmd` entry points. The matching PowerShell scripts and `_env.ps1` are internal helpers.

## Start on the existing computer

```powershell
Set-Location 'C:\Dev\Neon-theft-auto'
git status -sb
git log -10 --stat
git diff --stat
.\tools\godot_mcp.cmd --path
$env:GODOT = (Resolve-Path '.\.godot\bin\Godot_v4.8-stable_win64_console.exe').Path
Get-Command git, node, rtk -ErrorAction SilentlyContinue
```

The 4.8 launcher targets the **GUI executable** `.godot\bin\Godot_v4.8-stable_win64.exe`. The check wrappers use the **console executable** in `GODOT`. Keep both files. On a different computer first restore Godot 4.8 and the binary assets. See [recovery](#asset-and-repository-recovery).

## Godot 4.8 and Rust

Keep the 4.7.2 pair for recovery. The QA-004 launcher and MCP use the 4.8 GUI binary. PowerShell prefers the 4.8 console unless an explicit override is supplied. Restart any existing MCP connection before relying on the new version. See the [4.8 comparison](../MASTER_PLAN.md#engine-001-comparison) for the import, headless results and outstanding issues.

Run `tools\ride_frequency.cmd` from a VS 2022 x64 developer prompt for the offline Rust suspension report. It uses the project-local stable MSVC toolchain under `.godot/rust` or a system Rust compiler. It reads stock GEVP defaults and estimates undamped single-wheel natural frequency from sag. It does not measure chassis roll or modify tuning. The game has no Rust runtime dependency.

For a compatibility investigation use `-ShowDiagnostics` with `Invoke-GodotImport` or `tools\check.cmd` to see engine output on completion. For a specific leaking scene use `-VerboseEngine` with `-Scene` to include Godot's resource names. Keep logs private. The wrapper repeats the engine's PASS line with timing. Count each scene once and inspect shutdown messages even on exit 0.

[Shift 1.2](https://store.godotengine.org/asset/kakoii-hito/shift-advanced-vehicle-physics/) provides the frequency-based comparison convention. [Terrain3D 1.1](https://store.godotengine.org/asset/tokisangames/terrain3d/) provides terrain detiling and shader references for GFX-003. Checksum-verified archives are held outside the imported resource tree in `.godot/references`. Keep GEVP and the custom island active until comparisons are reviewed.

## Shared worker setup

All workers can use the host's available plugins, skills and tools within their assignment. Discover capabilities through the current tool catalog and read the relevant skill instructions. For Superpowers, start with using-superpowers. Trace bugs with systematic-debugging, demonstrate the failure before a repair with test-driven-development and inspect fresh evidence with verification-before-completion. Use Plugin Management to check the directory for missing capabilities. No dedicated Godot plugin was listed at the 4.8 setup check.

The lead supplies the task ID, starting revision, allowed paths, expected behavior and existing evidence. Keep one assignment through review. On the PC post questions, blockers and evidence in Shazam as plain messages, never as calls to Claude, Crew or Duet. The master plan remains the only queue. Return read-only findings or an assigned private patch for review. Name any unavailable capability and provide the exact targeted check for the lead. On the PC only Codex runs the engine. Duet's helpers run `tools/audits.sh` in cloud copies, with stand-in art from `tools/cloud_art.py`. Preserve the shared Blender scene, original assets and personal profiles.

## MCP connections

| Tool | What worked here | How to use it in a new client |
| --- | --- | --- |
| Godot MCP, Coding-Solo | A fresh server returned 4.8 stable for this checkout via `get_project_info` | Reconnect stale sessions and confirm the version before use. Use project wrappers for isolated launches. The MCP inventory counts files, while compile checks exclude add-ons. This server has no general live scene-tree inspector |
| Blender MCP | Reconnected during 4.8 setup. `get_scene_info` confirmed the unsaved default scene with a cube, light and camera | Check `get_scene_info` first, then `look` or `execute_blender_code` for scoped inspection. Verify the intended file before editing. One client on localhost port 9876 at a time |
| Git, PowerShell, Node.js and optional `rtk` | Local CLI tools | Git for status and history, PowerShell for wrappers, Node for the Godot server, `rtk` for concise output. Keep complete test logs |

For a Google client that supports stdio, launch `cmd.exe` with arguments `/d`, `/c` and `tools\godot_mcp.cmd`. The wrapper sets `GODOT_PATH` for its process and runs `%USERPROFILE%\.codex\mcp\godot\node_modules\@coding-solo\godot-mcp\build\index.js`. Verify this installation exists under the current account. If launching the server directly, set `GODOT_PATH` to the GUI path in the client. The optional `--configure` flag persists that variable for the Windows user and requires a client restart. It was already configured here.

Blender is useful for orientation, pivot, wheel sockets, transformed bounds, materials, LOD and rig inspection. Use an isolated scene or separate factory-startup background process. Preserve the user's open file. Roads are generated by Godot. Test them in Godot. If either MCP is unavailable, document the missing capability and continue independent wrapper checks.

## Visual review and Ultra High

Visual captures require owner approval. Use a fresh output folder for each run. The wrapper launches the main game in a separate profile with a fixed seed and saves 24 full-HD PNGs, an overview, a JSON report and a log. Read each row left to right as midday, dusk, clear night and wet night. Rows show the downtown avenue, road surface, bank, skyline, river bridge and coast. The wet shot tests the sky and wet materials with simulation held still. Use live gameplay for precipitation, motion and traffic.

```powershell
.\tools\look_review.cmd -Quality medium
.\tools\look_review.cmd -Quality ultra_high
.\tools\look_review.cmd -Set pilot
.\tools\fps_gate.cmd -Quality ultra_high -Res 1920x1080 -Police chase
```

The report samples brightness every six pixels in the saved image. Near-black and near-white mean below 2% and above 98% respectively. Compare the same camera and quality across runs. Inspect full-size crops for lost lane markings, rooftop edges, wet reflections, floating objects and shadow artifacts. Screenshot speed includes readback and file writes. Measure FPS separately with the same resolution, seed, police mode and power settings.

Choose **Pause & Settings → Display & Camera → Quality → Ultra High** to opt in. Ultra renders at 150% per axis below 1440 pixels of output height and at native scale from 1440p upward. Auto still picks Low or Medium. Restart after a preset change to refresh startup-only building and traffic budgets.

## Verification

Check the assigned row, existing evidence and [test workflow](../docs/testing/team.md). Run `tools\plan.cmd` before assignment and the staged check with every applicable ID before each commit. Use the wrappers with one worker and a fresh disposable profile per launch. Windows PowerShell needs `pwsh.exe` on PATH for timeout cleanup. Close the editor and wait for voice jobs to finish.

- For changed game code use `tools\check.cmd -Jobs 1 -HeavyJobs 1` and only relevant checks from [tests/audits.tsv](../tests/audits.tsv). For a single scene use `-Scene res://tests/road_graph_audit.tscn` when relevant. Inspect exit status and errors as well as the success marker.
- Full audits, demo stages and visual captures require explicit owner approval. The [historical audit review](../docs/AUDITS.md) describes an earlier inventory. Use a fresh output directory and inspect captured images. Record revision, inputs, results, remaining risks and next step in the master plan.
- [Demo stages](demo_audit.ps1) include Boot, Roads, Vehicles, Population, Framing, Profiles, Legacy and Gallery. Handling, Drive, Camera, Traffic and Playtest are opt-in. Boot uses rendered mode after compile preflight.
- [Low FPS baseline](../MASTER_PLAN.md#low-performance-baseline) uses 1600×900, calm police and seed 41729. Chase holds three stars and live permits normal police activity. Keep quality, power and refresh conditions matched. The owner skipped the post-crowd gate.
- For [city observations](observe.ps1) select exactly one of `-MovingSmoke` or `-CrowdSmoke`. The moving check needs all three sites with pedestrians, eligible patrol samples, no wall hits and no road drift. Half-second sampling can miss a brief sidestep. Use `-VerboseEngine` to diagnose shutdown. CITY-002 remains on hold. The separate window check uses `-Scene window_modes`. Captures require permission.
- For an approved private Downtown ground comparison use `look_review.cmd -Set ground -Quality low -TraceStartup` with a fresh private `-OutDir`. Each row shows one view with preset filtering, occlusion off, 16× filtering and the plaza material marked magenta. These overrides only affect the review process.
- Use `-Set courtyard` for the S3 office gap at street level. For flight-height checks use `-Set air_ground` on Low and Medium. The first column is the regular view, the second temporarily restores the original 240 or 380 m cutoff, and the third highlights paving. Check the regular view first. The six heights are 45, 110, 185, 215, 260 and 395 m. These are camera comparisons, not flight controls or performance benchmarks.

Debug controls include P for the sandbox menu, F3 for performance, F6 or Shift+F10 for storm stress, F8 for weather, F9 for lightning, F11 for bottleneck isolation and F7 to add a wanted star. Use J for a job, G for the garage menu and hold R for 1.2 seconds for recovery.

## Indexes and asset tools

```powershell
.\tools\lookup.cmd code VehicleVisuals
.\tools\lookup.cmd vehicle town_bus
.\tools\lookup.cmd wheel wheel_01
.\tools\lookup.cmd world airfield
.\tools\rebuild_indexes.cmd
```

Look up IDs or patterns before reading targeted source ranges. Other domains are `weapon`, `audio`, `wildlife`, `building` and `prop`. Vehicle lookup covers imports. For the five additional vehicles inspect `BUILTIN_FLEET`. Refresh `CODE_INDEX.tsv`, `WORLD_INDEX.tsv` and the arsenal index after relevant edits. Review the diff.

| Additional tool in this folder | When needed |
| --- | --- |
| `optimize_assets.py` and `compress_3d_imports.py` | Planned mesh, texture, wheel or import optimization. Review scope before any batch writes |
| `install_textures.cmd` and its Python helper | Intentional texture installation |
| `install_weather_audio.py` and `install_world_audio.py` | Intentional audio setup |
| `sync_lib.cmd` | Separate model-library intake that can change tracked metadata |
| `tools/blender/build_vegetation_pilot.py` | Builds the 23 Step 2 vegetation/rock/hedge/ivy/weed GLBs in `assets/props_world/` and the shared 2048 `assets/textures/foliage/veg_atlas.png` in headless Blender 5.3 (`--force --preview <dir>`). Run `.\tools\look_review.cmd -Set pilot` to capture 8 pilot views (`pilot_walk`, `pilot_chase` across midday/dusk/night/rain) |
| `sync_assets.cmd` | Missing binary files between this checkout and Drive |

## Asset and repository recovery

**Same working copy.** Check for uncommitted work and unpushed commits against GitHub `main` before recovery. Preserve local work. Never replay old patches over the checkout.

GitHub main contains filtered history, code, scenes, settings, tests, UID and import sidecars, indexes and text manifests. Keep the original Desktop snapshot, old Drive copies and external backup `C:\Dev\Neon-migration-backups\desktop-20261218-203730\.git` intact. Do not merge pre-migration branches into main.

The intended binary mirror is `G:\My Drive\Neon-theft-auto-assets`. Its completeness is unverified. Confirm the mount and source before copying. On a fresh checkout preview `.\tools\sync_assets.cmd Pull -DryRun`. After reviewing, use `.\tools\sync_assets.cmd Pull` before importing. If the mirror is missing or incomplete, recover from the original machine. For an authorized backup, preview `.\tools\sync_assets.cmd Push -DryRun` before `.\tools\sync_assets.cmd Push`. Both directions copy missing files and preserve existing files. Exit 2 means conflicting content. Review and back up conflicts separately. Keep `.godot\bin` intact.
