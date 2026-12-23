# Patches waiting to go into the game

Apply in this order on a fresh `main` with `git apply --3way`. State at 2026-12-23 10:00Z. All 20 waiting patches apply together on 903c6cf in the order of the batches, and run as one game: every cloud test passes but one, Knot My Boat's road sign stands 0.7 m inside the road (Signs moves it).

| Patch | What the player sees | Own tests | Will saw a picture | Low run on his PC |
|---|---|---|---|---|
| S1, UI1, S1c | **On `main` since 2026-12-23 09:42Z** (batch 1). Brighter ground, softer evening shade, all nine menu screens, calmer fronts from afar on Low | pass | yes, his yes 4:17 AM | pass: 60 FPS at all four spots, slowest 5% at 17.8 ms or better (D6) |
| INT1 | The button at a counter offers what you stand at. One press no longer robs a shop by accident: a robbery needs you within 1.6 m of the till, or nothing else in reach | pass; read by the lead dev | no look | with batch 2 |
| S1d | The bank, car wash, market, speed shop, gas station and pit stop stay whole from any distance, on every level (S1c only helped up to 65 m; his laptop's pictures showed it) | pass with stand-in models, 12 checks failed before it | a repair of what he approved | with batch 2 |
| S1b (needs S3) | Brighter lamps, wet kerbs | pass | yes, his yes 4:30 AM | with batch 2 |
| S3 | Walls and pavements, same look, base for the next one | pass | morning | pass, D5 |
| S4 | Windows with depth, shop fronts, 64 parody signs | pass | yes: likes it, wants Manhattan, South Beach, Palm Beach (S6, S7) | pass, D5 |
| T1 | Light traffic cars, made again from each car's own shape | pass with the real cars; SKIP rule for copies without them still to come | no, picture this morning | old version: 3 draws a car instead of 17 to 153 (D3) |
| T2 | Your cars in real street colours, and the car you steal keeps its colour | pass, 24 deliberate breaks of T1 and T2 all caught | no | with T1 |
| T4 | 40 parked cars, 12 on Low, that no longer creep away | pass | no | with T1 |
| T3 | Up to 10 cars on Low, 36 on Medium, 48 above; far ones move the cheap way; his slider to 35% once | pass; read by the lead dev | no picture needed, his yes 4:30 AM | with T1, `traffic_load` before and after |
| T5 | A real burnout: gas and brake together, smoke, and tyres that spin a moment when you let go. Every other start as before | its own test passes (its builder); read by the lead dev | he drives it first | batch 7 |
| SIGN1 | 22 shop signs, 22 road signs, 24 billboards (paper, old paper, digital) | pass alone; read by the lead dev | this morning | batch 5 |
| BOAT1 | Knot My Boat at the jetty | pass alone; read by the lead dev | he has it, his answer decides | batch 8 |
| SND1, SND2, SND3 | Real recordings can play, tyre slides, each boat its own sound | pass | will hear ten sounds | with the batch |
| SND6 | Footsteps by ground, car doors, gear changes, swimming, five animals | pass, 27 deliberate breaks all caught (its builder) | will hear them | with the sounds |
| COP1 | Six street cops and a desk sergeant in one uniform | read and seen by the lead dev, vests mended | this morning | with P1 |
| P1 | Twenty new walkers | read and seen by the lead dev | this morning | batch 4 |
| CHECK1 | **On `main` since 09:55Z.** Nothing for the player: `tools/check.ps1` runs the tests at full speed, four at a time, by area | pass on Windows (AUD1) | not needed | not needed |
