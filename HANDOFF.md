# NTA - P0.2 road surfaces - 2026-12-19

- See [PROJECT_PLAN.md](PROJECT_PLAN.md). Road checkpoint based on 1af0553, covering P0.1 and P0.2.
- P0.1 preserved the 7.2 m spur asphalt trim and restored routing to authored ring anchors. Keep 4.5 m XZ and 2.5 m vertical thresholds, nine direct spur turns, separate overpasses and the mandatory 600-frame traffic PASS.
- P0.2 Roads PASS 0/109,926 (previous 1,151/111,573) seed 41729. See build/p02-draw/20261219-131233-09fc258e/roads/result.json. All 36 splines remain. Changed routes alter sample counts. No tolerance reductions in test coverage. Added required roads, 24% grade and draw-range gates plus failure groups.
- Rerouted South Haul past Harbor Freight, ended stops link at bridge 2, separated airport approach from hangar and circuit. Adjusted Midtown, Westside, Arts, Northgate and Highlands approaches. Moved foothill, wash, bluffs and Bridgeview stops. Fixed Arts terrain overlap and stale wash pad.
- Preserve level approaches, grade envelope after height matching, deck-aligned apron colliders, shoulder signal clearance and mesh-radius-aware road/rail/apron render ranges.
- Graph PASS 108 nodes, 152 edges, 1 component, 10/10 districts, 16/16 stops, coast max 93.5 m. Visual PASS 20/20 PNGs and zero runtime errors. Verified ring visible again at build/p02-visual-draw/18_junction_ring.png.
- Full check suite during P0.2 passed movement, natural world, road graph, systems and visual. Known failures remain performance (534,984 estimated vs <480,000) and world_collision (30 vehicles vs >=34). Demo startup check mutes playback only for its one-frame run. Watch for occasional audio cleanup warnings.
- Next verify behind-the-wheel ride quality both directions around bridge 2, airfield, Highlands and the ring. Then P1.1 roster reconciliation. Preserve shared coastal rock materials, baked carving, vehicle axes and pool resets.

# Local development and asset sync

- Open C:\Dev\Neon-theft-auto\project.godot for development. This checkout came from the Desktop snapshot. Leave Desktop and any older Drive copies intact.
- Godot 4.7.2 and its console launcher are in .godot\bin. Preserve that directory when clearing import caches.
- GitHub main contains filtered history, scripts, scenes, project configuration, tests, UID and import sidecars, indexes and text manifests. Never merge pre-migration branches back into main.
- The external pre-migration Git backup is C:\Dev\Neon-migration-backups\desktop-20261218-203730\.git.
- Binary assets use G:\My Drive\Neon-theft-auto-assets. From the repo root preview with tools\sync_assets.cmd Push -DryRun, then run tools\sync_assets.cmd Push to seed Drive. Use Pull -DryRun and Pull on a fresh checkout before importing in Godot.
- Push and Pull copy missing binary files. Different existing content is reported as a conflict (exit 2). Review and back up conflicting files manually. Neither direction removes files. DryRun prints relative paths without creating folders.
- tools\sync_to_gdrive.cmd is retired. tools\sync_lib.cmd is a separate model-library import workflow that can update versioned metadata.
- The migrated project passed tools\check.cmd and all seven tools\check.cmd -Audit scenes with the editor closed. Next step is the initial asset Push after reviewing the dry-run.

# MCP setup

- tools\godot_mcp.cmd launches the installed Coding-Solo server with the absolute .godot\bin GUI executable. Tested via stdio get_godot_version and get_project_info (4.7.2, Neon-theft-auto). Use --path to print it.
- Built-in Godot MCP verified after user configuration. Saved and active GODOT_PATH both match the project executable. get_godot_version returned 4.7.2 and get_project_info identified Neon-theft-auto.
- Blender MCP connected to a default scene with no project roads. Roads are generated in Godot. Keep the interactive Godot editor closed for check wrappers.
