> Historical audit review from 23 December. Use [the live audit inventory](../tests/audits.tsv) and [current test workflow](testing/team.md). Run one Godot process at a time. Earlier timings and parallel commands are historical evidence only.

# A copy without the art (30 December)

The art isn't in Git, so a cloud copy can't judge it. Each test now says so itself (`tests/need_art.gd`):

- `SKIP name: no art in this copy (file)`: nothing of this test can be judged here.
- `SKIP name, only 3 checks of ...: no art in this copy (file)`: those are left out, the rest is judged. `tools/audits.sh` lists it as `pass ... without 3 checks of ...`.
- A stand-in from `tools/cloud_art.py` doesn't count as art.
- On the PC `tools\check.cmd` counts either line as a failure, because there it means that an art file is missing.
- `CUT OFF` in `tools/audits.sh`: the test didn't end by itself. After a script error it gets 20 more seconds, not 240.

# Every test, checked

Lead dev, 2026-12-23. Will asked at 3:58 AM: "Can you have lead dev review all audits and test to make sure we're not wasting time and they have errors". How: each of the 90 tests ran on the untouched game, then the game was broken on purpose 259 times, one thing at a time, to see which test notices.

**What came out**
- **68 tests are right as they are, 22 were wrong and are fixed, none has to go.** Every one guards something of its own, so nothing is deleted.
- **The waste was in how they ran.** Nearly all of them wait for a real clock, one after another. At full speed and four at a time the whole set takes about 3 minutes in the cloud; one after another in real time it was about an hour.
- **88 of the 90 no longer run after every change,** only when their area was touched.
- **194 of the 259 breaks were noticed.** Of the 65 others, most were side jobs of the game that the test isn't about, or another test catches them. Eight tests were really too weak and now fail when their own subject is broken; each new check was proven by breaking it.
- **Proven on Will's PC too (09:49Z, job AUD1):** the five tests that need the real art pass there, and `tools/check.ps1 -Area ...` runs the tests at full speed, four at a time: 31 tests in 5 minutes with the voices running beside them, his save folder untouched.

**The short list**
| When | What | Time in the cloud |
|---|---|---|
| After every change | `compile_audit`, `systems_audit`, plus the tests of the areas you touched: `tools/audits.sh cars traffic` | about 1 minute |
| Before a batch goes into the game | everything: `tools/audits.sh main`, then one Low run on his laptop with a full road | about 3 minutes, and 2 on the laptop |
| Only on his PC, once per batch | the five that need the real art: `roadside_look_audit`, `street_furniture_audit`, `solid_scenery_audit`, `solid_scenery_low_audit`, `coastal_models_audit` | about a minute |

Areas are in `tests/audits.tsv`. A script error, or a failed check inside a test that says PASS, counts as a failure. A test that needs the real art says SKIP in the cloud; SKIP on his PC means an art file is missing.

