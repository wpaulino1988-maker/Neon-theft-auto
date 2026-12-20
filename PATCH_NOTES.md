# Neon Theft Auto — Complete Local Voice AI + Smart Police Pursuit + 54-Role NPC Contract Bundle

**Rebased cleanly onto `main` commit `59909d5`** (preserves all Sprint 08 witness, 2.5s `store_robbery` alarm, search sweep, and cooling-off logic in `modules/police/police_module.gd`, plus aligns 1:1 with `docs/NPC_LIST.md`).

## Everything Included in This Complete Handoff Bundle

### 1. Zero-Install Local CPU-Only Voice AI Stack
- **Models**: Moonshine ONNX (`moonshine/base` quantized, MIT English STT) + Qwen3.5-2B (`unsloth/Qwen3.5-2B-GGUF:Q4_K_M`, ~1.28 GB, Apache 2.0, CPU-only `-ngl 0`, thinking disabled) + Kokoro-82M ONNX (`kokoro-v1.0.int8.onnx` + `voices-v1.0.bin`, Apache 2.0, 54 voices). Zero VRAM contention with Forward+ Vulkan.
- **Zero-Install Boot (`modules/voice_npc/ai_model_manager.gd`, `voice_npc_module.gd`)**: Checks `ai_runtime/models/` then `user://ai_models/`, and, only after the player turns on "Voice chat with NPCs" (off by default) and accepts a ~1.4 GB download dialog, downloads missing weights via `HTTPRequest` (to `.part` files, renamed when complete), spawns `ai_runtime/voice_sidecar/voice_sidecar.exe` + `ai_runtime/llama-server.exe` (or the sidecar's own `.venv` python in the editor, never bare `python`), and kills both when voice chat is turned off or on exit.
- **One-Click Release Builder**: `tools/voice_sidecar/build_release_runtime.cmd` (plus `setup_ai_models.cmd`, `start_voice_sidecar.cmd`, `test_sidecar.py`).

### 2. Smarter Tactical Police Chases + Live Smack-Talk
- **Squad Pursuit AI (`modules/police/police_cruiser_agent.gd`, `modules/police/police_module.gd`)**:
  - `CHASER` (Lead): Tail pursuit + PIT / box-in flank offset on moving vehicles.
  - `FLANKER` (Unit 2): Races `~72 m` ahead (snapped to road graph) to cut off intersections.
  - `BLOCKER` (Unit 3, 3★+): Parks broadside `~105 m` ahead to seal the lane.
  - 5-ray context steering (`±24°` and `±52°`), corner-speed braking (`angle_err > 0.55`), stuck-recovery reverse, and full `NodePool` resets.
- **Megaphone Smack-Talk & Tactical Radio (offline lines)**:
  - Chase callouts use only the ready-made lines (no AI work during pursuits, 12 s minimum gap); `POST /bark` stays in the sidecar but the game does not call it.
  - Plays 3D megaphone taunts from the lead cruiser (`VoiceAudio3D`, `am_adam`) and 2D dispatch/tactical radio (`af_bella`) + instant offline fallback lines.

### 3. Universal 54-Role NPC Voice Integration (`docs/NPC_LIST.md`)
- **`modules/voice_npc/voice_role_catalog.gd`**: Maps all 54 roles from `docs/NPC_LIST.md` into 8 archetypes (`cop`, `desk_sergeant`, `cargo_contact`, `mechanic`, `store_clerk`, `armed_guard`, `nightlife_host`, `ops_staff`) with distinct Kokoro-82M voices, prompts, and gameplay intents (`bribe_ok`, `let_go`, `escalate`, `discount` 15% off Speed Shops, `kick_out`, `alarm` → Sprint 08 `store_robbery`, `job_tip`).
- **Action-Triggered 3D Staff Barks**: Automatically speaks from the nearest `"voice_npc"` when interacting with Speed Shops, Precinct Desk, Robberies, Diners, Car Washes, Flight Ops, or Stores (and exposes `trigger_npc_bark()` for delivery jobs).
- **Double-Spawn Guard**: Temporary `NpcClerkProp` stand-ins (`hero_gun_store.gd`, `hero_speed_shop.gd`, `hero_roadside_stop.gd`) auto-hide if a rigged `"voice_npc"` is placed within `3.0 m`.
- **Handoff Spec for Other Agent**: See `docs/VOICE_NPC_CONTRACT.md` for the exact 3-line hook, role IDs, and animation callbacks (`face_world_position`, `on_voice_reaction`).

## Install & Verify on Windows
1. **Close Godot Editor**, extract this zip into your `Neon-theft-auto` repo root (overwrite when prompted).
2. Run `.\tools\rebuild_indexes.cmd` and `.\tools\check.cmd -Audit` to verify strict GDScript typing and Sprint 08 `tests/police_reactions_audit.tscn`.
3. Hand `docs/VOICE_NPC_CONTRACT.md` to your other agent so every rigged NPC they spawn automatically hooks into Voice AI.
4. *(When ready to ship a zero-install release)*: Run `winget install llama.cpp`, run `tools\voice_sidecar\build_release_runtime.cmd`, and place `build\ai_runtime\` beside `NeonTheftAuto.exe`.
