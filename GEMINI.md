# NTA | Start here, Google Antigravity

Continue P1.1 in `C:\Dev\Neon-theft-auto`. The next job is **validate the local 35-vehicle fleet**, then fix reproducible failures. The road checkpoint `2e6677a` is on GitHub. The vehicle changes and these instructions are local.

1. Read [AGENTS.md](AGENTS.md) for shared rules and [HANDOFF.md](HANDOFF.md) for the exact state. Run `git status -sb`, `git log -10 --stat` and `git diff --stat`. Keep the existing work. A clean checkout of the checkpoint alone lacks P1.1.
2. Check for `BUILTIN_FLEET` in `core/vehicles/vehicle_visuals.gd` and `_audit_fleet` in `tests/world_collision_audit.gd`. If either is missing, locate the working copy or the portable handoff before proceeding. Never apply the patch over the working copy.
3. Read [the P1.1 plan](PROJECT_PLAN.md#p11-vehicle-integrity) and [asset rules](.agents/rules/asset-import.md). Run the [Windows check sequence](tools/TOOLKIT.md#vehicle-verification) with the editor closed. Use one agent at a time.
4. Focus the first playtest on the runway jet, 787, marina craft and vehicle menu. Prove which model spawned, its heading, collision fit and seat exit. Save the failing vehicle ID, screenshot, location, seed and test output before editing.
5. Report actual passes, failures, skipped checks and report paths in `HANDOFF.md`. The open performance budget is a separate issue. Keep the vehicle changes reviewable as a separate checkpoint.

The user wants an original open world with responsive driving, convincing physical weight and a world that reacts to the player. They approved better player-facing vehicle names. Preserve IDs and existing saves. Use the Godot and Blender MCPs when connected. Never assume a tool from a previous client is available in this session.