| Test | What it guards | Before | Now | Runs when these change | Verdict |
|---|---|---|---|---|---|
| compile_audit | Every script and scene loads | 8 s | 8 s | every change | kept |
| systems_audit | The game starts with modules on or off; getting in and out of all five kinds of vehicle | 28 s | 12 s | every change | fixed: it stayed green with the thing broken (a clock that stands still) |
| boat_board_audit | You can board a boat from where you really stand on the dock | 3 s | 2 s | boats | kept |
| boat_feel_audit | Boats turn, lift their bow and ride waves like boats | 99 s | 3 s | boats | kept |
| dock_audit | Holding Square docks the boat without hitting the dock | 61 s | 3 s | boats | fixed: it stayed green with the thing broken |
| water_waves_audit | Waves: gentle near the shore, storm swell far out | 4 s | 2 s | boats, sea | kept |
| edge_of_world_audit | The sea edge, the three falls, the way back and the bill | 300 s | 13 s | edge, sea | fixed: it failed only because the real art isn't in the cloud |
| vehicle_edge_audit | Cars in water, sinking, boats and mines, boxed in | 190 s | 6 s | cars, boats, planes, sea | kept |
| drive_feel_audit | How each class drives: 0 to 100, braking, steering, reverse | 181 s | 5 s | cars | kept |
| car_specs_and_mods_audit | Real specs and speed shop upgrades add up | 3 s | 3 s | cars, menus | kept |
| crash_audit | Kerbs, walls and drops don't launch or spin a car | 41 s | 4 s | cars | kept |
| crash_damage_audit | Crashes cost the right amount of health | 120 s | 4 s | cars | kept |
| damage_visuals_audit | Smoke, bent wheels, damage you can see | 40 s | 5 s | cars | kept |
| jump_audit | Ramps and jumps fly as they should | 49 s | 3 s | cars | kept |
| repair_colour_audit | A repair brings back the right colours | 13 s | 3 s | cars | fixed: it failed only because the real art isn't in the cloud |
| wreck_tow_audit | Wrecks stay in sight and are towed later | 4 s | 2 s | cars, traffic | fixed: it stayed green with the thing broken |
| water_spray_audit | Wheels throw up water | 9 s | 2 s | cars, sea | kept |
| haptics_audit | The pad's rumble | 2 s | 3 s | cars, menus | kept |
| input_curves_audit | Stick feel and dead zones | 3 s | 2 s | cars, planes, boats | kept |
| control_map_audit | No two controls on one button | 3 s | 2 s | cars, planes, boats, menus | fixed: it stayed green with the thing broken |
| transitions_audit | Getting in and out beside walls, slopes and docks, 20 times each | 196 s | 9 s | cars, boats, planes, foot | kept |
| vehicle_exit_audit | You never get out inside a wall or over a drop | 7 s | 2 s | cars, boats, planes, foot | kept |
| starter_fleet_audit | The vehicles at the start stand free and on the ground | 55 s | 14 s | cars, boats, planes, city | kept |
| flight_feel_audit | Planes climb, dive and stall | 90 s | 4 s | planes | kept |
| heli_feel_audit | Helicopter momentum | 54 s | 3 s | planes | kept |
| camera_rig_audit | The chase camera | 3 s | 2 s | cars, camera | kept |
| movement_audit | Walking, all five vehicles, cars hitting people | 13 s | 3 s | foot, cars, people | fixed: it said PASS with an error inside; the runner now counts that as a failure |
| locomotion_audit | Your walk: feet on kerbs and slopes, no sliding | 92 s | 15 s | foot, people | kept |
| crouch_pose_audit | Crouching looks like crouching | 2 s | 3 s | foot | kept |
| people_look_audit | Walkers settle into a pose, beachwear stays at the beach | 36 s | 11 s | people | kept |
| ped_hold_audit | Phone, umbrella and bench seat fit every body | 3 s | 2 s | people | fixed: the cloud now has stand-in people |
| pedestrian_bark_audit | People speak only under your voice rules | 6 s | 3 s | people, voice | fixed: it stayed green with the thing broken |
| pedestrian_crossing_audit | Crossings: cars stop, people wait for green | 66 s | 20 s | people, traffic | kept |
| pedestrian_edge_audit | People step aside, rain, blocked crossings | 85 s | 13 s | people, weather | kept |
| pedestrian_reactions_audit | Panic, and crowds by hour and weather | 5 s | 2 s | people, police | kept |
| routine_audit | Commuters, night crowd, shop hours | 86 s | 16 s | people | kept |
| staff_motion_audit | Shop workers' gestures | 13 s | 3 s | people | kept |
| staff_npc_audit | Every shop has its people, standing where there's room | 69 s | 10 s | people, city | kept |
| harbor_life_audit | People can walk the whole harbor | 17 s | 13 s | people, roads | kept |
| witness_memory_audit | Witnesses remember you and report once | 37 s | 3 s | people, police | kept |
| npc_perf_audit | What people cost in script time (runs in real time) | 300 s | 93 s | before a batch | kept |
| police_pursuit_audit | Cruisers follow without ramming a stopped player | 16 s | 2 s | police | kept |
| police_reactions_audit | Who reports a crime, how fast, and the search | 12 s | 2 s | police | kept |
| police_roadblock_audit | Roadblocks stand sensibly on the road ahead | 12 s | 2 s | police, roads | kept |
| police_tactics_audit | Boxing in, PIT only at three stars, the search | 27 s | 4 s | police | kept |
| police_water_audit | Police lose you out on the water | 64 s | 10 s | police, boats | kept |
| traffic_awareness_audit | Drivers notice bikes and cars off their line | 33 s | 2 s | traffic | kept |
| traffic_blocked_audit | Traffic finds a way round a wreck | 36 s | 2 s | traffic | kept |
| traffic_night_audit | Fewer cars at night, none vanish in view | 5 s | 2 s | traffic | kept |
| traffic_parked_audit | Nobody drives into parked cars | 61 s | 30 s | traffic, cars | kept |
| traffic_temperament_audit | Hotheads honk, patient drivers wait | 12 s | 3 s | traffic, people | kept |
| road_clearance_audit | No wall, prop or tree stands on a road | 53 s | 13 s | roads, city, nature | kept |
| road_drop_rail_audit | Guard rails at every drop | 63 s | 9 s | roads | kept |
| road_graph_audit | Every place can be reached by road | 55 s | 11 s | roads, traffic | kept |
| road_surface_audit | No steps, gaps or bumps in the road surface | 45 s | 11 s | roads | kept |
| roadside_drive_audit | Driveways to the 16 roadside stops | 33 s | 8 s | roads, city | kept |
| sidewalk_level_audit | Pavements meet the ground | 80 s | 15 s | roads, city, foot | kept |
| coastal_spur_audit | Coast roads end on dry land | 12 s | 8 s | roads, nature | kept |
| roadside_look_audit | Pit stops and car washes aren't black or bare | 9 s | PC only | city, graphics | fixed: it failed only because the real art isn't in the cloud |
| mesh_merge_audit | Merged buildings look the same | 4 s | 3 s | city | kept |
| street_furniture_audit | Lamps, benches and bins stand right (needs the real art) | 44 s | PC only | city | fixed: it failed only because the real art isn't in the cloud |
| street_tree_audit | Trees on the Downtown pavements | 34 s | 9 s | city, nature | kept |
| boulevard_trees_audit | Trees along Central Boulevard | 12 s | 8 s | city, nature | kept |
| verge_colour_audit | Grass strips match the ground beside them | 22 s | 8 s | nature, graphics | fixed: it stayed green with the thing broken |
| solid_scenery_audit | Every tree and rock is solid (needs the real art) | 47 s | PC only | nature | fixed: it failed only because the real art isn't in the cloud |
| solid_scenery_low_audit | The same on Low (needs the real art) | 57 s | PC only | before a batch | fixed: it failed only because the real art isn't in the cloud |
| coastal_models_audit | Your 38 new models load right (needs the real art) | 13 s | PC only | nature, city | fixed: it failed only because the real art isn't in the cloud |
| natural_world_audit | Coast, river and hills have the right height | 3 s | 3 s | nature | kept |
| district_streaming_audit | Street props appear in time and go when far | 5 s | 2 s | city | fixed: the cloud now has stand-in art for it |
| world_collision_audit | The island, buildings and vehicles are solid and load | 18 s | 8 s | city, cars | fixed: it failed only because the real art isn't in the cloud |
| wildlife_pose_audit | Animals stand on their feet (needs the real art) | 300 s | 2 s | animals | fixed: it failed only because the real art isn't in the cloud, and then hung for 5 minutes |
| wildlife_audio_audit | Animal calls | 4 s | 2 s | animals, sound | kept |
| vehicle_audio_audit | Every vehicle has its own sound (needs the real art) | 8 s | 2 s | sound, cars | fixed: it failed only because the real art isn't in the cloud |
| world_audio_audit | World sounds, how many at once | 4 s | 2 s | sound | kept |
| radio_audit | Radio stations and their lines | 10 s | 2 s | sound, voice | kept |
| voice_npc_audit | Voice chat is off until you turn it on | 4 s | 2 s | voice | kept |
| weather_perf_audit | Rain and fog per graphics level | 5 s | 2 s | weather, graphics | kept |
| weather_transition_audit | Weather changes gently | 11 s | 2 s | weather, graphics | kept |
| graphics_preset_audit | What each graphics level switches on | 2 s | 2 s | graphics | kept |
| visual_audit | One long run through the whole game: drive, shop, shoot, chase, race, save | 14 s | 9 s | graphics, city, cars, police | kept |
| perf_audit | Memory and the city's size | 55 s | 11 s | before a batch | kept |
| fps_gate_rules_audit | The speed test follows your law | 2 s | 2 s | tools | kept |
| hud_layout_audit | Nothing on the screen covers something else | 3 s | 3 s | menus | fixed: it stayed green with the thing broken |
| shop_labels_audit | Shop categories read as proper names | 10 s | 2 s | menus | fixed: it stayed green with the thing broken (an empty gun store) |
| save_load_audit | Saving and loading puts you back where you were | 50 s | 9 s | saves | kept |
| player_economy_audit | A broken save never eats your money | 13 s | 3 s | saves | kept |
| demo_slice_audit | The demo starts and its goals tick off | 17 s | 9 s | demo | kept |
| demo_wanted_audit | A seen carjack gives one star | 69 s | 30 s | before a batch | kept |
| demo_escape_audit | The three ways to lose the police | 76 s | 23 s | before a batch | kept |
| demo_chase_audit | A whole chase down the demo route | 171 s | 53 s | before a batch | kept |
