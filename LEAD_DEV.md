# NTA | Lead developer notes — rules and decisions (read after HANDOFF.md)

Owner: **Will**. Lead developer: **Claude** (appointed by Will on 2026-12-19). Every agent working in this repo follows this file; it overrides older direction in `GEMINI.md`, `AGENTS.md` and `PROJECT_PLAN.md` where they disagree. Keep it current.

## Vision

- An original open-world driving and crime game for **Windows PC**, built in Godot 4.7 (Forward+, Jolt) on a 2.4 km island.
- **Visual bar: Red Dead Redemption 2 / GTA VI — lifelike and realistic.** Will set this as the target, period. Don't argue feasibility; get as close as possible, ordered by visible impact (see the realism track in `PROJECT_PLAN.md`).
- Performance target: 60 FPS on Medium on low-end graphics cards from two generations back: NVIDIA RTX 3050 class and AMD Radeon RX 6600 class (Will, 2026-12-21: "the frame rate should be based off of like 2 series ago low-end cards, like 3050s and 6000 Radeon cards, like 6600 Radeon cards. We don't need to base medium on my laptop"). Will's laptop (Radeon integrated) is not the bar: it runs Low, and Medium and High aim higher on looks. Keep the 60 FPS work (`d68dcde`, vehicle LOD bias 0.5) for Low. Every visual feature ships behind the Low / Medium / High presets.
- Stand-in rule for Will's laptop (Will, 2026-12-21: "Yes, use that rule"), because no RTX 3050 / RX 6600 PC is available: (1) Medium, 1920x1080, Downtown police chase (`tools\fps_gate.cmd -Police chase`): p95 >= 26 FPS (desktop RTX 3050 is about 2.3-2.7x a Radeon 680M in Notebookcheck's 3DMark graphics scores; 60 / 2.3 = 26; RX 6600 is faster, so it is covered); (2) game logic (physics, traffic, police, scripts) <= 16.7 ms per frame on the laptop; (3) no change makes Medium more than 5% slower on the laptop than before it; (4) Low stays at 60 FPS on the laptop. The laptop's chip shows only as "AMD Radeon Graphics": the first PC run records its name, and the 26 is adjusted if it is not 680M-class. **Recorded 2026-12-23: Ryzen 7 5825U, so the chip is the older Vega type, slower than a 680M.** The 26 stays: a weaker laptop only makes the test stricter than the real target, never easier.

## Rules for every agent

- **No new features (Will, 2026-12-22):** "No do not want to add anything else to the game just improving what we have". Fix and polish what exists; never propose new content, jobs, modes or areas. One exception, his own idea, asked for the same day: the Edge of the World (HANDOFF.md).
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

## Order of work

The driving, walking and police work of December 21 and 22 is built. Will's approved model order comes next, then the remaining gameplay milestones, then the wider look (Milestone 5). His playtest notes go ahead of all of it. The list is in [HANDOFF.md](HANDOFF.md) section 4; the model order is in [PROJECT_PLAN.md](PROJECT_PLAN.md#model-integration-plan).

## How Will wants agents to work

- **Plan first:** "come to me to make a plan before working on the code". Bring a short plan for a new feature and wait for his go.
- Changes to look or feel he has not asked for go to him as a decision, with pictures where it is a look (HANDOFF.md section 7).
- Write code, not long test runs: after a change, `tools\check.cmd` and the one audit for what changed. Full suites only when he asks.
- Will's PC is for what needs it: GPU, window, FPS, art, Blender and animation.
- Prefer his own model library (`C:\Users\wpaul\Desktop\Raw Game 3D models`) and pick the best-looking asset. Check scenery at walking height by day, dusk, night and wet night.
- Never lose work: bring old work in as a diff onto main, never unpack it over main.
- Cloud agents stop at **$400 of the $500 weekly Duet credit** unless Will sets another figure, and warn him at 80% of any usage limit.

## Lead dev review checklist (every push to main)

- Builds: `--check-only` and `compile_audit`; every `tests/*_audit.tscn` prints its own `PASS <name>:` line (see the note on `check.cmd -Audit` below).
- Claims in the commit message and `HANDOFF.md` match the code and the test numbers.
- Nothing lost: police reactions (Sprint 08), staff, Will's voice rules, 60 FPS settings (`d68dcde`, vehicle LOD bias 0.5), Medium option D, bus fix (`town_bus` off `BACKWARDS_MODELS`), road rework, handling calibration.
- No binaries or personal audio in Git (`.ogg`, `.wav`, `.glb`, models, music, podcasts); `.import` records are fine.
- Flag any new draw or script cost, and ask Will for an FPS gate run when it could matter; gate runs happen only when Will asks (HANDOFF.md section 3).
- Will's standing rules: one version on main, no new branches; voice chat opt-in (a default start downloads nothing and starts no process); `llama -t 2`; hard intent rules (bribe only at 1-2 stars and affordable, let-go never above 2 stars, one discount per shop per game day at most 15%, talking never cancels an alarm or a witness call); police chase lines ready-made only, 12 s apart across all units; bark cache only for NPCs on foot while the player is on foot and not wanted, never while driving or chased; the radio AI DJ may use the model while driving when voice chat is on; anything that changes the look or feel is Will's call.
- `tools\check.cmd -Audit`: an audit that prints its own `PASS <name>` line runs to its end (up to 240 s) and fails if that line is missing. It also rescans scripts (`--import`) before the audits, so a new `class_name` from a pull is known. Every new audit prints `PASS <name>: ...` and calls `get_tree().quit()`.

