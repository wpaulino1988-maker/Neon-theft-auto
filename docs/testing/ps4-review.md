# PS4 owner review sheet


## DualShock 4 verification · CTRL-003 and QA-007

Run with a disposable profile on the current build. Record the revision, controller connection type, physical device name, output device, viewport and UI scale. Start at boot using the pad alone. Record pass, fail or blocked for each control and context below. Use a separate mixed-input pass after the pad-only run.

| Context | Current routes to retain | Physical checks |
|---|---|---|
| Menus and overlays | D-pad or stick navigation, Cross confirm, Circle back, Options pause | Boot, profiles, three save slots, pause, controls, graphics and accessibility, Sandbox, map, shops, garage, radio, dialogue and Quick Drive. Verify focus, scrolling, selection retention and safe return to gameplay. |
| On foot and swimming | Left stick movement, right stick camera, L3 sprint, Cross jump or swim up, Circle crouch or swim down, Square interact, Triangle enter, R3 melee, D-pad left reload, L1/R1 weapon cycling | Check L2 aim and R2 fire, including semi-automatic fire, sustained automatic fire and release. Check action prompts and enter/exit near vehicle, clerk and shop. |
| Shared shortcuts and suit | Options pause, Share map, D-pad up Sandbox, down camera, right suit | Check simultaneous stick input and shortcut isolation. Verify Valkyrie summon, takeoff, movement, landing and exit. Compare pad hints with the actual device. |
| Cars and bikes | Left stick steer, R2 throttle, L2 brake or reverse, Square handbrake, R3 horn, D-pad left held recovery, Triangle exit, L3 boost where fitted, Cross rear brake on bikes | Verify straight and turning stops, steering with throttle or brake held, horn without boost, and recover/exit without another action. |
| Boats and mini-sub | Left stick steer or travel, R2/L2 propulsion on boats and depth on mini-sub, Cross/Circle depth on mini-sub, Square held docking, Triangle exit | Check docking prompts, approach, reverse and exit. Verify mini-sub depth without changing travel. |
| Planes and helicopters | Left stick pitch/roll or tilt/turn, L1/R1 yaw or sideways tilt, R2/L2 throttle or climb/descend, Triangle exit | Verify shoulders preserve flight control, held input stays isolated, and landing, recovery and plane throttle remain available. |
| Racing | Pad menu focus plus vehicle controls | Enter race, drive checkpoints, finish, leave and resume Free Roam without keyboard. |
| Radio and voice | Tap touchpad for radio. Hold 300 ms to begin push-to-talk and release to send. In the stopped radio overlay use L1/R1 to tune, D-pad left/right to select tiles, up/down for volume, Cross to choose and Circle to dismiss. | Verify just below and at the hold threshold. A tap opens the stopped menu or advances one station while moving. A hold starts and releases once without a radio action. Test DJ in a stopped car and clerk on foot with radio off. Both station directions, volume, source selection and dismiss need independent results. |
| Quick Drive | Hold Options for half a second and release for Review. Tap Options for Pause. Circle resumes from Review. | Test step selection, travel, resume, Good, Issue, Skip and incident flag. Repeat Radio and Review tests while stopped and moving. Each gesture must trigger exactly one route. Verify F1 Review, U radio and Insert incident flag during the keyboard regression pass. |
| Rebind, reset and reconnect | Controls menu and persisted profile | Check conflict feedback, glyph updates, restart persistence, reset defaults and pad reconnect. Open a modal and disconnect during push-to-talk, then verify neither a stale recording nor a delayed radio action fires on return. |

Record voice off, starting, listening, processing and failure feedback where applicable. Run voice audio verification under VOICE-002. Check prompt legibility at 720p and 1080p in a bright and a dark scene under UI-003. Automated checks can cover action events and modal state. Physical results need a connected DualShock 4.

### Combat trigger carryover

