# NTA | Lead developer notes — read this first

Owner: **Will**. Lead developer: **Claude** (appointed by Will on 2026-12-19). Every agent working in this repo follows this file; it overrides older direction in `GEMINI.md`, `AGENTS.md` and `PROJECT_PLAN.md` where they disagree. Keep it current.

## Vision

- An original open-world driving and crime game for **Windows PC**, built in Godot 4.7 (Forward+, Jolt) on a 2.4 km island.
- **Visual bar: Red Dead Redemption 2 / GTA VI — lifelike and realistic.** Will set this as the target, period. Don't argue feasibility; get as close as possible, ordered by visible impact (see the realism track in `PROJECT_PLAN.md`).
- Performance target: 60 FPS on Medium on low-end graphics cards from two generations back: NVIDIA RTX 3050 class and AMD Radeon RX 6600 class (Will, 2026-12-21: "the frame rate should be based off of like 2 series ago low-end cards, like 3050s and 6000 Radeon cards, like 6600 Radeon cards. We don't need to base medium on my laptop"). Will's laptop (Radeon integrated) is not the bar: it runs Low, and Medium and High aim higher on looks. Keep the 60 FPS work (`d68dcde`, vehicle LOD bias 0.5) for Low. Every visual feature ships behind the Low / Medium / High presets.
- Stand-in rule for Will's laptop (Will, 2026-12-21: "Yes, use that rule"), because no RTX 3050 / RX 6600 PC is available: (1) Medium, 1920x1080, Downtown police chase (`tools\fps_gate.cmd -Police chase`): p95 >= 26 FPS (desktop RTX 3050 is about 2.3-2.7x a Radeon 680M in Notebookcheck's 3DMark graphics scores; 60 / 2.3 = 26; RX 6600 is faster, so it is covered); (2) game logic (physics, traffic, police, scripts) <= 16.7 ms per frame on the laptop; (3) no change makes Medium more than 5% slower on the laptop than before it; (4) Low stays at 60 FPS on the laptop. The laptop's chip shows only as "AMD Radeon Graphics": the first PC run records its name, and the 26 is adjusted if it is not 680M-class.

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

## Priority order (2026-12-20 PC playtest)

1. **Will's playtest** is underway. Follow the PC verification order in `HANDOFF.md` after he finishes.
2. **Open requests from 2026-12-20** (table below), in the owners' queues: agent 1 Sprint 05 chase camera then P0.3 drive checks; agent 2 Downtown Medium slow frames, pedestrian coverage, police roadblocks.
3. **Decisions for Will** in `HANDOFF.md` (look or feel changes): nobody builds them until he picks.
4. **Realism L1** (image & lighting), then Sprints 06, 07, 09, 10 per `PROJECT_PLAN.md`.

Done and merged to main 2026-12-20: one money balance, one police system, one HUD, one garage (overhaul), road rework, police reactions (Sprint 08 part 1).

## Agents working on main (2026-12-20; all stopped at 13:35Z, see `HANDOFF.md` "Where things stand")

