# Split `voice_npc_module.gd` Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reduce `modules/voice_npc/voice_npc_module.gd` from 1,268 lines to ~820 lines by extracting three cohesive `RefCounted` helper modules with zero behavior changes.

**Architecture:** Mirror the `district_chunk_3d.gd` split: each extracted module is a focused `RefCounted` helper in `modules/voice_npc/` accepting `mod: VoiceNpcModule`. `VoiceNpcModule` retains all public API methods, test hooks, signals, constants mirrored by tests, and conversation/PTT orchestration.

**Tech Stack:** Godot 4.7.2, GDScript, existing headless audits (`voice_npc_audit.tscn` — 80 checks, `radio_audit.tscn` — 23 checks, full `tools/check.cmd -Audit`).

**Spec:** User-approved next oversized script split following `docs/superpowers/plans/2026-12-20-split-district-chunk-3d.md`.

## Global Constraints

- Default boot (`SettingsManager.module_voice_npc == false`) must still make zero HTTP requests, zero health checks, and zero sidecar launches.
- Preserve all public methods and test hooks on `VoiceNpcModule` verbatim (`record_street_deed`, `register_voice_npc`, `trigger_npc_bark`, `get_download_confirm_text`, `is_download_confirm_open`, `get_negotiated_discount_mult`, `compute_allowed_intents`, etc.).
- Preserve all hard game rules over AI intents (1 discount/shop/day max 15% off; bribe/let-go only at low heat; alarms/kick-outs never cancelled by talk).
- Refresh `CODE_INDEX.tsv` via `tools/rebuild_indexes.cmd` after all three tasks complete.

## Review Focus

1. **Zero sidecar launches on default boot:** `VoiceRuntimeManager` must keep the exact `module_voice_npc` guard and `_launch_attempts` counter used by `voice_npc_audit`.
2. **Download confirm dialog safety:** Accept/decline handlers must save settings and clean up dialogs identically.
3. **Intent rule parity:** `VoiceIntentRules` must enforce exact role allow-lists, fallback `"warn"` vs `"none"`, and daily discount cap (`MIN_DISCOUNT_MULT`).
4. **Radio & pursuit offline rules:** `VoiceBarkDispatcher` must never send AI requests for pursuit callouts or when voice chat is off.
5. **Pooled staff keys:** `VoiceIntentRules.npc_key()` must preserve per-post keys for pooled `StaffManager` NPCs.

---

### Task 1: Extract `VoiceIntentRules` (`modules/voice_npc/voice_intent_rules.gd`)

**Files:**
- Create: `modules/voice_npc/voice_intent_rules.gd`
- Modify: `modules/voice_npc/voice_npc_module.gd:1088-1185`
- Test: `tests/voice_npc_audit.tscn`

**Interfaces:**
- Consumes: `mod: VoiceNpcModule` (active NPC, shop discounts, wanted stars, shunned dict, police module)
- Produces:
  - `class_name VoiceIntentRules extends RefCounted`
  - `static func compute_allowed_intents(mod: VoiceNpcModule) -> PackedStringArray`
  - `static func discount_available(mod: VoiceNpcModule, shop_id: String) -> bool`
  - `static func sanitize_intent(mod: VoiceNpcModule, intent: String) -> String`
  - `static func apply_gameplay_consequence(mod: VoiceNpcModule, raw_intent: String) -> void`
  - `static func shun_active_npc(mod: VoiceNpcModule) -> void`
  - `static func npc_key(npc: Node) -> Variant`

- [ ] **Step 1: Create `modules/voice_npc/voice_intent_rules.gd`** moving the intent enforcement helpers verbatim as static functions taking `mod`.
- [ ] **Step 2: Delegate from `modules/voice_npc/voice_npc_module.gd`** keeping public/internal method names intact as thin forwarders.
- [ ] **Step 3: Register class + run `voice_npc_audit.tscn`**
  - Expected: `PASS voice_npc_audit: 80 checks`.
- [ ] **Step 4: Commit Task 1**
  - `refactor(voice): extract VoiceIntentRules from voice_npc_module.gd`

---

### Task 2: Extract `VoiceBarkDispatcher` (`modules/voice_npc/voice_bark_dispatcher.gd`)

