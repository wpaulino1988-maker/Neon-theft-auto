# New look and sound: the plan

> **2026-12-23.** Being built as patches with Will's yes: streets and walls, traffic and parked cars (2:31 AM), signs and menus (2:59 AM), sounds (2:51 AM), voices (3:26 AM), new walkers and street cops (3:36 AM). Nothing reaches the game before his PC has measured it and he has seen the picture. Stages 5 and 6 wait for his yes to this plan.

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
- **Speed is the project law in LEAD_DEV.md** (Will, 3:37 to 3:40 AM: "let's aim for the available GPUs most used on steam", "ultra high setting for 4k playing and low for my laptop", "Make that law for this project"). Low on his laptop holds 60 FPS: that is the only speed pass or fail. Medium aims at an RTX 3050 at 1080p, High at an RTX 3060, 4060 or 5060 at 1080p, Ultra at 4K on the top cards. Nobody here has those cards, so every number for them is an estimate and says so.
- Room above Low: Downtown on Medium took his laptop 17.8 ms of graphics time at 1080p, about 4.5 ms on an RTX 3050 by the estimate. New looks may bring a level up to about 10 ms estimated: 40 ms on his laptop for Medium, 55 ms for High, both at 1080p.
- What still blocks on every level: scripts and physics over 16.7 ms on his laptop, a hitch over 33 ms that wasn't there before, memory over 3,000 MB.
- New picture memory for the whole plan: 100 MB on Low, 1 GB on Medium, 2 GB on High and Ultra (most common cards have 8 GB).
- One Low gate run per batch of patches; Medium and up once per batch, for the record.
- No lower render scale and no fewer sun shadows Downtown (Will refused both). Higher is welcome above Low.
- Off limits: South Beach sand, the Service Bay wall, the shop photos, the Edge of the World waterfall files, how anything drives, the police rules, the demo's goals, the map.
- Free means the file's own page allows use in a game: CC0 first, then CC BY with credit. Nothing ripped from another game. No sign-ups, no paying.
- Model, picture and sound files never go in Git, except our own small art that his PC has no other way to get, in `docs/superpowers/patches/art/`. Every new file has a fallback, so the cloud copy without art still runs.
- Each stage ends with before and after pictures from the same cameras (docs/PC_JOBS.md P2) that Will judges.
- One agent at a time changes the look of the game (see Decision 7).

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
| 1 | Streets, pavements, plaza and walls that look like the real thing, windows with depth, shop fronts | None for the colours; fewer draws for the fronts | Approved, build now |
| 2 | Many more kinds of cars and colours on the road, cars parked along the whole route | Should save: with its shadow one car costs 21 to 171 draws today, a light copy 6 or 7 | Approved, build now |
| 3 | Twelve to twenty new people on the pavement, six cops in one uniform, staff in real clothes | Should save: a walker drops from 78,492 triangles to under 10,000 | Walkers and cops approved, building |
| 4 | Menus with their own look, real signs with parody names, one trash company | Signs: one material; menus: no more than today | Approved, building |
| 5 | Contact shading, glow, offices behind the glass, car paint, street reflections, a sharper picture | Uses the room the target cards have; Low only gets what costs nothing | Waits for this plan's yes |
| 6 | Four damaged cars repaired, roof units, props, animals | Fewer draws for the cars | Waits for this plan's yes |
| 7 | Real recordings everywhere, a voice for everyone | None expected | Sounds and voice clips approved |

Stages 1 and 2 are first because Will picked them. They are also a good start for speed on Low: cars are the heaviest thing on the street. The new wall shader hardly matters for speed: the PC measured the old way of reading pictures at only about 0.25 ms Downtown. It stays because it is what makes slab joints, dirt and deep windows possible.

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
- [ ] **Step 4: Patch** `S3-surface-box.patch`, one Low gate run with the batch. The PC measured the most this could save at about 0.25 ms Downtown, so it is done for the look it allows, not for speed.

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
  - `const KEEP_OUT: Array[String] = ["toyota_hilux", "bmw_m3_e30", "tesla_model_3"]`: known faults until Task 6.1 repairs them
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
- [ ] **Step 5: Patch** `T3-more-traffic.patch`, one Low gate run with the batch, at the default 30% and at 100%.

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

---

## Stage 3: people

Will, 3:36 AM: "Replace the walkers". 3:34 AM: six street cops "in the same uniform but I want different models for them, male and female in all parts". 3:35 AM: "we need more tan brown and black skin tones". Builder: the Models helper. Rows M01 to M05 in `look-plan/models.md`.

