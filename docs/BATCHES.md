# The batches, and where each one stands

Lead dev's file, 2026-12-23. Each batch is **one** patch on top of the ones before it, in `docs/superpowers/patches/`. All ten passed one Low run on his laptop together (F1, 23 December) and are on `main`, one commit each, and in his game folder since that evening. The patch files are only a record now. Next: Will's game folder (F1 step 12, `docs/PC_JOBS.md`).

| Order | Batch | What the player gets | Patches inside | State |
|---|---|---|---|---|
| 1 | `B2-city` | Manhattan, South Beach and Palm Beach streets, walls and shop fronts, solid paving, brighter lamps, wet kerbs, the better button at counters | INT1 W1 W2 S1d S3 S4 S1b S4b S6 S4c S4d S4e | in his game folder |
| 2 | `B3-traffic` | More cars for less work, parked cars, street colours, funny names, badges and plates | T1 T2 T4 T3 UI3 SIGN4 SIGN4b W3 W4 | in his game folder |
| 3 | `B3b-four-cars` | The Hilux, E30, Tesla and Maybach repaired and in traffic | CAR1 CAR2 | in his game folder |
| 4 | `B4-people` | New cops, walkers, shop workers and beach people, swimming, his own clothes | COP1 P1 P2 PLAYER1 SWIM1 BEACH1 | in his game folder |
| 5 | `B4b-boat-shop` | Knot My Boat with Just Steve, the fishing, the odd finds | BOAT1 FISH1 FISH2 | in his game folder |
| 6 | `B5-signs` | Road signs, billboards, shop names, the dumpster | SIGN1 SIGN2 | in his game folder |
| 7 | `B8-shop-insides` | Full shelves, tools and tires | SHOP1 | in his game folder |
| 8 | `B9-levels` | Offices behind the tower glass, the four graphics levels | T09 G1 | in his game folder |
| 9 | `B10-trees-guns` | Leafy trees Downtown, funny names on all 135 weapons | TREE1 GUN1 | in his game folder |
| 10 | `B6-sound` | The real recordings | SND1 to SND7 | in his game folder |
| later | `B7-burnout` | A real burnout | T5 | Built, fits `main` as it is. Waits for Will's yes, then he drives one. Steps: LATER.md, step 3 |
| later | voices | Recorded lines for police, shops and radio | VOICE1 | The code is on `main` (`6b7e00d`). The recordings: LATER.md, steps 4 to 6 |

**The ten later batches** (streets and walls, districts, animals, toys, Steve's sets, light) are on `main` too, listed with their commits in [LATER.md](LATER.md), "Finished, don't do it again". They are in his game folder since PC job F2, Steve's sets come with F3.

The art isn't in this repo: it's public. The PC makes the badges, light cars and four cars itself from Will's files; the rest comes over his own Drive.

## What must stay true whatever goes in

- Off switches: every new thing has one, and with it off the game is as it was.
- Nothing old is deleted before Will says so.
- Will's nos: no cheaper far-off sea, no slower sky reflections, his shop photos stay, South Beach's sand and the Service Bay's wall stay.
- Low on his laptop at 60 FPS is the only speed that passes or fails.
