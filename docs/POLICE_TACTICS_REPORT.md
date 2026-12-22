# Task 3.4 (smarter police): report

Branch `claude/tender-johnson-oybo3b`, from `main` at `304436a`. Not merged. Not yet run on the PC.

## Done

- **Box-in:** 2+ cruisers close the front, rear and at most one side of a car stopped for 1 s. One side stays open. The box breaks when the car passes 3 m/s, is out of sight, or the player gets out.
- **PIT:** only the lead cruiser, only on cars, at 3+ stars, 9-32 m/s, on straight road with no junction for 45 m. One push, then 12 s without another. Otherwise the chaser follows 9 m behind.
- **Search:** each unit takes its own direction in a ring that widens with time (still at most 60 m) and moves on when it arrives. Hidden players no longer make nearby cruisers slow down.
- **Fix found on the way:** cruisers rammed a stopped car at about 20 m/s; they now brake in time.
- Roadblocks, bust rules, sight rules and voice lines are unchanged.

Code: `modules/police/police_maneuvers.gd` (box, following, PIT, all tunable constants at the top), `modules/police/police_search_pattern.gd`, hooks in `police_module.gd` and `police_cruiser_agent.gd`.

Cost: at most 4 extra physics rays per second, only while a stopped car is being boxed in. PIT and search add none.

## Audits (headless, Linux, Godot 4.7.2)

- Pass: police_tactics (81), police_pursuit (21), police_reactions (43), police_roadblock (20), systems (162), traffic_blocked (15), voice_npc (80), compile (0 failed).
- All 51 audits were run. `district_streaming`, `street_furniture` and `vehicle_audio` fail, and `movement` and `world_collision` pass with one logged assertion. All five give the same result on untouched `main` without the models and sounds.

## Left, for the PC

- Drive it: box-in Downtown (kerbs, traffic, real car sizes), PIT strength (`PIT_NUDGE_MPS`), following distance at 1-2 stars, search on real streets.
- `tools\fps_gate.cmd -Police chase` and the visual test.
- `HANDOFF.md`, `LEAD_DEV.md` and the roadmap tick were outside this task's files and are not updated.
- Not changed, worth a decision: while the player is hidden, new cruisers still spawn 65-95 m from the player's real position (`_spawn_cruiser(pawn_pos)` in `police_module.gd`), not from the last known one.