1. Equip an automatic weapon before entering a car. Hold R2 at low speed, exit with Triangle while R2 remains down, and verify no weapon fire or ammo change until R2 is released and pressed again.
2. On foot, open Pause with R2 held. Repeat by first pressing R2 while Pause is open. Resume with R2 still held and verify no weapon fire before release and a fresh press. Repeat with the left mouse button.
3. Check a fresh L2 aim and R2 fire press on foot. Verify one shot per press for a semi-automatic weapon and normal sustained fire for an automatic weapon. Repeat with the mouse and check that the vehicle triggers still accelerate, brake and reverse.

### RADIO-002 handoff

RADIO-002 separated Review from the touchpad. Player View verified stopped tuning, volume, dismissal and a moving station change with scripted input. Repeat on a physical pad. Test press and release with the guide open and closed. Check that a voice hold never changes station. Verify source selection, return to driving and whether an incident can be flagged using only the pad.

### Separate checks outside the ten retries

- **CTRL-003** · Check held triggers through menu and vehicle transitions, remapping, reconnect and haptics.
- **UI-002** · Navigate Pause → Save and Load → Back, then test map travel, airport marker overlap and shop focus at the last selectable item.
- **UI-003** · Enter a car and bike for the first time. Tune while moving, pause and check for stray captions. Resume and tune again in daylight and at night.
- **ART-006** · Walk and sprint Kit across a curb, enter and exit a car, equip and stow Valkyrie. Check boots, pack fit, Dad’s glasses and detail transitions separately.

