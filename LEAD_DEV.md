# NTA | Lead developer notes — rules and decisions (read after HANDOFF.md)

Owner: **Will**. Lead developer: **Claude** (appointed by Will on 2026-12-19). Every agent working in this repo follows this file; it overrides older direction in `GEMINI.md`, `AGENTS.md` and `PROJECT_PLAN.md` where they disagree. Keep it current.

## Vision

- An original open-world driving and crime game for **Windows PC**, built in Godot 4.7 (Forward+, Jolt) on a 2.4 km island.
- **Visual bar: Red Dead Redemption 2 / GTA VI — lifelike and realistic.** Will set this as the target, period. Don't argue feasibility; get as close as possible, ordered by visible impact (see the realism track in `PROJECT_PLAN.md`).

## Project law: what each graphics level aims at (Will, 2026-12-23)

His words, 3:37 to 3:40 AM: "I'm not worried about my PC let's aim for the available GPUs most used on steam", "Plus I have a ultra high setting for 4k playing and low for my laptop", "Make that law for this project", "The fps audit is killing us so we need to get it in check". This replaces every older speed target in this repo.

| Level | Aims at, 60 FPS | How we know |
| --- | --- | --- |
| Low | Will's laptop (Ryzen 7 5825U, Vega 8) | **Measured. The only speed pass or fail:** `tools\fps_gate.cmd` on Low, all four spots, average 58 or more (60 less run-to-run noise), slowest 5% at 20 ms or better |
| Medium | RTX 3050 at 1920x1080 | Estimated. Nobody here has the card |
| High | RTX 3060, 4060, 5060 at 1920x1080 | Estimated from the RTX 3060, the slowest of the three |
| Ultra | 4K on the top cards | Not estimated yet |

- **Medium and up never block a change.** `fps_gate` prints their numbers and marks them "noted". It adds an estimate for the RTX 3050 and 3060: his laptop's graphics time, scaled to 1080p, divided by 4 and by 5.5. That is a little under the lower of Notebookcheck's two 3DMark graphics ratios against the Vega 8 (3050: 4.3 and 5.3 times; 3060: 5.7 and 7.3 times; read 2026-12-23). Write "estimate" beside such a number every time.
- **Room for looks above Low.** Downtown on Medium took his laptop 17.8 ms of graphics time at 1080p on December 23, about 4.5 ms on an RTX 3050 by the estimate. Use that room, up to about 10 ms estimated per level, so an error in the estimate doesn't sink it.
- **What a fast card doesn't fix** still counts on every level: scripts and physics (the most common Steam processors have 6 or 8 cores, much like his), hitches over 33 ms, and memory. Memory stays under 3,000 MB; picture memory under 6 GB on Medium, because 8 GB cards are the most common.
- Steam survey, November 2026: RTX 5070 3.68%, 3060 3.57%, 4060 laptop 3.41%, 4060 3.25%, 3050 3.07%, 5060 3.01%; 1080p 50% of screens, 1440p 22%; 8 GB of graphics memory 35%, 12 GB 21%.
- **Fewer runs.** One Low run per batch of patches, twice only when it fails. Medium, High and Ultra once per batch, for the record. No with-and-without pairs for every patch.
- Every new effect goes behind the levels. Low never pays for something that Low doesn't show.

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

**The baseline first: [docs/LATER.md](docs/LATER.md), nothing else.** Then Will plays, and his notes go ahead of everything. Older plans ([HANDOFF.md](HANDOFF.md) section 4, [PROJECT_PLAN.md](PROJECT_PLAN.md)) rest until he asks for them.

## How Will wants agents to work

- **Plan first:** "come to me to make a plan before working on the code". Bring a short plan for a new feature and wait for his go.
- Changes to look or feel he has not asked for go to him as a decision, with pictures where it is a look (HANDOFF.md section 7).
- **No repeated testing.** Will, 24 December: "Stop with all the over and over testing we are wasting almost all tokens on test at this point." A change gets the one or few audits that cover it, once. What passed is never run again, by nobody, also not on the PC after the cloud. No extra measuring. A patch from Astra or Codex: read the code, run its one test once. The full set runs one time, for the baseline ([docs/LATER.md](docs/LATER.md), step 8). Saves stay safe: copy old files before replacing them.
- Will's PC is for what needs it: GPU, window, FPS, art, Blender and animation.
- Prefer his own model library (`C:\Users\wpaul\Desktop\Raw Game 3D models`) and pick the best-looking asset. Check scenery at walking height by day, dusk, night and wet night.
- Never lose work: bring old work in as a diff onto main, never unpack it over main.
- Cloud agents stop at **$400 of the $500 weekly Duet credit** unless Will sets another figure, and warn him at 80% of any usage limit.

## Lead dev review checklist (every push to main)

- Builds: `compile_audit` and the audit of what changed, once each; every `tests/*_audit.tscn` prints its own `PASS <name>:` line (see the note on `check.cmd -Audit` below).
- Claims in the commit message and `HANDOFF.md` match the code and the test numbers.
- Nothing lost: police reactions (Sprint 08), staff, Will's voice rules, 60 FPS settings (`d68dcde`, vehicle LOD bias 0.5), bus fix (`town_bus` off `BACKWARDS_MODELS`), road rework, handling calibration.
- No binaries or personal audio in Git (`.ogg`, `.wav`, `.glb`, models, music, podcasts); `.import` records are fine.
- Flag any new draw or script cost. A Low gate run only when something new is drawn in the city, one for everything together (project law above).
- Will's standing rules: one version on main, no new branches; voice chat opt-in (a default start downloads nothing and starts no process); `llama -t 2`; hard intent rules (bribe only at 1-2 stars and affordable, let-go never above 2 stars, one discount per shop per game day at most 15%, talking never cancels an alarm or a witness call); police chase lines ready-made only, 12 s apart across all units; bark cache only for NPCs on foot while the player is on foot and not wanted, never while driving or chased; the radio AI DJ may use the model while driving when voice chat is on; anything that changes the look or feel is Will's call.
- `tools\check.cmd -Audit`: an audit that prints its own `PASS <name>` line runs to its end (up to 240 s) and fails if that line is missing. It also rescans scripts (`--import`) before the audits, so a new `class_name` from a pull is known. Every new audit prints `PASS <name>: ...` and calls `get_tree().quit()`.

## Standing decisions

- Police keep the one cop car: no police boats, helicopters, planes or motorcycles (2026-12-21).
- Vehicles are not saved; loading puts the player on foot on dry ground.
- Vehicle code work was released on 2026-12-22. How vehicles look and handle stays Will's call; handling stays as it is until he has driven it.
- Fallen bikes stay down until flipped by hand. Wrecks are towed 3 minutes after leaving sight and 150 m, 8 at most. No coastal crest jump.
- Guard rails where a road edge drops more than 3 m. The Harbor is a real harbor with people.
- Keep the game's own road builder; no road add-on.
- No more visible cuts for speed: Will turned down a render scale under 75% on Medium and cheaper shadows Downtown. Under the project law Medium may go up again: full picture size and contact shading.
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

**Built, all of it, and on `main`: don't build or test these again.** They wait only for Will to play.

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
