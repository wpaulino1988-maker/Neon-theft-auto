# Patches waiting to go into the game

Apply in this order on a fresh `main` with `git apply --3way`. State at 2026-12-23 09:20Z. All 14 together apply cleanly on 4a9f1d3 (the waterfall, wet streets, trees and sky are in it). S3 was refitted for it.

| Patch | What the player sees | Own tests | Will saw a picture | Low run on his PC |
|---|---|---|---|---|
| S1, S1b, S1c | Brighter ground, softer evening shade, later lamps, rain on kerbs, calmer fronts from afar on Low | pass | morning | pass: 60 FPS at all four spots (D5, with S1, S3, S4) |
| S3 | Walls and pavements, same look, base for the next one | pass | morning | pass, D5 |
| S4 | Windows with depth, shop fronts, 64 parody signs | pass | yes: likes it, wants Manhattan, South Beach, Palm Beach (S6, S7) | pass, D5 |
| T1 | Light traffic cars | pass, round two under way | no, looks still being improved | D3 |
| T2 | Your cars in real street colours, and the car you steal keeps its colour | own test, not reviewed yet | no | with T1 |
| UI1 | Pause menu and settings with their own look and font | own test, not reviewed yet | morning | with the batch |
| SND1, SND2, SND3 | Real recordings can play, tyre slides, each boat its own sound | pass | will hear ten sounds | with the batch |
