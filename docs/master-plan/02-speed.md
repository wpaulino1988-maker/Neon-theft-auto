> **Historical draft at a0e3741.** Use [MASTER_PLAN.md](../../MASTER_PLAN.md) for current scope, sequence and assignments. Instructions below are superseded.

# 2. Faster, with the same picture

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task, together with the godot-optimization skill. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** the game loads in 10 seconds, never stutters, and has room to spare on Low.

**Architecture:** measure, give the cost a name, cut it, prove the picture is the same. A cut without a number before and after doesn't go in.

**Tech Stack:** Godot 4.7.2, Forward+ on D3D12, Jolt. `tests/fps_gate.gd` is the meter.

**Spec:** [README.md](README.md) and the project law in [LEAD_DEV.md](../../LEAD_DEV.md).

## What the numbers say today

All from the notes, on Will's laptop, Low at 1600x900. Nothing here was measured again for this plan.

| | 24 December | 26 December, `6fc9fb5` |
|---|---|---|
| Downtown | 115.8 FPS | 60.0 |
| Midtown | 135.1 | 60.0 |
| Estates | 120.5 | 60.0 |
| Edge | 144.0 | 60.0 |
| Slowest 5% | 12.0 ms or better | 18.0 to 18.2 ms |
| Frames over 17 ms | 0 | about 200 per spot on the 25th |
| Picture memory | 1,467 MB | 2,158 MB in one spike line on the 25th |
| Loading | 28 to 29 s | not noted |

**Five spots at exactly 60.0 is a cap, not a result.** The graphics card works 8 to 10 ms a frame, so the game could show 100. Something holds it at the screen's 60, though the test turns V-Sync off. So nobody knows today what steps 2 to 10 cost, and the pass hides it. That is why S1 comes first.

One more trap: the `process` figure in the gate (38 ms Downtown) looks like Godot's worst frame of the last second, not an average. Don't rank anything by it until S1 has checked it.

## Global Constraints

- **The picture stays the same.** Fewer lights, softer shadows, a lower render scale, fewer people, a lower physics rate: each is a design change and goes to Will with numbers. He already said no to "visible cuts for speed".
- Low on his laptop is the only speed that passes or fails. Average 58 or more, slowest 5% at 20 ms or better.
- One Low run per batch. Before the first timed run: charger in, nothing heavy running, processor under about 15% load. Write the conditions beside the number.
- Old against new, alternated, twice each, only for a cut that claims under 2 ms.
- His saves and settings are never touched by a test.

## Review Focus

- A cache from an older version of the world: a stale cache must rebuild itself, never show an old road.
- First start on a new computer, with no cache at all: still works, only slower.
- Alt-tab, a second monitor, a laptop on battery: the meter must say so instead of printing a false pass.
- Merged meshes at a district's edge that vanish because their middle is far away.
- A chase in heavy rain at night Downtown: the worst case, and in no test today.

---

### Task S1: a meter that tells the truth

**Files:** Modify: `tests/fps_gate.gd`, `tools/fps_gate.ps1`. Test: `tests/fps_gate_rules_audit.gd`

**Interfaces, Produces:** each spot line gains `capped=<yes|no>` and `work=<ms>`, where `work` is the larger of graphics time and processor time per frame.

- [ ] **Step 1: failing test** in `fps_gate_rules_audit`: `Gate.is_capped(avg_ms, gpu_ms, refresh_hz)`, a new `static func` in `tests/fps_gate.gd`, is true for (16.67, 10.0, 60.0), false for (8.6, 8.0, 60.0) and false for (16.67, 16.2, 60.0).
- [ ] **Step 2:** Implement: capped when the average is within 0.3 ms of the screen's frame time and `gpu_ms` is under 85% of it.
- [ ] **Step 3:** Print processor time measured in the test itself, from the start of `_process` to `RenderingServer.frame_post_draw`, instead of `Performance.TIME_PROCESS`.
- [ ] **Step 4:** Find the cap. Check in this order and stop at the first that explains it: V-Sync read back from the window after the first frame; the game window not in front; the Radeon software's frame rate limit; Windows' own compositor in windowed mode (try full screen). The run of 24 December had no cap: compare its settings (`docs/PC_JOBS_DONE.md`, near line 697).
- [ ] **Step 5:** One Low run. Expected: `capped=no`, and real numbers at all five spots. **This is the baseline for everything below.** Commit it into `docs/perf_log.txt` (a text file, because Godot imports .csv as a translation).

### Task S2: name the costs

- [ ] **Step 1:** One run with `--gate-breakdown`. It hides each part of the world in turn, then pauses its scripts. It exists already.
- [ ] **Step 2:** Write the ten biggest parts, with milliseconds for drawing and scripts, into `docs/perf_log.txt`.
- [ ] **Step 3:** Reorder S4 to S7 by that list. A task whose part costs under 0.3 ms is dropped, and says so.

### Task S3: loading, from 28 seconds to 10

The one speed-up a player feels every time.