| Agent | Owns (don't edit while it works) | Queue |
| --- | --- | --- |
| 1 "Code overhaul and road fixes" | vehicle scripts, `core/camera/camera_rig.gd`, `tests/demo/handling.gd` | Done: P0.3 drive stage (`7e369cb`), camera stage (`9412f27`), bike flip key (`2c62dce`). Will's decisions: fallen bike settles (`8864198`), wreck rule (`4aeda6a`) |
| 2 "Port v3 voice and radio bundles" | `modules/voice_npc/`, `core/autoload/audio_manager.gd`, `modules/police/`, `modules/weather/` | Done: hero mesh merge (`2376e92`), Harbor coverage written up for Will, roadblocks (`b82472e`), knockdown reports (`e2e72af`, `9dae92a`), traffic flow gate (`069525f`). Queue from 08:30Z done (`bc41f2f`, `fba8b05`, `b164cb8`, `534ad60`, `63727c8`). Queue from 09:20Z done (`16a4ea1`, `7a35752`, `7dcab26`). Will's decisions: a real harbor with people |
| 3 "Guard rails and crest jump" (from 13:10Z) | road files for rails and the crest (`core/world/road_spline_3d.gd` and the road builders) | Guard rails at drop-offs past 3 m, then the coastal crest jump |
| 4 "South Beach jetty and dock" (from 13:10Z) | the jetty builder and the South Beach boat spawns in `core/main.gd` | Done: jetty and dock for the starter boats (`core/world/south_beach_jetty.gd`); stopped |
| Lead dev reviewer | this file, `HANDOFF.md`, `PROJECT_PLAN.md` | Reviewed every push of the night up to `fc211fb`; all pass. Reviews each push of the decision work |
| PC sessions (Will's "NTA the game" and the debug check) | settings Medium preset, committing `tests/*.gd.uid` | GPU, window and art checks only |

Everyone stops at **$400 of the $500 weekly Duet credit** and warns Will at 80% of any usage limit.

## Lead dev review checklist (every push to main)

- Builds: `--check-only` and `compile_audit`; every `tests/*_audit.tscn` prints its own `PASS <name>:` line (run uncapped: see the note on `check.cmd -Audit` below).
- Claims in the commit message and `HANDOFF.md` match the code and the test numbers.
- Nothing lost: police reactions (Sprint 08), staff, Will's voice rules, 60 FPS settings (`d68dcde`, vehicle LOD bias 0.5), Medium option D, bus fix (`town_bus` off `BACKWARDS_MODELS`), road rework, handling calibration.
- No binaries or personal audio in Git (`.ogg`, `.wav`, `.glb`, models, music, podcasts); `.import` records are fine.
- No new draw or script cost without a number from the FPS gate.
- Will's standing rules: one version on main, no new branches; voice chat opt-in (a default start downloads nothing and starts no process); `llama -t 2`; hard intent rules (bribe only at 1-2 stars and affordable, let-go never above 2 stars, one discount per shop per game day at most 15%, talking never cancels an alarm or a witness call); police chase lines ready-made only, 12 s apart across all units; bark cache only for NPCs on foot while the player is on foot and not wanted, never while driving or chased; the radio AI DJ may use the model while driving when voice chat is on; anything that changes the look or feel is Will's call.
- `tools\check.cmd -Audit` (fixed 2026-12-20 by the reviewer, not yet run on the PC): an audit that prints its own `PASS <name>` line now runs to its end (up to 240 s) and fails if that line is missing; before, a 300-frame cap cut `police_pursuit_audit` and `staff_npc_audit` off and still reported a pass. It also rescans scripts (`--import`) before the audits, so a new `class_name` from a pull is known. Every new audit prints `PASS <name>: ...` and calls `get_tree().quit()`.

## Open requests (Will, 2026-12-21)

- Will approved the [model integration order](PROJECT_PLAN.md#model-integration-plan). Begin with one Downtown street furniture pilot.
- Will released vehicle code work (2026-12-22). Looks and handling remain Will's call.

## Decisions (Will, 2026-12-22; built, each waiting for Will to play it)

- The game continues from the most recent save at startup. A fresh session never overwrites a save it has not loaded.
- Robbed registers show "Locked" with a countdown. The quality menu says when a restart is needed. Mute Audio (F10) is gone from the controls.
- Sandbox and saved rain drive the real rain and wet roads. Storm fog uses the thinner formula. Service wall lamps are off by day.
- Tyre spray, dust, smoke and nitro come from the back of cars. Volume sliders cover tyres, wind and wildlife.
- Police see the player only when some unit really has a clear view; any unit counts, not just the nearest. Roadblock cruisers sit on the road.
- Cars deep in a red-light queue are waiting, not stuck. Nearby traffic keeps its wheel shadows.
- NPCs comment on robberies and shop visits. "You're busted" keeps ignoring the 12 s gap between police lines.
- Discounts promised by gun store staff really apply. Staff at places that charge nothing (diners, gas, pit stops) no longer offer one.
- The pause menu has New Game (asks twice). It saves the current game, starts from nothing in an empty slot and never replaces a save. Upgrades and job count belong to a save slot now.
- Trees and boulders are solid. The chase camera passes tree trunks.
- Crashes damage cars and bikes, as they already did boats and planes (being built).
- `perf_audit` limits: 480,000 triangles for the world without vehicles, 1,500,000 with them, 1,000 MB.

- PC art review uses the Desktop raw library. Will to check the corrected head, pedestrian reactions, staff poses, new buildings and shop photos. Check the remaining model inventory before creating assets.
- Visual review and Ultra High are ready for Will to try. Compare the same street at noon and night, then check the wet crossing. Keep Ultra High manual and preserve Auto, Low, Medium and High preset budgets.
- Hold vehicle changes, including damage visuals and spray, until Will has driven the current build. Driving feel and controller feedback still await his verdict.


| Request | State |
| --- | --- |
| Downtown pedestrians underground, starter motorcycle wheel wobble, dated graphics | Local pavement and wheel fixes awaiting Will. Population passed. GPU run failed starter car distance. Visual overhaul open. |
| Continue the plan on the PC and improve game quality | Local changes on main. Focused bike, Harbor and PC fixes passed individually. Will requested immediate play and stopped the NPC conversation review. Finish the full suite after play. |
| NPC list for shops and buildings | Done: `docs/NPC_LIST.md` (`59909d5`) |
| Build the four staff setups (cargo contact, mechanic, precinct, counter clerk) | On main `ca59ff5`, motions wired by name `f7559b6` (staff 31, staff_motion 29 checks). Idle pose only until the PC imports the talk/point/hand-over/crouch clips. Awaiting Will's look on the PC |
| Voice NPC AI + smarter police bundle with his four changes | On main `93c34ec`; rules verified in code by the reviewer. Awaiting PC |
| Voice v3 (keep chase lines ready-made; bark cache for every NPC on foot) | On main `21684a9`. Awaiting PC |
| 6-station radio v4 ("Let the AI DJ run") | On main `d1c45a1`. Awaiting PC FPS check with the DJ talking |
| Handling: fix all, real-life speeds | On main `28a576d`. Feel decision open (bikes turn wider at speed). Awaiting Will's drive |
| Per-vehicle engine sounds (immersion audio v3) | On main `72b3e2b`. The 19 `.ogg` files must be copied on the PC from his zip (never in Git) |
| Weather performance patch | On main `9751aef`. GPU gain needs the PC |
| Police reactions (merge) | Merged `91ab71e`. Roadblocks (`b82472e`) and bystanders reporting knockdowns (`e2e72af`) on main 2026-12-20, awaiting Will's drive |
| Lighter downtown models or textures if the DJ costs frames | Not needed so far (DJ work moved off the main thread); offer options only if the PC shows a cost |
| Second agent, third agent (lead dev) | Running |
| Decisions (12:50Z): guard rails at drop-offs, real harbor with people, coastal crest as a jump, fallen bike settles, wreck rule (our call), South Beach jetty and dock, mechanics crouch | On main: bike settle `8864198`, wreck rule `4aeda6a`/`7cb84c5`, rails `f347395`, jetty `c39bd7f`, crouch clip `34b6c56`. Harbor patch completed locally, 15 checks passed. Will cancelled the jump. Fallen bikes stay down until flipped. Awaiting Will's drive and full regression. |
| His Gemini chat for the lead dev | Not read: the share site can't be opened from the cloud browser and his Chrome isn't connected. Paste the text or save it in the project files |

## Open list (from Will's playtest, 2026-12-19; all on main since the 2026-12-20 merge)

| Item | State |
| --- | --- |
| Road / junction ledges (car floats, invisible boxes, can't drive back on) | On main: sloped shoulders, ghost slabs replaced by real roads, road rework. Drop-offs past 3 m (`city_st_s200` west end, bridges) are a decision for Will. Awaiting his drive |
| Game "too buggy, not fun, not real life" | Overhaul on main (one money, police, HUD, garage). Awaiting test |
| 27 FPS on the PC run | LOD bias back to 0.5; Low 1600x900 60 FPS on the PC at `847b2b1`. Medium downtown ~57 FPS after option D |
| Car wash in junction at Open Coast; gas stations out in grass | On main (set back + driveway), awaiting test |
| Red & blue motorcycle wheels misaligned, spins | Wheels centred, awaiting test. If still broken, get the bike's name |
| BMW E36 backwards | On main, awaiting test |
| Pedestrians off sidewalks | On main, plus dry paved spots (`1121ea8`); headless Population still 1 coverage miss (agent 2 queue) |
| Pickup rear polygons mashed | LOD change on main; if still mashed on High, the model file is damaged |
| Fish poke out of water | On main, awaiting test |
| Silent ambience | Ambience scripts wired; 40 immersion OGGs installed on the PC only (`beaca01`). Awaiting Will's ear check |
| Real world sounds | Immersion pack recordings installed locally on the PC; slot list in `docs/SOUND_LIST.md`. Awaiting Will's ear check |
| Fish turning ripples (Will's idea) | Not started — polish backlog |

## Road audit

District cross streets are real `RoadSpline3D` roads (invisible slabs gone), then the road rework (`c0adff4`, `f6f0dfb`) built the city grid east of the river; details in `docs/ROADS_LAYOUT_HANDOFF.md`. Still to review on the PC: junction pads on the new crossings, traffic on the new streets.

## Asset audit (2026-12-19)

`tools/check_assets.py` found 680 literal asset paths. The only ones with no Godot import record in Git are 109 ammo and attachment models listed in `assets/weapons/weapon_catalog.json` (`assets/weapons/extras/...`). Every vehicle, building, character, texture and sound the game loads directly has a record, so it existed on the machine that pushed. Will's local folder may still be missing files: run the script on his PC.
