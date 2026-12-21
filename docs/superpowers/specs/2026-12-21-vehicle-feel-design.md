# Vehicle Feel Design (Milestone 1: everything Will drives or rides)

Date: 2026-12-21. Status: approaches are the lead dev's picks, waiting for Will's go-ahead. No code changed.

## Intent

Will (2026-12-21): focus on gameplay first, "how the driving and walking/NPCs behave", aiming "1000x better", and Milestone 1 must cover "boats, bikes and planes as well so this plan covered everything I'm driving/riding". He tests on his PC with a PS4 controller.

Success: in one session on the PS4 pad, each vehicle type feels distinct and believable, and nothing launches, spins or flips for no reason. Will judges the feel; automated checks prove the numbers.

Performance target: 60 FPS on Medium on low-end graphics cards from two generations back: NVIDIA RTX 3050 class and AMD Radeon RX 6600 class (Will, 2026-12-21: "the frame rate should be based off of like 2 series ago low-end cards, like 3050s and 6000 Radeon cards, like 6600 Radeon cards. We don't need to base medium on my laptop"). Will's laptop (Radeon integrated) is not the bar: it runs Low, and Medium and High aim higher on looks. Keep the 60 FPS work (`d68dcde`, vehicle LOD bias 0.5) for Low. Everything here must hold that with a Downtown chase going.

Non-goals: police boats, helicopters, planes or motorcycles (police keep the one cop car, Will 2026-12-21); new player vehicles, new art, multiplayer, saving vehicle positions. Anti-goals: losing the 60 FPS work (vehicle LOD bias 0.5, Low preset), making vehicles harder to control on a pad than today, simulator-style difficulty (stalls or capsizes that punish a casual player).

## Constraints

