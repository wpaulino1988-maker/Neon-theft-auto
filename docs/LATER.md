# Later work, in order

Lead dev's file, 2026-12-23, 8 PM ET. **For an agent who knows nothing yet:** read [HANDOFF.md](../HANDOFF.md) first, then this page. Will, 7:51 PM, asked which list he wants finished before we start fresh: "Everything approved". And: "Don't add polish to the list."

**Will, 7:54 PM: "Yes, build it", and 7:56 PM: "start now". 8:12 PM: less testing (PC_JOBS.md, top). 8:14 PM: a second agent makes the art for batches 4, 5, 6 and 9; the lead dev checks it and puts it on `main`.** Batch 1 is on `main`, not in his game folder yet. Everything F1 built is in his game folder (`ba3eb97`): [PC_JOBS.md](PC_JOBS.md).

"Project files" is the shared folder of Will's Claude project, `neon-theft-auto/look-plan/`. It isn't in this repo, because the repo is public. A session on the PC can't open it: ask the main chat.

## The order

One batch at a time: built and tested in the cloud, one Low run and pictures on his laptop, then into his game folder. A failure from the full tests of 23 December goes in front of batch 1. "PC, as always" = take the art from his Drive, import, one Low run, pictures, copy in with the game closed.

| # | Batch | What he notices | Cloud | His PC | Waits for Will |
|---|---|---|---|---|---|
| 1 | **Loose ends: built, on `main`** | Red rear lamps on the full E30, real shelves in the 24/7 Corner Market, quicker loading, no error at startup | All of it. Loading: find which batch costs the 3 s (27.7 s, was 24.7 s) | As always, and the E30 built again from his library | Nothing |
| 2 | **Streets and walls: built, on `main`** | Real asphalt, pavement, lawns, stucco, brick, concrete, clay roofs, cracks and manholes, drip marks | Tasks 1.2, 1.5, 5.9 | As always, and the downloaded pictures sent to his Drive first | A picture |
| 3 | **People who move like people: built, on `main`** | They start, stop and turn without sliding | Task 3.4 | As always | Nothing, he sees a clip |
| 4 | **Neon strip and Old Town: built, on `main`** | Stacked neon and painted walls; warm stucco, arcades, wooden balconies | The look table, new pieces | As always | A picture of each |
| 5 | **Harbor and Southside: built, on `main`** | Brick warehouses with faded adverts; old Florida motels with neon arrows, the Crossroads stops too | The same | As always | A picture of each |
| 6 | **Suburbs and coast roads: built, on `main`** | Ranch houses with carports; bait shops and faded wooden shacks | The same | As always | A picture of each |
| 7 | **Steve's five secret sets: built, on `main`** | Four odd finds make a set. Steve gives free upgrades: three for cars, two for boats. The chicken on the bow is the boat's nitrous (toy 8) | All of it | As always | He tries the two boat upgrades: they change handling. Turning circle 20% smaller; slide only 6 to 7% less and bobbing 1% less, where the design hoped for a third |
| 8 | **Map toys 1, 2, 3, 6, 7: built, on `main`** | Big Ball, Gutter Ball, Steve's Long Jump, Party Raft, the Vending Machine, with 12 real sounds | All of it, and the sounds cut from the 7 recordings | As always, and the 7 recordings are in his Drive | Nothing |
| 9 | **Animals, the trash truck and Will's own props: built, on `main`** | Chicken, cow, sheep, duck and dog in the right size, better boxes, crates and cameras, the whole trash truck in the dumpster's paint | Task 6.3 | As always, and the truck's body from his library | A picture. A choice: does the truck drive, or stand by the dumpsters? |
| 10 | **Light for better graphics cards: built, on `main`** | Almost nothing on his laptop's Low. On Medium and up: shiny car paint, the street in the reflections, softer sun shadows; sharper shop boards on High and Ultra | Tasks 5.5, 5.6, 5.7, the two 4K boards' `.import` files | As always, and one picture for each level | A picture |

**Why this order:** the small things first, as he was told. 2 before 4 to 6, because the districts wear the new wall pictures. 7 before 8, because the Party Raft comes with a set. 10 last, because he won't see it on his own laptop.

**Watch in every batch:** Low at 60 FPS, memory (2,190 of 3,000 MB in F1; batches 2, 4, 5, 6 and 9 add pictures) and loading time.

### Where each one's papers are