Source for all of it: Microsoft Rocketbox (MIT licence, github.com/microsoft/Microsoft-Rocketbox). 19 of them already walk in the game's own code in the cloud with nothing but a list of bone names (`look-plan/people_in_engine_test.jpg`). Today's suited walker costs 78,492 triangles and 11 draws and is nearly half the crowd; a new person costs 6,700 to 9,900 and 2 or 3.

### Task 3.1: six street cops and a desk sergeant

**Files:** Modify `scripts/human.gd:4-23` (`SCENE_PATHS`, `MODELS`, `GUARD_KIND`), `core/ai/pedestrian_agent.gd:141-154`, `core/ai/staff_manager.gd:43-44`, `modules/voice_npc/voice_role_catalog.gd` (voice per cop). On the PC only: `assets/characters/police/street_cop_1.glb` to `_6.glb`, `desk_sergeant.glb`, `uniform_albedo.png`. Test `tests/street_cop_audit.gd`, `.tscn`.

**Interfaces:**
- `Human.STREET_COPS: Array[String]`, six kinds, `street_cop_1` to `street_cop_6`: three men, three women, at least four of six tan, brown or black.
- `Human.cop_kind(seed_value: int) -> String`: always the same cop for the same number; falls back to `guard_suit` when the files are missing.
- The kind's name is also the voice's id, so face and voice never swap. Dispatchers are only heard.
- One uniform picture for all seven, badge and patch from `police_emblem.png` (Signs helper), our own invented force.

- [ ] **Step 1: Test:** `cop_kind` is stable and reaches all six in 60 tries; every cop has the walking, running, aiming and hands-on bones the game asks for; no cop wears the business suit when the files are there; all seven share one uniform picture; voice sex matches body.
- [ ] **Step 2: Bodies** in Blender in the cloud: one uniform body each for man and woman, seven heads, seam under the collar. Under 10,000 triangles, far version under 3,000, at most 3 materials.
- [ ] **Step 3: In the game:** foot chase, arrest, roadblock and precinct each in a picture. Patch `COP1-street-cops.patch`.

**Will judges:** can you tell the six apart in a chase, and do they look like one force?

### Task 3.2: new walkers

Will, 3:37 AM: "We can add more in this additional pass": more different people, not a fuller street. So 12 first, then up to 20.

**Files:** Modify `core/ai/pedestrian_manager.gd:29-30,370-400`, `core/ai/pedestrian_agent.gd:40,158` (`_formal_walk`), `scripts/human.gd:4-23`. On the PC only: `assets/characters/street/<name>.glb`. Test `tests/street_people_audit.gd`, `.tscn`.

- [ ] **Step 1: Test:** `CITY_MODELS` and `BEACH_MODELS` weights add up to 1 and name only kinds that exist; without the files today's walkers come back; no two people within 12 m of each other are the same person when others are free; suits keep the formal walk; 32 walkers cost fewer draws than today's 32.
- [ ] **Step 2: The mix:** 12 people, then up to 20, always more than half tan, brown or black, half women, young to old, dressed for Florida. Printed company names on clothes are painted over.
- [ ] **Step 3: Weight:** 1K pictures, hair as cut-out instead of see-through, far version under 3,000 triangles, at most 5 MB of picture memory each, 100 MB for twenty. How many walk at once stays as it is.
- [ ] **Step 4: Run** `npc_perf_audit`, `demo_slice_audit`, `systems_audit`, then on the PC one Low gate run with 60% people. Patch `P1-walkers.patch`.

**Undo:** the two weight tables back to today's.

### Task 3.3: real clothes for shop, harbor and beach people