## Standing decisions

- Police keep the one cop car: no police boats, helicopters, planes or motorcycles (2026-12-21).
- Vehicles are not saved; loading puts the player on foot on dry ground.
- Vehicle code work was released on 2026-12-22. How vehicles look and handle stays Will's call; handling stays as it is until he has driven it.
- Fallen bikes stay down until flipped by hand. Wrecks are towed 3 minutes after leaving sight and 150 m, 8 at most. No coastal crest jump.
- Guard rails where a road edge drops more than 3 m. The Harbor is a real harbor with people.
- Keep the game's own road builder; no road add-on.
- No more visible cuts for speed: Will turned down a render scale under 75% on Medium and cheaper shadows Downtown.
- Budget new props by draw cost, not triangle count.
- Shops named after real brands and the drift part photos are fine only while the game is private.
- Mechanics crouch at work. Boats auto-dock on a held button, as in GTA 6.

## Decisions (Will, 2026-12-22; built, each waiting for Will to play it)

- Road fixes (his picks, 13:05Z): guard rails run right up to where a side road joins; coast roads stop where the land does; the Lookout gas station moves to a lot level with the highway. Built as road plan Tasks 1-3.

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
- Crashes damage cars and bikes, as they already did boats and planes.
- No triangle or model-count limits (Will, 2026-12-22: "lets remove the limit and we will use FPS"). `perf_audit` still prints both and fails over 3,000 MB of memory or if the Edge of the World is not hooked up. After adding models, ask Will for a `tools\fps_gate.cmd -Quality medium` run with nothing else running: every spot must average 55 FPS or more with a 95th-percentile frame of 20 ms or less.
- Ultra High is chosen by hand only; Auto still picks Low or Medium.


## Will's open requests

All of these are on main. Each stays here until Will confirms that it works.

| Request | State |
| --- | --- |
| Roads: ledges, floating cars, invisible boxes, can't drive back on | Real roads, sloped shoulders, city grid, gaps fixed 2026-12-22; then rails up to junction mouths, level gas station lots and coast roads that end on dry land (road plan Tasks 1-3, 2026-12-22). Awaiting his drive |
| "Too buggy, not fun, not real life" | One money, police, HUD and garage system; Milestone 1 vehicles; real walking. Awaiting his test |
| 27 FPS on the PC run | Low 60 average, Medium 50 to 60 in a chase. See HANDOFF.md section 3 |
| Handling: fix all, real-life speeds | Milestone 1. Awaiting his drive |
| Red and blue motorcycle wheels misaligned, spins; starter motorcycle wobble | Wheels centred. If one is still broken, get the bike's name |
| BMW E36 backwards | Fixed, awaiting test |
| Pickup rear polygons mashed | LOD change. If still mashed on High, the model file is damaged |
| Car wash in the junction at Open Coast; gas stations out in the grass | Set back with driveways; on 2026-12-22 8 stops moved 6-60 m to lots level with their road (driveways at most 12%). Awaiting test |
| Pedestrians off sidewalks or underground Downtown | Fixed, awaiting test |
| Dated graphics | Lighting, asphalt, Ultra High and street furniture are in. Continues with the model order and Milestone 5 |
| Corrected player head, pedestrian reactions, staff poses, new buildings, shop photos | Awaiting his look |
| Fish poke out of water | Fixed, awaiting test |
| Silent ambience, real world sounds | 40 recordings installed on the PC only. Awaiting his ear check; slots in `docs/SOUND_LIST.md` |
| Per-vehicle engine sounds | Code on main; the 19 `.ogg` files live on the PC only |
| Four staff setups (cargo contact, mechanic, precinct, counter clerk) | Awaiting his look; talk animations are Task 4.3 |
| Voice NPCs, voice v3, 6-station radio with the AI DJ | Awaiting a first opt-in run and an FPS check with the DJ talking |
| Police reactions, roadblocks, box-in, PIT, search | Awaiting his drive |
| Weather performance patch | Awaiting a GPU measurement |
| NPC behavior plan: crossings, routines and shop hours, witnesses, drivers, walker lines, personal space | Built 2026-12-22 with his picks 1-8. Awaiting his corner test (HANDOFF.md section 6, item 10) and an FPS gate |
| Edge of the World (Will's idea) | Built 2026-12-22. Awaiting Will's play (HANDOFF.md section 6, item 15) |
| Fish turning ripples (his idea) | Not started |
| His Gemini chat for the lead dev | Not read: the share link could not be opened. Paste the text or save it as a file |
