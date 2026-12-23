# Neon Theft Auto sound shopping list

**Source of truth.** This file is the master copy. The "Neon Theft Auto sound shopping list" page and the copy in the project folder must match it; update this file first.

Every sound the game needs, from real recordings only (Will, 2026-12-23: "I want real life recordings for everything not AI sounds"). Nothing computer-made or AI-made goes in; where no free real recording exists, today's sound stays and Will gets it on his short list.

**Since 2026-12-23 nobody has to shop by hand.** `tools/sounds/sound_sources.tsv` names the recording picked for each slot, its page, maker and licence; `get_sounds.ps1` fetches them on the PC without an account; `sound_cuts.tsv` and `build_sounds.py` cut, level and install them with the Python inside Blender, keep what they replace, and can undo it. To swap one sound, change its line in the two lists and run the build again. The tables below stay as the list of slots and what each one is for.

## How the sounds will play

These design decisions, agreed with Will on 2026-12-19, apply to every sound below.

- **Sounds belong to their objects:** each sound attaches to the thing that makes it: frogs on frog models, gulls on gulls, sirens on police cars, horns on traffic, splashes on your tyres. It plays only while that object is loaded and near you, so it disappears when the model does.
- **A few area loops:** sounds with no single source, like wind, distant city hum, surf and crickets, stay as background loops for the area.
- **Lots of sounds, kept cheap:** extra ambient sounds are welcome. Cost stays low with distance culling, a cap on how many play at once, OGG for long loops and small one-shot files.
- **Storms and rain:** birds and frogs fade down when rain starts, as real animals go quiet. Thunder stays rare. Rain volume swells and fades instead of sitting at one flat level.

The "Attached to" column in each table says which object or area plays the sound.

## Which licences are fine

CC0 or public domain first. CC BY only where nothing CC0 is as good; the maker's name then stays in `CREDITS_recordings.md`, which the build writes. Never non-commercial, no-derivatives, share-alike or a page with no licence.

## File rules

- **Format:** WAV or OGG is best. MP3 is fine too; it gets converted.
- **Names don't matter.** Send them with any name and say which is which. They get renamed to the slot names `tools/install_world_audio.py` expects (it matches on keywords such as `bird`, `seagull`, `siren`, `urban`, `wet_tire`).
- **Loops:** 30 seconds to 2 minutes, steady sound with no obvious single event, so the repeat isn't noticeable.
- **One-shots:** 1 to 4 seconds, little silence at the start, no music or voices.

## 1. Background beds (loops, play all the time)

These replace the AJ Labs pack, which is also computer-generated.

| Slot | Attached to | Search terms | Length |
|---|---|---|---|
| urban_loop | Area loop: downtown and city districts | city ambience loop, distant traffic ambience, urban street ambience | 1 to 2 min |
| beach_loop | Area loop: beaches, marina, coast | ocean waves beach ambience loop, gentle surf loop | 1 to 2 min |
| rural_day_loop | Area loop: countryside and hills by day | forest ambience daytime, countryside ambience loop (wind and leaves, few birds) | 1 to 2 min |
| rural_night_loop | Area loop: countryside at night | night crickets ambience loop, summer night insects | 1 to 2 min |

## 2. Place and driving loops

| Slot | Attached to | Search terms | Length |
|---|---|---|---|
| waterfall_loop | Each waterfall | waterfall close loop, waterfall ambience | 30 s to 1 min |
| edge_fall_wind | Falling off the edge of the world (not wired in yet: the fall is silent and the code needs a slot for it) | falling wind loop, skydive wind rush | 10 to 20 s |
| cave_interior_loop | Inside caves and tunnels | cave ambience drips loop, tunnel room tone | 30 s to 1 min |
| wet_tire_loop | Your vehicle on wet roads | car tires wet road loop, tire spray rain driving | 20 to 40 s |
| gravel_tire_loop | Your vehicle on dirt, sand, gravel | car tires gravel loop, driving on gravel road | 20 to 40 s |
| wind_rush_loop | Your vehicle at high speed | wind noise driving fast, car interior wind rush loop | 20 to 40 s |

## 3. Countryside wildlife (one-shots)

| Slot | How many | Attached to | Search terms | Length |
|---|---|---|---|---|
| bird | 4 different | Bird models and trees with birds, by day | songbird chirp single, bird call short, blackbird call | 1 to 3 s |
| owl | 2 different | Owl or night-tree spots, at night | owl hoot, tawny owl call | 2 to 4 s |
| frog | 2 different | Frog models at ponds, at night | frog croak, bullfrog croak single | 1 to 3 s |

## 4. Beach (one-shots)

| Slot | How many | Attached to | Search terms | Length |
|---|---|---|---|---|
| seagull | 3 different | The coastal seagull flock over beaches, marina and waterfalls | seagull call, gull cry single | 1 to 3 s |

