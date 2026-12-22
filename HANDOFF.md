# Neon Theft Auto | PC visual pass | 2026-12-21

Will asked for a local baseline, a detailed visual test and Ultra High for high-end PCs. **Hold all vehicle edits until Will drives the latest vehicles.** The earlier vehicle handoff, file map, decisions and backlog are preserved in `git show fc8bbf0:HANDOFF.md`. See [LEAD_DEV.md](LEAD_DEV.md), the [roadmap](docs/superpowers/plans/2026-12-21-gameplay-first-roadmap.md), the [vehicle design](docs/superpowers/specs/2026-12-21-vehicle-feel-design.md) and [tool guide](tools/TOOLKIT.md).

## Start here — Downtown street furniture

Will approved the [ten-step model integration plan](PROJECT_PLAN.md#model-integration-plan). No implementation started in this planning pass. **All vehicle changes remain on hold until Will explicitly releases them**, including damage, spray, traffic models and aircraft. The earlier gameplay backlog remains open.

Start with one Downtown block. Capture the existing street first, then extract the bus shelter, sign, bench, bin, parking meters and drains from the local kits. Follow the hydrant example in WorldPropAssets and the district street builder. Test pedestrian clearance, streaming, road clearance and matched screenshots before expanding. Use the current art build (4f2a10e) as the starting point. The earlier FPS figures predate those art changes.

## PC art follow-up after 88f30d7

- Prefer existing assets. Local inventory C:/Dev/nta-models.tsv compares 672 source files under Desktop/Raw Game 3D models to project paths. 394 byte matches, 132 different exports, 109 alternative ammo/attachment encodings with standard GLBs installed, one animation library and 36 absent vehicle paths (24 bodies and 12 wheels). Literal references are leads only. Dynamic spawns need runtime checks. Leave vehicles on hold.
- Player head was 10.46 cm off center. Human now corrects this specific Peter export at spawn without changing the source. The visual suite checks neck alignment. See C:/Dev/nta-poses-final/player.png and motions.png. All five private shop photos loaded, including two served as JPEGs. Only import metadata is tracked. Replace the photos before distribution.
- UAL1.glb from OG Models/Immersion-20261220 supplied the source for tools/bake_reactions.js. Run it with the GLB path to refresh the generated section of pedestrian_clips.gd. Staff raise hands, cower and rest at the counter. Pedestrians duck for flyovers, sidestep bike threats and flinch at near misses. Sprint uses entry/exit samples. Walk and jog ease between existing poses. Dedicated walk/jog clips, full torso movement and foot planting still need review. UAL2 was absent. No Blender animation files were created.
- The 11 cm rural sample kit is replaced by a 14 m wide diner near the airfield (-460, 2, 590) and an existing house in the Highlands (-448, 42, -444). The city kit supplies downtown hydrants above Low. Check the shop, diner steps and nighttime silhouettes in person. Building collisions are simple boxes.
- Use an isolated APPDATA and set SNAP_DIR to an existing output directory before launching tests/character_review.tscn or tests/art_review.tscn windowed. Art review passed 7/7 plus hydrant mesh lookup. Full 21-shot gameplay suite passed with head check. Compile, staff motions, pedestrian reactions, district streaming and road clearance passed. Earlier FPS data predates this art pass.

## What changed

- Pause & Settings → Display & Camera → Quality now selects directly from Auto, Low, Medium, High and Ultra High. Auto retains its original Low/Medium choices. Ultra High uses 150% resolution on each axis plus 2× MSAA, a 0.5 mesh LOD threshold, an 8192 directional shadow atlas, 460 m shadows, 512 sky radiance, 128 reflection steps and 260 m volumetric fog. Startup-only detail budgets inherit High. Restart for a full comparison.
- World lighting now preserves more shadow detail at night. Boulevard masts illuminate crossings more strongly using the existing six lamps. Pier bollards retain their original energy. Asphalt uses a cooler tint, finer grain and defined smoothstep ranges. No new texture reads or road geometry changes.
- The gameplay snapshot test waits for the sky to update and frames the car from across the street. No changes to driving, damage, spray, vehicle models or controller feedback.
- `tools\look_review.cmd -Quality medium` captures six fixed views × four light states at 1920×1080 with the HUD hidden. Use a new output directory. See [tool guide](tools/TOOLKIT.md#visual-review-and-ultra-high) for the method. The wet view tests wet materials and a rain sky, with movement paused.

## PC checks on Envy

- Godot 4.7.2 Forward+ on AMD Radeon (TM) Graphics. Startup and 46/46 headless audits passed including district streaming (21) and vehicle audio (95). Suite started on fc8bbf0 and continued during graphics edits. Follow-up graphics audit passed 26 checks including the menu, persistence and preset switching. Compile check covered 221 scripts and 77 scenes.
- Full gameplay visual checks passed 21/21 before and after. New review passed 24/24 for each manual preset. Downtown clear night on Medium dropped from 57.6% to 18.3% near-black samples at a matched viewpoint. This is a visibility check, not an FPS measurement.
- Local evidence in C:\Dev includes nta-review.html (five sets, original Medium plus four revised presets), nta-baseline.log, nta-verified and nta-fps-*.log. Screenshots, saves and profiles stay local.
- Asset check found 574/683 literal references on disk. All 109 missing references are from the weapons catalog. Prop-plane texture UID falls back to its path. Some headless tests report resource warnings during shutdown. No gameplay or asset repairs attempted in this pass.

## FPS checks on the revised working copy

Seed 41729. Averages below are Downtown, Midtown, Estates. The standard gate failed each preset. No pre-edit FPS comparison was collected.

- Low 1600×900 calm averaged 60/60/60 FPS. Downtown p95 was 24.40 ms against the 20 ms gate.
- Medium 1920×1080 police chase averaged 46.0/60.0/59.8 FPS. Downtown p95 was 33.83 ms (29.6 FPS equivalent), above the provisional 26 FPS floor. Midtown reached 508,637 triangles.
- Ultra High 1920×1080 police chase averaged 7.8/10.8/11.5 FPS. Downtown p95 was 122.16 ms. Peak location average was 845,950 triangles. This exceeds the existing geometry target. No high-end GPU tested.
- The optional six-stage demo suite was blocked by the running audits. Will moved on from reruns. Vehicle changes remain on hold.

## Next

- Will to check night visibility and manually drive the vehicle classes, test transitions and compare PS4 haptics over USB and Bluetooth. Then discuss Milestone 1 damage visuals, shallow spray and remaining bike/low-plane traffic reactions. Keep walking, NPC animation, missing reaction clips and shop art on the existing roadmap.
- Next visual review should check repetitive glass towers, sparse shoreline dressing, dark unlit stretches and the player's silhouette. Check actual high-end GPUs before making performance claims. Preserve the existing Low and Medium performance goals in LEAD_DEV.md.

## Preserve
- **Axes:** `CarVehicle` (GEVP) `-Z` forward (`CameraRig` `forward_sign = -1.0`); bikes, aircraft, watercraft, and AI traffic/police `+Z` forward.
- **Core contracts:** `PhysicsLayers` (1-8), `NodePool` resets, `WorldRegistry`/`GameSession` APIs, `AudioManager.request_spatial_voice`/`release_spatial_voice`, `0.8 m` road shells, `CARVE_DEPTH = 0.45`, dry-land clamp `>= 0.70`, airfield clearance, 35 playable / 30 imported vehicles, Low LOD bias `0.5`, Medium option D, Forward+, `480,000` triangle cap.
- **Repo hygiene:** Keep binaries/personal audio local, protect `.godot/bin` and backups, `main` only, `git pull --rebase` before pushing, zero backup clutter on Google Drive.