- Godot 4.7.2, Jolt, GDScript strict typing, files under 1k lines, helpers as RefCounted classes.
- Cars and bikes stay on GEVP / VehicleBody3D; planes and helicopters are CharacterBody3D; boats are RigidBody3D.
- Traffic and parked vehicles must cost no more per frame than today (new forces run only for the player's vehicle or vehicles near the player).
- Every feel value is a named constant or per-class profile entry so Will can ask for "a bit more" without a rewrite.
- Look or feel choices Will hasn't asked for go under "Decisions for Will".

## What the code does today (read 2026-12-21 at 2106e8c)

- Cars: all 17 cars and trucks share one set of tyre grip (3.2), springs, anti-roll, 36 degree lock and stability help (`car_vehicle.gd` `_configure_gevp_defaults`). `REAL_SPECS` only sets weight, torque and weight split.
- Pad: 16% radial dead zone, then linear stick and linear R2/L2 straight to the vehicle (`gamepad.gd`, `player_controller.gd` `_populate_pawn_input`). Cars already shorten their steering lock with speed (`VehicleHandlingConfig.get_steer_limit`, 0.44 rad down to x0.24 by 45 m/s).
- Water: flat; each water area has one surface height, no waves (`world_registry.gd` `get_water_level_at`).
- Police: cruisers, roadblocks and witnesses only; no police boats or helicopters.
- Rumble: works for cars, bikes and boats; planes and helicopters give none (`vehicle_haptics.gd` handles RigidBody3D only).
- Crashes: a speed drop over 10 m/s only adds camera shake and a sound.
- Camera: up to +14 degrees wider view at 55 m/s; spring follow with stiffness 6.
- Bikes: a gyro holds the bike upright and leans it toward `steering x speed x 0.72`. Steering is capped at the tyre limit, which shrinks with speed squared, so lean shrinks too: about 2 degrees at 70 km/h where a real bike at 0.9 g leans about 42 degrees. One brake value for both wheels; X (handbrake) brakes as well.
- Boats: one lift force holds the hull at a fixed depth; thrust and turning act at the centre; turning works at full rate with the boat stopped; water drag is the same in every direction (`linear_damp 1.4`), so boats slide sideways; no lean in turns, no bow lift at speed.
- Planes: the plane always moves exactly where the nose points and speed only follows throttle, so climbs cost no speed and dives gain none. All four aircraft (airliner jet, prop plane, F-22, Spitfire) share takeoff 24 m/s (the hovercar uses 8 m/s); no stall; pitch capped at 33 degrees and bank at 54, so no loops or rolls.
- Helicopter: moves at a set speed in the stick direction with a cosmetic tilt.

## Research (what the choices rest on)

- GTA V gives each vehicle its own handling entry: peak and sliding grip, the slide angle where grip peaks, centre of mass, brake strength and front/rear bias, anti-roll force and bias, suspension (5mods handling wiki: https://github-wiki-see.page/m/5mods/tutorials/wiki/Handling-%E2%80%90-Understanding-and-editing-GTAV's-Handling). This is the model for per-class profiles on top of GEVP's tyre.
- Tyre curves: a peaky grip curve feels twitchy and lets go suddenly; a rounder one is forgiving (GDSim Godot sim devlog: https://lupine-vidya.itch.io/gdsim/devlog/677587/workshop-iii-rays-go-round-lateral-force-mirror). Sports cars get a sharper curve, sedans and trucks a rounder one.
- Pad steering: racing games offer non-linear steering so small stick moves near centre turn less, plus speed sensitivity (Forza controller linearity thread: https://forums.forza.net/t/controller-settings-for-steering-sensitivity-and-linearity/649211/2; steering linearity explainer: https://kommandotech.com/guides/what-is-steering-linearity).
- Bikes: a fully emergent bike falls over below about 25-30 km/h and needs countersteer skill (80.lv UE5 motorcycle system: https://80.lv/articles/creating-a-custom-motorcycle-system-for-unreal-engine-5). Real lean angle in a steady turn is atan(sideways acceleration / g) (Wikipedia, bicycle and motorcycle dynamics: https://en.wikipedia.com/wiki/Lean_angle).
- Boats: separate, tunable forces for buoyancy, viscous drag along the hull, pressure drag that gives planing lift, slamming and submerged-scaled damping (Game Developer, water interaction model for boats: https://www.gamedeveloper.com/programming/water-interaction-model-for-boats-in-video-games-part-2). Unreal's water buoyancy component uses several pontoon points (https://dev.epicgames.com/documentation/unreal-engine/water-buoyancy-component-in-unreal-engine).
- Planes: Godot arcade flight controllers model lift, drag, stall and thrust with assists on top (Physics-Based Arcade Flight Controller for Godot: https://joesh-snipper.itch.io/flightphysics).

## Approaches per part (lead dev's pick first)

1. Car classes. Pick: per-class handling profiles (sports, sedan, muscle, pickup/SUV, bus/motorhome) feeding GEVP's existing tyre, springs, anti-roll, brake bias and steer lock. Alternative: replace GEVP's tyre with a custom brush tyre; rejected, GEVP's tyre already has peak and falloff and a swap risks every car at once.
2. Controls (all vehicles, Will 2026-12-21: "the stick idea for controls is interesting. Make sure that's in the plan"). Pick: one shared `InputCurves` helper (dead zone, response curve, speed-limited lock, gentler trigger start) plus a per-vehicle control map: PS4 layouts for cars, bikes, boats, planes (left stick as a flight stick, triggers as a throttle lever, L1/R1 rudder, invert option) and helicopter, keyboard as fallback. Vehicle position saving is out (Will doesn't want it). Alternative: per-vehicle curves in each file; rejected, duplicates and drifts.
3. Bikes. Pick: keep the gyro (no tip-overs while moving); the rider and bike visual lean by the real angle, atan(a_lat / g) up to 45 degrees, while the physics body leans at most 25 degrees so the wheels keep their grip and cornering never trips the 'fallen' check; split braking so L2 is front+rear with front bias and X is rear only (skids, slides); a hard stop pitches the nose down and a hard launch on sport bikes lifts the front slightly. Alternative: emergent bike physics with countersteer; rejected, it tips over at low speed and is hard on a pad.
4. Crashes and kerbs (cars and bikes). Pick: tune suspension bump stops and the impact response (cap upward speed from kerbs, add yaw damping after big hits), checked by scripted crashes. Alternative: a scripted crash animation system; rejected, fights physics.
5. Camera (all vehicles). Pick: weighted chase spring that lags on hard turns and settles in 0.6 s, view widening capped at 8 degrees plus a small pull-back with speed, per-type distances kept. Alternative: fixed rigid camera; rejected, loses the sense of weight.
6. Boats. Pick: first add cheap waves (one shared formula for the water shader and the physics), then four float points at the hull corners using the wave height at each point, drag that is strong sideways and light forwards, thrust at the stern, rudder turning that scales with water flow (speed plus throttle wash, so a stopped boat barely turns), and planing lift that raises the bow while getting up to speed then levels it. Jetski leans into turns. Alternative: per-triangle hull model from the Game Developer article; rejected for now, costs CPU per boat and needs porpoising fixes.
7. Planes. Pick: keep the CharacterBody (landing and collision code stays) but move velocity by forces: thrust, lift from speed and nose angle with a stall past a set angle, drag, gravity, so climbs cost speed and dives gain it. Per-aircraft profiles (takeoff speed, top speed, roll and pitch rates, stall angle) for the airliner jet, prop plane, F-22, Spitfire and hovercar. Assists: auto-level when the stick is released, stall warning with a gentle nose-drop recovery, roll makes the plane turn. Limits on pitch and bank lifted for the F-22 and Spitfire so loops and rolls work. Alternative: full rigid-body flight; rejected for now, rewrites landing and collision.

Helicopter is not in Will's list; it is a candidate part 8 (tilt to move, momentum) if he wants it.

## Review (2026-12-21, independent reviewer on the plan)

Changed after review: waves added as their own task (water was flat); police boats and helicopters split out, then dropped (Will: police keep the one cop car); plane and helicopter rumble bug noted; dead zones moved to one place so they don't stack; existing speed-steering reused; PS4 buttons named with Godot's enums and a no-clash test per vehicle; PawnInput gains pitch/roll/yaw/climb; bike physics lean capped at 25 degrees with the full lean shown on the rider; car impact code extracted to keep files under 1k lines; aircraft scan at 4 Hz for pedestrian reactions; typed flight state.

## Order

1 car classes, 2 pad response, 3 bikes, 4 crashes and kerbs, 5 camera, 6 boats, 7 planes. Reason: cars are driven most; the pad helper is shared by every later part; crashes and camera touch cars and bikes together once both handle right.

## Immersion parts (Will's call, 2026-12-21: "the whole point of this game is to feel like it's really immersive")

8 (optional) helicopter; 9 getting in and out with no clipping, sticking or camera jumps; 10 edge cases (plane on a road, boat on the beach, bike into water, car into the sea); 11 people and traffic react to bikes and low planes; 13 sound and rumble per vehicle type; 14 visible damage (smoke, dents, bent wheel); 15 weather for boats and planes. They come after parts 1-7 because each builds on the new handling, and part 14's look goes to Decisions for Will.

## Left to the builder

Exact constants inside the stated ranges, file splits under 1k lines, test fixtures.
