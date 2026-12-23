# Patches waiting to go into the game

Apply in this order on a fresh `main` with `git apply --3way`. State at 2026-12-23 09:40Z. All 18 together apply cleanly on 4a9f1d3 (the waterfall, wet streets, trees and sky are in it). S3 was refitted for it.

| Patch | What the player sees | Own tests | Will saw a picture | Low run on his PC |
|---|---|---|---|---|
| S1, S1c | Brighter ground, softer evening shade, calmer fronts from afar on Low | pass | yes, his yes 4:17 AM | pass: 60 FPS at all four spots (D5, with S1, S3, S4) |
| S1b (needs S3) | Brighter lamps, wet kerbs | pass | yes, his yes 4:30 AM | with batch 2 |
| S3 | Walls and pavements, same look, base for the next one | pass | morning | pass, D5 |
| S4 | Windows with depth, shop fronts, 64 parody signs | pass | yes: likes it, wants Manhattan, South Beach, Palm Beach (S6, S7) | pass, D5 |
| T1 | Light traffic cars, made again from each car's own shape | pass with the real cars; SKIP rule for copies without them still to come | no, picture this morning | old version: 3 draws a car instead of 17 to 153 (D3) |
| T2 | Your cars in real street colours, and the car you steal keeps its colour | pass, 24 deliberate breaks of T1 and T2 all caught | no | with T1 |
| T4 | 40 parked cars, 12 on Low, that no longer creep away | pass | no | with T1 |
| UI1 | Pause menu and settings with their own look and font | own test, not reviewed yet | morning | with the batch |
| SND1, SND2, SND3 | Real recordings can play, tyre slides, each boat its own sound | pass | will hear ten sounds | with the batch |
| SND6 | Footsteps by ground, car doors, gear changes, swimming, five animals | pass, 27 deliberate breaks all caught (its builder) | will hear them | with the sounds |
| COP1 | Six street cops and a desk sergeant in one uniform | new, lead dev's check still to come; vests being mended | this morning | with P1 |
| P1 | Twenty new walkers | new, lead dev's check still to come | this morning | batch 4 |
| CHECK1 | Nothing: `tools/check.ps1` runs the tests at full speed, four at a time, by area | not tried on Windows yet (PC job AUD1) | not needed | not needed |