| # | Where |
|---|---|
| 1 | Built 23 December: `VehicleVisuals.LAMP_FIXES` (E30, no new model needed), room `corner_market` in `make_shop_fittings.py`, people and light cars read in the background from the first moment (`start_reading`, 1.5 s less waiting in the cloud, more on the PC), the startup error (a timer that switches far shop lights off never got into the game), five people on the beach at People 30% instead of two (the sand counted as open country). The notes from before: E30: `tools/blender/recut_car.py` (`--glow`, `--glass` for `bmw_m3_e30` in `tools/vehicles/four_cars.py`); the lamp glass lost its red when the car was repaired, the light copy's is right. 24/7: `prefabs/buildings/hero_corner_market.gd`, `ShopFittings`. Startup error: `core/ai/people_cast.gd:242` (seen on the PC, not looked into). Beach: two pictures of South Beach at 1 PM were empty in F1, at People 30% about five are there; see whether it's a fault (`core/ai/beach_activity.gd`), don't add people |
| 2, 3, 9, 10 | [The plan](superpowers/plans/2026-12-23-look-and-sound.md), under those task numbers. Downloads: [PC_JOBS_DONE.md](PC_JOBS_DONE.md), T01 to T20. Lists: project files, `textures-lighting.md`, `models.md`. The five animals are fetched and worked on already: project files `work/models/animals`. Go easy on dirt in South Beach and the Estates: he asked for Palm Beach. South Beach's sand and the Service Bay's wall stay |
| 4, 5, 6 | The plan, "The city's look"; `core/world/district_look.gd`, `core/world/city_bits.gd` |
| 7 | Project files: `boat-shop-sets.md`. The chicken goes on boats only (Will, 4:14 AM: "it's nos for the boat"), not on car roofs |
| 8 | Project files: `boat-shop-toys.md`. Sounds: Drive `Neon-theft-auto-reviews\audio\toys`, `tools/sounds/sound_sources_toys.tsv`, project files `work/sound/NOTES.md` |
| 9 | Truck: project files `../signs-menus/waste-mismanagement/`, `work/signs/NOTES.md`. Not ours: lamps, traffic lights, benches, bins, hydrants, trees, beach set, jet ski, mini-sub (Will's own model maker) |
| 10 | Boards: project files `patches/art/signs/` (`shop_boards_4k.png`, `blade_signs_4k.png`) |

## Will's to decide, outside the order

| What | State | Next step | Where |
|---|---|---|---|
| **Voices** | 44 made, two takes each. None is in the game. **The code that plays them is on `main`** (VOICE1, by OpenAI's Astra, checked here): with no recordings the game is as it was, with voice chat on or off. The hosts say our own shop names | 1. Redo seven: 4, 8, 43, 13, 15, 32, 41, on the PC, no download. 2. His picks. 3. The program that speaks all the lines (next job for Astra). 4. **A download of about 4.5 GB on his PC (Qwen3-TTS Base): his yes is open.** 5. The recordings go to `assets/audio/voices/<voice>/` | The list to record: `data/voice/spoken_lines.json`, written by `tools/voice_lab/make_line_list.py` (run it again after any change to a text). 1,111 recordings, but 825 of them are 25 lines for each of 33 walkers who have no voice yet; 286 are for 43 of the voices we have (`shop_diner_b` is spare: the diner's server is a woman). `flight_ops` has nobody and stays silent; Steve's own shop lines aren't on the list. Project files: `work/voices/NOTES.md`, `work/voices/pc-job/cast_3.json`, clips in `morning/voices/` |
| **Burnouts** (T5) | Built and tested in the cloud | He drives one first. Then batch `B7-burnout` | Project files: `patches/batches/B7-burnout.patch` |

## Taken off the list, and why

| What | Why |
|---|---|
| Better containers, forklift, rusty car and cat (part of 6.3: M12, M13, M14, M16) | They need a free Sketchfab account that only he can open, and that question is still open. If he opens one they join batch 9. Until then the cat still stands on two legs |
| Badge drawing check, stopped once at the hovercar | He doesn't want it run again, and F1 drew every car without a stop |
| Raised names on the 930 and AE86 | Settled: no maker's name can be read |
| Raised roads you can drive in under, hiding from the police on land, the rowboat's speed, Midtown on Medium | He never approved work on them, and only Low passes or fails. They stay in [HANDOFF.md](../HANDOFF.md), sections 7 and 8 |
| **Credits** for models | Nothing in his game changes. It has to be right before the game is given to anyone: project files `CREDITS.md`, job CRED1 in [PC_JOBS_DONE.md](PC_JOBS_DONE.md) |

## Rules that hold for all of it

`main` only. Nothing on the PC gets installed, deleted or paid for without Will's yes. No car models, no pictures painted from them and no private things in this repo. Low on his laptop at 60 FPS is the only speed that passes or fails.