**Files:** `core/ai/staff_manager.gd:39-50` (`LOOKS`), `prefabs/buildings/hero_speed_shop.gd:130` (its mechanic wears the player's body today), `hero_roadside_stop.gd:197`, `pedestrian_manager.gd:30`.

- [ ] Mechanic, clerks, dock workers, fisherman, bank staff and cargo contact get their own Rocketbox person from row M03; beach people from M04. Test: no staff member uses the bare tinted body or the player's body when the files are there; hand props (wrench, boxes, rod) still sit in the hand. Patch `P2-staff.patch`.

### Task 3.4: people start, stop and turn like people

- [ ] Starts, stops, quarter turns, phone, umbrella and sitting from the same project (M05), baked into `scripts/pedestrian_clips.gd` the way `tools/bake_reactions.js` does. Test: no foot slides more than 4 cm a step at walking speed; every clip ends in the pose the next one starts from. Patch `P3-movement.patch`.

---

## Stage 4: signs, menus and shop insides

Will, 2:59 AM: AAA quality for "the signs in the world and in game menus", "I want to say wow that's wild when I wake up", "realistic", "a unique font for the menus". 3:00 AM: "all signage is to be funny parodies of real companies", "any real names on models you can cover up". The dumpster "needs to match the trash truck". Builder: the Signs and menus helper (`look-plan/signs-menus.md`).

Rules for all of it: our own logos and colours, never a real logo redrawn or nearly copied; nothing about private people; fonts whose licence allows use inside a game, licence file kept beside the font; the shop photos stay.

### Task 4.1: menus with one look

**Files:** the menu scenes and scripts under `ui/` and `core/ui/` that the helper lists, one shared `Theme` file, `assets/fonts/` with its licence. Test `tests/menu_look_audit.gd`, `.tscn`.

- [ ] **Step 1: Test:** every menu button can still be reached and pressed with the controller alone, in the same order as today; no text is cut off at 1280x720 and 1920x1080; every menu uses the one theme and no default font is left.
- [ ] **Step 2:** pause and settings, map, speed shop, gun store, race events, demo end card, driving display. One idea throughout: a breeze-block motel wall lit by neon.
- [ ] **Step 3: Speed:** the driving display costs no more script time and draws than today (`fps_gate` prints both). Patch `UI1-menus.patch`.

### Task 4.2: shop boards

Done: 64 boards, `signs-menus/shop_boards.png` and `.json`. Task 1.4 puts them on the buildings.

### Task 4.3: real signs in place of floating words

Fourteen big buildings and sixteen roadside stops carry floating text today (`Label3D`).

- [ ] **Step 1: Test:** no `Label3D` is left as a shop sign; every shop's name in the world, on the map, in the menus and in the radio lines is the same parody name; signs are solid objects with a back; one material for all of them.
- [ ] **Step 2:** demo route first: plaza, pawn shop, Service Bay, Speed Shop, car wash, boulevard billboards. Patch `SIGN1-route-signs.patch`, then the rest as `SIGN2`.

### Task 4.4: the trash company

- [ ] Dumpster and trash truck get one invented company: same name, colours and joke, no real phone number or web address. Rooftop billboards and bus shelter ads get new art; the one with a real sports car goes. Patch `SIGN3-trash-and-ads.patch`.

### Task 4.5: something real inside the door

- [ ] Rows M06 to M09 of `models.md`: tyres, tool chest, barrel and vice at the Service Bay and Speed Shop, fridge and till in the stores, brushes in the car wash. CC0 pieces first; pieces that need a Sketchfab account wait for Decision 6. Each group replaces boxes and shares one picture, at most 2 draws more per shop. Test: the clerk's place, the counter and every door stay free. Patch `SHOP1-insides.patch`.

---

## Stage 5: light, glass and paint, by the new law

Builder: the Textures helper, rows L03 to L12 of its list. Will's new targets change this stage most: Medium no longer has to run well on his laptop, so what was switched off on December 20 to save it (contact shading, full picture size) comes back for the cards that Medium is meant for.

Now, from `core/autoload/graphics_preset_rules.gd`: Medium draws at 75% size with no contact shading and no screen reflections. Ultra draws at 150% in both directions, which at 4K is 5760x3240 with extra edge smoothing on top: more than twice the pixels of 4K, too much for any card we aim at.

| Task | What the player sees | Low (his laptop) | Medium (RTX 3050, 1080p) | High (3060, 4060, 5060, 1080p) | Ultra (4K, top cards) |
|---|---|---|---|---|---|
| 5.1 Picture size and edges | Crisp lines, no blur | 65% as now; 75% FSR 1 only if it still holds 60 | 100%, SMAA | 100%, 2x MSAA and SMAA | 100% at 4K; 150% only below 1440p |
| 5.2 Contact shading | Corners, gaps and things on the ground sit in soft shadow | off | SSAO at half size | SSAO and SSIL as now | full size |
| 5.3 Glow (L04, L03) | Halos on lamps, neon, headlights; the rest crisp | off unless free | on, screen mode | on | on |
| 5.4 Tower rooms (T09) | Believable offices behind the glass | yes | yes | yes | yes |
| 5.5 Car paint (L08, T18, T19) | Clear coat that catches the sun, faint smudges | tuned roughness only | all cars | all cars, metal flake | all cars, metal flake |
| 5.6 Street in the reflections (L10) | Buildings, not only sky, in glass, paint, wet road and sea | none | plaza, Crossroads, jetty | the same, refreshed more often, plus screen reflections | all, full size |
| 5.7 Sun shadows (L11) | Sharp at the foot, soft further off, further out | as now | as now | soft, 320 m | soft, 460 m |
| 5.8 Sharp roads far away (L06) | Lane lines stay clear | 4x | 16x | 16x | 16x |
| 5.9 Roofs, road marks, jetty boards, floors, moon (T11, T12, T14 to T17, T20) | Clay tiles, real cracks and manholes, salt-worn boards | 1K | 2K | 2K | 2K |

**Files:** `core/autoload/graphics_preset_rules.gd` (`viewport_spec`, `atmosphere_spec`), `core/atmosphere/world_atmosphere.gd`, `core/vehicles/car_spec_and_mod_helper.gd` (`apply_paint_tint`), `assets/textures/buildings/interior_atlas.png` (same 4 by 4 layout), materials of Stage 1.

- [ ] **Step 1: Test:** `tests/graphics_preset_audit` with this table; Ultra at 3840x2160 draws at 100% and at 1920x1080 at 150%; Low's settings are exactly today's; auto still picks Low on built-in graphics; a painted car has one paint material, shared by cars of the same colour.
- [ ] **Step 2: Build** 5.1, 5.2, 5.3 and 5.8 as one patch, `G1-levels.patch`: they are settings, and they're judged together. Then one patch each for 5.4 to 5.7 and 5.9.
- [ ] **Step 3: On the PC:** one Low gate run for the batch. Medium and High once each, for the estimate: Medium up to 40 ms and High up to 55 ms of graphics time on his laptop at 1080p. A reflection refresh may not hitch over 33 ms.
- [ ] **Step 4: Pictures** of each level from the same cameras, so Will sees what a player with each card sees. His laptop can draw them slowly; a picture doesn't need 60 FPS.

---

## Stage 6: repaired cars, street props and animals

Builder: the Models helper.

### Task 6.1: the four damaged cars

Found tonight: our own shrinking step (`tools/optimize_assets.py`) gave lamps and glass their full share first and left the paint panels as little as 3%. That tore the Hilux and the Tesla and dented the E30. The Maybach is solid black.

- [ ] **Step 1:** cut Will's originals again on his PC: 60,000 triangles, panels protected, outline kept, 57 materials to about 6, 2K body picture.
- [ ] **Step 2: Test** (`tests/vehicle_shape_audit.gd`): no hole wider than 3 cm in the silhouette against the original from eight sides; lamps, glass and plates present; wheels and size unchanged.
- [ ] **Step 3:** Will sees each car before and after. Only then do they come back into parking bays and traffic, with a light copy (Stage 2).

### Task 6.2: roof units, roller doors, fire escapes (M10)

- [ ] One shared picture, one draw per kind and city block, paid for by the box ledges that Task 1.4 removes. Patch `B1-city-bits.patch`.

### Task 6.3: props and animals (M11 to M16)

- [ ] Boxes, crates, camera, containers, forklift; chicken, cow, sheep, duck, dog from Rocketbox at real size. Same file names, so no code change. Test: `wildlife_pose_audit` on the PC, and every animal's height within 15% of a real one.
- [ ] Not ours: lamps, traffic lights, benches, bins, hydrants, trees, palms, the beach set, jet ski and mini-sub belong to Will's own model maker.

---

## Stage 7: sound and voices

Will, 2:51 AM: "I want real life recordings for everything not AI sounds". For speech he wants a voice for the AI to use that sounds like a person. Builders: the Sound helper (`look-plan/audio.md`) and the Voices helper (`look-plan/voices.md`).

### Task 7.1: the code that lets real recordings in

Done as patches: `SND1-effect-files.patch` (horn, crash, punch, explosion and the rest take files, the constant hum is gone, rain plays once) and `SND2-tyre-slides.patch` (drift, handbrake and burnout follow the tyres, 33 checks). Next `SND3-boats.patch`: each boat its own sound.

### Task 7.2: 220 real recordings

- [ ] PC job SND-A fetches them. The cloud checks, cuts, levels and loops them. Ten go to Will first: drift, handbrake, burnout, speedboat, water scooter, horn, big crash, explosion, punch, gulls. What he likes goes in with one install step (`tools/install_*audio.py`, `docs/SOUND_LIST.md`). His own 19 vehicle recordings stay.

### Task 7.3: things that are silent today

- [ ] Footsteps by ground, landing, swimming, car doors, gear changes, shop doors, five animals. Waits for Decision 2, because it's sound where there was none. Test: each ground names its own bank, no more than 12 at once, none for people further than 25 m.

### Task 7.4: a voice for everyone

- [ ] **Clips:** PC job V1 speaks 43 lines in made-up voices, two takes each: 25 shops, six street cops, two dispatchers, desk sergeant, the hosts. Radio and loudspeaker sound are added in the cloud. Will picks. He has already picked DJ Zonk's and kept Boone Walker's.
- [ ] **In the game,** after he has picked: 156 ready-made lines as files (about 15 MB), police lines through the radio and loudspeaker sounds that exist, 12 seconds apart as he decided. With voice chat off they play too if he says yes (Decision 3).
- [ ] **Live talk:** the new small voice tool in place of today's, held to 2 processor cores, each person's own voice. Test on his PC: 60 FPS on Low with someone talking.

---

## How it goes into the game

1. The PC's own two commits go up first, once Will says the waterfall is ready (`1cc1280` waterfall, `a65b6bf` trees, wet roads, police loading).
2. Then the patches, in this order, each its own commit: S1, S3, S4, T1 with T2, T4, T3, SND1, SND2, SND3, COP1, P1, UI1, SIGN1 to 3, S2, S5, then the later stages.
3. A patch goes in when it has: its test (and proof that the test can fail), a fresh reviewer's check, before and after pictures from Will's PC, the Low speed run of its batch, and Will's yes to the picture.
4. The lead dev stacks all patches on a fresh copy every time one is added and runs the checks on the whole pile, so they never meet for the first time on `main`.
5. One stage a day at most reaches `main`, so if something feels wrong to Will we know which.

**Undo:** every patch is one commit and one switch or table, named in its task. Art files stay on the PC and in Drive under new names; nothing old is deleted before Will says so.

## Where the free files come from

| Source | Licence | Used for | Who fetches |
|---|---|---|---|
| ambientcg.com, polyhaven.com | CC0 | ground, walls, roofs, garage and street props | PC jobs A2, A3; more once the picture is approved |
| github.com/microsoft/Microsoft-Rocketbox | MIT, notice kept in the credits | people, cops, movement, farm animals | cloud |
| freesound.org, bigsoundbank.com, National Park Service | CC0, public domain, a few with credit | sounds | PC job SND-A, no account |
| sketchfab.com | CC BY, credit in the game | fridge, forklift, container, cat | only if Will opens a free account (Decision 6) |
| svs.gsfc.nasa.gov | free, no NASA logo | the moon | PC, small |
| Made by us | ours | signs, menus, badge, uniform, light cars, car wash brushes | cloud |

Rules when fetching: read the licence on the file's own page that day, save page, licence words and date beside the file, nothing ripped from another game, no copies from other places when a site refuses.

**Meshy** (his 3D generator plugin) and **mojulo** (his 3D studio plugin) aren't needed for any task here. Meshy costs credits, so if a free model can't be found the plan names it and asks him first. mojulo needs a program on his PC; nothing here depends on it.

## Decisions for Will

Each with my pick. Nothing waits on them except where it says so.

1. **Brighter ground and evening shade** (Task 1.1, picture ready). Pick: yes.
2. **Sound for things that are silent today** (Task 7.3). Pick: yes.
3. **Spoken lines with voice chat off too** (Task 7.4). Pick: yes.
4. **A real burnout with smoke.** The wheels spin at 2 to 4 m/s on the spot today and a real one is 10 to 20. It changes how cars pull away. Pick: yes, as a separate change he drives before it stays.
5. **Clay roofs in Estates and Old Town, believable offices in the towers, street lamps from about 5:45 PM** (Tasks 5.6, 5.2, 1.1). Pick: yes to all three.
6. **A free Sketchfab account** for four or five better props. Only he can open it. Pick: later.
7. **One agent at a time on the look of the game.** Tonight three tools change it: our helpers, the speed session and Antigravity. Pick: after the waterfall, everything goes through the lead dev's order.
8. **The body you play as.** Its source and licence were never written down. Pick: a new body before anyone else plays.
9. **Copy the 403 art files that exist only on his PC to his Drive.** Pick: yes.
