# Local development and asset sync

- Open C:\Dev\Neon-theft-auto\project.godot for development. This checkout came from the Desktop snapshot. Leave Desktop and any older Drive copies intact.
- Godot 4.7.2 and its console launcher are in .godot\bin. Preserve that directory when clearing import caches.
- GitHub main contains filtered history, scripts, scenes, project configuration, tests, UID and import sidecars, indexes and text manifests. Never merge pre-migration branches back into main.
- The external pre-migration Git backup is C:\Dev\Neon-migration-backups\desktop-20261218-203730\.git.
- Binary assets use G:\My Drive\Neon-theft-auto-assets. From the repo root preview with tools\sync_assets.cmd Push -DryRun, then run tools\sync_assets.cmd Push to seed Drive. Use Pull -DryRun and Pull on a fresh checkout before importing in Godot.
- Push and Pull copy missing binary files. Different existing content is reported as a conflict (exit 2). Review and back up conflicting files manually. Neither direction removes files. DryRun prints relative paths without creating folders.
- tools\sync_to_gdrive.cmd is retired. tools\sync_lib.cmd is a separate model-library import workflow that can update versioned metadata.
- The migrated project passed tools\check.cmd and all seven tools\check.cmd -Audit scenes with the editor closed. Next step is the initial asset Push after reviewing the dry-run.

# MCP setup on this Windows workstation

- Configured the user-level Codex `godot` and `blender` stdio servers with absolute executable paths and 120-second startup timeouts.
- Verified Coding-Solo Godot MCP 0.1.1 against Godot 4.7.2 and this project. The editor stayed closed during project inspection.
- Verified MCP for Blender 2.6.7 with the existing Blender 5.3.0 add-on over loopback port 9876. A temporary default scene returned Cube, Camera, and Light. The test instance was closed.
- Use a fresh Codex session to load the tools. For live Blender work, open the intended file and start the add-on listener if needed. Use one MCP client at a time.
- Keep the interactive Godot editor closed for imports, resource-saving scripts, and project check wrappers.
