# NTA | Start here, Google Antigravity

> Read [LEAD_DEV.md](LEAD_DEV.md) first: it sets the current lead developer's rules, priorities and open list, and overrides this file where they differ.

**Sprints 01–04 (`P0.1`, `P0.2`, `P1.1`, `P1.2`) are complete and pushed to `origin/main` at `d68dcde`.** Read [AGENTS.md](AGENTS.md) for shared rules, [HANDOFF.md](HANDOFF.md) for verified results, [PROJECT_PLAN.md](PROJECT_PLAN.md) for the remaining roadmap, and [tools/TOOLKIT.md](tools/TOOLKIT.md) for commands and recovery.

1. Run `git status -sb` and `git log -5 --oneline` first to orient on `d68dcde` (clean working tree; zero binary assets in Git).
2. **Next up:**
   - **P0.3** — Two-way driving playtest over the repaired roads (dry daylight, then rain at night with chase camera), extending `tests/demo/vehicles.gd` from `baked_surface_pts` and pairing automated logs with live human observations.
   - **Sprint 05** — Handling and chase camera polish (distinct vehicle-class feel, progressive steering/braking, weight transfer, wet grip, occlusion, audio/vibration).
   - **Sprints 06–10** — Character movement, traffic/pedestrians, police/pursuit, environment, and the full end-to-end downtown-to-canyon-to-garage playtest.
3. Follow the [Windows verification sequence](tools/TOOLKIT.md#verification) with the interactive Godot editor closed. Use one active test run at a time, and keep `project.godot` on Windows PC **Forward+**.
4. Protect all verified invariants listed in [HANDOFF.md](HANDOFF.md) (35 unique playable / 30 imported vehicles, retired 4 models absent, car `-Z` / non-car `+Z` axes, `0.8m` volumetric road/junction decks, dry-land terrain carving clamp, strict road/airfield clearances, `perf_audit < 480,000` tris, and `20/20` visual QA).

The user wants an original Windows PC open world with responsive driving, convincing physical weight, solid ~60 FPS, and a world that reacts to the player. Use the Godot and Blender MCPs when connected; never assume a tool from a previous client is available.
