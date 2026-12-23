# Edge of the World Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The sea ends at a waterfall into the stars, and how fast you go over it picks one of three endings, then drops you back at the jetty with a bill.

**Architecture:** The ocean gets a round edge that boats, swimmers and the water shader all respect. A scenery node builds the waterfall ring, signs and shack around it. A module watches for anything going over, moves the boat along a scripted path through a staged set (stars, bobber, turtle), then returns it, charges the bill and saves the count and best distance.

**Tech Stack:** Godot 4.7.2, strictly typed GDScript, Jolt, Forward+. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-22-edge-of-the-world-design.md`

## Global Constraints

- Built on `feat/edge-of-the-world` in `C:\Dev\nta-edge`: Will's one-time exception (2026-12-22) to "no new branches", because other sessions are on main. Merge and push only when Will asks.
- Read `.agents/rules/asset-import.md` before Task 2. Keep the Godot editor closed during checks.
- Run only the named checks. No full suite, no `-Audit`.
- Model files stay out of Git. Everything must run, without errors, when they are missing.
- World axes: +Z is south and out to sea from the jetty. Boats face +Z. Sea level is y 0.
- Endings by outward speed: slow under 10 m/s, medium 10 to under 38 m/s, flat out 38 m/s and up.
- Lengths: slow about 8 s, medium about 10 s, flat out about 14 s.
- Bill: $50, then $25 more each fall, capped at $200.
- Wanted stars are not touched. Boat handling before the last 300 m is not touched.
- Copy, exact: `Edge of the World rescue: $50`, `Frequent faller: $75`, `We'll bill the turtle.`, `New record`.

## Measured facts

