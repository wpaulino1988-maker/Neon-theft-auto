# Patches waiting to go into the game

**Since 2026-12-23 noon only the ten `B*.patch` files count:** everything Will approved, one file per batch, in the order of `docs/BATCHES.md`. The PC tries them in job F1 (`docs/PC_JOBS.md`). The single patches below are what they were made from, some in older versions: don't apply those.

Apply in this order on a fresh `main` with `git apply --3way`. State at 2026-12-23 11:56Z. **What goes in after it, batch by batch: `docs/BATCHES.md`.** **Batch 2 is packed as one file, `B2-city.patch`** (INT1, W1, W2, S1d, S3, S4, S1b, S4b, S6, S4c, S4d and the import settings of its pictures; art in `art/b2/`). **Batch 3 is one file too, `B3-traffic.patch`** (T1, T2, T4, T3, UI3, SIGN4), on top of it. Will said yes to both at 6:32 AM; each waits for one Low run (PC jobs D7 and D8). The others apply on top, in the order of `look-plan/work/lead/stack.sh`.

| Patch | What the player sees | Own tests | Will saw a picture | Low run on his PC |
|---|---|---|---|---|
| S1, UI1, S1c | **On `main` since 2026-12-23 09:42Z** (batch 1). Brighter ground, softer evening shade, all nine menu screens, calmer fronts from afar on Low | pass | yes, his yes 4:17 AM | pass: 60 FPS at all four spots, slowest 5% at 17.8 ms or better (D6) |
| INT1 | The button at a counter offers what you stand at. One press no longer robs a shop by accident: a robbery needs you within 1.6 m of the till, or nothing else in reach | pass; read by the lead dev | no look | with batch 2 |
| W1 | Someone who runs from a car and ends up on the road goes to the nearest kerb, not through the traffic to his old goal | pass, failed before it; read and written by the lead dev | no look | with batch 2 |
| W2 | Nothing. The player's model reads its 13 pictures from its own folder again, not from `build/`, which Git ignores and anyone may empty | `compile_audit` now checks every .gltf; 13 fails before it, none after | no look; the same pictures (PC job SAFE1 compares them) | with batch 2 |
| S1d | The bank, car wash, market, speed shop, gas station and pit stop stay whole from any distance, on every level (S1c only helped up to 65 m; his laptop's pictures showed it) | pass with stand-in models, 12 checks failed before it | a repair of what he approved | with batch 2 |
| S1b (needs S3) | Brighter lamps, wet kerbs | pass | yes, his yes 4:30 AM | with batch 2 |
| S3 | Walls and pavements, same look, base for the next one | pass | morning | pass, D5 |
| S4 | Windows with depth, shop fronts, 64 parody signs | pass | yes: likes it, wants Manhattan, South Beach, Palm Beach (S6, S7) | pass, D5 |
| T1 | Light traffic cars, made again from each car's own shape | pass with the real cars; SKIP rule for copies without them still to come | yes, 6:32 AM | old version: 3 draws a car instead of 17 to 153 (D3) |
| T2 | Your cars in real street colours, and the car you steal keeps its colour | pass, 24 deliberate breaks of T1 and T2 all caught | no | with T1 |
| T4 | 40 parked cars, 12 on Low, that no longer creep away | pass | no | with T1 |
| T3 | Up to 10 cars on Low, 36 on Medium, 48 above; far ones move the cheap way; his slider to 35% once | pass; read by the lead dev | no picture needed, his yes 4:30 AM | with T1, `traffic_load` before and after |
| T5 | A real burnout: gas and brake together, smoke, and tyres that spin a moment when you let go. Every other start as before | its own test passes (its builder); read by the lead dev | he drives it first | batch 7 |
| UI3 | Funny names for all 35 cars, bikes, boats and planes, with a line under each | pass; read by the lead dev | yes, 6:32 AM | batch 3 |
| SWIM1 | The player swims with recorded strokes: treading, breaststroke, crawl, a climb out of the water (1.15 s instead of about 0.3) | pass; read by the lead dev | picture still to come | batch 7 |
| S4c, S4d | The new paving is a floor and slopes down to the roads, road works stand on it, no strip of lawn between footpath and road in the city, 4K shop boards on High and Ultra | pass; lead dev's own probes: no open edge over 0.12 m in all six districts (478 checked Downtown), both cars roll on at 15 km/h without stopping, jolt 0.2 m/s at most at 40 km/h | yes, 6:32 AM | in `B2-city.patch` |
| P2 | 32 shop and dock workers and Just Steve, one for every shop, in memory only while you're near | its builder: pass, 12 deliberate breaks caught; the parts that run in the game read by the lead dev | this morning | batch 4 |
| PLAYER1 | Our own marks on the player's clothes in place of a film hero's | pass (its builder); seen by the lead dev | this morning | batch 5 |
| T09 | Real rooms behind the tower glass, no more dots in lit windows; Low keeps its one cheap read | its builder: pass; read and seen by the lead dev | yes to the idea 4:30 AM, picture this morning | batch 9 |
| S4b, S6 | Manhattan, South Beach, Palm Beach: walls, shop fronts, paving; water tanks, fire escapes, Deco fins, arches, clay roofs | pass, together too | yes, 6:32 AM | with batch 2 |
| SIGN2 | The shops' new names on the map, in menus, prompts, crews and six radio lines; the real tuning brands are gone from the game's text | pass, 5,212 checks; read by the lead dev | this morning | batch 5, with SIGN1 |
| SND7 | Each hand is heard as it goes into the water, breaststroke softer | pass, 55 checks; read by the lead dev | will hear it | batch 7 |
| BEACH1 | People lie, sit, stroll, wade, talk and play at the beach, by the hour; loungers and umbrellas stand on the sand, not 30 cm off it; people near the water run from a shot again | pass, 138 checks; read by the lead dev | film this morning (`People at the beach`) | batch 7, one Low run at South Beach at noon |
| G1 | The graphics levels by Will's law: Medium for an RTX 3050, High for an RTX 3060 and up, Ultra for 4K; Low frozen, every single setting tested | pass, 45 checks; read by the lead dev | a picture per level first | batch 9 |
| FISH1 | Fishing off the jetty: throw, bite, tug of war, 11 things to catch, Steve buys them | pass, 45 checks; read by the lead dev | this morning, and he feels it on the pad | batch 8 |
| FISH2 | Fishing at Last Chance, past the waterfall's edge: 20 odd finds, each once, on Steve's wall; now and then the turtle pulls you over | its builder: pass, 22 deliberate breaks caught; read by the lead dev, touches no waterfall file | the sheet of the 20 finds first | batch 8 |
| SIGN4 | No real maker's name on 14 vehicles, their tyres and light copies: our own funny badges and plates | its builder: nine car tests pass, 16 deliberate breaks caught; read and seen by the lead dev, fits the pile | yes, 6:32 AM | batch 3, because the light cars are made with it |
| SIGN1 | 22 shop signs, 22 road signs, 24 billboards (paper, old paper, digital) | pass alone; read by the lead dev | this morning | batch 5 |
| SHOP1 | Tyres, benches, tools, shelves with goods and real ceilings in the garages, pawn shop and corner stores, where plain blue boxes stood | pass, 73 checks; read and seen by the lead dev | this morning | batch 8 |
| BOAT1 | Knot My Boat at the jetty, with its own sounds | pass, 53 checks; read by the lead dev | he has it, his answer decides | batch 8 |
| SND1, SND2, SND3 | Real recordings can play, tyre slides, each boat its own sound | pass | will hear ten sounds | with the batch |
| SND6 | Footsteps by ground, car doors, gear changes, swimming, five animals | pass, 27 deliberate breaks all caught (its builder) | will hear them | with the sounds |
| COP1 | Six street cops and a desk sergeant in one uniform | read and seen by the lead dev, vests mended | this morning | with P1 |
| P1 | Twenty new walkers | read and seen by the lead dev | this morning | batch 4 |
| CHECK1 | **On `main` since 09:55Z.** Nothing for the player: `tools/check.ps1` runs the tests at full speed, four at a time, by area | pass on Windows (AUD1) | not needed | not needed |
