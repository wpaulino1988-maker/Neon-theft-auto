# New look and sound: the plan

**Finished, 24 December 2026.** All of it is on `main` except burnouts (T5) and the voice recordings (7.4): [LATER.md](../../LATER.md). The open tick boxes below were never kept up; they aren't open work.

> **Where it stands, 2026-12-23, 6:45 PM.** Everything Will approved and that was built has passed on his laptop together: 60 FPS on Low at all four spots (job F1). It's on `main` and in his game folder. Will, 7:51 PM, on the rest: "Everything approved"; the order is in docs/LATER.md. **The table "Status by stage" below is what counts.** The checkboxes further down were never ticked while the work ran: they're the building instructions, not the state. What's open, in ten batches, stands in [docs/LATER.md](../../LATER.md), with its files.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the island look like a real Florida-style coast from the first step on the plaza to the jetty, and finish its sounds, without losing frame rate.

**Architecture:** Swap or relight what is there, never add features. Each stage first takes weight out (draws, heavy models), then spends part of it on looks. The cloud writes the code and does the Blender work; Will's PC downloads, imports, takes the pictures and measures.

**Tech stack:** Godot 4.7.2 Forward+ on Direct3D 12, typed GDScript, Godot shaders, Blender 5.3 (Python), CC0 pictures and models.

**Spec:** Will's words of 2026-12-23 (section "What Will asked for"), [LEAD_DEV.md](../../../LEAD_DEV.md), and the three helper lists named in "Where the free files come from".

## What Will asked for

- 2:51 AM: "I want real life recordings for everything not AI sounds". For the spoken voices he wants a voice for the AI to use, a different one for each radio host and shop worker, and the cops' voice "extremely unique".
- "An extremely detailed plan on how to improve the textures/models and over looks of the game", "finding them for free online", "finish the audio files", "We are going to improve it 100x."
- 2:31 AM, to the outline: "Dx 12 work goes in for sure, 4. Definitely 5. Yes we need more traffic and parked cars if possible." 4 is streets and walls, 5 is traffic. So stages 1 and 2 may be built now. He has since said yes to stages 3, 4 and 7 (table below); stages 5 and 6 wait for his yes (Decision 1).
- 3:48 AM, on the first shop fronts: "I like the shop fronts but I feel like you can do better, think palm beach and south beach with Manhattan as the main urban area". That is the look of the whole city now (next section).
- 3:51 AM: "Also make the stores have road signs. Also billboards that are digital and old school paper with some of the paper ones older and weathered need added. At the beach I want NPCs to act like they are at the beach. We need to figure swimming animations as well."
- 3:55 AM: "we need to make a shop where boats are call it a boat and tackle. Also fishing would be kinda fun and funny at the shop at the edge of the world. Or maybe make a better name".
- Standing: "No do not want to add anything else to the game just improving what we have". The things of 3:51 and 3:55 AM are his own exceptions.

## The city's look (Will, 2026-12-23, 3:48 AM)

"I like the shop fronts but I feel like you can do better, think palm beach and south beach with Manhattan as the main urban area". This decides the look of every building, sign, awning, colour and piece of street from now on. Real streets and hotels are only for reference: our own designs, parody names, no copy of a real building.

**Three that Will named**

| Area (name in the code) | Think of | Walls and shape | Ground floor | Roof and extras | Colours | At night |
|---|---|---|---|---|---|---|
| Downtown (`downtown`) | Fifth and Sixth Avenue | Glass towers beside pale limestone towers from the 1920s and 30s that step back as they rise; tall narrow windows in straight rows, stone bands, bronze frames | Double-height shop glass in dark metal, stone piers, revolving doors, long canopies over the pavement, flagpoles | Stepped tops, water tanks and machine rooms, thin masts | Limestone, granite grey, bronze, deep green glass | White and gold shop light, a few big restrained signs, lit tower tops |
| Midtown (`midtown`) | SoHo, Chelsea, Hell's Kitchen | Red and brown brick and painted cast iron, 5 to 12 floors, deep cornices, stone sills | Narrow shops wall to wall: deli, pizza, laundry, bar; roller shutters, cloth awnings, crates by the door | Fire escapes on the street side, wooden water tanks | Brick red, oxblood, cream, bottle green | Neon in every second window, vertical signs down the block |
| South Beach (`marina`) | Ocean Drive, 1930s Art Deco | 2 to 5 floors, rounded corners, "eyebrow" ledges over the windows, three stripes around the building, a tall fin in the middle with the hotel's name | Raised porch with thin columns, café tables' space, striped awnings, terrazzo step, glass-brick corners | Flat with a stepped centre, round "porthole" windows | White, mint, coral, sky blue, butter yellow, one accent each | Neon lines along every ledge and the fin: pink, turquoise, violet |
| Estates (`estates`) | Palm Beach, Worth Avenue | Cream and pale pink stucco, arches, loggias, dark wood doors, black iron balconies, shutters | Quiet luxury shops under arches, small gold letters, clipped hedges in pots | Low clay tile roofs with deep eaves, chimneys, small towers | Cream, blush, sage, white, terracotta | Warm lanterns, no neon at all |

**The rest: Will said "Good to go" at 3:54 AM.** He sees a picture of each before it goes in the game. The first three come first.

| Area | Think of | In one line |
|---|---|---|
| Neon strip (`neon`) | Times Square and the Lower East Side, with Wynwood's painted walls | Brick and glass stacked with vertical signs, whole walls painted by an artist |
| Old Town (`civic`) | Española Way and Little Havana | Warm stucco, arcades over the pavement, wooden balconies, hand-painted signs |
| Harbor (`industrial`) | Red Hook, Brooklyn, and the Miami River | Brick warehouses with arched windows and faded painted adverts, corrugated sheds |
| Southside and the Crossroads stops | US 1, old Florida roadside | Breeze-block motels, zigzag roofs, neon arrows; the menus' motel look comes from here |
| Suburbs (`suburbs`) | 1960s South Florida ranch houses | Low roofs, carports, breeze-block screens, pale stucco, one palm in front |
| Coast roads | Highway A1A | Bait shops, wooden shacks in faded paint, shell shoulders |
| Highlands and airfield | as they are | No change |

