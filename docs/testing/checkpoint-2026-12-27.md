# Local verification record · 27 December 2026

[Work register](../../MASTER_PLAN.md) · [Test workflow](team.md) · [Earlier population observations](city-002.md)

These results came from successive versions of the working copy based on `84142b0`. The register controls assignments and approvals. Check the inputs and revision before reusing a result. The latest recorded compile covered 441 scripts and 183 scenes, with zero failures. The code index also includes add-on scripts outside the compile audit.

## Launchers and demo

OPS-003 isolated each Godot process in a disposable profile, serialized launches and checked timeout cleanup. The original taskkill attempt left a child process and profile. PowerShell 7.6.9 terminated the tree in 3.10 s. Windows PowerShell 5.1 delegated to pwsh in 3.50 s. Both timeout probes passed again with no residual Godot processes or profiles. A competing launcher was rejected. Headless import, profile checks and compile passed (435 scripts, 179 scenes).

The first full visual check failed at 1,594.0 MB against the former 1,050 MB threshold. After the owner approved removing that gate, the second check passed 21/21 with zero warnings and recorded 1,635.7 MB in the three-car scene. PERF-005 still covers Low memory use. This was a change in acceptance criteria.

QA-001 fixed two separate failures. Headless Boot encountered intermittent dummy-renderer texture errors. A rendered rerun exposed a starter-car interaction problem. Windowed Boot now walks into reach of the McLaren and passed 225/225 including entry, driving, braking and exit. Profiles originally required 25 vehicles despite capturing all 22 indexed ground models. The corrected comparison passed 290/290 and all 22 captures were reviewed. Both runs passed compile preflight. These checks predate the later crowd and wheel changes. They did not verify physical audio output.

The earlier Low run recorded 60.0 FPS at five stops (p95 17.51–17.84 ms). See the separate [144 Hz baseline](../../MASTER_PLAN.md#low-performance-baseline) for instrumented measurements. Both runs predate the new crowd layer.

## Crowd and window settings

CITY-007 received owner sign-off on 27 December. New profiles start at 85% people and the scripted demo sets 100% temporarily. Existing preferences are preserved. Foreground caps are 48 on Low and 72 otherwise, with eight prewarmed actors. The near spawn limits are 7.5 m and 8.5 m. The beach spawn limit fell from 42 m to 16 m. The airfield walking area moved to Z 414–438.

Distant walkers travel back and forth on segments checked with a 0.55 m capsule against static geometry, props and vehicles. Beach sampling favours the shoreline 65% of the time. Placement leaves 3 m around foreground actors. Promotion is attempted within 26 m if a pooled actor and budget are available. Direction is passed to the new actor. Continuity of appearance and full route progress remains unverified.

The static smoke run recorded the following counts. Foreground view uses the camera frustum. Background view uses visibility rays. Occlusion and shader fading can reduce the number actually visible.

| Site | Active | In frustum | Background instances | Clear rays |
|---|---:|---:|---:|---:|
| Highlands | 22 | 17 | 142 | 101 |
| Airfield | 27 | 17 | 20 | 12 |
| Arts Neon | 41 | 26 | 238 | 112 |
| Beach | 33 | 4 | 232 | 111 |
| Beach facing sea | 34 | 12 | 232 | — |

| Moving sample | Active | Background | Wall hits | Road drift | FPS | p95 ms |
|---|---:|---:|---:|---:|---:|---:|
| Arts Neon | 41 | 211 | 0/269 | 0/269 | 72.6 | 18.32 |
| Airfield | 27 | 35 | 0/189 | 0/189 | 105.9 | 14.74 |
| Beach | 34 | 232 | 0/172 | 0/172 | 106.8 | 19.37 |

One promotion was recorded at each of the moving airfield and beach stops. The static beach sample also logged a promotion. UI-001 verified exclusive and borderless 1920 × 1080, restoration to 1600 × 900 and settings reload. Compile at this stage covered 438 scripts and 181 scenes.

**Test limitations.** Both smoke modes printed `CITY PASS`. The moving path [prints the counters](../../tests/city_observations.gd#L105) without failing on wall hits, drift or missing samples. The session notes also report exit code 1, 296–297 leaked ObjectDB instances at shutdown and texture UID fallbacks for the player and aircraft. Causality is unconfirmed. [The wrapper](../../tools/observe.ps1) exposes static smoke and capture only. Its default city invocation starts the long matrix, stopped by the owner after 19 visits. Keep that hold in place. The owner skipped the post-change FPS gate. The four-second moving samples cannot establish a five-stop gate result.

## Vehicles

**VEH-001.** Two control-loss paths were reproduced with the Maybach. The fixes preserve movement after failed wreck re-entry and loss of the occupied vehicle. Simulated Triangle exited after a survivable 100 km/h impact. Haptics no longer queues repeated wreck pulses. Wreck tow also had a freed-object cast. Recorded passes were exit 13/13, haptics 20/20, crash damage 80/80 and wreck tow 19/19. Felt feedback and the original physical PS4 incident still need owner review.

**VEH-002.** [Eight model corrections](../../assets/vehicles/wheel_alignment.json) were generated from catalog sockets. Original GLBs and suspension tuning were preserved. The audit fixed the scooter hub measurement and added spin and steering motion checks. The reported maximum wobble was 0.0055 m and pivot drift 0.0021 m. The Tesla overhead view was reviewed. Full-fleet results improved from 11/22 to 20/22.

| Outstanding model | Recorded finding | Acceptance limit |
|---|---|---|
| Mercedes Maybach | Front and rear axle yaw about −0.79° and +0.79° | 0.75° absolute yaw |
| McLaren F1 | Rear left/right lateral sum about 0.075 m | 0.05 m symmetry |

Both flags count as [audit failures](../../tests/wheel_alignment_audit.gd#L329). The saved TSV files currently contain only the later Tesla sample. The audit uses the same filenames for filtered and fleet runs. Preserve separate results for future comparisons. A filtered generator run can retain an old entry when a model becomes clean. Inspect the output before accepting regeneration.

The [alignment transform](../../core/vehicles/vehicle_visuals.gd#L559) changes [physical wheel positions](../../core/vehicles/vehicle_visuals.gd#L617). GEVP derives [steering geometry](../../addons/gevp/scripts/vehicle.gd#L549) from them. Static comparison of catalog positions found a maximum displacement of about 11.7 cm on the Countach. The effect on driving has not been established. Compile passed 440/182, burnout 31/31, driving feel 66/66 and light traffic 49/49. The [six driving-feel fixtures](../../tests/drive_feel_audit.gd#L10) have no overlap with the eight corrected models. Compare the affected cars before sign-off. Preserve the handling hold.

**VEH-003.** The sedan audit retained the driver at 30, 60 and 90 km/h (948.5, 672.2 and 377.9 HP), ejected on a 145 km/h wreck and verified deliberate exit. Collision checks passed 19/19, vehicle exit 13/13 and crash damage 80/80. These cases do not identify the cause of the original incident. Look for `EJECT wreck` and the input state when investigating.

[Crash damage](../../core/vehicles/crash_damage.gd#L56) deducts 3.5% of maximum health per m/s of horizontal speed lost above a 6 m/s allowance per qualifying impact. A full-health wreck from one impact takes about 34.57 m/s of speed loss (124.46 km/h). Multiple impacts accumulate the losses above each allowance. Initial driving speed alone cannot predict ejection. The diagnostic speed is measured at ejection in m/s, and the logged damage is applied to the driver.
