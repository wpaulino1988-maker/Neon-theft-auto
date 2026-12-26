# Implementation Plan: Walking Cat Fish Broker NPC ("Twitchy Whiskers" / "T-Whisk")

- **Design doc:** [2026-12-25-fish-broker-cat-design.md](../specs/2026-12-25-fish-broker-cat-design.md)
- **Current status:** **Task 1 (simple AI voice role & sidecar prompt) DONE now.** Tasks 2–6 wait for Will's go before any gameplay/UI/GLB edits.

## Task 1 — AI Voice Role & Sidecar Prompt *(DONE 2026-12-25)*
- [x] Add `"fish_broker"` to `ROLES` and `ACTION_FALLBACK_BARKS` in `modules/voice_npc/voice_role_catalog.gd` (`archetype: "fish_broker"`, `display_name: "T-Whisk (Fish Broker)"`, `voice_id: "am_eric"`, `patience: 3`).
- [x] Add `"fish_broker"` routing in `_resolve_archetype`, eccentric seafood-arbitrage persona in `build_system_prompt`, and `intents_by_arch["fish_broker"] = ["none", "warn", "fish_haggle_ok", "fish_sell", "kick_out", "alarm"]` in `tools/voice_sidecar/server.py`.
- [x] Verify `tools/voice_sidecar/test_sidecar.py` and `tests/voice_npc_audit.tscn` once each.

## Task 2 — Repack `wildlife_cat_stylized.glb` to `1K` & Remove from Wild Spawns *(awaiting go)*
- Write `tools/npc/build_cat_broker_asset.py` to repack embedded `8192×8192` textures down to `1024×1024` (keeping the bipedal rig, `MOTION` clip, and iconic scouter meshes intact; stripping any `APP2` JPEG markers; setting `min.y = 0.0`, matte non-metallic fur where appropriate).
- Export `assets/immersion/cat_broker_1k.glb` (~`3 MB`), run `--headless --import --path .` + `compress_3d_imports.py` (`s3tc_bptc`).
- Remove `wildlife_cat_stylized.glb` from normal wild animal spawning in `core/ai/wildlife_manager.gd` so he is strictly a unique NPC.

## Task 3 — Market Pricing, Edible Filter & Haggle State *(awaiting go)*
- Create `modules/fishing/fish_broker_market.gd` (`class_name FishBrokerMarket`):
  - `EDIBLE_IDS`: `["snapper", "grunt", "sheepshead", "snook", "barracuda", "tarpon", "puffer", "eel", "crab"]`.
  - `shift_for_hour(hour: float) -> String` (`"harbor"` 06–14, `"lakeside"` 14–20, `"downtown"` 20–06).
  - `multiplier(day: int, shift: String, fish_id: String) -> float` (deterministic `1.10–2.20` with district biases).
  - `quote_bag(bag: Array, day: int, shift: String, haggle_bonus: bool) -> Dictionary` separating edible payouts vs refused trash/odd-finds.
  - Per-shift one-shot haggle lock (`haggle_state`: `open` | `won` | `locked`).

## Task 4 — Fallback Broker Popup UI *(awaiting go)*
- Create `modules/fishing/fish_broker_menu.gd` (`class_name FishBrokerMenu`):
  - Shows current shift, live market quotes for the player's edible fish (with scouter-reading flavor quips), refused items pointing back to Steve, and 3 buttons: **Sell Edible**, **Haggle (+25%)** (disabled after 1 attempt), **Walk Away**.
  - Respects `CoreHUD` layering and gamepad navigation.

## Task 5 — World Anchor, Radar Blip & Voice Bridge *(awaiting go)*
- Create `modules/fishing/fish_broker_module.gd` (`class_name FishBrokerModule`), installed from `core/main.gd` beside `FishingModule`:
  - Spawns one `cat_broker_1k.glb` actor in group `voice_npc` with `voice_role = "fish_broker"`, `Interactable3D` prompt `"Talk to T-Whisk (Fish Broker)"`, and solid prop bounds clear of roads/doors.
  - Teleports/moves cleanly across the 3 shift anchors when game hour crosses a boundary (Harbor quay, Lakeside pier, Downtown alley — clear of Step 1–10 structures).
  - Publishes broker position for a dedicated `NeonRadar` blip.
  - Bridges `VoiceNpcModule` intents (`fish_haggle_ok`, `fish_sell`, `kick_out`, `alarm`) into `FishBrokerMarket` with strict GDScript enforcement (`allowed_intents` omits `fish_haggle_ok` once the shift's 1 shot is used; `alarm` triggers immediate lock + police report).

## Task 6 — Audit & D3D12 Verification *(awaiting go)*
- Create `tests/fish_broker_audit.{gd,tscn}` (prints `PASS fish_broker_audit: ...`): edible-only filter, odd finds refused, deterministic `1.10–2.20` bounds, 1-shot haggle win/lock, shift transitions, voice intent restrictions, zero road overlaps.
- Run `compile_audit` and `fish_broker_audit` once, plus 1 D3D12 `1920×1080` `look_shot` at Lakeside/Harbor showing T-Whisk standing cleanly on the ground.
