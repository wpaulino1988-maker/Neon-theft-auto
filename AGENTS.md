# AGENTS.md — Neon-theft-auto / FreeRoam Base World (Godot 4.7, Jolt 3D, Win)

Shared repo rules for every coding agent. Several at once: only by the rules in [docs/LATER.md](docs/LATER.md), "When several agents work at once".

**Since 24 December 2026 the only open work is [docs/LATER.md](docs/LATER.md): read that page and its standing rules first, and do nothing that isn't on it.** Where every folder is, and what must not get lost: [docs/WHERE_EVERYTHING_IS.md](docs/WHERE_EVERYTHING_IS.md). For background: [HANDOFF.md](HANDOFF.md) (current state and next steps), then [LEAD_DEV.md](LEAD_DEV.md) (rules, decisions, open requests), [PROJECT_PLAN.md](PROJECT_PLAN.md) for the roadmap and [tools/TOOLKIT.md](tools/TOOLKIT.md) for setup, checks and recovery.

## Project Map (Do Not Re-Discover)
- **Stack:** Godot 4.7, GDScript (strict typing), Forward+ (Direct3D 12 on Win; Vulkan runs out of its 4,096 allocations here), Jolt 3D, Windows PowerShell. Main: `res://scenes/main.tscn` (`core/main.gd` -> `MainBootstrapper`).
- **Autoloads (`core/autoload/`):** `SettingsManager`, `GameSession`, `WorldRegistry`, `Gamepad`, `InputManager`, `AudioManager`, `SaveSystem`.
- **Layers (`core/world/physics_layers.gd`):** 1=`TERRAIN`, 2=`STATIC`, 3=`PLAYER`, 4=`VEHICLE`, 5=`NPC`, 6=`PROP`, 7=`WATER`, 8=`INTERACTABLE`.
- **Dirs:** `addons/gevp/` (MIT pure-GDScript vehicle physics; no editor plugins enabled — road-generator, phantom_camera and proton_scatter were removed as unused), `core/{atmosphere,autoload,camera,player,ui,vehicles,world,ai}/`, `modules/{audio,combat,debug,edge,flight_suit,garage,jobs,police,racing,traffic,vehicle,vfx,voice_npc,weather,world_life}/`, `ui/`, `shaders/`, `prefabs/buildings/`, `scripts/`, `tests/`.
- **Core Gameplay Loop (one system each since 2026-12-19):** money = `GameSession.cash` (`add_cash`/`spend_cash`, `cash_changed`; `PlayerEconomy` only persists it plus upgrades/job count) <-> `JobDirector` (`modules/jobs/`, `[J]` quick-start) <-> `PoliceModule` (`modules/police/`, the only wanted/pursuit system: stars, cruisers, officers, busted/evade, risky jobs raise stars, `[F7]` debug) <-> `GarageModule` (`modules/garage/`, speed shops + green drive-in bay, permanent upgrades in `SpeedShopMenu`) <-> `VehicleHandlingConfig` & `VehicleRecovery` (`modules/vehicle/`, hold `[R]` 1.2s). `CoreHUD` is the only HUD (radar, job card, police bar, nitro, one queued toast line).
- **Debug/Profiling Hotkeys (`OS.is_debug_build()`):** `[F3]` Perf HUD, `[Shift+F10]`/`[F6]` Storm Stress Test, `[F11]` Bottleneck Toggle, `[F8]` Cycle Weather, `[F9]` Lightning Strike, `[F7]` +1 wanted star (clears at 5), `[G]` Garage Menu.
- **Axes (1:1m):** Non-car vehicles `+Y` Up, `+Z` Fwd, `+X` Right (`Y=0` ground). `CarVehicle` (GEVP `Vehicle`) uses `-Z` Fwd (`VehicleSpawner` adds `+PI`, `CameraRig` uses `forward_sign = -1.0`). Weapons `+Y` Up, barrel `-Z` (`rotation.y = PI` if `+Z` fwd).