**Files:** Create: `core/world/world_cache.gd`, `tests/world_cache_audit.gd/.tscn`. Modify: `core/world/base_island_world.gd`, `core/main.gd`

**Interfaces, Produces:** `class_name WorldCache extends RefCounted`
- `static func key(parts: Array[String]) -> String`: a hash of the content of the scripts and data that make that part
- `static func fetch(part: StringName, key: String) -> Resource` (null when missing or damaged)
- `static func store(part: StringName, key: String, data: Resource) -> void`, under `user://cache/world/`

- [ ] **Step 1:** Time every step of the load with `Time.get_ticks_msec()` and print one table. One run. Nothing is cached before this list exists.
- [ ] **Step 2: failing test** `world_cache_audit`: store then fetch gives the same data; another key gives null; a file cut in half gives null and no error; a world built from the cache has the same road points, ground heights (400 fixed spots) and plant transforms as one built fresh.
- [ ] **Step 3:** Cache the steps that take longest and always give the same result. Most likely: the road graph, the carved ground, the plants' transforms.
- [ ] **Step 4:** Anything else over 0.3 s in the table goes to a worker thread (`ResourceLoader.load_threaded_request`, as `people_cast.gd` does) or is loaded when it's first near.
- [ ] **Step 5:** Run the audit once, then load twice on the PC. Expected: second load 10 s or less, first load no slower than today.

### Task S4: no stutter the first time something appears

The notes show an 86.6 ms frame in Estates with 164 surface and 204 mesh pipelines built while playing.

**Files:** Modify: `modules/vfx/shader_prewarmer.gd`. Test: windowed, `fps_gate`

- [ ] **Step 1:** During the loading screen, walk every material in the loaded world and in the pools (people, traffic, animals, weapons). Collect the distinct pairs of material and mesh format, draw one small mesh for each in front of the camera, once with a light and once in shadow. Spread them over frames, at most 12 ms each.
- [ ] **Step 2:** Keep the warmed materials referenced, or the engine drops the compiled program again.
- [ ] **Step 3:** One Low run. Expected: after the 5 s warm-up, pipeline compiles 0 and no frame over 33 ms at any spot.

### Task S5: fewer, bigger pieces to draw

The dressing scripts hold about 150 calls that each make a box with its own node: rural 83, harbor 29, hidden places 29, people's places 8. Many run in loops.

**Depends on:** C1 (`DressingKit`).

- [ ] **Step 1:** Add `static func merge(root: Node3D) -> void` to `DressingKit`: all boxes under `root` with the same material, shadow setting and view distance become one `ArrayMesh`. Colliders stay as they are. Boxes that anything finds by name stay out.
- [ ] **Step 2: test** in `dressing_kit_audit`: the merged mesh has the same triangles in world space as the boxes had, and the node count under the Highlands root falls by at least 60%.
- [ ] **Step 3:** Pictures: the four `bridge_tunnel_shots` views, old against new. Expected: no pixel differs by more than 2 of 255, moving leaves and grass aside.

### Task S6: picture memory back under 1,500 MB on Low

His laptop's graphics share the computer's own memory, so this counts twice.

- [ ] **Step 1:** Print the 40 largest loaded textures at Downtown and Estates, with size and format.
- [ ] **Step 2:** 4K pictures on things smaller than 3 m go to 1K, as the pack of 11 did (`apply_staged_optimizations.py`: copies first, can be undone). Sort by megabytes. Stop at 1,500 MB.
- [ ] **Step 3:** Will sees each changed model from 2 m, before and after, in one sheet. Nothing goes in before his yes.

### Task S7: scripts, only what S2 names

Found by reading. Each needs its number from S2 first.

| Where | What it does every frame | The cheaper way, same result |
|---|---|---|
| `core_hud.gd` line 447 | `HudStack.layout` lists two groups, sorts, and lays out | only when a piece shows, hides or changes height |
| `pedestrian_agent.gd` line 865 | compares the quality's name as text, per walker | an int from `SettingsManager`, updated on `changed` |
| `vehicle_wheel_vfx.gd` `_process` | makes a Dictionary and asks `has_method` twice | typed references, two out values kept as fields |
| `staff_manager.gd` line 402 | walks every post on the island | only the posts `_stream` found near |
| `world_biome_decorator.gd` line 938 | every wall lamp twice a second, also by day | only when the lamp strength changed |

- [ ] One commit each, with its audit from `docs/AUDITS.md`, once.

### Task S8: the worst case, and keeping it fast

- [ ] **Step 1:** Add `-Scene storm_chase` to `fps_gate`: Downtown, 22:30, rain, three stars. Printed and "noted", not pass or fail, until Will says otherwise.
- [ ] **Step 2:** Every push that touches drawing or per-frame code adds its one line to `docs/perf_log.txt`: commit, spot, average, slowest 5%, worst, graphics ms, memory, conditions.
- [ ] **Step 3:** A new worst number is named in the commit that caused it.