**How it's built, so three helpers don't collide**

- One table, `core/world/district_look.gd` (Textures helper): for each area its wall kinds, window rhythm, ground floor kind, colours, night colours. `add_building` gets the area's name as a last, optional argument.
- The wall shader draws everything flat: windows, sills, bands, shop glass, neon lines (Textures helper).
- **Whatever stands out from the wall or on the roof** is a real piece from one shared set, `assets/props_world/city_bits.glb`, one picture, one material, one batch per kind and city block (City pieces builder): water tank, fire escape, cornice, canopy, cloth awning, flagpole; Deco fin, eyebrow ledge, porch with columns; arch, iron balcony, shutters, clay roof, lantern. Placed by `core/world/city_bits.gd`, `static func dress(arch, look, pos, width, depth, height, rot_y, seed_value)`, called once at the end of `add_building`. Gone beyond 120 m, on Low beyond 60 m with half the kinds.
- Signs (Signs helper): the 64 boards get an area in `shop_boards.json` (`"look": "downtown|midtown|marina|estates|neon|civic|industrial|roadside|any"`), and a second sheet, `blade_signs.png`, 2048 x 2048, 16 columns by 2 rows of 128 x 1024: vertical signs and hotel names for the fins.
- Footprints, positions and collision stay. Where a tower steps back, its collision steps back too, so nobody flies into thin air. Not touched: trees and palms (Will's model maker), shop photos, the waterfall, the Service Bay wall, South Beach sand.

## Global constraints

- One version: `main`, no branches. Look changes are built as patches in `docs/superpowers/patches/` and go on `main` only after a speed check on Will's PC.
- **Speed is the project law in LEAD_DEV.md** (Will, 3:37 to 3:40 AM: "let's aim for the available GPUs most used on steam", "ultra high setting for 4k playing and low for my laptop", "Make that law for this project"). Low on his laptop holds 60 FPS: that is the only speed pass or fail. Medium aims at an RTX 3050 at 1080p, High at an RTX 3060, 4060 or 5060 at 1080p, Ultra at 4K on the top cards. Nobody here has those cards, so every number for them is an estimate and says so.
- Room above Low: Downtown on Medium took his laptop 17.8 ms of graphics time at 1080p, about 4.5 ms on an RTX 3050 by the estimate. New looks may bring a level up to about 10 ms estimated: 40 ms on his laptop for Medium, 55 ms for High, both at 1080p.
- What still blocks on every level: scripts and physics over 16.7 ms on his laptop, a hitch over 33 ms that wasn't there before, memory over 3,000 MB, picture memory over 6 GB on Medium.
- New picture memory for the whole plan: 100 MB on Low, 1 GB on Medium, 2 GB on High and Ultra (most common cards have 8 GB). Low's 100 MB is shared out: ground 12 (1K there, 2K above), walls and roofs 12, city pieces and signs 16, light cars 20, people 30 (512 pixels there, 1K above), the rest 10. Low loads the small pictures, not the big ones shrunk.
- One Low gate run per batch of patches; Medium and up once per batch, for the record.
- No lower render scale and no fewer sun shadows Downtown (Will refused both). Higher is welcome above Low.
- Off limits: South Beach sand, the Service Bay wall, the shop photos, the Edge of the World waterfall files, how anything drives, the police rules, the demo's goals, the map.
- Free means the file's own page allows use in a game: CC0 first, then CC BY with credit. Nothing ripped from another game. No sign-ups, no paying.
- Model, picture and sound files never go in Git, except our own small art that his PC has no other way to get, in `docs/superpowers/patches/art/`. Every new file has a fallback, so the cloud copy without art still runs.
- Each stage ends with before and after pictures from the same cameras (docs/PC_JOBS.md P2) that Will judges.
- One agent at a time changes the look of the game.
- Nothing new may load for the first time in the middle of play: every person, car and sign in the tables is loaded while the loading screen is up.

## Review focus

What is most likely to go wrong for a player, though no old test would catch it:

1. A light car is stolen: the car you drive must be the same model and the same colour as the one you saw.
2. A parked car is hit at speed, shot, or blown up: it must move, take damage and never stay as an invisible wall.
3. The new files are missing (cloud copy, or a sync not done yet): the old look must come back, with no error and no empty street.
4. The car right beside the player: a light copy seen from one metre must not look like a toy.
5. Rain and night: brighter ground must still darken when wet, and the night must not turn grey or blown out.
6. The first cop or a new walker appears in the middle of a chase: no freeze. The speed run stands still at four spots, so a test has to look for it (Tasks 3.1, 3.2).
7. The graphics level is changed in the pause menu: number of cars, picture size and people must follow at once, not after a restart (Tasks 2.3, 5.1).
8. The stand-in clerk steps aside when the real shop worker has loaded: same face and same voice before and after (Task 3.3).
9. A spoken line says a shop's old name: names are fixed before the last lines are recorded (Tasks 4.3, 7.4).

## Status by stage (2026-12-23, 6:45 PM)

| Stage | Built, passed in F1 | Not built, or waiting |
|---|---|---|
| 0 Finished work | Trees, wet reflections, police loading (on `main` since the morning) | |
| 1 Streets and walls | 1.1 brightness and shade, 1.3 wall shader, 1.4 windows and shop fronts, 1.6 for Manhattan, South Beach and Palm Beach, solid paving | 1.2 new ground pictures, 1.5 new wall pictures and dirt, 1.6 for the other districts |
| 2 Traffic | 2.1 to 2.4, and the four repaired cars in traffic | |
| 3 People | 3.1 cops, 3.2 walkers, 3.3 a body for every shop worker, 3.5 beach and swimming | 3.4 starts, stops and turns; voices (3.3, 7.4) |
| 4 Signs and menus | 4.1 to 4.4, 4.6, 4.5 for the Service Bay, Speed Shop and roadside stores | 4.5 for the 24/7 Corner Market; the trash truck |
| 5 Light and glass | 5.1, 5.2, 5.3, 5.8 (the four levels), 5.4 tower rooms | 5.5 car paint, 5.6 street in the reflections, 5.7 sun shadows, 5.9 roofs, road marks, boards, moon |
| 6 Cars, props, animals | 6.1 the four damaged cars | 6.3 props and animals |
| 7 Sound and voices | 7.1 to 7.3 | 7.4 voices (Will listens first); burnouts (he drives one first) |
| 8 Boat shop and fishing | 8.1 the shop, fishing at the jetty and at the edge | Five secret sets, six toys |

## The order, and why

| Stage | What Will sees | Speed | Status |
|---|---|---|---|
| 0 | Fuller trees, lamp and neon reflections on wet roads, no freeze when the first police car arrives | Measured by the speed session | Finished by "Game quality with DX12 fix", approved, waiting on the PC |
| 1 | Streets and walls that look like the real thing; Manhattan, South Beach and Palm Beach fronts you can look into; water tanks, fire escapes, Deco fins, arches | None for the colours; fewer draws for the fronts | Approved, build now |
| 2 | Many more kinds of cars and colours on the road, cars parked along the whole route | Should save: with its shadow one car costs 21 to 171 draws today, a light copy 6 or 7 | Approved, build now |
| 3 | Twelve to twenty new people on the pavement, six cops in one uniform, staff in real clothes, people who enjoy the beach, real swimming | Should save: a walker drops from 78,492 triangles to under 10,000 | Walkers, cops, beach life and swimming approved, building |
| 4 | Menus with their own look, real signs with parody names, road signs for every store, digital and weathered billboards, one trash company | Signs: one material a kind; menus: no more than today | Approved, building |
| 5 | Contact shading, glow, offices behind the glass, car paint, street reflections, a sharper picture | Uses the room the target cards have; Low only gets what costs nothing | His yes: 4:30 AM |
| 6 | Four damaged cars repaired, roof units, props, animals | Fewer draws for the cars | His yes: 4:30 AM |
| 7 | Real recordings everywhere, a voice for everyone | None expected | Sounds and voice clips approved |
| 8 | "Knot My Boat" at the jetty, fishing there and at the edge of the world, five secret sets, six toys | One building, nothing runs when nobody is near | His yes: 3:55 to 4:14 AM. Last in the order |

Stages 1 and 2 are first because Will picked them. They are also a good start for speed on Low: cars are the heaviest thing on the street. The new wall shader hardly matters for speed: the PC measured the old way of reading pictures at only about 0.25 ms Downtown. It stays because it is what makes slab joints, dirt and deep windows possible.

---

## Stage 0: finished work, waiting for its pictures

Owner: "Game quality with DX12 fix". Nothing here is a new step.

- Fuller trees (`core/world/world_prop_assets.gd`, `shaders/foliage_palette_wind.gdshader`), wet road reflections (`shaders/road_nfs.gdshader`), first police cars built while loading (`modules/police/police_module.gd`), two outdated tests fixed.
- It commits them on the PC, asphalt colour left out (Stage 1 does that at its source), and makes before and after pictures in `C:\Dev\nta-look`.
- It goes to GitHub together with the waterfall. Will to the speed session, 3:45 AM: "Check it over to make sure it's ready, then push". He likes the wet streets and trees, and said no to a cheaper far-off sea and to slower sky reflections.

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

- [ ] T05 stucco, T06 concrete, T07 brick, T08 sheet metal (PC job A3) into Tasks 1.3 and 1.4's shaders, each divided by its own average with `SurfaceTone`. Drip streaks T13 under roof lines and sills, a grubby band at the foot of walls. Roofs T14 and T15 come with Task 1.6. At most 25 MB of pictures. Patch `S5-wall-pictures.patch`, same views.

### Task 1.6: every district its own city

Will has seen Task 1.4's picture and wants more: Manhattan in the middle, South Beach and Palm Beach at the edges. Two builders, one line of code where they meet.

**Files:** Textures helper: create `core/world/district_look.gd`; modify `shaders/facade.gdshader`, `core/world/building_architect.gd:286` (`add_building`), `core/world/district_chunk_3d.gd:410-512` (passes the area's name and takes colours from the table). City pieces builder: create `tools/blender/make_city_bits.py`, `core/world/city_bits.gd`; on the PC only `assets/props_world/city_bits.glb`. Tests `tests/district_look_audit.gd`, `tests/city_bits_audit.gd` with their `.tscn`.

**Interfaces:**
- `class_name DistrictLook`, `static func for_area(area: StringName) -> Dictionary`: `walls`, `rows`, `ground`, `day`, `night`, `pieces`. Unknown or empty area gives today's look.
- `BuildingArchitect.add_building(pos, width, depth, height, style, tint, rot_y := 0.0, add_neon := false, look := &"")`: `look` is new and last, so no caller breaks.
- `class_name CityBits`, `static func dress(arch: BuildingArchitect, look: StringName, pos: Vector3, width: float, depth: float, height: float, rot_y: float, seed_value: int) -> int`: called once at the end of `add_building`, returns how many pieces it placed. Without the model file it places plain boxes in tests and nothing in the game.

- [ ] **Step 1: Test the table:** all ten areas have an entry; the same position gives the same building twice; footprint, position and collision are today's to the millimetre, except where a tower steps back: there its collision steps back with it; Estates have no neon; with an empty area the picture is today's.
- [ ] **Step 2: Test the pieces:** same seed, same pieces; none within 0.4 m of a door, none below 4.5 m over a road, none inside another building; one draw per kind and city block; Low at most half the kinds and none beyond 60 m; 120 m above Low.
- [ ] **Step 3: Midtown and South Beach first,** then Downtown, then the Estates, then the others (his yes to the direction: 3:54 AM), each with its own picture.
- [ ] **Step 4: Pictures** of the same corner before and after, day and night, at eye height and from across the street. Patches `S6-district-fronts.patch` and `S7-city-pieces.patch`, in that order. PC: the same views, one Low run with the batch.

**Will judges:** without a street name, would you know which part of town you're in?
**Undo:** `DistrictLook.enabled = false` gives today's city.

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
  - `const KEEP_OUT: Array[String] = ["toyota_hilux", "bmw_m3_e30", "tesla_model_3", "mercedes_maybach_2022"]`: known faults until Task 6.1 repairs them
  - `static func has(model_id: String) -> bool`
  - `static func build(model_id: String, paint_hex: int, faces_minus_z := false) -> Node3D`: node `BodyVisual`, child 0 the body (`Body`, with near and far meshes under it), children 1 to 4 the wheels. Null when `has` is false.
  - `static func set_lights(visual: Node3D, front: float, rear: float) -> void`
  - `static func spin_wheels(visual: Node3D, metres: float) -> void`
  - `static func register_for_test(id: String, body: Mesh, wheel: Mesh, albedo: Texture2D, orm: Texture2D) -> void`

- [ ] **Step 1: Test** (runs without art, with a box car registered for the test): missing files give null and today's visual; near, far and four wheels exist; the nose points along the direction of travel for a car on `BACKWARDS_MODELS` and one that isn't (`tests/demo/population.gd` reads child 0 as the body, so keep that order); front and rear lights answer separately; a kept-out car may drive only when its light copy exists and it isn't in `KEEP_OUT`; eight cars of one kind add no more draws than two.
- [ ] **Step 2: Run, see it fail. Step 3: Implement.** Near until 35 m, far to the car's draw distance, no overlap margin (HANDOFF.md warns why). Cars of one kind share meshes and material; the paint is an instance uniform.
- [ ] **Step 4: Lamps** at the front and back of the body are told apart in the shader by which half of the car they are on.
- [ ] **Step 5: Run** the new audit, `traffic_night_audit`, `traffic_awareness_audit`, `traffic_blocked_audit`, `traffic_temperament_audit`, `traffic_parked_audit`, `starter_fleet_audit`, `demo_slice_audit`, `check.cmd`.
- [ ] **Step 6: Patch** `T1-light-traffic.patch`. On the PC: today's car beside its light copy at 2 m, 8 m and 25 m, and one Low run together with T2 to T4.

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
- [ ] **Step 2: Implement.** Low is the level that counts, so it must gain too: its number is still worked out from 24 and then capped at 10, `mini(target_count(24, density, night), 10)` in place of the 3 on line 557. Test: 7 cars on Low at 30% by day, 10 at 100%. The level is read again when it changes in the menu; today only once at the start (line 183). No car closer than 18 m to the next in its lane, as today.
- [ ] **Step 3: Game logic:** 36 cars at 100%, `perf_audit` and the gate's CPU breakdown. Physics and scripts stay under 16.7 ms on Will's laptop, or the number steps down by 6 until they do.
- [ ] **Step 4: Traffic still flows** at 100% for 120 s: no car stands more than 20 s except at a red light.
- [ ] **Step 5: Patch** `T3-more-traffic.patch`. The gate gets `--gate-traffic=` and `--gate-people=` (0 to 100, forced like its other settings), and the one Low run of the batch is done at 100% traffic, the worst case.

His slider stays where he put it. From Medium up 5% becomes two cars and the demo's 35% eleven at its start instead of seven. On Low the demo's start gets seven instead of three.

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

**Files:** Modify `scripts/human.gd:4-23` (`SCENE_PATHS`, `MODELS`, `GUARD_KIND`), `core/ai/pedestrian_agent.gd:141-154`, `core/ai/staff_manager.gd:43-44`, `modules/police/police_module.gd:293` (`_create_officer` chooses the person), `modules/voice_npc/voice_role_catalog.gd` and `voice_npc_module.gd:707-718` (every officer has the one voice `am_adam` there today). On the PC only: `assets/characters/police/street_cop_1.glb` to `_6.glb`, `desk_sergeant.glb`, `uniform_albedo.png`. Test `tests/street_cop_audit.gd`, `.tscn`.

**Interfaces:**
- `Human.STREET_COPS: Array[String]`, six kinds, `street_cop_1` to `street_cop_6`: three men, three women, at least four of six tan, brown or black.
- `Human.cop_kind(seed_value: int) -> String`: always the same cop for the same number; falls back to `guard_suit` when the files are missing.
- The kind's name is also the voice's id, so face and voice never swap. Dispatchers are only heard.
- One uniform picture for all seven, badge and patch from `police_emblem.png` (Signs helper), our own invented force.

- [ ] **Step 1: Test:** `cop_kind` is stable and reaches all six in 60 tries; every cop has the walking, running, aiming and hands-on bones the game asks for; no cop wears the business suit when the files are there; all seven share one uniform picture; man or woman comes from the person, not from the coin toss on `pedestrian_agent.gd:137`, and the voice matches; no cop is out twice while another is free; after loading, `Human._scene_cache` holds all seven and nothing is loaded later. Without art the test registers box people, as Task 2.1 does with cars, and prints "SKIPPED, no art" for what it can't see.
- [ ] **Step 2: Bodies** in Blender in the cloud: one uniform body each for man and woman, seven heads, seam under the collar. Under 10,000 triangles, far version under 3,000, at most 3 materials.
- [ ] **Step 3: In the game:** foot chase, arrest, roadblock and precinct each in a picture. Patch `COP1-street-cops.patch`.

**Will judges:** can you tell the six apart in a chase, and do they look like one force?

### Task 3.2: new walkers

Will, 3:37 AM: "We can add more in this additional pass": more different people, not a fuller street. So 12 first, then up to 20.

**Files:** Modify `core/ai/pedestrian_manager.gd:8` (`DEFAULT_KIND` still builds the old 78,492-triangle man), `:29-30`, `:368-400` (`BEACH_MODELS["ubc"]` is written into the code there), `:578-580`, `core/ai/pedestrian_agent.gd:40,158` (`_formal_walk`), `scripts/human.gd:4-23`, `tests/people_look_audit.gd:40-50` (demands the old beach body). On the PC only: `assets/characters/street/<name>.glb`. Test `tests/street_people_audit.gd`, `.tscn`.

**Interface:** `PedestrianManager.pick_model(district_id: String, rng: RandomNumberGenerator, taken: Array[String] = []) -> String`: `taken` holds who is within 12 m already.

- [ ] **Step 1: Test:** `CITY_MODELS` and `BEACH_MODELS` weights add up to 1 and name only kinds that exist; without the files today's walkers come back; no two people within 12 m of each other are the same person when others are free; suits keep the formal walk; every kind in the tables is loaded before play starts and none after; no person has more than 3 surfaces (counted on the mesh, because nothing is drawn without a window).
- [ ] **Step 2: The mix:** 12 people, then up to 20, always more than half tan, brown or black, half women, young to old, dressed for Florida. Printed company names on clothes are painted over.
- [ ] **Step 3: Weight:** 1K pictures, hair as cut-out instead of see-through, far version under 3,000 triangles, at most 5 MB of picture memory each above Low; Low uses 512 pixel pictures, 1.5 MB each, 30 MB for twenty. How many walk at once stays as it is.
- [ ] **Step 4: Run** `npc_perf_audit`, `demo_slice_audit`, `systems_audit`, then on the PC one Low run with COP1 at `--gate-people=60`. Patch `P1-walkers.patch`.

**Undo:** the two weight tables back to today's.

### Task 3.3: every shop worker their own body, face and voice

`tools/voice_lab/cast.json` already says who works where: 25 shops, men and women of 20 to 70. The bodies have to match. Today the stand-in clerk is always the same man with one skin colour (`modules/voice_npc/npc_clerk_prop.gd:65`), the real one is man or woman by a coin toss (`core/ai/staff_npc.gd:42`), and every roadside store speaks with one voice (`hero_roadside_stop.gd:197`).

**Files:** create `core/ai/shop_cast.gd`; modify `npc_clerk_prop.gd:60-68`, `staff_npc.gd:38-60`, `core/ai/staff_manager.gd:39-50` (`LOOKS`), `prefabs/buildings/hero_speed_shop.gd:130` (its mechanic wears the player's body today), `hero_gun_store.gd:54`, `hero_roadside_stop.gd:197`. Test `tests/shop_cast_audit.gd`, `.tscn`.

**Interface:** `class_name ShopCast`, `static func for_shop(shop_id: String) -> Dictionary`: `kind`, `female`, `voice_id`, `name`. Read by the stand-in and the real worker, so the person doesn't change in front of the player.

- [ ] **Step 1: Test:** every shop id in the game has an entry and every entry a body of the right sex and a voice in `cast.json`; stand-in and real worker are the same person; no worker uses the bare tinted body or the player's body when the files are there; hand props (wrench, boxes, rod) still sit in the hand; more than half are tan, brown or black.
- [ ] **Step 2:** mechanic, clerks, dock workers, fisherman and cargo contact from row M03, 6 beach people in swimwear from M04 with the same mix of skin tones. No bank staff: the bank has no place for one today, and adding it would be a new feature. Patch `P2-staff.patch`.

### Task 3.4: people start, stop and turn like people

- [ ] Starts, stops, quarter turns, phone, umbrella and sitting from the same project (M05), baked into `scripts/pedestrian_clips.gd` the way `tools/bake_reactions.js` does. Test: no foot slides more than 4 cm a step at walking speed; every clip ends in the pose the next one starts from. Patch `P3-movement.patch`.

### Task 3.5: people who are at the beach, and real swimming

Will, 3:51 AM: "At the beach I want NPCs to act like they are at the beach. We need to figure swimming animations as well." Builder: the Beach helper (`look-plan/beach.md`). Today beach walkers walk as they do Downtown, and the player swims by walking upright in the water (`core/player/player_swim_helper.gd:32`).

**Files:** create `core/ai/beach_life.gd`, `scripts/beach_clips.gd`; modify `core/player/player_swim_helper.gd`, and one call each in `core/ai/pedestrian_manager.gd` and `pedestrian_agent.gd`, on top of `P1`. Tests `tests/beach_life_audit.gd`, `tests/swim_audit.gd` with their `.tscn`.

**Interfaces:**
- `class_name BeachLife`, `static func activity_for(pos: Vector3, hour: float, rain: float, seed_value: int) -> StringName`: `&"lie"`, `&"sit"`, `&"stroll"`, `&"wade"`, `&"chat"`, `&"phone"`, `&"lotion"`, `&"jog"`, `&"catch"`, `&"swim"`, or `&""` for a normal walk.
- `static func place_for(activity: StringName, pos: Vector3) -> Transform3D`: lounger, towel, water's edge or water, from the beach set that is in the game.

- [ ] **Step 1: Test the beach:** each activity only where it belongs (nobody lies in the sea or on the road, nobody wades deeper than the waist); nobody lies down at night or in rain; two people never share a towel; at a gunshot everyone gets up and runs within 1.5 s; no more people than the crowd has today; someone lying down thinks at most once a second.
- [ ] **Step 2: Test the swimming:** head out of the water in calm sea and in the biggest waves; crawl when moving, fast crawl when sprinting, treading water when still; changes take 0.2 to 0.4 s; speed, diving and climbing out are exactly today's; the same after getting off a boat, out of a sinking car and under fire.
- [ ] **Step 3: Motions** recorded from real people (Rocketbox, MIT; or CC0), made by hand only where none is free, and then said so.
- [ ] **Step 4: Pictures** in rows of frames: a full beach at noon, sunset, the swim strokes from the side. Patches `BEACH1-beach-life.patch`, `SWIM1-swimming.patch`.

**Will judges:** would you want to be on that beach? Does he swim like a person?
**Undo:** `BeachLife.enabled = false`; the swim helper falls back to today's pose without its clips.

---

## Stage 4: signs, menus and shop insides

Will, 2:59 AM: AAA quality for "the signs in the world and in game menus", "I want to say wow that's wild when I wake up", "realistic", "a unique font for the menus". 3:00 AM: "all signage is to be funny parodies of real companies", "any real names on models you can cover up". The dumpster "needs to match the trash truck". Builder: the Signs and menus helper (`look-plan/signs-menus.md`).

Rules for all of it: our own logos and colours, never a real logo redrawn or nearly copied; nothing about private people; fonts whose licence allows use inside a game, licence file kept beside the font; the shop photos stay.

### Task 4.1: menus with one look

**Files:** the menu scripts under `core/ui/`, `modules/garage/speed_shop_menu.gd`, `modules/combat/gun_store_menu.gd`, one shared `Theme` file, `assets/fonts/` with its licence. Test `tests/menu_look_audit.gd`, `.tscn`.

- [ ] **Step 1: Test:** every menu button can still be reached and pressed with the controller alone, in the same order as today; no text is cut off at 1280x720 and 1920x1080; every menu uses the one theme and no default font is left.
- [ ] **Step 2:** pause and settings, map, speed shop, gun store, race events, demo end card, driving display. One idea throughout: a breeze-block motel wall lit by neon.
- [ ] **Step 3: Speed:** the driving display costs no more script time and draws than today (`fps_gate` prints both). Patch `UI1-menus.patch`.

### Task 4.2: shop boards

Done: 64 boards, `signs-menus/shop_boards.png` and `.json`. Task 1.4 puts them on the buildings.

### Task 4.3: real signs in place of floating words, and road signs for every store

Fourteen big buildings and sixteen roadside stops carry floating text today (`Label3D`, made in `prefabs/buildings/hero_building_base.gd:200`, `_add_sign`). Will, 3:51 AM: "make the stores have road signs".

**Files:** create `core/world/shop_signs.gd`; modify `hero_building_base.gd` (`_add_sign`), and where names live: `core/world/crew_catalog.gd`, `core/world/base_island_world.gd:17-18`, `hero_auto_garage.gd:7,103`, `modules/voice_npc/vehicle_radio_module.gd:84,92` (radio lines). Tests that name the old shops change with it: `car_specs_and_mods_audit.gd:163`, `visual_snapshot_test.gd:449-456`, `roadside_look_audit.gd:74`. Test `tests/shop_signs_audit.gd`, `.tscn`.

- [ ] **Step 1: Ids first.** `NpcClerkProp` uses the shop's *name* as its id when none is given. Give every shop a fixed id, so saves, discounts and voices survive a new name.
- [ ] **Step 2: Test:** no `Label3D` is left as a shop sign; every shop's name in the world, on the map's label, in the menus and in the radio lines is the same parody name; signs are solid objects with a back; every shop the player can enter has a road sign that a driver sees from 60 m on the side they come from; signs stand 3 m or more from the lane, cover no door, traffic light or other sign; a sign pole hit by a car behaves like the poles in the game now; one material for all.
- [ ] **Step 3: By district:** low stone or gold letters in the Estates, a pole sign with an arrow on the roadside, vertical signs on the wall Downtown and in Midtown where there is no room for a pole, a Deco sign in South Beach.
- [ ] **Step 4:** demo route first: plaza, pawn shop, Service Bay, Speed Shop, car wash, boulevard. Patch `SIGN1-route-signs.patch`, then the rest as `SIGN2-all-signs.patch`.

### Task 4.4: billboards, and the trash company

Will, 3:51 AM: "billboards that are digital and old school paper with some of the paper ones older and weathered". Rooftop billboards exist (`building_architect.gd:485-529`, `WorldPropAssets.get_billboard_mat`); new ones stand by the road.

**Files:** create `core/world/billboards.gd`, `shaders/billboard_ad.gdshader`; art `assets/textures/signs/billboard_ads.png` (2048 x 2048, 2 by 4 ads of 1024 x 512). Test `tests/billboards_audit.gd`, `.tscn`.

- [ ] **Step 1: Test:** three kinds on one frame: digital (glows by night, dimmer by day, a new ad every 8 seconds), fresh paper, old paper (bleached, torn, an older ad showing through); about a quarter digital and a third old; each faces the traffic coming toward it, 3 m or more from the lane, outside the waterfall area; one draw per kind and city block; none within 40 m of another.
- [ ] **Step 2: Where:** digital in Midtown and the Neon strip, old paper at the Harbor, Southside and the coast roads, none in the Estates. Written down one by one, demo route first.
- [ ] **Step 3: The trash company:** dumpster and trash truck get one invented company: same name, colours and joke, no real phone number or web address. Bus shelter ads get new art; the one with a real sports car goes. The truck itself wasn't found in the files that are on GitHub: look on his PC first, then ask Will which one he means. Patch `SIGN3-billboards-and-trash.patch`.

### Task 4.5: something real inside the door

- [ ] Rows M06 to M09 of `models.md`: tyres, tool chest, barrel and vice at the Service Bay and Speed Shop, fridge and till in the stores, brushes in the car wash. CC0 pieces first; pieces that need a Sketchfab account wait for Decision 1. Files: `prefabs/buildings/hero_auto_garage.gd`, `hero_speed_shop.gd`, `hero_roadside_stop.gd`, `hero_gun_store.gd`. Each group replaces boxes and shares one picture, at most 2 draws more per shop. Test: the clerk's place, the counter and every door stay free. Patch `SHOP1-insides.patch`.

### Task 4.6: real names on the models

Will, 3:00 AM: "any real names on models you can cover up".

- [ ] Badges, lettering and number plates on the cars, planes, boats and bikes are painted over or get our own made-up badge, in the pictures of both the full car and its light copy; the originals stay untouched. List first, one line per model with a close picture of what was found. Test: every model in `assets/vehicles/vehicle_catalog.json` is on the list. The names in the menus ("BMW E36 M3") become parodies too (his yes: 4:17 AM). Patch `SIGN4-badges.patch`, after Task 6.1, so nothing is painted twice.

---

## Stage 5: light, glass and paint, by the new law

Builder: the Textures helper, rows L03 to L12 of its list. Will's new targets change this stage most: Medium no longer has to run well on his laptop, so what was switched off on December 20 to save it (contact shading, full picture size) comes back for the cards that Medium is meant for.

Now, from `core/autoload/graphics_preset_rules.gd`: Medium draws at 75% size with no contact shading and no screen reflections. Ultra draws at 150% in both directions, which at 4K is 5760x3240 with extra edge smoothing on top: more than twice the pixels of 4K, too much for any card we aim at.

| Task | What the player sees | Low (his laptop) | Medium (RTX 3050, 1080p) | High (3060, 4060, 5060, 1080p) | Ultra (4K, top cards) |
|---|---|---|---|---|---|
| 5.1 Picture size and edges | Crisp lines, no blur | as now | 100%, SMAA | 100%, 2x MSAA and SMAA | 100% at 4K; 150% only below 1440p |
| 5.2 Contact shading | Corners, gaps and things on the ground sit in soft shadow | off | SSAO at half size | SSAO and SSIL as now | full size |
| 5.3 Glow (L04, L03) | Halos on lamps, neon, headlights; the rest crisp | off, as now | on, screen mode | on | on |
| 5.4 Tower rooms (T09) | Believable offices behind the glass | yes | yes | yes | yes |
| 5.5 Car paint (L08, T18, T19) | Clear coat that catches the sun, faint smudges | tuned roughness only | all cars | all cars, metal flake | all cars, metal flake |
| 5.6 Street in the reflections (L10) | Buildings, not only sky, in glass, paint, wet road and sea | none | plaza, Crossroads, jetty | the same, refreshed more often, plus screen reflections | all, full size |
| 5.7 Sun shadows (L11) | Sharp at the foot, soft further off, further out | as now | as now | soft, 320 m | soft, 460 m |
| 5.8 Sharp roads far away (L06) | Lane lines stay clear | 4x | 16x | 16x | 16x |
| 5.9 Roofs, road marks, jetty boards, floors, moon (T11, T12, T14 to T17, T20) | Clay tiles, real cracks and manholes, salt-worn boards | 1K | 2K | 2K | 2K |

**Files:** `core/autoload/graphics_preset_rules.gd` (`viewport_spec`, `atmosphere_spec`), `core/atmosphere/world_atmosphere.gd`, `core/vehicles/car_spec_and_mod_helper.gd` (`apply_paint_tint`), `assets/textures/buildings/interior_atlas.png` (same 4 by 4 layout), materials of Stage 1.

- [ ] **Step 1: Test:** `tests/graphics_preset_audit` with this table; Ultra at 3840x2160 draws at 100% and at 1920x1080 at 150%; Low's settings are exactly today's; auto picks Low on built-in graphics, High for an RTX 3060, 4060, 5060 and faster, Medium for a 3050 and every card it doesn't know (settled by the speed law; today every card gets Medium, so nobody with the most used cards sees High); this replaces the audit's old checks for Medium, High and Ultra and its `EXPECTED_CHECKS`; a painted car has one paint material, shared by cars of the same colour.
- **Interface:** `GraphicsPresetRules.viewport_spec(quality: String, output := Vector2i(1920, 1080)) -> Dictionary`; `SettingsManager` applies it again when the window changes size (today only when the display settings change, `settings_manager.gd:81`).
- [ ] **Step 2: Build** 5.1, 5.2, 5.3 and 5.8 as one patch, `G1-levels.patch`: they are settings, and they're judged together. Then one patch each for 5.4 to 5.7 and 5.9.
- [ ] **Step 3: On the PC:** one Low gate run for the batch. Medium and High once each, for the estimate: Medium up to 40 ms and High up to 55 ms of graphics time on his laptop at 1080p. A reflection refresh may not hitch over 33 ms.
- [ ] **Step 4: Pictures** of each level from the same cameras, so Will sees what a player with each card sees. The street and night views of Task 1.1 are taken again beside the ones he approved, because glow and contact shading change them. His laptop can draw them slowly; a picture doesn't need 60 FPS.

---

## Stage 6: repaired cars, street props and animals

Builder: the Models helper.

### Task 6.1: the four damaged cars

Found tonight: our own shrinking step (`tools/optimize_assets.py`) gave lamps and glass their full share first and left the paint panels as little as 3%. That tore the Hilux and the Tesla and dented the E30. The Maybach is solid black.

- [ ] **Step 1:** cut Will's originals again on his PC: 60,000 triangles, panels protected, outline kept, 57 materials to about 6, 2K body picture.
- [ ] **Step 2: Test** on the PC, a Blender script beside the originals (`tools/blender/check_vehicle_shape.py`, because the originals exist only there): no hole wider than 3 cm in the silhouette against the original from eight sides; lamps, glass and plates present; wheels and size unchanged.
- [ ] **Step 3:** Will sees each car before and after. Only then do they come back into parking bays and traffic, with a light copy (Stage 2).

### Task 6.2: roof units, roller doors, fire escapes (M10)

Moved to Task 1.6, City pieces.

### Task 6.3: props and animals (M11 to M16)

- [ ] Boxes, crates, camera; containers and forklift only with a Sketchfab account (Decision 1); chicken, cow, sheep, duck, dog from Rocketbox at real size, with their sizes, clip names and bones changed in `core/ai/wildlife_manager.gd:42` (`FLEE_CLIP`, `HELD_BONES`). Test: `wildlife_pose_audit` on the PC, and every animal's height within 15% of a real one.
- [ ] Not ours: lamps, traffic lights, benches, bins, hydrants, trees, palms, the beach set, jet ski and mini-sub belong to Will's own model maker.

---

## Stage 7: sound and voices

Will, 2:51 AM: "I want real life recordings for everything not AI sounds". For speech he wants a voice for the AI to use that sounds like a person. Builders: the Sound helper (`look-plan/audio.md`) and the Voices helper (`look-plan/voices.md`).

### Task 7.1: the code that lets real recordings in

Done as patches: `SND1-effect-files.patch` (horn, crash, punch, explosion and the rest take files, the constant hum is gone, rain plays once) and `SND2-tyre-slides.patch` (drift, handbrake and burnout follow the tyres, 33 checks). `SND3-boat-engines.patch`: each boat its own sound, the speedboat a deep sea racing boat. `SND5-cut-and-install.patch` cuts, levels and installs.

### Task 7.2: 220 real recordings

- [ ] PC job SND-A fetches them. The cloud checks, cuts, levels and loops them. Ten go to Will first: drift, handbrake, burnout, speedboat, water scooter, horn, big crash, explosion, punch, gulls. What he likes goes in with one install step (`tools/install_*audio.py`, `docs/SOUND_LIST.md`). His own 19 vehicle recordings stay.

### Task 7.3: things that are silent today

- [ ] Footsteps by ground, landing, swimming, car doors, gear changes, shop doors, five animals. Will's yes: 4:17 AM. Test: each ground names its own bank, no more than 12 at once, none for people further than 25 m.

### Task 7.4: a voice for everyone

- [ ] **Clips:** PC job V1 speaks 43 lines in made-up voices, two takes each: 25 shops, six street cops, two dispatchers, desk sergeant, the hosts. Radio and loudspeaker sound are added in the cloud. Will picks. He has already picked DJ Zonk's and kept Boone Walker's.
- [ ] **In the game,** after he has picked: 156 ready-made lines as files (about 15 MB), police lines through the radio and loudspeaker sounds that exist, 12 seconds apart as he decided. With voice chat off they play too (his yes: 4:17 AM). The parody names of Task 4.3 are fixed before the last lines are spoken.
- [ ] **Live talk:** the new small voice tool in place of today's, held to 2 processor cores, each person's own voice. Test on his PC: 60 FPS on Low with someone talking.

---

## Stage 8: a boat and tackle shop, and fishing

Will, 3:55 AM: "we need to make a shop where boats are call it a boat and tackle. Also fishing would be kinda fun and funny at the shop at the edge of the world", then "Or maybe make a better name". He named it "Knot My Boat". Builder: the Boat and tackle shop helper (`look-plan/boat-shop.md`). It comes after streets, people and signs, because it uses their walls, workers and signs.

### Task 8.1: the shop at the South Beach jetty

**Files:** create `prefabs/buildings/hero_boat_shop.gd` on `hero_building_base.gd`; modify `core/world/base_island_world.gd` (placed beside `core/world/south_beach_jetty.gd`), `ShopCast`, the sign list. Test `tests/boat_shop_audit.gd`, `.tscn`.

- [ ] **Step 1: One page for Will:** what he can do there, where it stands, a picture, the name on the sign. His yes comes before the inside is built.
- [ ] **Step 2: Test:** berths, pier, demo end (475, 743), road and the beach's water's edge stay free; the door can be reached on foot and from a boat's berth; the worker has their own body and voice; everything it sells works through systems the game has (boats, repair, colour), with the same prices and no new money; a save made inside loads inside; at most 12 draws seen from the jetty.
- [ ] **Step 3:** outside first, in South Beach's look with its own road sign, picture for Will, then the inside. Patch `BOAT1-shop.patch`.

### Task 8.2: fishing, five secret sets, six toys

Will said yes to all three (3:58 to 4:14 AM). Details with numbers: `look-plan/boat-shop.md`, `boat-shop-sets.md`, `boat-shop-toys.md` (1, 2, 3, 6, 7, 8; the chicken becomes the boat's nitrous). Odd catches are things already in the game, made odd.

- [ ] Order: jetty fishing (`FISH1`), fishing at the edge (`FISH2`), then one patch per set (`SETS1-<name>`) and per toy (`TOY1-<name>`), each complete by itself with its own test, off switch and picture.
- [ ] Tests that belong to every one of them: works with the controller alone; saved once and not found twice; a chase, rain, night or getting into a boat in the middle ends it cleanly; a free upgrade uses the upgrade system the game has and leaves every car without its set exactly as it drives today.

---

## How it goes into the game

1. The PC's own three commits go up first (`1cc1280` waterfall, `a65b6bf` trees, wet roads, police loading, `bc08284` sky). Then the lead dev refits all patches once.
2. Then the patches, one batch at a time, each patch its own commit. **One batch, one Low run with a full road, one look by Will, then the next** (checked as a whole 2026-12-23 09:30Z: his laptop is the bottleneck, not the building):
   - **Batch 1:** S1, S1c, UI1 (his yes is there, job D6).
   - **Batch 2, the city:** S3, S4, S1b, S6, S7.
   - **Batch 3, the road:** T1 with T2, T4, T3. Low must hold 60 with ten cars on the road.
   - **Batch 4, people:** COP1, P1, P2. Low loads their pictures at half size: at full size 40 new people are 230 MB, and Low has 30 for all of them.
   - **Batch 5, signs:** SIGN1, SIGN4 (the dumpster and its truck, moved up: it shows a real company today), SIGN2, SIGN3, UI2, UI3.
   - **Batch 6, sound and voices:** SND1, SND2, SND3, SND5, the recordings, SND6, VOICE1.
   - **Batch 7, movement:** BEACH1, SWIM1, P3, T5.
   - **Batch 8, shops:** SHOP1 (City pieces builder, after S7), BOAT1, FISH1, FISH2. The sets and toys after he has played those.
   - **Batch 9:** S2, S5, G1, the repaired cars, the rest of Stages 5 and 6 (his yes, 4:30 AM; a picture before each).

   `docs/superpowers/patches/README.md` has the state of each. Sounds may jump the queue: they cost no pictures and no frames.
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
| sketchfab.com | CC BY, credit in the game | fridge, forklift, container, cat | only if Will opens a free account (Decision 1) |
| svs.gsfc.nasa.gov | free, no NASA logo | the moon | PC, small |
| Made by us | ours | signs, menus, badge, uniform, light cars, car wash brushes | cloud |

Rules when fetching: read the licence on the file's own page that day, save page, licence words and date beside the file, nothing ripped from another game, no copies from other places when a site refuses.

**Meshy** (his 3D generator plugin) and **mojulo** (his 3D studio plugin) aren't needed for any task here. Meshy costs credits, so if a free model can't be found the plan names it and asks him first. mojulo needs a program on his PC; nothing here depends on it.

## Decisions for Will

**Answered, "Yes to all", 4:17 AM:** the new menus go in; brighter ground and softer evening shade go in (Task 1.1, patch S1 as in its picture); sounds for silent things: footsteps, car doors, gear changes, swimming, animals (7.3); people can be heard with voice chat off (7.4, the voice download stays opt-in); a real burnout with smoke, which changes how cars pull away (`T5-burnout.patch`, he drives it before it's called finished); copy the 403 art files that exist only on his PC to his Drive; funny car names in the menus in place of real brands (`UI3-car-names.patch`). Settled by the speed law: new players with an RTX 3060, 4060 or 5060 start on High.

**Answered, "Yes to all", 4:30 AM:** his own traffic slider goes from 5% to 35% when batch 3 goes in, not before, by that batch's PC job and nothing else in his settings; brighter night lamps and wet kerbs (S1b: lamps 30 instead of 22, headlights 18 instead of 13); Stages 5 and 6. A picture before each new look goes on `main`, and Low holds 60.

**Still open,** each with my pick. Nothing waits on them.

1. **A free Sketchfab account** for four or five better props. Only he can open it. Pick: later.
2. **The body you play as.** Its source and licence were never written down. Pick: a new body before anyone else plays.
3. **Eight art files** differ between his PC and Drive. Pick: the PC's count, the Drive ones are kept beside them.
