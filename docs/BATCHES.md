# The batches, and where each one stands

Lead dev's file, 2026-12-23. Each batch is **one** patch on top of the ones before it, in `docs/superpowers/patches/`. All of them go through **one** job on the PC, F1 (`docs/PC_JOBS.md`), with one Low run. After "F1 passed" each goes on `main` as one commit, then into Will's game folder.

| Order | Batch | What the player gets | Patches inside | State |
|---|---|---|---|---|
| 1 | `B2-city` | Manhattan, South Beach and Palm Beach streets, walls and shop fronts, solid paving, brighter lamps, wet kerbs, the better button at counters | INT1 W1 W2 S1d S3 S4 S1b S4b S6 S4c S4d S4e | Low run passed on its own (D7). S4e: the furniture test sees the new paving now, nothing in the game changes |
| 2 | `B3-traffic` | More cars for less work, parked cars, street colours, funny names, badges and plates | T1 T2 T4 T3 UI3 SIGN4 SIGN4b W3 W4 | F1 |
| 3 | `B3b-four-cars` | The Hilux, E30, Tesla and Maybach repaired and in traffic | CAR1 CAR2 | F1 |
| 4 | `B4-people` | New cops, walkers, shop workers and beach people, swimming, his own clothes | COP1 P1 P2 PLAYER1 SWIM1 BEACH1 | F1 |
| 5 | `B4b-boat-shop` | Knot My Boat with Just Steve, the fishing, the odd finds | BOAT1 FISH1 FISH2 | F1 |
| 6 | `B5-signs` | Road signs, billboards, shop names, the dumpster | SIGN1 SIGN2 | F1 |
| 7 | `B8-shop-insides` | Full shelves, tools and tires | SHOP1 | F1 |
| 8 | `B9-levels` | Offices behind the tower glass, the four graphics levels | T09 G1 | F1 |
| 9 | `B10-trees-guns` | Leafy trees Downtown, funny names on all 135 weapons | TREE1 GUN1 | F1 |
| 10 | `B6-sound` | The real recordings | SND1 to SND7 | F1 |
| later | `B7-burnout` | A real burnout | T5 | Will drives one first. Not in this repo yet |
| later | voices | | VOICE1 | Will listens first |

The art isn't in this repo: it's public. The PC makes the badges, light cars and four cars itself from Will's files; the rest comes over his own Drive.

## What must stay true whatever goes in

- Off switches: every new thing has one, and with it off the game is as it was.
- Nothing old is deleted before Will says so.
- Will's nos: no cheaper far-off sea, no slower sky reflections, his shop photos stay, South Beach's sand and the Service Bay's wall stay.
- Low on his laptop at 60 FPS is the only speed that passes or fails.
