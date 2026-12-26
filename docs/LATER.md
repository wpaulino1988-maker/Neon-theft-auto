# What is open

Lead dev's page, 26 December 2026, checked against `main` at `cc981d5`. **The one list of open work.** Nobody starts what isn't on it. State of the game: [HANDOFF.md](../HANDOFF.md). Every folder: [WHERE_EVERYTHING_IS.md](WHERE_EVERYTHING_IS.md). Rules: [LEAD_DEV.md](../LEAD_DEV.md).

**Done:** the baseline (`815dbda`: everything approved, 296 voice lines, burnouts) and steps 1 to 7 & 10 of the [model plan](../PROJECT_PLAN.md#model-integration-plan) (Steps 8 and 9 remain on HOLD). Will hasn't judged steps 2 to 7 or 10 yet.

## In this order

| # | What | Who | Waits on |
|---|---|---|---|
| 1 | The art of steps 2 to 4 into his Drive: [PC_JOBS.md](PC_JOBS.md), P1 | Antigravity | **Done, 25 December (`art-2026-12-25`: 495 files, 468.80 MB, 495/495 SHA256 matched)** |
| 2 | Three faults in the new places | Antigravity | **Two done and checked, 25 December (`28b0a38`): the fuel yard and the barn's clearing. The bridge is still open: 6** |
| 3 | One speed run on Low, with the fixes in: PC_JOBS.md, P2 | Antigravity | **Done, 25 December (`85787a4`, before steps 5, 6, 7 and 10 went in: see 8) — 4/4 land spots PASS (59.8–60.0 fps, p95 17.88–18.48 ms, Highlands 60.0 fps / 0 slow); `edge` marked `MOVED` only because Will walked during the run (still 60.0 fps / p95 18.19 ms)** |
| 4 | Model plan, step 5: people's activities | Antigravity | **On `main` (`f3d5f13`), waits for Will's look** |
| 5 | Model plan, steps 6, 7 and 10, `cow`/`pug`/`sheep` fix, usable Lakeside rowboat, 11 shrunk models | Antigravity | **On `main` (`a07b3fb`), waits for Will's look.** Steps 8 and 9 stay on hold |
| 6 | **The Highlands bridge & bike-passable dry creek bed + green-hillside Abandoned Tunnel (Option A)** | Antigravity | **Done, 26 December (uncommitted, awaiting Will's push): `3.95 m` gully on `7.5 m` grid, 2-bent `5.4 m` clear bike span, smooth `ArrayMesh` dry creek bed, stone-only cropped `abandoned_tunnel.glb` (`18k` tris, 0 dead sticks/dirt) + `Build.terrain_mat()` green hill cap & native `veg_tree_a/b` trees, `@tool`-safe terrain decoupling. Verified: `compile_audit` 435/179 PASS, `step_overlap_audit` 40/40 PASS + 4× D3D12 stills in `C:\Dev\nta-look\bridge_tunnel_shots\`** |
| 7 | **The newest art into his Drive:** finished art of steps 5, 6, 7 and 10 and the 11 shrunk models | Antigravity | **Done, 26 December (`art-2026-12-26`: 203 files, 210.89 MB, 203/203 SHA256 matched, 0 mismatches)** |
| 8 | **One speed run on Low with everything in,** once | Antigravity | **Done, 26 December: `FPS_GATE PASS` — all 5/5 spots `60.0 fps`, p95 `17.98–18.24 ms`, gpu `8.04–10.23 ms`** |
| 9 | **Will plays** and says what he thinks of steps 2 to 7 and 10, the shop, the jetty, the Highlands bridge & dry creek bed, the carved tunnel, and how the boats handle | Will | Ready now |
| 10 | His notes from 9 | Antigravity | 9 |

## The bridge and the tunnel (lead dev's check, 26 December, on `cc981d5`)

Found by building the world once in the cloud, without pictures. Of the three faults of 25 December two are gone: the fuel yard stands free at local (-76, 0, -6), and nothing grows through the red barn's yard. The bridge is still open.

1. **The Highlands bridge still can't be crossed.** `core/world/rural_dressing.gd`, `_build_wooden_bridge`. It now spans a real gully, 2.4 m deep, and the ramps are solid, but both ends have two faults:
   - **A hole between deck and ramp:** local z 4.65 to 5.35, 0.7 m wide and 2.2 m deep, the same at the other end. The concrete you see there is only a picture. **Fix:** a solid box under each abutment.
   - **The outer end of each ramp hangs 0.48 m above the ground** (local z = 10), because the gully lowered the ground there. A person steps up 0.26 m at most (`player_step_helper.gd`). **Fix:** longer ramps, picture and solid shape, down to the real ground height.
   - **The test, once:** `step_overlap_audit` passes but doesn't look at crossing. Add a height profile along the bridge to it: no hole, no step over 0.26 m, from the ground on one side to the ground on the other.
2. **The abandoned tunnel (step 10) is full of hill,** not slightly bulged: the ground stands 0.4 m over the tunnel floor at 2 m inside, 2.9 m at 10 m and 5.9 m at 22 m. Nobody can walk in. **Will's choice:** open it up (carve the ground, as was done for the gully) or leave it as a closed entrance.

## Small things, only if Will wants them

- You can drive through the picnic tables, the fences and the sign posts. They have no solid shape.
- Eight models were cut out and prepared but stand nowhere: a bridge piece, a second diner, a second store, a cabin, two large pipes, a pipe corner and a pipe frame. The red barn, cabin and bridge in the Highlands are built from textured boxes. (The ninth, the restored barn, stands in the North Meadow since step 10.)
- The tunnel, the shipwreck and the restored barn moved 27, 83 and 33 m from their set spots when the world is built, but their clearings in the plants stayed at the set spots (`CLEARINGS` in `step10_hidden_locations.gd`). No plant stood inside them in the check.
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
