# NTA | Lead developer notes — read this first

Owner: **Will**. Lead developer: **Claude** (appointed by Will on 2026-12-19). Every agent working in this repo follows this file; it overrides older direction in `GEMINI.md`, `AGENTS.md` and `PROJECT_PLAN.md` where they disagree. Keep it current.

## Vision

- An original open-world driving and crime game for **Windows PC**, built in Godot 4.7 (Forward+, Jolt) on a 2.4 km island.
- **Visual bar: Red Dead Redemption 2 / GTA VI — lifelike and realistic.** Will set this as the target, period. Don't argue feasibility; get as close as possible, ordered by visible impact (see the realism track in `PROJECT_PLAN.md`).
- Runs on Will's modest laptop (AMD Radeon integrated, `quality=low`) at ~60 FPS. Every visual feature ships behind the Low / Medium / High presets.

## Rules for every agent

1. **One version, on `main`** (Will, 2026-12-20). No new branches. `git pull --rebase` before every push: the cloud session codes and runs headless Godot; the PC session only runs what needs the GPU, the game window or the art files.
2. **Nothing is "done" until Will has run it on his PC.** This repo's checks need Windows + GPU + the binary assets (not in Git). Say clearly what you could not run.
3. **Track every request.** Anything Will asks for (including sound, assets, polish) goes in the open list below the moment he asks, and stays until he confirms it works. Untracked requests are how the sound packs got lost.
4. **Wire what you build.** A new system isn't finished until something in the game starts it (`core/main.gd`, `scenes/main.tscn` or a district/world builder) and you've said how to see it in game.
5. **Update notes before you stop:** this file's open list, `HANDOFF.md` (the single status note: where main stands, open items in order, next PC check) and the plan if priorities changed.
6. Protect the invariants in `HANDOFF.md` (vehicle axes, physics layers, pool resets, road deck thickness, 35 playable vehicles). If a fix must change one, say why.
7. Binary assets (models, textures, audio) are kept out of Git. Run `python tools/check_assets.py` on Will's PC to see anything referenced but missing.

## Audio design (Will, 2026-12-19)

- **Sounds belong to the object that makes them:** frogs on frog models, gulls on gull models, sirens on police cars, horns on traffic, splashes on tyres. A sound plays only while its object is loaded and near the listener (`AudioStreamPlayer3D` on the node, distance-culled), with a global cap on voices playing at once.
- **Area beds stay loops:** city hum, surf, wind, crickets and cave tone have no single source, so `AmbientZoneDirector` keeps them as cross-faded background loops.
- Use OGG for long loops, short WAV/OGG for one-shots. Plenty of sounds is fine; many playing at once is what costs.
- **Storms and rain:** duck birds and frogs as rain starts (animals go quiet), keep thunder rare, and let rain volume swell and fade with storm intensity instead of one flat level.
- **To build:** move one-shots from `AmbientOneshotSpawner` (random points around the camera) onto their owners: `WildlifeManager` species, police/pursuit cars, `TrafficDirector` agents, `SurfaceTireAudio` splashes. Add frog and seagull models where the world has none.
- Will is sourcing real recordings. The slot list, search terms and these rules live in **[docs/SOUND_LIST.md](docs/SOUND_LIST.md), the source of truth**; his "Neon Theft Auto sound shopping list" page and the copy in the project folder must match it, so update the repo file first.

## World feel

Ideas for animals, everyday objects and routines, by area, with easy wins first: **[docs/IMMERSION_LIST.md](docs/IMMERSION_LIST.md)** (source of truth; Will's "Neon Theft Auto immersion list" page matches it).

## Priority order

1. **Open items in `HANDOFF.md`**, in its order (Low regression check, buses, Downtown CPU stutter, Estates hitch, pedestrians, Will's 5-minute drive).
2. ~~Merge doubled systems~~ done and merged to main 2026-12-20: one money balance, one police system, one HUD, one garage.
3. **P0.3** two-way road playtest.
4. **Realism L1** (image & lighting) alongside **Sprint 05** handling & chase camera.
5. Sprints 06–10 per `PROJECT_PLAN.md`.

## Open list (from Will's playtest, 2026-12-19)

| Item | State |
| --- | --- |
| Road / junction ledges (car floats, invisible boxes, can't drive back on) | Fixed on branch: sloped shoulders, and the district "ghost street" slabs replaced by real roads. Awaiting Will's test |
| Game "too buggy, not fun, not real life" (Will, 2026-12-19) | Overhaul on branch: doubled systems merged, overlapping HUD text fixed, police chase cars spawn on roads, car top speeds per class, traffic slows for turns. Awaiting test |
| 27 FPS on the PC run (was ~60 after P1.2) | Likely the vehicle LOD bias change in 102737c; reverted to 0.5 except the player's car. Confirm with the FPS A/B in the test plan |
| Car wash in junction at Open Coast; gas stations out in grass | Fixed on branch (set back + driveway), awaiting test |
| Red & blue motorcycle wheels misaligned, spins | Wheels centred, awaiting test. If still broken, get the bike's name |
| BMW E36 backwards (driven and traffic) | Fixed on branch, awaiting test |
| Pedestrians off sidewalks | Fixed on branch (sidewalk walking), awaiting test |
| Pickup rear polygons mashed | LOD change on branch; if still mashed on High graphics, the model file is damaged |
| Fish poke out of water | Fixed on branch, awaiting test |
| Silent ambience | Ambience scripts wired on branch, awaiting test |
| Real world sounds: 4 beds, 5 place/driving loops, bird x4, owl x2, frog x2, seagull x3, siren x2, horn x2, splash x3 | Will rejected the procedural pack (too fake) and is sourcing real recordings (CC0 Freesound / Pixabay) from a search list Claude gave him. When files arrive: convert to WAV/OGG, rename to slot names, zip for `_audio_inbox`. Procedural pack (`tools/gen_world_audio.py`) stays as fallback |
| Fish turning ripples (Will's idea) | Not started — polish backlog |

## Road audit (resumed 2026-12-19 22:40)

Fixed on the branch: the 7 districts' straight cross streets were invisible 14 m collider slabs at the district base height plus graph-only lanes (traffic, sidewalks, junction pads, the map and Hold-R recovery all used them across lawns, beaches and water). `BaseIslandWorld._build_district_cross_streets()` now builds them as real `RoadSpline3D` roads on dry land only (terrain >= 0.75, runs >= 40 m, river band skipped, no lengthwise overlap with arterials); slabs and ghost lanes are removed.

Still to review after the PC run: anything `road_clearance_audit` lists, junction pads on the new crossings, traffic on the new streets.

## Asset audit (2026-12-19)

`tools/check_assets.py` found 680 literal asset paths. The only ones with no Godot import record in Git are 109 ammo and attachment models listed in `assets/weapons/weapon_catalog.json` (`assets/weapons/extras/...`). Every vehicle, building, character, texture and sound the game loads directly has a record, so it existed on the machine that pushed. Will's local folder may still be missing files: run the script on his PC.