**Files:**
- Create: `modules/voice_npc/voice_bark_dispatcher.gd`
- Modify: `modules/voice_npc/voice_npc_module.gd:700-814,1235-1253`
- Test: `tests/voice_npc_audit.tscn`, `tests/radio_audit.tscn`

**Interfaces:**
- Consumes: `mod: VoiceNpcModule`
- Produces:
  - `class_name VoiceBarkDispatcher extends RefCounted`
  - `static func on_pursuit_callout(mod: VoiceNpcModule, event_kind: String, context: Dictionary) -> void`
  - `static func on_radio_bark_requested(mod: VoiceNpcModule, payload: Dictionary) -> void`
  - `static func finish_radio_bark(mod: VoiceNpcModule, req: Dictionary, line: String, stream: AudioStreamWAV) -> void`
  - `static func on_bark_completed(mod: VoiceNpcModule, data: Dictionary, stream: AudioStreamWAV) -> void`
  - `static func on_bark_failed(mod: VoiceNpcModule, reason: String) -> void`
  - `static func emit_fallback_bark(mod: VoiceNpcModule, event_kind: String, district: String, channel: String) -> void`
  - `static func player_on_foot(mod: VoiceNpcModule) -> bool`
  - `static func can_use_bark_cache(mod: VoiceNpcModule) -> bool`
  - `static func update_bark_refill_state(mod: VoiceNpcModule) -> void`

- [ ] **Step 1: Create `modules/voice_npc/voice_bark_dispatcher.gd`** moving bark/pursuit/radio dispatch and bark-cache gating helpers verbatim.
- [ ] **Step 2: Delegate from `modules/voice_npc/voice_npc_module.gd`**.
- [ ] **Step 3: Register class + run `voice_npc_audit.tscn` and `radio_audit.tscn`**
  - Expected: `PASS voice_npc_audit: 80 checks` and `PASS radio_audit: 23 checks`.
- [ ] **Step 4: Commit Task 2**
  - `refactor(voice): extract VoiceBarkDispatcher from voice_npc_module.gd`

---

### Task 3: Extract `VoiceRuntimeManager` (`modules/voice_npc/voice_runtime_manager.gd`) & Final Verification

**Files:**
- Create: `modules/voice_npc/voice_runtime_manager.gd`
- Modify: `modules/voice_npc/voice_npc_module.gd:402-590`
- Test: `tools/check.cmd -Audit`

**Interfaces:**
- Consumes: `mod: VoiceNpcModule`
- Produces:
  - `class_name VoiceRuntimeManager extends RefCounted`
  - `static func kill_sidecar(mod: VoiceNpcModule) -> void`
  - `static func on_health_checked(mod: VoiceNpcModule, ok: bool, info: Dictionary) -> void`
  - `static func on_models_ready(mod: VoiceNpcModule, paths: Dictionary) -> void`
  - `static func on_model_download_failed(mod: VoiceNpcModule, reason: String) -> void`
  - `static func launch_bundled_runtime(mod: VoiceNpcModule, model_paths: Dictionary) -> void`
  - `static func start_health_poll(mod: VoiceNpcModule) -> void`
  - `static func show_download_confirm(mod: VoiceNpcModule) -> void`
  - `static func hide_download_confirm(mod: VoiceNpcModule) -> void`
  - `static func on_download_accepted(mod: VoiceNpcModule) -> void`
  - `static func on_download_declined(mod: VoiceNpcModule) -> void`

- [ ] **Step 1: Create `modules/voice_npc/voice_runtime_manager.gd`** moving runtime launch, health poll, and download-confirm UI logic verbatim.
- [ ] **Step 2: Delegate from `modules/voice_npc/voice_npc_module.gd`**.
- [ ] **Step 3: Rebuild indexes and run `tools/check.cmd -Audit`**
  - Expected: `29/29 PASS`, `compile_audit` 174 scripts / 58 scenes, `perf_audit` `tris=317802`.
- [ ] **Step 4: Commit Task 3 (with `.gd.uid` files, `CODE_INDEX.tsv`, and plan doc)** and run a fresh final code reviewer subagent.
