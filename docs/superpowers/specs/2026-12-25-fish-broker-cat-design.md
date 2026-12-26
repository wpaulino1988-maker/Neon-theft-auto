# Design: Walking Cat Fish Broker NPC ("Twitchy Whiskers" / "T-Whisk")

- **Date:** 2026-12-25
- **Status:** Drafted per Will's brainstorm choices (Approach C, time-of-day roaming, fluctuating market + one-shot haggle). Only the AI voice role & sidecar prompt wiring are implemented now; gameplay, UI, and GLB repack wait for Will's go.
- **Asset:** `assets/wildlife/wildlife_cat_stylized.glb` (repacked `8K → 1K` into `cat_broker_1k.glb`, ~`3 MB`, scouter & bipedal rig preserved; optional cleanup of stray `Scouter_Editable_Normal_*`? **No** — keep the iconic scouter since it fuels his market-reading persona!). Remove `wildlife_cat_stylized.glb` from normal wild animal spawning.

## 1. Intent & Persona

Turn the eccentric bipedal scouter-cat (`wildlife_cat_stylized.glb`) into a memorable, wildly crazy yet razor-sharp seafood broker (**Twitchy Whiskers**, aka **T-Whisk**). He runs an off-book wholesale arbitrage hustle flipping fresh local fish to restaurants and night kitchens across the island, reading fish grades through his eye-scouter like a stock ticker.

## 2. Role Split vs. Just Steve (`BoatShopModule` / `FishingModule`)

| Seller | Buys | Price | Extra |
| --- | --- | --- | --- |
| **Just Steve** (Knot My Boat, South Beach Jetty) | All fish, junk, and Edge odd finds | Flat base `worth` | Sells rods & bait; hangs odd finds for `SecretSets` upgrades |
| **Twitchy Whiskers (T-Whisk)** (Fish Broker, roams by time of day) | **ONLY the 9 edible catches** (`snapper`, `grunt`, `sheepshead`, `snook`, `barracuda`, `tarpon`, `puffer`, `eel`, `crab`) | **`1.1× – 2.2×`** fluctuating market + optional **one-shot haggle** | Refuses trash (`volleyball`, `trash_bag`) and Edge odd finds with crazy-smart quips pointing back to Steve |

## 3. Schedule & Radar Presence

Moves cleanly by game hour across 3 anchored spots (always grounded on dry footing, clear of roads/traffic, marked with a dedicated broker blip on `NeonRadar`):

| Game Hours | Shift ID | Location | Market Bias |
| --- | --- | --- | --- |
| `06:00 – 14:00` | `harbor` | Harbor Fish Quay (industrial dock/crates) | Higher bids on offshore/big fish (`tarpon`, `barracuda`, `sheepshead`) |
| `14:00 – 20:00` | `lakeside` | Lakeside Pier (Step 10 river ruin, beside usable rowboat) | Higher bids on coastal/shallow fish (`snapper`, `snook`, `grunt`) |
| `20:00 – 06:00` | `downtown` | Downtown back-alley / night kitchen run | Higher bids on specialty night-menu catches (`crab`, `eel`, `puffer`) |

## 4. Market Pricing & One-Shot Haggle

- **Deterministic quote per `(game_day, shift_id, species_id)`:** Seeded hash produces a multiplier in **`[1.10, 2.20]`** biased by the shift's district specialties. Quotes stay stable during a shift so players can fish or drive between spots without unfair RNG flips.
- **One-shot haggle per shift (hard-enforced in GDScript):**
  - Player gets **1** haggle attempt per `(game_day, shift_id)`.
  - Success (`fish_haggle_ok` via Voice AI or menu haggle roll): **`+25%`** bonus multiplier on this shift's edible sale (never exceeds sane cap, e.g. `2.75×` base `worth`).
  - Push too hard / fail (`kick_out`): T-Whisk snaps his scouter shut and cuts the player off **until he moves to the next shift** (no infinite retries, no talking your way past a lock).
  - Threats / weapons (`alarm`): immediately locks the deal and alerts nearby police/witnesses like any shop.

## 5. Approaches Considered

1. **Approach A — Self-contained `FishBrokerModule` + dedicated popup menu:** Clean isolation, zero voice work, fastest to build. *Trade-off:* loses the comedic voice-haggle moment.
2. **Approach B — Fold into `BoatShopModule` / `BoatShopMenu`:** Fewer files, but mixes Steve's static jetty trophy wall with a roaming broker's shift schedule and haggle locks.
3. **Approach C — Full Voice-NPC Broker + menu fallback *(CHOSEN by Will)*:** Wires `fish_broker` into `VoiceRoleCatalog` + `tools/voice_sidecar/server.py` so players with voice chat ON can pitch/haggle T-Whisk over mic using the local CPU LLM (`llama -t 2`), while players with voice chat OFF seamlessly use a crisp 3-button fallback popup (**Sell Edible**, **Haggle +25%**, **Walk Away**).

## 6. Goals, Non-Goals & Anti-Goals

- **Goals:** Distinct reason to travel beyond South Beach Jetty; hilarious crazy-genius character using the existing bipedal scouter-cat; zero extra GPU/VRAM bloat (`1K` repack); strict GDScript-enforced haggle/intent caps; full fallback without voice chat.
- **Non-Goals:** No stock-market spreadsheet UI; no multi-turn quest line; no replacing Steve; no dynamic walking path between districts (clean fade/swap at shift change when off-screen).
- **Anti-Goals:** Never start the voice sidecar unless the player opts into voice chat; never allow infinite haggling or free money exploits; never let T-Whisk buy or destroy Edge odd finds needed for `SecretSets`.

## 7. Constraints & Hard Rules

- **Voice opt-in:** Default boot downloads nothing and spawns no sidecar process.
- **`llama -t 2` CPU-only:** Sidecar remains CPU-bound with zero GPU/VRAM contention.
- **Hard intent enforcement:** `server.py` restricts schema intents via `allowed_intents`; GDScript enforces edible-only filtering, 1 haggle per shift, max bonus cap, and `alarm` immediacy.
- **Asset budget:** Repack `wildlife_cat_stylized.glb` (`41.4 MB`, `8K` textures) down to `1K` (`~3 MB`) and verify `min.y = 0.0` before placing him in-world.
- **Left to builder during implementation:** Exact Downtown back-alley `(x, z)` coordinate (clear of roads/doors/Step 1–6 props), exactKokoro/recorded voice sample if Will picks a custom voice later, and exact radar icon tint.