## 5. City (one-shots)

| Slot | How many | Attached to | Search terms | Length |
|---|---|---|---|---|
| siren | 2 different | Police cars and ambulances | police siren passing distant, ambulance siren distant | 3 to 6 s |
| horn | 2 different | Traffic cars and trucks | car horn honk, truck horn | 0.5 to 2 s |

## 6. Driving (one-shots)

| Slot | How many | Attached to | Search terms | Length |
|---|---|---|---|---|
| splash | 3 different | Your vehicle's tyres in puddles | car driving through puddle splash, water splash tire | 0.5 to 2 s |
| boat_splashdown | 1 | A boat landing off the jetty after the fall (not wired in yet: the code plays splash, pitched down) | big water splash heavy object, boat slam into water | 1 to 3 s |

## 7. Extra: animals already in the game

The game has these animal models, and each has a call slot (`WildlifeManager.CALLS`). Two or three of each is plenty. There are no frog models yet, so frog calls play from pond spots until models are added. Seagulls already fly as a coastal flock.

| Animal | Attached to | Search terms | Length |
|---|---|---|---|
| crow | Crow models (highlands, suburbs, alleys) | crow caw single | 1 to 2 s |
| duck | Duck models at the marina | duck quack | 1 to 2 s |
| elk | Elk in the highlands | elk bugle, deer call | 2 to 4 s |
| bear | Bears in the highlands | bear growl | 1 to 3 s |
| fox | Foxes in the highlands | fox bark, fox scream | 1 to 2 s |
| chicken | Chickens in the suburbs | chicken cluck | 1 to 2 s |
| cat | Cats in suburbs and alleys | cat meow | 1 to 2 s |
| rat | Rats in alleys | rat squeak | 0.5 to 1 s |

## 8. Effects (files in `assets/audio/sfx`, `<name>_01.ogg` to `_06.ogg`)

A computer tone plays only while a slot has no file.

| Slot | Plays when |
|---|---|
| player_horn | You press the horn |
| crash, hit | You hit something with a car; a punch lands |
| explode, explode_low | An explosion near and far |
| nitro | You use nitro |
| jump, coin, ui_click | You jump, get money, press a menu button |
| radio_squelch, radio_cut_click, fm_static | Police radio and changing the station |

## 9. Tyres (same folder, `modules/audio/tire_slide_audio.gd`)

| Slot | Plays when |
|---|---|
| drift_loop_01, drift_loop_02 | A medium and a hard slide on dry road |
| drift_start, drift_end | The tyres let go, and grip again |
| handbrake | Each pull of the handbrake at speed |
| burnout_start, burnout_loop | The driven wheels break loose and spin |
| drift_wet_loop, drift_gravel_loop | A slide on a wet road, on dirt or sand |
| brake_skid | A full stop from speed |

## 10. Boats (`modules/audio/boat_audio.gd`)

Engines in `assets/audio/vehicles`: `<boat>_loop` at full speed and `<boat>_idle_loop`, for speedboat, jetski, skiff, trawler, rowboat and minisub. In `assets/audio/sfx`: `speedboat_start`, `boat_wash_loop` (water along the hull) and `hull_slap` (landing off a wave).

## 11. Weather (`assets/audio/weather`)

rain_loop, rain_light_loop, rain_inside_loop, wind_loop, wind_light_loop, thunder_01 to 08. An `.ogg` wins over a `.wav` with the same name.

## 12. Knot My Boat and fishing (files in `assets/audio/sfx`, same naming)

- **Shop:** screen_door, shop_door (the bell), till_drawer, bait_tank_loop, neon_buzz_loop, ice_chest, ratchet, hull_bump.
- **Fishing:** fishing_cast, fishing_reel_free_loop, fishing_plop, fishing_creak, fishing_reel_slow_loop, fishing_reel_fast_loop, fishing_drag_loop, fishing_line_snap, fish_flap, fish_slap, metal_on_wood.

## 13. Footsteps, doors, gears and swimming (same folder, `modules/audio/foley_audio.gd`)

Silent while a slot has no file. Six takes of each step, so none repeats soon.

| Slot | Plays when |
|---|---|
| step_asphalt, step_grass, step_sand, step_dirt, step_wood, step_metal, step_water | A foot comes down: yours, and those of the three nearest people within 25 m |
| land | You come down from a jump or a drop |
| swim | A hand goes into the water |
| car_door_open, car_door_close | You get into or out of a car that stands still |
| gear_shift | The lever goes into reverse or back; softly at every other change, never in an electric car |

A floor says what it is made of with the mark `footstep` ("wood", "metal" ...). Everything built with `Build.landmark_mat("wood", ...)` has it already; a body with its own collision sets it itself: `body.set_meta(&"footstep", "wood")`.
