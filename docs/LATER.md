# Later work, one list

Lead dev's file, 2026-12-23 5:35 PM ET. **For an agent who knows nothing yet:** read [HANDOFF.md](../HANDOFF.md) first, then this page. Will, 5:30 PM: "Lets have them finish it up and use what we have then update the notes for later work needed." So nothing below is started. It starts when Will asks for it.

"Project files" is the shared folder of Will's Claude project, `neon-theft-auto/look-plan/`. It isn't in this repo, because the repo is public. A session on the PC can't open it: ask the main chat.

## First: F1 step 12

All ten batches passed on the laptop and are on `main` since the evening of 23 December, with the badge fix and five mends. **Open: step 12, copying them into Will's game folder.** The PC agent does it. Result, table of what was wrong and the steps: [PC_JOBS.md](PC_JOBS.md).

Then Will plays. What nobody has done by hand yet: roll off the avenue onto the paving, take a parked car and one out of traffic, drive into the Service Bay, walk to the pawn shop's till, swim out and climb back, fish at Knot My Boat with the pad.

## Waits for Will

| What | State | Next step | Where |
|---|---|---|---|
| **Voices** | 44 made, two takes each, the best chosen. They stay as they are for now. None is in the game | 1. Redo seven: 4, 8 and 43 (men who sound like women), 13 and 15 (too high, too alike), 32 and 41 (sound like someone else). About ten minutes on the PC, no download. 2. His picks. 3. VOICE1: 156 lines in those voices and the code that plays them. **Needs a download of about 4.5 GB on his PC (Qwen3-TTS Base): his yes is still open** | Project files: `work/voices/NOTES.md` (all steps), `work/voices/pc-job/cast_3.json` (the seven), clips in `morning/voices/` |
| **Burnouts** (T5) | Built and tested in the cloud | He drives one first. Then batch `B7-burnout` | Project files: `patches/batches/B7-burnout.patch` |

## Approved, not built

| What | State | Where |
|---|---|---|
| **Rest of the look plan** | His yes. Not started: new pictures for roads, pavements and lawns (Task 1.2; downloaded, not in the game), new wall pictures and dirt (1.5), people who start, stop and turn like people (3.4), car paint, street in the reflections, softer sun shadows, roofs and road marks (5.5, 5.6, 5.7, 5.9), props and animals (6.3) | [The plan](superpowers/plans/2026-12-23-look-and-sound.md), under those numbers. Lists of pictures and models: project files, `look-plan/` |
| **Steve's secret sets** | His yes. Written up in full. After he has played the shop and the jetty | Project files: `boat-shop-sets.md` |
| **Map toys** | He picked 1, 2, 3, 6, 7 and 8 (8 is the boat's nitrous). 4 and 5 are out. After the sets | Project files: `boat-shop-toys.md` |
| **12 toy sounds** | The 7 recordings are fetched, not cut yet. Only needed with the toys | Will's Drive: `Neon-theft-auto-reviews\audio\toys`. List: `tools/sounds/sound_sources_toys.tsv` (batch 6). Steps: project files, `work/sound/NOTES.md` |
| **The other districts** | Manhattan, South Beach and Palm Beach are in the city batch. His "Good to go" also covers the Neon strip, Old Town, Harbor, Southside, Suburbs, coast roads and the rest. **He sees a picture of each before it goes in.** None made yet | Project files: `00-rules.md`, "The city's look" |

## Small things and loose ends

| What | State | Where |
|---|---|---|
| **Trash truck** | The game has only its wheels; the whole model is in Will's library. A paint that matches the new dumpster is made. Whether it should drive is his decision, not asked yet | Project files: `../signs-menus/waste-mismanagement/`, `work/signs/NOTES.md` |
| **Sharper 4K shop boards** for High and Ultra | Two pictures made (`shop_boards_4k.png`, `blade_signs_4k.png`). They need `.import` files like their smaller twins, and a trip to the PC. The game uses them when they're there | Project files: `patches/art/signs/` |
| **Credits** | Maker and licence are missing for many models. Must be right before the game is given to anyone. PC job CRED1 reads what's in his library | Project files: `CREDITS.md`. Steps: [PC_JOBS_DONE.md](PC_JOBS_DONE.md), CRED1 |
| **The full E30's rear lamps are clear** | The light copy's are red. Only a look, seen in F1's pictures. The lamp glass lost its red when the car was repaired | `tools/blender/recut_car.py` (`--glow`, `--glass` for `bmw_m3_e30` in `tools/vehicles/four_cars.py`) |
| **24/7 Corner Market, inside** | Still plain boxes. The new shelves went into the Service Bay, the Speed Shop and the roadside stores, not here | `prefabs/buildings/hero_corner_market.gd`, `ShopFittings` |
| **Nobody at the beach in F1's pictures** | Two views of South Beach at 1 PM were empty. The beach test passes, and at People 30% only about five are there. Look when he plays, then decide whether it's a fault | `core/ai/beach_activity.gd`, `beach_life_audit` |
| **Loading takes 3 s longer** than with the city alone (27.7 s) | Which batch costs it isn't known | F1's report |
| **Badge drawing check stopped once** at the Mercedes hovercar | 12 passes after it, all before the later batches went in. Cause unknown. Will doesn't want it run again on his PC | `tests/badge_shadow_draw.gd` |
| Raised names on the 930 and AE86 | Settled: no real maker's name can be read, only tiny marks on the 930's engine lid | |
| Older open points: raised roads you can drive in under, hiding from the police on land, the rowboat's speed, Midtown on Medium | Unchanged | [HANDOFF.md](../HANDOFF.md), sections 7 and 8 |

## Rules that hold for all of it

`main` only. Nothing on the PC gets installed, deleted or paid for without Will's yes. No car models, no pictures painted from them and no private things in this repo. Low on his laptop at 60 FPS is the only speed that passes or fails.
