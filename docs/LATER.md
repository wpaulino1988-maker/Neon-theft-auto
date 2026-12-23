# Later work, one list

Lead dev's file, 2026-12-23 5:35 PM ET. **For an agent who knows nothing yet:** read [HANDOFF.md](../HANDOFF.md) first, then this page. Will, 5:30 PM: "Lets have them finish it up and use what we have then update the notes for later work needed." So nothing below is started. It starts when Will asks for it.

"Project files" is the shared folder of Will's Claude project, `neon-theft-auto/look-plan/`. It isn't in this repo, because the repo is public. A session on the PC can't open it: ask the main chat.

## First: finish F1

| What | State | Where |
|---|---|---|
| **F1**, all ten batches tried on the laptop | **Result: not in yet.** The PC agent runs it. All 52 art files are in Will's Drive, folder `Neon-theft-auto-art-D9`, since 5:33 PM | Job and result line: [PC_JOBS.md](PC_JOBS.md) |
| The batches on `main` | Waits for "F1 passed". One commit each, one test run, one push, then "Bring in" in PC_JOBS.md | [BATCHES.md](BATCHES.md), `docs/superpowers/patches/B*.patch` |
| **Badge fix** | Made by the PC agent in the test copy, **not on `main`**. `tools/vehicles/make_badges.py` picks pictures by number, and the numbers differ in Will's real models: wrong or missing pictures on the Porsche 911 4S, the Spy Hypersport, and the wheels of the Countach and McLaren. The fix goes by material name. It must go on `main` with `B3-traffic` and `B3b-four-cars` (both change that file), read by the lead dev first. Don't write a second one | Will's PC: `C:\Dev\nta-look\F1\FIX-badge-numbers.patch` |
| **Badge drawing check stopped once** | At the Mercedes hovercar (`merc_hovercar`); the next run ended normally. **Cause unknown.** The PC agent is looking. An earlier stop of this kind came from a mesh that kept its old shadow mesh (`mesh.shadow_mesh = null` mended it, SIGN4b), so look there first | `tests/badge_shadow_draw.gd` |

## Waits for Will

| What | State | Next step | Where |
|---|---|---|---|
| **Voices** | 44 made, two takes each, the best chosen. They stay as they are for now. None is in the game | 1. Redo seven: 4, 8 and 43 (men who sound like women), 13 and 15 (too high, too alike), 32 and 41 (sound like someone else). About ten minutes on the PC, no download. 2. His picks. 3. VOICE1: 156 lines in those voices and the code that plays them. **Needs a download of about 4.5 GB on his PC (Qwen3-TTS Base): his yes is still open** | Project files: `work/voices/NOTES.md` (all steps), `work/voices/pc-job/cast_3.json` (the seven), clips in `morning/voices/` |
| **Burnouts** (T5) | Built and tested in the cloud | He drives one first. Then batch `B7-burnout` | Project files: `patches/batches/B7-burnout.patch` |

## Approved, not built

| What | State | Where |
|---|---|---|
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
| **Raised names on the 930 and AE86** | F1 step 10 looks whether a real maker's name can still be read there | F1's report |
| Older open points: raised roads you can drive in under, hiding from the police on land, the rowboat's speed, Midtown on Medium | Unchanged | [HANDOFF.md](../HANDOFF.md), sections 7 and 8 |

## Rules that hold for all of it

`main` only. Nothing on the PC gets installed, deleted or paid for without Will's yes. No car models, no pictures painted from them and no private things in this repo. Low on his laptop at 60 FPS is the only speed that passes or fails.
