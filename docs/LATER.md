# What is open

Lead dev's page, 25 December 2026, checked against `main` at `a07b3fb`. **The one list of open work.** Nobody starts what isn't on it. State of the game: [HANDOFF.md](../HANDOFF.md). Every folder: [WHERE_EVERYTHING_IS.md](WHERE_EVERYTHING_IS.md). Rules: [LEAD_DEV.md](../LEAD_DEV.md).

**Done:** the baseline (`815dbda`: everything approved, 296 voice lines, burnouts) and steps 1 to 7 & 10 of the [model plan](../PROJECT_PLAN.md#model-integration-plan) (Steps 8 and 9 remain on HOLD). Will hasn't judged steps 2 to 7 or 10 yet.

## In this order

| # | What | Who | Waits on |
|---|---|---|---|
| 1 | The art of steps 2 to 4 into his Drive: [PC_JOBS.md](PC_JOBS.md), P1 | Antigravity | **Done, 25 December (`art-2026-12-25`: 495 files, 468.80 MB, 495/495 SHA256 matched)** |
| 2 | Three faults in the new places (below) | Antigravity | **Done & pushed, 25 December (`step_overlap_audit` 17 checks PASS)** |
| 3 | One speed run on Low, with the fixes in: PC_JOBS.md, P2 | Antigravity | **Done, 25 December (`85787a4`) — 4/4 land spots PASS (59.8–60.0 fps, p95 17.88–18.48 ms, Highlands 60.0 fps / 0 slow); `edge` marked `MOVED` only because Will walked during the run (still 60.0 fps / p95 18.19 ms)** |
| 4 | **Will plays** and says what he thinks of the plants, the rural buildings, the harbor, the shop, the jetty and the boats | Will | 1 to 3 help, but he can start any time |
| 5 | His notes from 4 | Antigravity | 4 |
| 6 | Model plan, step 5: people's activities | Antigravity | **On `main` (`f3d5f13`, 2026-12-25), awaiting Will's review** — 9/9 audits + 9/9 D3D12 `look_shot` stills in `C:\Dev\nta-look\step5_shots\`. |
| 7 | Model plan, steps 6, 7 & 10 + `cow`/`pug`/`sheep` fix + usable Lakeside rowboat + 11-GLB 1K pack | Antigravity | **On `main` (`a07b3fb`, 2026-12-25), awaiting Will's review** — **14/14** audits PASS, `0` `libjpeg-turbo` errors, `cow`/`pug`/`sheep` opaque & textured, usable `boat_old_rowboat` at Lakeside pier (`0.05 m` drop), D3D12 stills in `C:\Dev\nta-look\step{6,7,10}_shots\`. Steps 8 and 9 remain on hold. |

## The three faults (lead dev's check, 25 December)

Found by building the world without a picture and asking which solid things stand inside each other. The coordinates are the same on his PC.

1. **The fuel yard stands inside the brick building.** `HarborDressing.FUEL_YARD_CANDIDATES`: only the last of four spots passes the road check, (-76, 0, -18), and nobody checks for buildings. The building covers z -41.2 to -19.7, the tanks reach back to z -21.5, the pad to -22.9. Both tanks hit the building's walls.
   **Fix:** put (-76, 0, -6) first in the list. (-78, -6) and (-72, -6) beside it are free: no road, no building, no other solid thing within 17 x 14 m. And skip any spot whose pad meets one of `chunk.building_rects`.
2. **Nobody can cross the wooden bridge in the Highlands.** `RuralDressing._build_wooden_bridge`: the deck is solid at 0.69 m, but the two gravel ramps are only pictures. A person steps up 0.26 m at most (`player_step_helper.gd`), so people and cars hit the end of the deck. It also stands on flat ground and crosses nothing.
   **Fix:** a sloped solid box under each ramp. Whether the bridge stays there, moves to a stream or goes is Will's choice.
3. **A tree and bushes grow through the red barn's yard.** Step 3 moved the barn from (-95, -75) to (-115, -45), but the clearing in the woods stayed at the old spot: `VegetationBiomes.HIGHLANDS_BARN_XZ`. One tree and nine plants stand on the new gravel, one clump on the shed's, one plant in a ramp of the bridge. The old spot is an empty circle.
   **Fix:** `HIGHLANDS_BARN_XZ` to (-635, -585), and the same kind of clearing for the shed (-645, -600) and the bridge (-620, -570).

**The test for all three, once:** a small audit that fails when a building, tank or tree of steps 2 to 4 stands inside another. Steps 3 and 4 have no test of their own. That's how these got through: the road check passed, and that was all it looked at.

## Small things, only if Will wants them

- The porch of the Highlands cabin is one solid block: you can't step onto it (`_build_highlands_cabin`, last line).
- You can drive through the fuel yard's curb, the picnic tables, the fences and the sign posts. They have no solid shape.
- Nine models were cut out and prepared but stand nowhere: the restored barn, a bridge piece, a second diner, a second store, a cabin, two large pipes, a pipe corner and a pipe frame. The barn, cabin and bridge you see are built from textured boxes.
- `VehicleVisuals` distances in the two new files ask for the setting "low", not for what Auto picks (`get_effective_quality()`).
- The comment above `WorldBiomeDecorator.cell_size_for` says Low waits for Will. It doesn't any more: since `d48ecd7` Low shows all its grass and bushes.
- `record_lines.py` skips a line whose file is there, also after its voice or text changed. Delete that voice's folder in the output first. (The 296 in his game are right: every one was recorded after its voice was picked.)

## After Will asks, not before

- **Twitchy Whiskers ("T-Whisk") Fish Broker NPC (Tasks 2–6):** Design doc at [2026-12-25-fish-broker-cat-design.md](superpowers/specs/2026-12-25-fish-broker-cat-design.md), plan at [2026-12-25-fish-broker-cat.md](superpowers/plans/2026-12-25-fish-broker-cat.md). Task 1 (AI voice role & sidecar prompt in `voice_role_catalog.gd` + `tools/voice_sidecar/server.py`) is done and verified (`voice_npc_audit` 81 checks). Remaining: `1K` repack of `wildlife_cat_stylized.glb` (`cat_broker_1k.glb`) + remove from wild spawns, `fish_broker_market.gd`, `fish_broker_menu.gd`, `fish_broker_module.gd` (Harbor/Lakeside/Downtown shifts, `1.1×–2.2×` fluctuating edible-only market, 1-shot haggle), and `fish_broker_audit`.
- Voices for the 33 walkers, 825 lines: [BASELINE_DONE.md](BASELINE_DONE.md), step 7.
- High is too slow Downtown on his laptop; three people instead of five at South Beach at 1 PM; the green counter in the 24/7 Corner Market.
- Road crests that throw cars, gaps under raised roads, the cat on two legs, one walker who sometimes drifts into the road: HANDOFF.md, section 8.
- Before anyone else gets the game: licenses. About 40 models have none on file, the four plant kits and the rural, pipe, cargo, barn and bridge models among them. The credits check was stopped by Will on 24 December. Ras Judah's voice is modelled on a real person in a free recording (CC BY 3.0): that license covers the recording, so ask before it's sold with the game.

## His standing rules

1. One version, `main` only. No branches, no pull requests. Bring work in as a patch on the newest `main`, never by copying files over it.
2. A short plan to Will before any change to the game. How something looks, sounds or drives is his call.
3. **No repeated tests.** The one or few tests that cover a change, once. What passed never runs again. The full set only when he asks.
4. Nothing is deleted or moved without his yes. His saves, settings and 19 vehicle recordings stay as they are.
5. The repo is public: no models, recordings, pictures painted from his models, names, mail addresses or keys.
6. Nothing is installed, signed up for or paid.
7. Low on his laptop at 60 FPS is the only speed that passes or fails.
8. Push only when he says "push": `git fetch origin; git rebase origin/main; git push origin HEAD:main`, never with force. Commit before any `git checkout -f`.

## When several agents work at once

1. **One main agent** hands out the work, talks to Will, pushes, and alone writes these pages and `C:\Dev\nta-look\HANDOVER.md`.
2. **One owner per job,** named in `HANDOVER.md` before it starts.
3. **One writer at a time** in the game folder, one in the copy. Helpers read, search and check.
4. **One Godot at a time** on the laptop, and never beside a voice job.
5. No branches, no worktrees, no second copy of the game. Never stash, reset, clean or `git add -A`.
