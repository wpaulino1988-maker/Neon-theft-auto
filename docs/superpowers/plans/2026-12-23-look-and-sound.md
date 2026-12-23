# New look and sound: the plan

> **Draft, 2026-12-23.** Stages 1 and 2 are reviewed and being built as patches (Will's yes, 2:31 AM). The later stages are still being written and need his yes.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the island look like a real Florida-style coast from the first step on the plaza to the jetty, and finish its sounds, without losing frame rate.

**Architecture:** Swap or relight what is there, never add features. Each stage first takes weight out (draws, heavy models), then spends part of it on looks. The cloud writes the code and does the Blender work; Will's PC downloads, imports, takes the pictures and measures.

**Tech stack:** Godot 4.7.2 Forward+ on Direct3D 12, typed GDScript, Godot shaders, Blender 5.3 (Python), CC0 pictures and models.

**Spec:** Will's words of 2026-12-23 (section "What Will asked for"), [LEAD_DEV.md](../../../LEAD_DEV.md), and the three helper lists named in "Where the free files come from".

## What Will asked for

- 2:51 AM: "I want real life recordings for everything not AI sounds". For the spoken voices he wants a voice for the AI to use, a different one for each radio host and shop worker, and the cops' voice "extremely unique".
- "An extremely detailed plan on how to improve the textures/models and over looks of the game", "finding them for free online", "finish the audio files", "We are going to improve it 100x."
- 2:31 AM, to the outline: "Dx 12 work goes in for sure, 4. Definitely 5. Yes we need more traffic and parked cars if possible." 4 is streets and walls, 5 is traffic. So stages 1 and 2 may be built now. Everything after them waits for his yes to this plan.
- Standing: "No do not want to add anything else to the game just improving what we have".

## Global constraints

- One version: `main`, no branches. Look changes are built as patches in `docs/superpowers/patches/` and go on `main` only after a speed check on Will's PC.
- Downtown on Medium already misses the first mark below (57.4 FPS, slowest 5% at 22.9 ms). There the rule is: no worse than before, and better after Stage 2.
- Pass marks (LEAD_DEV.md): `fps_gate -Quality medium` averages 55 FPS or more with the slowest 5% at 20 ms or better in all four spots; Medium police chase at 1920x1080 keeps its slowest 5% at 26 FPS or better; Low holds 60; nothing makes Medium more than 5% slower; memory under 3,000 MB.
- New picture memory for the whole plan: 300 MB on Medium, 100 MB on Low.
- No lower render scale and no fewer sun shadows Downtown (Will refused both).
- Off limits: South Beach sand, the Service Bay wall, the shop photos, the Edge of the World waterfall files, how anything drives, the police rules, the demo's goals, the map.
- Free means the file's own page allows use in a game: CC0 first, then CC BY with credit. Nothing ripped from another game. No sign-ups, no paying.
- Model, picture and sound files never go in Git. Every new file has a fallback, so the cloud copy without art still runs.
- Each stage ends with before and after pictures from the same cameras (docs/PC_JOBS.md P2) that Will judges.
- One agent at a time changes the look of the game (see Decision 1).

## Review focus

What is most likely to go wrong for a player, though no old test would catch it:

1. A light car is stolen: the car you drive must be the same model and the same colour as the one you saw.
2. A parked car is hit at speed, shot, or blown up: it must move, take damage and never stay as an invisible wall.
3. The new files are missing (cloud copy, or a sync not done yet): the old look must come back, with no error and no empty street.
4. The car right beside the player: a light copy seen from one metre must not look like a toy.
5. Rain and night: brighter ground must still darken when wet, and the night must not turn grey or blown out.

## The order, and why

| Stage | What Will sees | Speed | Status |
|---|---|---|---|
| 0 | Fuller trees, lamp and neon reflections on wet roads, no freeze when the first police car arrives | Measured by the speed session | Finished by "Game quality with DX12 fix", approved, waiting on the PC |
| 1 | Streets, pavements, plaza and walls that look like the real thing | None for the colours; the wall shader should save | Approved, build now |
| 2 | Many more kinds of cars and colours on the road, cars parked along the whole route | Should save: with its shadow one car costs 21 to 171 draws today, a light copy 6 or 7 | Approved, build now |
| 3 to 7 | People, shop fronts, light and glow, car paint, props, sound | See each stage | Waits for this plan's yes |

Stage 1 and 2 are first because Will picked them. They are also the right start for speed: cars are the heaviest thing on the street.

---

## Stage 0: finished work, waiting for its pictures

Owner: "Game quality with DX12 fix". Nothing here is a new step.

- Fuller trees (`core/world/world_prop_assets.gd`, `shaders/foliage_palette_wind.gdshader`), wet road reflections (`shaders/road_nfs.gdshader`), first police cars built while loading (`modules/police/police_module.gd`), two outdated tests fixed.
- It commits them on the PC, asphalt colour left out (Stage 1 does that at its source), and makes before and after pictures in `C:\Dev\nta-look`.
- It goes to GitHub after Will says the waterfall is ready, because the PC's `main` holds the waterfall commit too.

---

## Stage 1: streets and walls

Builder: the Textures helper, who tested these settings in the game's own code (`look-plan/textures-lighting-test.jpg`). Its list has the reasons: `look-plan/textures-lighting.md`, rows L01 to L14 and T01 to T21.

Why the ground looks wrong, measured from the real files: the road picture is a photo of brown dirt, and the code multiplies it by a dark tint. The road gives back about 2% of the light and a real one 8 to 9%. The plaza is about 11 times too dark. It is the same fault that made the sand brown and the Service Bay wall black.

**Who holds the files:** `shaders/road_nfs.gdshader`, `core/world/world_prop_assets.gd` and `tests/visual_audit.gd` have open edits by "Game quality with DX12 fix". Patches change only the lines named here, are made against `main`, and are applied after its commit with `git apply --3way`. New shaders are added to `modules/vfx/shader_prewarmer.gd` by that session when it applies the patch.

**Cloud or PC tests:** without art, `street_furniture_audit`, `repair_colour_audit` and `solid_scenery_audit` already fail in the cloud, so those three run on the PC.

### Task 1.1: real brightness for the ground, and shade you can see into

**Files:**
- Create: `core/world/surface_tone.gd`
- Modify: `shaders/road_nfs.gdshader:104,179`, `scripts/build.gd:146,150,190` and its wet share for pavements, `core/world/district_street_builder.gd:428,470`, `core/world/world_biome_decorator.gd:733,840,845`, `core/world/world_prop_assets.gd:199`, `core/vehicles/car_vehicle.gd:91`, `core/atmosphere/world_atmosphere.gd` (the three `ambient_light` lines, L14), `core/autoload/graphics_preset_rules.gd` (`use_debanding`, L05)
- Test: `tests/surface_tone_audit.gd`, `tests/surface_tone_audit.tscn`

**Interfaces:**
- Produces: `class_name SurfaceTone`, `static func average(tex: Texture2D) -> Color` (linear light, cached by path) and `static func tint_for(tex: Texture2D, target: Color, fallback: Color) -> Color`. Targets, as normal sRGB colours: `ROAD (0.317, 0.317, 0.322)`, `SIDEWALK (0.547, 0.541, 0.526)`, `PLAZA (0.506, 0.502, 0.490)`, `FORECOURT (0.293, 0.293, 0.298)`. The kerb has no picture: its colour is set straight to `(0.57, 0.565, 0.55)`.

- [ ] **Step 1: Write the test.** Three 8x8 pictures made in code (brown `(0.35, 0.28, 0.22)`, grey `0.5`, pale `0.8`), and for every target:
```gdscript
var t := SurfaceTone.tint_for(tex, target, Color.BLACK)
var want := target.srgb_to_linear().get_luminance()
var got := (SurfaceTone.average(tex) * t.srgb_to_linear()).get_luminance()
_check(absf(got - want) < 0.02 or t.get_luminance() >= 1.99, "tone reached, or the tint is at its cap")
_check(maxf(t.r, maxf(t.g, t.b)) <= 2.0, "tint capped at 2.0 in sRGB")
_check(SurfaceTone.tint_for(null, target, Color.RED) == Color.RED, "no picture: today's colour")
```
  For rain: call `Build.set_world_wetness(0.0)` and `(0.88)` and check that pavement, forecourt and plaza materials drop to 45 to 72% of dry. The road's own wet share lives in its shader and is checked in the PC's wet pictures.
- [ ] **Step 2: Run it, see it fail:** `godot --headless --path . res://tests/surface_tone_audit.tscn`.
- [ ] **Step 3: Implement `average`** from the picture's smallest mipmap in linear light, once per path, while loading. `tint_for` divides target by average per channel in linear light, turns the result back to sRGB, then caps at 2.0.
- [ ] **Step 4: Use it** at the places listed. The road shader gets `uniform vec3 road_tone` (linear) in place of the fixed vector on line 104, set by `Build.road_mat()`. Its night lift on line 179 goes from 1.75 to 1.0. The plaza also has to darken in rain: today `set_world_wetness` skips it.
- [ ] **Step 5: Lamps and shade, together** (alone, the lamp change makes the plaza dull): lamps from `smoothstep(0.50, 0.80, night)` and the early-out on line 845 from 0.18 to 0.50; `STREET_LAMP_BOOST_ENERGY` 44 to 22; `HEADLIGHT_ENERGY` 26 to 13; L14's shade light for the low-sun hours only. The Service Bay wall light keeps its old curve in a line of its own.
- [ ] **Step 6: Run** the new audit, `visual_audit`, `perf_audit`, `road_clearance_audit`, then `check.cmd`.
- [ ] **Step 7: Save** `docs/superpowers/patches/S1-ground-tone.patch`.
- [ ] **Step 8: On the PC:** views `close_road`, `close_sidewalk`, `close_plaza_ground`, `plaza_start`, `avenue_south` at 1 PM, 5:30, 6:18, 10:30 PM and wet, before and after; South Beach sand and the Service Bay wall in the same light; `fps_gate` on Low and Medium.

**Will judges:** can you tell what the ground is made of without the painted lines? Is the night still a night? Have the sand and the Service Bay wall kept the look you approved?
**Undo:** revert one commit.

### Task 1.2: real ground pictures

**Files:**
- Modify: `scripts/build.gd` (`road_mat`, `footpath_mat`, forecourt), `shaders/road_nfs.gdshader` (picture repeat across the road), `core/world/district_street_builder.gd:428`, `shaders/terrain_splat.gdshader`, `docs/IMMERSION_CREDITS.md`
- On the PC only: `assets/textures/roads/asphalt_city/`, `footpath/concrete_slab/`, `footpath/plaza_pavers/`, `terrain/lawn/`, `terrain/shell_shoulder/`, each with `albedo.jpg`, `normal.jpg`, `roughness.jpg`
- Test: extend `tests/surface_tone_audit.gd`

**Interfaces:**
- Consumes: `SurfaceTone.tint_for`.
- Produces: `Build.ground_tex(kind: StringName, map: String) -> Texture2D`, kinds `&"road"`, `&"sidewalk"`, `&"plaza"`, `&"lawn"`, `&"shoulder"`. New picture if the file exists, today's if not.

- [ ] **Step 1: Test** that `ground_tex` gives today's picture when the new folder is missing and that no ground material ends without a picture where it has one today.
- [ ] **Step 2: Downloads** come from PC job A2 (T01, T02, T03, T04, T10).
- [ ] **Step 3: Real scale.** The road picture repeats per road width today. Add `uniform float road_width_m` so one repeat covers 4.6 m; pavement 4 m, plaza 3.5 m, shoulder 3 m.
- [ ] **Step 4: Import** at 2K for all presets, compressed, with mipmaps. Read picture memory with `tests/traffic_cost`'s video counter or `fps_gate`'s `video` figure: at most 45 MB more.
- [ ] **Step 5: Slab joints** every 1.5 m on pavements, drawn by the shader from Task 1.3, fading out past 60 m.
- [ ] **Step 6: Pictures and speed** as in 1.1. Patch `S2-ground-pictures.patch`.

### Task 1.3: walls and pavements that read three pictures, not nine

**Files:** Create `shaders/surface_box.gdshader` (tested code at the end of `textures-lighting.md`). Modify `scripts/build.gd` (`facade`, `footpath_mat`, `district_road_mat`), `core/world/building_architect.gd` (`_get_style_mat`), `tests/visual_audit.gd:177`. Test `tests/surface_box_audit.gd`, `.tscn`.

- [ ] **Step 1: Test** that every material that used world triplanar gets the same tint, wetness, scale and Low version (no roughness picture) through the new shader, and that `Build.set_world_wetness` reaches it.
- [ ] **Step 2: Add** what the tested shader lacks: per-building colour from the instance colour, wetness, Low's version. The Service Bay wall keeps `painted_sheet`.
- [ ] **Step 3: Prove it looks the same:** on straight walls and flat ground, 0 pixels differ by more than 2 of 255.
- [ ] **Step 4: Patch** `S3-surface-box.patch`, `fps_gate` Medium with and without, twice each in turn. This is expected to save graphics time Downtown.

### Task 1.4: windows with depth and real shop fronts for the plain buildings

Today a plain building is a stretched box with two flat glass slabs laid over it, a glass band and up to ten trim boxes. The new shader draws punched windows with real depth, frames, sills, blinds, and shop fronts with shutters and sign boards on the one box. Cloud test of a six-building street: 33 draws today, 22 with the new fronts and awnings. Prototype and pictures: `look-plan/prototypes/`.

**Files:** Create `shaders/facade.gdshader`. Modify `core/world/building_architect.gd` (`_get_style_mat`, `add_building`). Test `tests/facade_audit.gd`, `.tscn`.

**Interfaces:**
- `static var facade_enabled := true` in `BuildingArchitect`.
- Main boxes of `concrete`, `brick`, `stucco` and `industrial` go to one new bucket style, `facade`; the style travels in the instance colour's alpha (`0.05`, `0.35`, `0.60`, `0.85`). Trim (`concrete:trim`, `industrial:trim`, `roof:trim`), balcony rails and `glass` towers keep today's materials, so no window ever lands on a fin or an air unit.

- [ ] **Step 1: Test** with six buildings written in the test (two each of concrete, stucco, brick, 13 to 28 m high): with it on, fewer `MultiMeshInstance3D` children than with it off, no window slab (`glass:win`) except the balcony rails, and the same colliders, roof heights and occluders to the millimetre; with it off, exactly today's children.
- [ ] **Step 2: Shader.** Metres on the face come from the box's own scale, so turned buildings work. Windows are placed per floor and bay and pushed in 0.26 to 0.34 m by following the view ray, with the side of the opening shaded. No depth step beyond 90 m or on Low. Without a picture it draws plain colour, so it also runs in the cloud.
- [ ] **Step 3: Night and signs:** 45% of windows lit, warm and cool mixed as in the glass towers; shops lit from inside. Sign boards read one shared picture, `assets/textures/signs/shop_boards.png`: 2048 x 2048, 4 by 16 boards of 512 x 128, alpha 0.5 glows at night by `world_night`. The Signs and menus helper makes that picture and the names (`00-rules.md`, last part). Without it the board is a plain colour. Wetness as today.
- [ ] **Step 4: Run** the new audit, `visual_audit`, `road_clearance_audit`, `perf_audit`, `check.cmd`. Patch `S4-facade.patch`. PC views `avenue_walls`, `close_bank`, `skyline_day` and the dusk set, `fps_gate`.

**Will judges:** would you believe people live behind those windows? This one changes the shape of the city's look most, so he sees the picture before it goes on `main`.
**Undo:** `facade_enabled = false`.

### Task 1.5: wall pictures and dirt

- [ ] T05 stucco, T06 concrete, T07 brick, T08 sheet metal (PC job A3) into Tasks 1.3 and 1.4's shaders, each divided by its own average with `SurfaceTone`. Drip streaks T13 under roof lines and sills, a grubby band at the foot of walls. Roofs T14 and T15 after Decision 5. At most 25 MB of pictures. Patch `S5-wall-pictures.patch`, same views.

---

## Stage 2: traffic and parked cars

Builder: the traffic builder. Task 2.1 is done as a patch (`docs/superpowers/patches/T1-light-traffic.patch`); how the copies look up close is still being improved.

What is wrong today:
- His own setting is 5%, which means one car. The demo asks for 35%: eight by day, seven at its 5:30 PM start, five at night. The most the game allows is 24, and 3 on Low.
- Only four of his seventeen cars drive in traffic, and every one of a kind has the same paint.
- One car is drawn with seats, engine bay and up to 57 materials. Draws for one parked car with its sun shadow, cloud test: Cutlass 21, E36 39, Porsche 49, Countach 62, R8 66, E34 106, McLaren F1 138, Celica 171. All of Downtown costs about 1,255.
- Parked cars: eight, all Downtown, full models too. None on Low, none on the rest of the demo route. Three of the eight are the Hilux, which looks wrong.

The fix is a second, light copy of each of his own cars: outside only, dark windows (nobody sees that the driver is missing), one material, a paint mask. `tools/blender/make_traffic_cars.py` makes them; 12 of the 17 are done in the cloud. You still drive the full model: getting in swaps it.

### Task 2.1: light copies in traffic

**Files:**
- Create: `core/vehicles/traffic_car_library.gd`, `shaders/traffic_car.gdshader`
- Modify: `modules/traffic/traffic_agent_3d.gd` (`ensure_visual_attached`, `_apply_headlight_level`, `set_night_lights`, `_sync_taillight_emission`), `core/ai/traffic_car.gd:71`, `modules/traffic/traffic_director.gd` (`classify_traffic_entry`, `_load_traffic_scenes`)
- On the PC only: `assets/vehicles/traffic/<id>.glb`, `_far.glb`, `_wheel.glb`, `_wheel_far.glb`, `_albedo.png`, `_orm.png`
- Test: `tests/traffic_light_car_audit.gd`, `.tscn`

**Interfaces:**
- `class_name TrafficCarLibrary extends Object`
  - `static var enabled := true`, `const DIR := "res://assets/vehicles/traffic/"`
  - `const KEEP_OUT: Array[String] = ["toyota_hilux", "bmw_m3_e30", "tesla_model_3"]`: known faults, Decision 3
  - `static func has(model_id: String) -> bool`
  - `static func build(model_id: String, paint_hex: int, faces_minus_z := false) -> Node3D`: node `BodyVisual`, child 0 the body (`Body`, with near and far meshes under it), children 1 to 4 the wheels. Null when `has` is false.
  - `static func set_lights(visual: Node3D, front: float, rear: float) -> void`
  - `static func spin_wheels(visual: Node3D, metres: float) -> void`
  - `static func register_for_test(id: String, body: Mesh, wheel: Mesh, albedo: Texture2D, orm: Texture2D) -> void`

- [ ] **Step 1: Test** (runs without art, with a box car registered for the test): missing files give null and today's visual; near, far and four wheels exist; the nose points along the direction of travel for a car on `BACKWARDS_MODELS` and one that isn't (`tests/demo/population.gd` reads child 0 as the body, so keep that order); front and rear lights answer separately; a kept-out car may drive only when its light copy exists and it isn't in `KEEP_OUT`; eight cars of one kind add no more draws than two.
- [ ] **Step 2: Run, see it fail. Step 3: Implement.** Near until 35 m, far to the car's draw distance, no overlap margin (HANDOFF.md warns why). Cars of one kind share meshes and material; the paint is an instance uniform.
- [ ] **Step 4: Lamps** at the front and back of the body are told apart in the shader by which half of the car they are on.
- [ ] **Step 5: Run** the new audit, `traffic_night_audit`, `traffic_awareness_audit`, `traffic_blocked_audit`, `traffic_temperament_audit`, `traffic_parked_audit`, `starter_fleet_audit`, `demo_slice_audit`, `check.cmd`.
- [ ] **Step 6: Patch** `T1-light-traffic.patch`. On the PC: gate Medium calm and chase with and without, twice each in turn, and today's car beside its light copy at 2 m, 8 m and 25 m.

**Undo:** `enabled = false`.

### Task 2.2: the right paint, and it stays when you take the car

**Files:** Modify `core/vehicles/car_spec_and_mod_helper.gd:426` (`apply_paint_tint(visual, hex, model_id := "")`) and its two callers (`:380`, `car_vehicle.gd:432`), `core/vehicles/vehicle_spawner.gd:156`, `modules/traffic/traffic_director.gd` (`PAINTS`). Test: `tests/car_paint_audit.gd`, `.tscn`; run `repair_colour_audit` on the PC.

- [ ] **Step 1: Test:** with a known car only its paint panels change colour, a black car can be repainted, trim and lamps never change; without a known car it behaves as today; a car taken from traffic shows the traffic car's colour on its paint material, not only in `paint_hex`.
- [ ] **Step 2: Table** `PAINT_MATERIALS` in `TrafficCarLibrary`, one line per car, printed by the Blender script (`--list`).
- [ ] **Step 3:** `convert_agent_to_car` sets `custom_painted = true`, because the full model is only repainted then.
- [ ] **Step 4: Street colours:** white 25%, black 20%, grey 18%, silver 12%, blue 9%, red 8%, 8% beige, green or orange. Bus and motorhome keep their own.
- [ ] **Step 5: Patch** `T2-paint.patch`.

### Task 2.3: more cars on the road

**Files:** Modify `modules/traffic/traffic_director.gd`. Test: extend `tests/traffic_night_audit.gd`, run `tests/demo/traffic.gd` through `demo_audit.cmd`.

- [ ] **Step 1: Test** `static func pool_for(quality: String) -> int`: Low 10, Medium 36, High and Ultra 48, and never fewer than 24 above Low (`visual_snapshot_test.gd:311`). `pool_size` set by a test before `_ready` wins, as the existing audits do.
- [ ] **Step 2: Implement.** Low's cap of 3 goes to 10. No car closer than 18 m to the next in its lane, as today.
- [ ] **Step 3: Game logic:** 36 cars at 100%, `perf_audit` and the gate's CPU breakdown. Physics and scripts stay under 16.7 ms on Will's laptop, or the number steps down by 6 until they do.
- [ ] **Step 4: Traffic still flows** at 100% for 120 s: no car stands more than 20 s except at a red light.
- [ ] **Step 5: Patch** `T3-more-traffic.patch`, PC gate on Low and Medium at the default 30% and at 100%.

His slider stays where he put it: 5% becomes two cars. The demo's 35% becomes 11 at its start instead of 7.

### Task 2.4: parked cars along the route

A parked car stays what it is today, an ordinary car he can take, hit, wreck and have towed. It only *wears* its light copy until someone uses it. So saves, the garage, the demo's Hilux swap, wrecks and towing keep working.

**Files:**
- Modify: `core/vehicles/car_vehicle.gd` (`wears_light`, `wear_full_model()`), `core/vehicles/vehicle_visuals.gd:417` (`attach_gevp_body_and_wheels` gets `light := false`), `core/main.gd:175-178`
- Create: `core/world/parked_car_spots.gd`
- Test: `tests/parked_cars_audit.gd`, `.tscn`

**Interfaces:**
- `CarVehicle.wears_light: bool`, set before the car enters the tree. `func wear_full_model() -> void`: called when someone gets in, on the first damage, and by the garage; swaps body and wheel meshes, keeps physics, position, paint and damage.
- `ParkedCarSpots.all() -> Array[Dictionary]`: `model: String`, `pos: Vector3`, `yaw: float`, `area: StringName`, world positions.

- [ ] **Step 1: Where.** Downtown: 17 of the 20 painted bays (three stay open so the street doesn't look staged). Rest of the route, on ground that is already paved: Southside Pawn, Crossroads Service Bay, the car wash apron, the Central Boulevard shops, the end of the jetty road. 35 to 45 in all, written down one by one. The map itself doesn't change.
- [ ] **Step 2: Test every spot:** 2.45 m or more to the nearest traffic lane, four wheels within 0.12 m of the ground, nothing solid inside the car's box, 1.5 m clear of doors, counters, crossings and driveways, and no closer than 6 m to a crossing (a car near one stops people crossing there, `ped_crossing.gd:158`).
- [ ] **Step 3: Test the car:** the light copy loads no full model until it is used; after `wear_full_model()` model, paint, position and hp are the same; a car hit at 15 m/s moves; at 0 hp it is a wreck as today; asleep it costs no script time (`set_physics_process(false)` until it wakes).
- [ ] **Step 4: No freeze when you get in:** the full model starts loading in the background when the player on foot comes within 8 m.
- [ ] **Step 5: Low** gets the 12 spots nearest the route if it still holds 60 FPS, otherwise none, as today.
- [ ] **Step 6: Run** the new audit, `traffic_parked_audit`, `starter_fleet_audit`, `demo_slice_audit`, `npc_perf_audit`, `wreck_tow_audit`, `check.cmd`, and on the PC `street_furniture_audit`. Patch `T4-parked-cars.patch`, a picture of each place, the gate.

**Will judges:** does the street look lived in?
**Undo:** the spots list back to today's eight.