Record results by ID. Keep the [current retry list](../../MASTER_PLAN.md#owner-retries) separate from this sheet. QA-007 is the full pad-only pass after its prerequisites.

---

**Historical records below** · Earlier routes, fleet rosters and pending counts are preserved for comparison only.

## Quick Drive follow-up · 28 December 2026

Medium borderless on 4.8, session ended normally. Vehicle coordinates mark the approach or incident. They do not pinpoint a particular mesh.

- **VEH-002, major.** Countach LPI 800-4 wheels looked wrong. The car felt too fast and reluctant to turn. Peak observed speed was 193.7 km/h. Review all five exotic models. Preserve accepted Maybach handling.
- **VEH-010.** Maybach hung near the west pit entrance at X/Z −673, 220. Reset at 199.1 s put it on another car near −701, 226. Exiting and changing vehicles worked. Verify clear landing, fully blocked recovery and pit shoulder separately.
- **WORLD-001.** Tree reported in the bridge roadway. Inspect the Cutlass route in both directions between Highlands and Estates, especially the slow approach around −612, −276.
- **GFX-006.** Four null-material renderer errors between on-foot and R8 markers, seven independent texture UID fallback warnings. Affected resource unknown.
- **PERF-004.** One live Estates sample reached 22 FPS on foot. The separate scripted Beach passes measured 26.9 and 28.2 FPS at Medium windowed 1600×900. Compare only matching runs.

## Quick Drive result · 28 December 2026

The owner accepted the Maybach's steering and wall impact feedback. Continuous vibration stopped and walking returned after Triangle. The session recorded a deliberate exit, re-entry and a separate zero-health wreck ejection. The remaining observation is intermittent visual shaking or splintering of the car. Retain the handling. Physical speaker routing was not separately confirmed.

For the next visual check, use the same Quick Drive launcher. Watch the roofline and wheel edges on a straight and a bend. No need to repeat the exit or rumble checks.

## Earlier quick drive

Connect the PS4 pad and open the private Quick Drive launcher. It uses a disposable profile and starts in the Maybach at the circuit.

1. Listen for the engine on the main speakers and check for continuous vibration while stopped.
2. Take a bend and brake firmly. Does the car turn and stop as expected?
3. Stop, press Triangle and walk. Check that control returns and vibration stops.

Quit normally. Report only what felt wrong, or say “all good”. The session records control changes, exit input, speed, location, rumble signals and audio levels locally. The team handles the eight-car comparison. The earlier route below is for reference.

## Playtest report 003

28 December 2026 · QA-004 · Owner's Live Playtest Notes. PS4 connected and inputs worked. Exact session, final V-Sync setting, output endpoint and measured FPS unconfirmed. Keep earlier drives separate.

1. **POLISH-002** — Maybach spawned and felt better. Cars still push straight under steering and need much stronger braking across the fleet. Owner released handling and wants visible suspension response on all vehicles, especially truck roll. Check stopping, cornering, bumps, wheel contact and recovery. Preserve inward motorcycle banking.
2. **VEH-001 / VEH-003** — Continuous vibration even on pavement, with distinct collision and jump feedback. Preserve those impacts. Survivable hit blackened the model and produced smoke. Deliberate Triangle exit, no unwanted ejection reported. Running felt better. Rumble at rest and after exit, immediate movement recovery and severe ejection remain unconfirmed.
3. **GFX-003** — Downtown tan plaza-like ground repeats where grass was expected. Detail pops across a single street in a visible radius. Identify the surface and transition before adjusting distance or texture detail.
4. **WORLD-006** — Selecting the aircraft hangar placed the player on its roof. Verify safe ground clear of parked aircraft and check other destinations.
5. **POLICE-001 / CITY-008** — Pursuit cleared, police too aggressive. Population at 85 felt unnatural. Owner selected 40. Compare density and pursuit behavior before changing defaults.
6. **AUDIO-001** — Street ambience and people audible, no dispatcher heard on controller. Retire optional controller routing and verify voices on main output. Engine, UI, HDMI and device switching unconfirmed.
7. **GFX-001** — Boat area looked good. Laptop felt very smooth on Auto and handled Medium. V-Sync was toggled. Measure matched frame times before increasing quality.

The matching private QA-004 run overlapped the notes. Realtek selected, 374 controller packets queued, exit 0. Rumble flagged in 857/971 rigid-body samples and 17/3,086 player samples. These are software signals. Three zero-HP wreck ejections logged with enter_exit=false are separate from the reported deliberate exit.

## Historical QA-003 drive record

- Date/time: ____________________
- Build/revision: `40d8cbd9ba32122b280fc55c6ef727574dc90f02` on `codex/lead-checkpoint-20261227`
- Godot version: `4.7.2.stable.official.ed1daf0bf`
- Display/settings: ____________________
- PS4 controller: ____________________
- Audio output/device: ____________________
- Private session ID (folder printed by the launcher): ____________________

## Route coverage

Tick each stop as you complete it. Record any skipped stop or detour.

- [ ] Downtown Plaza. Check startup audio before changing devices. Try UI, street ambience and the starter McLaren engine separately.
- [ ] Matched vehicle run. Use **P → Something to drive → Bring it here** to spawn the eight cars below. Use the same clear stretch, direction and settings. Also inspect the McLaren’s rear wheels.
- [ ] Police chase. Use **F7** to add wanted stars if needed. Record the car, speed and whether Triangle was pressed for any unexpected exit.
- [ ] Harbor, jetty and boat. Check the transition on foot and from land to water.
- [ ] Edge of the World.
- [ ] Westside Hillside Estates.
- [ ] Horizon Regional Airfield.
- [ ] Highlands hillside tunnel and creek bridge. Check both elevations and ride the creek crossing on a bike.
- [ ] River Bridge 0 and Smuggler’s Cave spur. Drive both directions near the coordinates below.
- [ ] Shop. Review the approach and interior.
- [ ] Nighttime rain. Set **P → Time and weather → Midnight neon**, then use **F8** to cycle to rain.

Use **P → Go somewhere** for shortcuts between checks. Drive the actual approaches for bridge, tunnel and handling comparisons. Use **M** to locate stops.

## Six outstanding playtest tasks

Record `pass`, `fail`, or `blocked`, with a short observation and location. Keep requests separate from faults.

| ID | Owner check | Existing evidence to carry into the drive | Outcome / notes |
|---|---|---|---|
| WORLD-001 | Review the bridge and tunnel crossing from above and below, including the bike route. | Compile 435/179 and step overlap 40/40 passed; visual route review remains open. | ____________________ |
| ART-001 | Review model steps 2–7 and 10 in near/far views. Check vegetation, barn and old house, NPC props, roadside dressing, wildlife and hidden buildings. Record the model and location of any visible fault. | Existing art revisions are recorded at 28b0a38, f3d5f13, a07b3fb and 6fc9fb5. | ____________________ |
| ROAD-002 | Drive River Bridge 0 and the Smuggler’s Cave spur in both directions; check crest, grade, collision and landing. | Surface 11/11, GRADE 0, clearance 0 overlaps, sidewalk 101/101; review points: bridge (-263, -360), spur (-789, 417) in X/Z. | ____________________ |
| VEH-001 | Repeat the Maybach control-loss incident: survivable Triangle exit, movement after exit and rumble recovery. | Exit 13/13, haptics 20/20, crash 80/80 and tow 19/19 passed in fixtures; physical PS4 feel remains unverified. | ____________________ |
| VEH-002 | Drive all eight corrected cars below on matched stretches; inspect wheels, steering, contact and feel. Review Maybach yaw and McLaren symmetry. | Fleet alignment improved 11/22 → 20/22; Maybach and McLaren still fail source limits. Six driving-feel fixtures cover none of these eight cars. | ____________________ |
| VEH-003 | Confirm deliberate Triangle exits and severe-crash ejections on PS4; compare unexpected exits with `EJECT wreck` and `enter_exit` input. | Collision 19/19, exit 13/13 and crash 80/80 passed; original incident cause remains unresolved. | ____________________ |

## Audio verification · AUDIO-001

- [ ] Confirm the intended Windows output before startup. For the dock test, select the dock’s HDMI audio in Windows Sound: ____________________
- [ ] Confirm Windows app mute and the game’s **Everything**, **Effects**, **Vehicles** and **City and nature** levels: ____________________
- [ ] At startup, hear UI, environment and engine separately: ____________________
- [ ] Change/reconnect the output device, then repeat all three sounds: ____________________
- [ ] Record whether silence follows the device change and capture distinct errors/warnings: ____________________
- [ ] Use F7. Check dispatcher voices and clicks on the PS4 controller. Officer voices, UI, engine and ambience should stay on the main speakers or HDMI. With controller audio unavailable, check that dispatch returns to the main output. ____________________

Existing evidence: the prior session was silent; the local log recorded WASAPI `GetBufferSize` failure and output-device invalidation. This does not establish the cause.

## VEH-002 eight-car verification

Use the same route segment and settings for each row. Record visual alignment, steering/contact behaviour and a short drive-feel note.

| Vehicle | Visual / wheel | Steering / contact | Drive feel | Result / notes |
|---|---|---|---|---|
| BMW M3 E30 (`bmw_m3_e30`) | ____ | ____ | ____ | ____ |
| Lamborghini Countach (`lamborghini_countach`) | ____ | ____ | ____ | ____ |
| Mercedes Maybach 2022 (`mercedes_maybach_2022`) | ____ | ____ | ____ | ____ |
| Police Crown Vic (`police_crown_vic`) | ____ | ____ | ____ | ____ |
| Porsche 911 930 (`porsche_911_930`) | ____ | ____ | ____ | ____ |
| Tesla Model 3 (`tesla_model_3`) | ____ | ____ | ____ | ____ |
| Toyota AE86 (`toyota_ae86`) | ____ | ____ | ____ | ____ |
| Toyota Celica (`toyota_celica`) | ____ | ____ | ____ | ____ |

## Diagnostics after the drive

- Each launcher session records the revision and exit code in `session.json`. It saves `engine.log` and groups Godot warnings and errors by message and stack in `diagnostics.txt`.
- Note the approximate time of an audio device change, unexpected exit or control loss to help match it to the log. Look for `EJECT wreck` and its `enter_exit` field.
- Keep session files private. The historical 143-entry editor debugger view still needs its own capture if available.

References: [master plan](../../MASTER_PLAN.md), [verification record](checkpoint-2026-12-27.md), [test workflow](team.md).