- `Waterfall-sector.glb` is a 10 degree piece with its origin on the lip. It is flat for z below 0 and drops from z 0 outward to z 32, y -230. The set is authored with the lip 1,200 m from the island's centre.
- Scaled by (2, 1, 2), the lip is **2,400 m** from the centre (the spec's 2,460 m is the outermost spray). From the speedboat's berth (x 466) that is z 2354, about 1,610 m out.
- The near piece is flat back to 135 m behind its lip, the far piece only 33 m. Scaled, both cover everything past 2,340 m from the centre.
- Near and far triangles: waterfall 41,072 / 10,324; turtle 182,804 / 48,014; shack 42,071 / 5,541; sign about 11,000 to 19,000 / 1,500.
- In `World-edge.blend`, turtle and island underside share one origin. In Godot axes the head points +Z, eyes at about (±178, -540, 1000), carapace top at y -250, underside from y 36 to -257.
- The pupils of both eyes are one mesh, so the eyes can only move together.

## File structure

| File | Job |
|---|---|
| `core/world/edge_math.gd` (new) | `EdgeMath`: every number and pure rule |
| `core/world/edge_scenery.gd` (new) | `EdgeScenery`: ring, signs, shack |
| `core/world/edge_fall_stage.gd` (new) | `EdgeFallStage`: star dome, bobber, turtle, underside |
| `core/world/edge_fall_path.gd` (new) | `EdgeFallPath`: where the boat is at each moment |
| `modules/edge/edge_module.gd` (new) | `EdgeModule`: spots a fall, runs it, return, bill, save |
| `core/ui/edge_bill_card.gd` (new) | `EdgeBillCard`: the bill |
| `shaders/edge_waterfall.gdshader` (new) | Moving water on the authored pieces |
| `tests/edge_of_world_audit.gd` + `.tscn` (new) | The one check |
| `water_volume_3d.gd`, `water_surface.gdshader`, `base_island_world.tscn`, `hull_forces.gd`, `watercraft_vehicle.gd`, `player_controller.gd`, `save_system.gd`, `police_module.gd`, `main.gd` | Small hooks |

## Review Focus

- **Loading an older save** that has no edge record: count and best start at zero, not carried over from the game on screen (Task 5).
- **Loading, New Game or Play Demo from the pause menu in mid-fall:** the fall ends cleanly, with normal sky, camera and controls (Task 4).
- **The splash spot is taken** by a boat left there: you land beside it, not inside it (Task 4).
- **Turning back late:** the weakest boat, already drifting out in the last 300 m, can still get away (Task 1).
- **Going over sideways or backwards:** the ending uses outward speed, so 100 mph along the lip is a slow fall (Task 1).

---

## As built (2026-12-22)

- The game loads prepared copies of the models from `assets/props_world/edge_set/`, through `EdgeModels` (`core/world/edge_models.gd`), not the originals in `edge_of_world/`.
- `EdgeScenery.set_ring_visible` became `set_shown`, which takes a share from 0 to 1. The waterfall fades out 45 to 85 m down, instead of going at 100 m.
- Not done: Task 2 Step 7 as written (screenshots at the sign, the shop deck and along the lip), the manual play, the frame rate, the 45 s timing and the push.

### Task 1: The sea has a round edge

**Files:**
- Create: `core/world/edge_math.gd`, `tests/edge_of_world_audit.gd`, `tests/edge_of_world_audit.tscn`
- Modify: `core/world/water_volume_3d.gd`, `assets/shaders/water_surface.gdshader`, `scenes/world/base_island_world.tscn`, `core/vehicles/hull_forces.gd` (`EDGE_*`, `edge_current`), `core/vehicles/watercraft_vehicle.gd` (`_apply_hull_forces`, `_edge_told`), `tests/boat_feel_audit.gd` (the "end of the sea" part)

**Interfaces:**
- Produces, on `EdgeMath` (static):
  - `const LIP_R := 2400.0`, `CURRENT_M := 300.0`, `CURRENT_RAMP_M := 60.0`, `DRIFT_MPS := 4.0`, `SLOW_BELOW := 10.0`, `FLAT_OUT_FROM := 38.0`, `SCORE_DROP_M := 60.0`
  - `enum Ending { SLOW, MEDIUM, FLAT_OUT }`
  - `outward(rel: Vector3) -> Vector3` (flat unit vector; `Vector3.BACK` at the centre)
  - `ending_for(out_speed: float) -> Ending`
  - `leap_m(out_speed: float, up_speed: float) -> float`
  - `fee(fall_number: int) -> int`
  - `lip_current(rel: Vector3, edge_radius: float, vel: Vector3) -> Vector3` (how fast the water itself moves here, m/s)
- Produces: `WaterVolume3D.edge_radius: float` (export, 0 means no round edge).

- [x] **Step 1: Write the failing test.** Copy the `_check`, `_boat`, `_drive` and PASS/FAIL print pattern from `tests/boat_feel_audit.gd`. Assertions:

```gdscript
_check(EdgeMath.ending_for(9.9) == EdgeMath.Ending.SLOW, "under 22 mph is slow")
_check(EdgeMath.ending_for(10.0) == EdgeMath.Ending.MEDIUM, "22 mph is medium")
_check(EdgeMath.ending_for(37.9) == EdgeMath.Ending.MEDIUM, "under 85 mph is medium")
_check(EdgeMath.ending_for(38.0) == EdgeMath.Ending.FLAT_OUT, "85 mph is flat out")
_check(EdgeMath.ending_for(-20.0) == EdgeMath.Ending.SLOW, "backwards is slow")
_check(absf(EdgeMath.leap_m(44.7, 0.0) - 156.3) < 1.0, "100 mph leaps about 156 m")
_check(EdgeMath.leap_m(44.7, 2.0) > EdgeMath.leap_m(44.7, 0.0), "a wave adds distance")
_check([1, 2, 6, 7, 8, 50].map(EdgeMath.fee) == [50, 75, 175, 200, 200, 200], "the bill")
# sea: 9000 x 40 x 9000 at the origin, edge_radius = 2400
_check(is_finite(WorldRegistry.get_water_level_at(Vector3(0, 0, 2399))), "water before the lip")
_check(not is_finite(WorldRegistry.get_water_level_at(Vector3(0, 0, 2401))), "no water past it")
_check(not is_finite(WorldRegistry.get_water_level_at(Vector3(1800, 0, 1800))), "the edge is round")
```

  Then three driven checks:
  - A driven boat left idle at z 2150 for 30 s drifts outward at 3 to 4.5 m/s, once facing out and once sideways on.
  - `EdgeMath.lip_current` at z 2200 for a boat already doing 44 m/s outward is `Vector3.ZERO`.
  - A `boat_old_rowboat`, a jetski and a speedboat, each at z 2380, facing the island and starting at 4 m/s outward on full forward throttle, never pass z 2400 and are inside z 2200 within 40 s.

- [x] **Step 2: Run it and see it fail.** `.\tools\check.cmd -Scene res://tests/edge_of_world_audit.tscn`. Expected: fails, `EdgeMath` not found.
- [x] **Step 3: Write `EdgeMath`.** `leap_m` is outward speed times the time to fall 60 m: `(up + sqrt(up * up + 2 * 9.81 * 60)) / 9.81`, never below 0. `lip_current` is zero further than `CURRENT_M` from the edge. Inside, it is `outward * DRIFT_MPS`, eased in over the first `CURRENT_RAMP_M`, times `1.0 - smoothstep(4.0, 6.0, v_out)`, so it never speeds up a boat already going faster.
- [x] **Step 4: Round the water.** `WaterVolume3D.contains_point` also returns false past `edge_radius` from the volume's centre when it is above 0. `water_surface.gdshader` gets `uniform float edge_radius = 0.0` and discards past `edge_radius - 60.0` from the world origin, where the waterfall pieces take over. Set it on the ocean's own copy of the material, so other water is unchanged. In `base_island_world.tscn`, set the ocean's `edge_radius = 2400.0`.
- [x] **Step 5: Turn the current round.** In `watercraft_vehicle.gd`, delete the `edge_current` block. For any sea whose `edge_radius > 0`, work out the water drag from the boat's speed through the water (`linear_velocity` minus `EdgeMath.lip_current`), so a boat drifts the same whichever way it points. Leave the drag alone while docking. Remove `HullForces.edge_current`, `EDGE_M`, `EDGE_PULL`, `EDGE_DRAG`, `_edge_told` and the "current is too strong" message.
- [x] **Step 6: Update `boat_feel_audit`.** Replace the "end of the sea" part: set `sea.edge_radius = 4300.0` just before it, start the boat at (0, -0.25, 3980) at 44 m/s on full throttle for 900 ticks, and check that it passes z 4300 and then falls below y -10. Set `edge_radius` back to 0 after.
- [x] **Step 7: Run both.** The new audit and `res://tests/boat_feel_audit.tscn`. Expected: `PASS edge_of_world_audit`, `PASS boat_feel_audit`.
- [x] **Step 8: Commit** "Edge of the World: the sea has a round edge and draws you to it".

### Task 2: The waterfall, signs and shack

**Files:**
- Create: `core/world/edge_scenery.gd`, `shaders/edge_waterfall.gdshader`
- Modify: `core/main.gd` (`_spawn_starter_fleet`, right after the jetty is added)
- Copy (not in Git): the 20 near and far GLBs from `C:\Dev\Coastal-Models\Edge-of-the-World\GLB` and `\Far\GLB` to `assets/props_world/edge_of_world/`, then import

**Interfaces:**
- Consumes: `EdgeMath.LIP_R`.
- Produces, on `EdgeScenery extends Node3D`:
  - `const DIR := "res://assets/props_world/edge_of_world/"`
  - `const RUN_X := 466.0`
  - `static func model(stem: String) -> Node3D` (null when the file is missing)
  - `static func sign_spots() -> Array[Dictionary]` with keys `stem: String`, `pos: Vector3`, `yaw: float`
  - `static func shack_transform() -> Transform3D`
  - `func set_ring_visible(on: bool) -> void`

- [x] **Step 1: Add failing checks.**
  - `sign_spots()` has 24 entries.
  - Three are on the jetty run: "Buoy-01-Turn-back", "Buoy-02-Seriously" and "Buoy-03-We-ran-out-of-ocean" at 600, 300 and 100 m before the lip, measured along x 466, each 20 m to the side.
  - Every sign faces the island (its front, dot the direction to the centre, is over 0.95).
  - The shack is 25 m to the side of x 466, on the other side from the signs, with its middle within 6 m of the lip.
  - `EdgeScenery.new()` added to the tree with a bad `DIR` makes no error. Make the folder an instance var, defaulting to `DIR`, so the test can change it.
- [x] **Step 2: Run the audit and see it fail** on `EdgeScenery`.
- [x] **Step 3: Build the scenery.**
  - **Ring:** 36 pieces, each turned 10 degrees further, under one node scaled (2, 1, 2). Near model to 700 m, far model beyond, no shadows, no colliders.
  - **Signs:** scale 4, one box collider each on the `STATIC` layer. The other seven sets stand at 45 degree steps round the ring from the jetty run. Near model to 250 m.
  - **Shack:** `Last-Chance` at real size with `Fishing-skeleton` seated on the deck edge as in `Fishing-pier.blend`, facing out over the drop. Box colliders for deck and hut. Near model to 150 m.
- [x] **Step 4: Move the water.** `edge_waterfall.gdshader` replaces the materials on meshes whose names start with "Ocean" or "Spindrift". It keeps each piece's own colour (`uniform vec3 tint`), discards inside 2,340 m from the world origin, and scrolls streaks outward on the flat and down on the fall using world position. Take the noise and foam from `shaders/waterfall_nfs.gdshader`.
- [x] **Step 5: Add the roar.** Four points along the lip nearest the camera's bearing reuse `AmbientZoneDirector.attach_waterfall_audio`. If one source following the nearest lip point sounds the same, use one.
- [x] **Step 6: Run the audit.** Expected: PASS.
- [ ] **Step 7: Look at it.** In the real window on Low and Medium, screenshot from the 300 m sign, from the shack deck, and looking along the lip. Check for a seam or flicker where sea meets waterfall, readable signs, and correct sign direction. Fix before going on.
- [x] **Step 8: Commit** "Edge of the World: waterfall ring, joke signs and the bait shop".

### Task 3: The path and the stage

**Files:**
- Create: `core/world/edge_fall_path.gd`, `core/world/edge_fall_stage.gd`

**Interfaces:**
- Consumes: `EdgeMath`, `EdgeScenery.model`.
- Produces:
  - `EdgeFallPath.new(ending: EdgeMath.Ending, start: Transform3D, vel: Vector3, out_dir: Vector3)`, `duration() -> float`, `at(t: float) -> Transform3D`, `depth(t: float) -> float` (metres below the start), `space(t: float) -> float` (0 sky, 1 stars)
  - `EdgeFallStage extends Node3D`: `place(start: Vector3, out_dir: Vector3) -> void`, `update(boat_pos: Vector3, cam_pos: Vector3, depth: float, space: float) -> void`

- [x] **Step 1: Add failing checks.**
  - Durations: slow 8.0, medium 10.0, flat out 14.0, each within 0.5 s.
  - `at(0.0)` equals the start for all three, and no 1/60 s step moves the boat over 2.5 m.
  - Flat out: when `depth` first reaches 60 m, the boat is within 2 m of `EdgeMath.leap_m` from the start.
  - Slow: for the first 3 s the boat moves less than 3 m and its pitch changes direction at least twice.
  - `space` is 0 at the start and 1 by 100 m deep, for medium and flat out.
- [x] **Step 2: Run the audit and see it fail.**
- [x] **Step 3: Write the path.**

| Ending | Phases |
|---|---|
| Slow | 3 s teeter (three rocks of 6, 10 and 16 degrees), 1 s tip to 70 degrees nose down, 4 s straight drop |
| Medium | Real arc to 60 m at normal speed, then ease to 35 m/s down with a slow tumble, to 10 s |
| Flat out | Real arc to 60 m played over 6 s, hull level and nose slightly up, then as medium, to 14 s |

- [x] **Step 4: Write the stage.** All of it fits within 760 m, so Low can draw it.
  - **Dome:** unshaded, unfogged inside-out sphere of 760 m centred on the camera, near-black blue, opacity equals `space`. `Starfield` models sit round the boat and fade in with it.
  - **Bobber:** the skeleton's "Bobber | line" meshes, 8 m to the side at 90 m deep, on a thin line running up out of sight.
  - **Island and turtle:** `Island-support-far` and `Atlas-turtle-far` at scale 0.25 on one shared origin, 330 m toward the island from the start and 100 m down, head facing out. The eyes then pass about 80 m away at 235 m deep. If the GLB origins differ from the measured facts, line them up to those numbers.
  - **Eye:** the "Pupil", "Amber" and "Starlight" eye meshes slide together, up to 8 model metres, toward the boat's height.
  - The stage loads the first time a boat comes within 1,200 m of the lip, on a background thread, so the first fall doesn't hitch.
- [x] **Step 5: Run the audit.** Expected: PASS, also with the model folder missing.
- [x] **Step 6: Commit** "Edge of the World: three falls, the stars and the turtle".

### Task 4: Going over and coming back

**Files:**
- Create: `modules/edge/edge_module.gd`
- Modify: `core/main.gd` (`_ensure_module`), `core/vehicles/watercraft_vehicle.gd`, `core/player/player_controller.gd`, `core/autoload/save_system.gd` (`_is_player_safe_for_autosave`), `modules/police/police_module.gd` (`player_on_water`)

**Interfaces:**
- Consumes: everything above.
- Produces, on `EdgeModule extends Node`:
  - `const SPLASH := Vector3(475.0, 0.0, 775.0)`, `const DOCK_STAND := Vector3(475.0, 0.6, 743.0)`
  - `static func is_falling() -> bool` (cleared in `_exit_tree`)
  - `signal fall_started(ending: EdgeMath.Ending)`, `signal fall_ended(ending: EdgeMath.Ending, leap_m: float)` (`leap_m` is 0 unless flat out)
  - `skip() -> void`, `abort() -> void`
  - `var falls: int`, `var best_m: float`

- [x] **Step 1: Add failing checks**, with a real player (set up as in `tests/transitions_audit.gd`) seated in a speedboat at the lip:
  - Outward at 5, 20 and 44 m/s gives slow, medium and flat out. 44 m/s along the lip and just crossing it gives slow.
  - After each: `is_falling()` is false, the player is still in the same boat, the boat floats within 20 m of `SPLASH`, and its `hp` and the player's `hp` are unchanged.
  - Mid-fall: pressing `enter_exit` keeps the player seated, `take_damage(100)` on the boat does nothing, `SaveSystem._is_player_safe_for_autosave()` is false, and `player.serialize_state()["pos"]` is within 2 m of `DOCK_STAND`.
  - Wanted stars are the same just before and just after `fall_started`.
  - `skip()` does nothing on the first fall and ends the second within 0.2 s.
  - Mid-fall `player.deserialize_state({"pos": [0, 3, 14]})`: within two frames `is_falling()` is false and the player stays near (0, 3, 14).
  - A second boat parked at `SPLASH`: the hulls don't overlap after landing.
  - A swimmer past the lip gets a medium fall and ends within 3 m of `DOCK_STAND`.
  - A seated aircraft at (0, -31, 2500): player on the dock on foot, aircraft freed.
  - An empty boat past the lip is freed within 5 s.
- [x] **Step 2: Run the audit and see it fail.**
- [x] **Step 3: Run the fall.**
  - **Trigger:** each physics tick, look for the player's boat or swimming player past `LIP_R`. Freeze the boat (kinematic), drive it from `EdgeFallPath`, update the stage, and hide the ring once `depth` passes 100 m.
  - **Swimmers:** use `flight_override` to hold the player's own movement during the fall, and always clear it.
  - **Aircraft and walkers:** past `LIP_R` and below y -30, they skip the staged fall, go straight to `DOCK_STAND`, and count as a medium fall.
- [x] **Step 4: Direct the camera.** Force third person and restore the player's choice after. Aim `CameraRig.yaw` and `pitch`: outward over the leap, down past the bobber, then back toward the island for the turtle. The rig snaps by itself on the jump to the jetty.
- [x] **Step 5: Sound.** Engine at full for 0.8 s after the lip, then off until the splash. "splash" plays on landing.
- [x] **Step 6: Return.** Put the boat at `SPLASH`, or 15 m further along x until clear, facing out to sea, unfrozen and still. Show `Jetty-splash` at scale 2.5 for 1.2 s, rising and sinking.
- [x] **Step 7: Skip and abort.** Interact skips once `falls >= 1`, after the first 0.5 s, with the prompt "Hold on, or press [key] to skip". `abort()` runs whenever the player is no longer in the falling boat: it returns the boat, restores sky, ring, camera and sound, and sends no bill.
- [x] **Step 8: Add the guards.** While falling: `WatercraftVehicle.apply_pawn_input` and `take_damage` return at once, `PlayerController` ignores `enter_exit`, `serialize_state` stores `DOCK_STAND`, autosave waits, and `PoliceModule.player_on_water()` returns true. Keep `exit_current_vehicle` itself working, because loading a save uses it.
- [x] **Step 9: Run** the edge audit, then `boat_board_audit`, `dock_audit` and `save_load_audit`. Expected: PASS for all four.
- [x] **Step 10: Commit** "Edge of the World: go over, fall, land back at the jetty".

### Task 5: The bill, the record and the save

**Files:**
- Create: `core/ui/edge_bill_card.gd`
- Modify: `modules/edge/edge_module.gd`, `core/autoload/save_system.gd` (`_apply_payload`)

**Interfaces:**
- Consumes: `EdgeModule.fall_ended`, `EdgeMath.fee`, `GameSession.spend_cash`.
- Produces: `EdgeBillCard.lines(fall_number: int, paid: bool, leap_m: float, best_m: float, is_record: bool) -> PackedStringArray` (static), `EdgeModule.serialize_state() -> Dictionary` with `falls` and `best_m`, and `deserialize_state(d: Dictionary) -> void`.

- [x] **Step 1: Add failing checks.**

```gdscript
_check(EdgeBillCard.lines(1, true, 0.0, 0.0, false) == PackedStringArray(["Edge of the World rescue: $50"]), "first bill")
_check(EdgeBillCard.lines(2, true, 0.0, 0.0, false) == PackedStringArray(["Frequent faller: $75"]), "second bill")
_check(EdgeBillCard.lines(3, false, 0.0, 0.0, false) == PackedStringArray(["Frequent faller: $100", "We'll bill the turtle."]), "broke")
_check(EdgeBillCard.lines(1, true, 156.3, 156.3, true) == PackedStringArray(["Edge of the World rescue: $50", "Leap: 156 m", "New record"]), "record")
_check(EdgeBillCard.lines(2, true, 140.0, 156.3, false) == PackedStringArray(["Frequent faller: $75", "Leap: 140 m   Best: 156 m"]), "no record")
```

  Also:
  - With $1,000, two falls leave $875. With $20, a fall leaves $20 and still counts.
  - A skipped fall is billed. An aborted one is not.
  - `deserialize_state({})` gives 0 falls and best 0. Bad values (`"x"`, -5, `INF`) also give 0.
  - Applying a save payload whose `modules` has no `"edge"` gives 0 falls.
- [x] **Step 2: Run the audit and see it fail.**
- [x] **Step 3: Build it.** Register the module as `"edge"`. In `_apply_payload`, call `deserialize_state({})` on it when the save has no `"edge"` entry. The card copies the look of the demo's end card (`DemoDirector._build_ui`), shows for 6 s and ignores the mouse. The demo needs nothing extra, because its session is never saved.
- [x] **Step 4: Run** the edge audit and `save_load_audit`. Expected: PASS.
- [x] **Step 5: Commit** "Edge of the World: the rescue bill and your best leap".

### Task 6: Play it and hand over

**Files:**
- Modify: `HANDOFF.md`, `LEAD_DEV.md`, `docs/SOUND_LIST.md`, the indexes

- [ ] **Step 1: Play it in the real window on Low**, from the jetty: one run for each ending, one skip, one turn back from the last sign, one stop at the shack, and one daytime and one night fall. Save screenshots of the lip, the leap, the turtle and the bill.
- [ ] **Step 2: Measure the frame rate** at the lip and beside the turtle on Low. The sea ran at about 140 FPS before. Under 60 is a fail: shorten the near-model distances first, and never lower the render scale (Will's rule).
- [ ] **Step 3: Compare the run with the spec's table:** about 45 s from the jetty to the lip, and signs readable at 100 mph. Adjust sign scale if not.
- [x] **Step 4: Run** `.\tools\check.cmd` and `.\tools\rebuild_indexes.cmd`.
- [x] **Step 5: Update the notes.**
  - `HANDOFF.md`: what was built, the feel numbers in `EdgeMath`, and that the models exist only on this PC until synced. Remove "only an idea, nothing built".
  - `LEAD_DEV.md`: Will's exception to the no-new-features rule, dated 2026-12-22.
  - `docs/SOUND_LIST.md`: a falling-wind loop and a big boat splash.
- [ ] **Step 6: Commit** "Edge of the World: played, notes updated". Tell Will to run `tools\sync_assets.cmd Push`, and ask before pushing to main.