## 1. Session Handoff & Anti-Regression
- **Orient first:** Before editing, check `git status`, `git log -n 10 --stat`, and root `HANDOFF.md` (if present) so you know what the previous agent changed and why.
- **Protect working fixes:** Do not silently revert, simplify away, or rewrite recent fixes or core contracts listed in `HANDOFF.md` (vehicle forward axes, `NodePool` resets, `PhysicsLayers`, `WorldRegistry`/`GameSession` APIs). If a prior fix conflicts with the new goal, flag the trade-off before changing it.
- **Respect uncommitted work:** If `git status` shows uncommitted changes you did not make, pause and ask before overwriting or branching over them.
- **Stop workaround loops:** If a fix fails twice or forces brittle workarounds, stop, summarize the root cause, and propose options.
- **Leave a clean handoff:** When finishing a task, update root `HANDOFF.md` (the one status note: correct it in place, no second notes or reports) with what changed, what was verified, any new do-not-break invariants, and the next logical step.

## 2. Low-Token Policy & Tools
- **Skip heavy/stale reads:** Avoid `README.md`, legacy `docs/*` archives, `*catalog.json`, `*MANIFEST.json`, `*_profiles.json`, `.glb`, `.import`, `.exr`, `.ctex`, `.scn`, and raw `.tscn`/`.tres` (shielded by `.rgignore`) unless explicitly editing scene serialization.
- **Indexes & lookup first:** Query `CODE_INDEX.tsv` (`class_name`, `signals`, `exports`, `func:line`), `WORLD_INDEX.tsv` (10 Districts, Hero POIs, Landmarks), or `.\tools\lookup.cmd <vehicle|weapon|world|code|audio|wheel|wildlife|building|prop> <id_or_regex>` first, then read only the target line range. Refresh after script/POI changes via `.\tools\rebuild_indexes.cmd`.
- **Asset rules:** Read `.agents/rules/asset-import.md` whenever touching `assets/`, vehicle/wheel fitting, weapons, or audio. Use `tools/optimize_assets.py` for batch headless decimation/EXR/wheel optimization.
- **Available MCP & CLI tools (choose what fits):**
  - `godot` MCP (`@coding-solo/godot-mcp`): check engine version and project info, work with resource UIDs, launch and stop the runtime, and collect debug output. Use the audits for live scene checks.
  - `blender` MCP (`ahujasid/mcp-for-blender`, Blender 5.3 on `localhost:9876`): interactive 3D mesh/material/bounds inspection (one client connected at a time).
  - `rtk`: route verbose shell output through `rtk` when available to keep logs concise.
- **Minimal edits:** Anchor on `class_name` + `func:line`, keep diffs targeted, and keep code/comments terse.

## 3. Verification (Windows)
- **Editor lock:** Keep the **interactive Godot Editor GUI closed** before running `--import`, resource-saving scripts, or `.cmd` checks. Headless/runtime runs via `.cmd` wrappers or `godot` MCP are fine.
- **Wrappers only:** Always run `.cmd` wrappers (`.\tools\check.cmd`, `.\tools\lookup.cmd`, `.\tools\rebuild_indexes.cmd`, `.\tools\visual_test.cmd`); never dot-source `.ps1` scripts directly.
- **Check order:**
  1. `.\tools\check.cmd` (`--check-only`, `$env:GODOT` -> `Godot_*_console.exe`) — run first.
  2. Audits: run only those of the areas you changed. The areas are in `tests/audits.tsv`, what each one guards is in `docs/AUDITS.md`. In the cloud: `tools/audits.sh cars traffic` (about a minute). On the PC: `.\tools\check.cmd -Scene res://tests/<name>.tscn`. Each once; never run again what passed. The whole set runs one time, for the baseline (docs/LATER.md, step 8).
  3. Only when LATER.md or PC_JOBS.md asks for it: `.\tools\demo_audit.cmd -Stage Vehicles -Seed 41729` for vehicle changes and `.\tools\demo_audit.cmd -Stage Roads -Seed 41729` for road changes. Review stage results.
  4. `.\tools\visual_test.cmd -OutDir <dir>` (real GPU visual, Direct3D 12 on Windows, + chase-cam + steering + exit + hero-showcase + catalog QA + strict zero-error/valid-PNG gate) — after a visual, vehicle, camera, or world change, but only when Will asks (HANDOFF.md section 3); visually inspect captured PNGs before signing off.