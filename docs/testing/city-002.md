# Living City observations

[Master plan](../../MASTER_PLAN.md) · CITY-002 · 27 December 2026 · Local working tree based on 84142b0

**Short follow-up on 28 December.** The owner released a limited check. A separate headless visit at 02:00 found an average of 3 civilians within 100 m of the beach against a target of 8. Two of three moved at least one metre. Five distinct cars were active. Strolling and talking were observed, with no completed activity during the ten-second sample. The observation passed its location, time, weather and sampling checks. Population fell short. People were set to 40% and traffic to 30%. Graphics performance was not measured.

A matched run at 85% people found 6 civilians against a target of 17, with 5 moving and 5 cars present. Both 02:00 visits used seed 41729, clear weather, Low settings and 30% traffic at the same beach position. Reducing the setting to the owner’s chosen 40% halved the local civilian count from 6 to 3 in this pair. Individual saved densities still override the default.

The 19 earlier visits below predate CITY-007. The headless follow-up used a different population setting and is logged separately. See the [later smoke samples](checkpoint-2026-12-27.md#crowd-and-window-settings) for the new crowd settings.

The isolated observation wrapper used a fresh profile. One continuous route uses seed 41729, Low at 1600 × 900, AMD Radeon (TM) Graphics, clear weather, police disabled, a stationary player and frozen clock. Fresh Free Roam settings gave 30% for people and traffic. The scripted demo uses different budgets. PERF-002 ran at 100% traffic, so its frame timings are not a matched comparison.

Each visit had 5 seconds to settle and 10 seconds of measurement. Population samples were taken at 10 Hz within 100 m, including people outside the camera view. Frame measurements cover the same interval. Each cell represents one visit. Roles and activities can vary between runs.

- **Target** is the manager's rounded local budget at the start. **Mean** counts active civilian pedestrians, excluding separately managed staff.
- **P/M/T/C** counts distinct pedestrian pool objects, those displaced by at least one metre, those with a non-activity target 0.9–100 m away, and distinct active traffic objects seen nearby. Reused objects count once per visit. A target is not proof of a safe route. Car counts include vehicles already present.
- **Roles** are first seen per object. **Activities** includes arrived routine goals and beach assignments. Beach actors can carry a default commuter role. **Finished** counts tracked routine goals that reached their dwell time, excluding beach-specific actions. Longer routines may extend beyond the sample.
- **Rejected** counts manager events during the measured interval. `no_spot` means no usable destination, `queue_full` a denied claim and `unsafe_slot` a rejected queue position. Warm-up attempts are excluded.
- **p95** measures wall time per frame. GPU and render-thread CPU are Godot viewport timers in ms, not total CPU work. Draws are mean draw calls per frame.

| Stop | Hour | Target | Mean | P/M/T/C | Roles | Activities | Finished | Rejected | FPS | p95 ms | GPU ms | Render CPU ms | Draws |
|---|---|---:|---:|---|---|---|---|---|---:|---:|---:|---:|---:|
| highlands | 08 | 2 | 0.0 | 0/0/0/5 | – | – | – | – | 144.0 | 8.88 | 5.48 | 1.08 | 149 |
| airfield | 08 | 2 | 0.0 | 0/0/0/5 | – | – | – | – | 144.0 | 8.98 | 5.08 | 1.13 | 148 |
| suburbs_east | 08 | 4 | 4.0 | 4/2/0/1 | dog_walker: 1, jogger: 2, commuter: 1 | wait_transit | – | – | 138.5 | 10.70 | 5.34 | 1.42 | 153 |
| arts_neon | 08 | 6 | 6.0 | 6/4/5/3 | commuter: 2, shopper: 3, jogger: 1 | wait_transit | – | – | 127.9 | 11.68 | 5.99 | 1.42 | 229 |
| beach | 08 | 5 | 3.0 | 3/2/0/4 | commuter: 3 | stroll, jog, yoga | – | – | 143.5 | 9.46 | 5.15 | 1.23 | 172 |
| highlands | 17 | 1 | 0.0 | 0/0/0/4 | – | – | – | – | 143.8 | 9.14 | 5.52 | 1.20 | 151 |
| airfield | 17 | 2 | 0.0 | 0/0/0/5 | – | – | – | – | 143.8 | 9.02 | 5.17 | 1.16 | 179 |
| suburbs_east | 17 | 4 | 4.0 | 4/4/4/3 | commuter: 3, shopper: 1 | phone | – | no_spot: 1 | 141.9 | 10.18 | 5.42 | 1.24 | 151 |
| arts_neon | 17 | 6 | 6.0 | 6/5/4/3 | tourist: 3, commuter: 3 | wait_transit | – | no_spot: 1 | 129.9 | 11.74 | 5.92 | 1.32 | 232 |
| beach | 17 | 5 | 3.0 | 3/1/0/3 | commuter: 3 | sit, stroll, photo | – | – | 144.0 | 9.17 | 5.18 | 1.16 | 191 |
| highlands | 23 | 1 | 0.0 | 0/0/0/3 | – | – | – | – | 144.0 | 8.84 | 5.62 | 1.06 | 145 |
| airfield | 23 | 1 | 0.0 | 0/0/0/4 | – | – | – | – | 143.4 | 8.82 | 5.33 | 1.11 | 146 |
| suburbs_east | 23 | 2 | 2.0 | 2/2/1/2 | commuter: 2 | – | – | – | 143.1 | 9.47 | 5.55 | 1.14 | 138 |
| arts_neon | 23 | 5 | 5.0 | 5/5/5/1 | shopper: 3, night_out: 2 | – | – | – | 128.7 | 11.36 | 6.56 | 1.33 | 179 |
| beach | 23 | 2 | 0.0 | 0/0/0/3 | – | – | – | – | 144.0 | 9.06 | 4.93 | 1.01 | 118 |
| highlands | 02 | 1 | 0.0 | 0/0/0/3 | – | – | – | – | 138.8 | 10.21 | 5.85 | 1.36 | 222 |
| airfield | 02 | 1 | 0.0 | 0/0/0/2 | – | – | – | – | 143.4 | 9.99 | 4.81 | 1.08 | 128 |
| suburbs_east | 02 | 2 | 2.0 | 2/2/2/2 | commuter: 2 | – | – | – | 139.8 | 10.35 | 5.93 | 1.32 | 176 |
| arts_neon | 02 | 5 | 5.0 | 5/5/5/1 | night_out: 2, commuter: 3 | – | – | – | 128.6 | 11.63 | 6.58 | 1.29 | 184 |

Stopped at owner request before the 02:00 beach observation. Both inland stops had traffic but zero walkers throughout. Arts Neon had five civilians at each night visit and no observed routine poses. These results precede crowd changes.

## CITY-003 inland routines

Highlands role weights favor morning joggers and daytime tourists. Airfield weights favor commuters and office workers around shifts, with military patrols retaining their separate walk-only profile. Civilian density is unchanged. Existing activity pools and points of interest are reused, with a daylight Highlands photo fallback and a public-side South Haul transit wait.

Inland legs check road and restricted-area crossings, static clearance and walkable ground at roughly 1.5 m intervals. The bounded South Haul fallback checks for an adjacent road and space from the caller, other walkers and their activity destinations. After a completed airfield wait, the agent tries a short validated public walking leg.

The controlled audit uses pooled agents, production goal selection and normal physics movement at two stops. It shortens dwell to 0.6 seconds to check arrival, completion and subsequent departure. This checks selected technical paths. Natural population turnover, full-length dwell and the visible daily rhythms still need observation.

## Short inland follow-up on 28 December

A separate Low headless run used seed 41729, clear weather, a stationary player and no police. Each stop settled for five seconds before a ten-second observation with 41 samples. This records the current local population. It cannot be combined with the original route for performance comparisons.

| Stop | Civilian objects | Activities reached | Completed | Left by over 2 m | Road hits / eligible samples | Cars seen / newly seen |
|---|---:|---:|---|---|---:|---:|
| Highlands at noon | 11 | 3 | Phone | None observed | 0 / 451 | 5 / 4 |
| Airfield at 08:00 | 12 | 1 | Phone | Phone | 0 / 492 | 5 / 4 |

No sampled wall overlaps. Activity selection reported three missing destinations during the Highlands visit and four at the airfield. These events are manager-wide. Newly seen pooled car IDs do not prove a completed trip. A phone pause can happen in place. CITY-003 needs distinct local destinations with arrival, dwell and departure. The missing 02:00 beach stop is documented above. This completes the approved short observations. No full route or fresh graphics comparison was run.
