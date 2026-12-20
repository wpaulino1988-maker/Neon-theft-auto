# Voice NPC Integration Contract (for `docs/NPC_LIST.md` Staff & Job NPCs)

This document is the clean boundary between **3D NPC bodies/animations/placement** and **local Voice AI (`modules/voice_npc/`)**. Neither side needs to import the other's prefabs.

## 1. Make Any Spawned NPC Talkable (3 Lines)

When spawning any NPC from `docs/NPC_LIST.md` (whether a `PedestrianAgent`, custom `StaffNpc`, or `Node3D`), add it to group `"voice_npc"` and set its role metadata:

```gdscript
npc.add_to_group(&"voice_npc")
npc.set_meta(&"voice_role", "mechanic")        # Any role ID in VoiceRoleCatalog.ROLES
npc.set_meta(&"display_name", "Voltwerks Mechanic") # Optional override
npc.set_meta(&"shop_name", "Voltwerks Speed Shop")  # Optional override
npc.set_meta(&"shop_id", shop_id)                   # Optional (enables 15% SpeedShopMenu haggle discount)
```

Or call the one-liner helper on `VoiceNpcModule`:

```gdscript
var vmod: Node = GameSession.get_module("voice_npc")
if vmod != null and vmod.has_method("register_voice_npc"):
    vmod.call("register_voice_npc", npc, "cargo_contact", {"display_name": "Downtown Dispatcher"})
```

**Automatic placeholder replacement:** Temporary `NpcClerkProp` stand-ins in `hero_gun_store.gd`, `hero_speed_shop.gd`, and `hero_roadside_stop.gd` check for any rigged `"voice_npc"` within `3.0 m` on `_ready()` and automatically hide & unregister themselves so two clerks never overlap.

## 2. Role IDs (Mapped to `docs/NPC_LIST.md`)

| Archetype | Role IDs in `VoiceRoleCatalog.ROLES` | Default Kokoro Voice | Gameplay Intents |
|---|---|---|---|
| `cop` | `cop`, `precinct_officer`, `patrol_crew` | `am_adam` | `bribe_ok`, `let_go`, `escalate` |
| `desk_sergeant` | `desk_sergeant`, `precinct_desk` | `am_adam` | `bribe_ok`, `let_go`, `escalate` |
| `cargo_contact` | `cargo_contact`, `dispatcher`, `cargo_receiver`, `cargo_pilot`, `package_receiver`, `marina_contact`, `parts_receiver` | `am_liam` / `am_michael` / `af_bella` | `job_tip`, `warn`, `kick_out` |
| `mechanic` | `mechanic`, `tuner`, `pit_mechanic`, `aircraft_mechanic`, `shop_owner` | `am_michael` / `am_liam` / `am_eric` | `discount` (15% off), `warn`, `kick_out`, `alarm` |
| `store_clerk` | `store_clerk`, `night_clerk`, `cashier`, `gun_dealer`, `pawn_broker`, `diner_server`, `vendor`, `stall_vendor`, `snack_vendor`, `bank_teller`, `sales_host` | `am_liam` / `af_sarah` / `am_eric` / `af_nova` | `discount`, `warn`, `kick_out`, `alarm` (emits `store_robbery` → Sprint 08 2.5s alarm) |
| `armed_guard` | `security_guard`, `store_security`, `bouncer`, `smuggler_guard` | `am_fenrir` | `let_go`, `warn`, `escalate` |
| `nightlife_host` | `dj`, `bartender`, `club_goer` | `af_nova` / `am_eric` | `none`, `warn`, `kick_out`, `alarm` |
| `ops_staff` | `warehouse_foreman`, `dock_worker`, `forklift_driver`, `dockmaster`, `flight_ops`, `ground_crew`, `booth_attendant`, `pump_attendant`, `wash_attendant`, `cook`, `bank_manager`, `tourist`, `fisherman`, `diner_customer` | `am_michael` / `af_bella` / `am_eric` / `am_liam` | `none`, `warn`, `kick_out`, `alarm` |

## 3. Triggering One-Line Action Barks

Voice chat is opt-in (`SettingsManager.module_voice_npc`, off by default; the ~1.4 GB model download only starts after the player accepts a confirm dialog). Game rules beat the AI: each turn sends `allowed_intents` (bribe only at 1-2 stars with the cash, let-go never above 2 stars, one 15% discount per shop per in-game day, alarms and kick-outs stick) and any other intent becomes `warn`/`none`. Barks are at most one every 12 s.

- **Police chase callouts** (radio, megaphone) always use the ready-made `FALLBACK_BARKS` lines and never reach the local AI (the sidecar also refuses those channels).
- **On-foot NPC barks** (any `"voice_npc"`, walking or standing, staff or not) are served from the sidecar's bark cache when voice chat is on, the runtime is ready, the player is on foot and not wanted. The cache answers at once; a miss plays a ready-made line from `VoiceRoleCatalog.ACTION_FALLBACK_BARKS`. The cache only refills (one line at a time, never during a conversation) while those same conditions hold: the game sends `POST /bark/state {"refill_allowed": false}` the moment the player gets in a vehicle, becomes wanted or turns voice off. Cached lines are generic; street reputation (`record_street_deed`, last 3 deeds) goes into face-to-face conversations.

`VoiceNpcModule` already listens to `GameSession.interaction_triggered` (speed shop, precinct desk, robbery, diner, car wash, flight ops, store browse) and automatically speaks from the nearest `"voice_npc"` within `22 m`.

For delivery job pickups/drop-offs or custom events, call:

```gdscript
var vmod: Node = GameSession.get_module("voice_npc")
if vmod != null and vmod.has_method("trigger_npc_bark"):
    vmod.call("trigger_npc_bark", contact_npc, "job_pickup", {"deadline_sec": 95})
```

## 4. Animation & Spatial Audio Hooks (`SOUND_LIST.md` Compliant)

- **Audio:** `VoiceNpcModule` automatically creates/reuses a child `VoiceAudio3D` (`AudioStreamPlayer3D` on `"Voice"` bus, `max_distance = 28 m`) on the NPC node and stops playback if the player walks out of range or the NPC unloads.
- **Facing:** If your NPC script implements `face_world_position(target_pos: Vector3)`, `VoiceNpcModule` calls it when Push-to-Talk `[T]` starts.
- **Reactions:** Implement optional `on_voice_reaction(intent: String)` on your NPC script (or connect `VoiceNpcModule.dialogue_reply(npc, reply_text, intent, patience)`):
  - `"alarm"` → play `hands_up` / `cower` animation
  - `"escalate"` → play `aim` / hostility animation (armed guards, cops)
  - `"none"` / `"warn"` / `"discount"` / `"job_tip"` → play `talk_gesture`
