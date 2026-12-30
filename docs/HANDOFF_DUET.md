# Handoff

First where Duet stopped, then the Downtown and Lido handoff.

# Where Duet stopped, 30 December 2026

The owner asked for a good stopping place. No helper is at work and nothing is half done on `main`.

## First step when work goes on

1. The PC on and Codex told to start by the owner: jobs 1 to 7 of [the job list](DEMO_JOBS.md). Job 1 brings `main` in under the local work.
2. The owner drives [the 12 stops](testing/duet-set-drive.md).
3. Duet: combine round 6 (below), test it once, and ask the owner before it goes on `main`.

## On main

Everything the owner approved, game code up to 0ef918a: the overnight repairs, the job list, the small set with the tables for a built game, and the helpers' round 5 (travel takes a car, bike or boat along, traffic queues, people at lights, hiding from the police, the controller in every list, shorter freezes). 167 of 177 listed tests passed in the cloud, the other ten need the real art. Not seen yet: the PC, the real art, sound, frame rate, a real pad.

## Not on main: round 6, cheaper frames

19 patches by Duet1 to Duet5 against 0ef918a, in Duet's shared folder (not on the PC, not in Git). Each helper tested its own part. They fit together in the order 1 to 5, but **the combination has not been compiled or tested, and no second helper has checked them.** Low, 1600x900, cloud, stand-in art:

| Part | Before | After |
|---|---|---|
| Draw calls of what stands still, 20 views added up | 3,002 | 2,061 |
| Draw calls of the interface, on foot | 45 | 15 |
| Draw calls of building shadows, one Downtown view | 26 | 4 |
| CPU a frame, people, Downtown at noon | 2.75 ms | 2.41 ms |
| CPU a frame, cars and police, standing Downtown | 2.6 ms | 2.4 ms |
| CPU a frame, all the rest, Downtown | 2.78 ms | 2.67 ms |

Each line was measured alone, so the CPU gains can't simply be added. The noise is about 0.1 ms. What it gives in frames a second only the PC can say.

Still to do before it can go in: compile and test the combination once, a second helper's look at each part, new rows in `tests/audits.tsv` for `shadow_merge_audit` and `loose_prop_sleep_audit`, and the owner's yes. `street_furniture` and `harbor_containers` have to run on the PC. `scripts/build.gd` (1,026 lines) and `core/world/city_bits.gd` (1,011) go over 1,000 lines with it and need a split. Visible, so the owner decides: far roofs show up to 90 m earlier, and a Highlands sign and fence that lay on the ground stand again.

## Not started

- **Files under 1,000 lines.** Two Godot files on `main` are over: `addons/gevp/scripts/vehicle.gd` 1,084 (third-party, holds the handling: compare the drive tests before and after, keep the licence) and `core/world/base_island_world.gd` 1,024 (after Codex's local work is in). Next in line: `tests/vegetation_audit.gd` 997, `downtown_switch.gd` 988, `rural_dressing.gd` 987, `scripts/build.gd` 984, `city_bits.gd` 982, `road_spline_3d.gd` 980, `road_graph.gd` 979.
- **Textures (Codex, after job 8).** The 210 textures of job 8 have `compress/mode=0`. Setting it to 2, `detect_3d/compress_to` to 0, and `compress/normal_map` to 1 for the 18 normal maps saves an estimated 100 to 300 MB in ordinary play on Low. Leave the size limit at 0. Compare paint, chrome, faces and the number plate by eye before and after. Not `tools/compress_3d_imports.py`, which also shrinks.
- **Looks, proposals only.** The first five, in order: a dusk that lights the ground, a city-lit sky and finer rain on wet nights, light at every street lamp, a promenade with palms and hedges in South Beach, and the finished waterfront switched on. The first three need no new art.

## Waits for the owner

- The test drive, and starting Codex and Antigravity.
- Looks: which of the five to start, and the Downtown and Lido choices below.
- Play: refuse a save by hand in Play Demo (advice: yes), no walkers appearing in plain sight (yes), "Need $X" inside the gun store (yes), stars after dying, starting a delivery on the pad (yes), travel that pays a delivery, "Bring personal ride here" giving a free car, people on the beach at 11 PM, two people alike in sight, an arrest after 4 seconds in a queue, motorcycles on a slope.
- The car damage idea, the story missions after the drive, and the rows on hold.

## Only on the PC

Codex's uncommitted work: Low furniture and mill roof, quay ends, west paving, mill contrast. The Downtown art, about 29 MB, has a second copy on the same PC but none elsewhere. A look at the four cars CAR-06 to CAR-09 (V02) and CAR-02 (V06).

# Downtown and Lido handoff

## Installed in this checkpoint

The original district remains the default. The waterfront preview requires NTA_DOWNTOWN_REVIEW=1 for the process. The district switch stages the replacement, including the walking route, bank, mill, quay, parks, frontage batches and staffed Lido. The gate handles repeat payment across a rebuild, skips the invisible barrier for the camera and restores control after an interrupted crossing. The pool is still painted.

All six reviewed changes are included. These cover graded road paint in the preview, the distant mill roof, eleven compressed texture imports, clear door approaches, both pier paving strips and the attendant's longer visible range. The nearer homes and shelter paving are also in. The startup image is waterfront.png and the menu loads garage.png.

## Evidence and remaining checks

The camera fixture went from six failures to zero. The crossing fixture passed 98 checks over 16 cases. Gate, admission and visitor suites passed 29, 54 and 19 checks with 579 perimeter samples. Five matched facade views showed no visible new blotches or color shifts. Door and pier pictures showed no blocked approach. Walking and driving over every join still need review.

The north walk recording missed its minimum duration by 24 ms. Scripted travel on a moving motorcycle caused a knockdown from that same bike while queued for removal. Ordinary play has not reproduced it here. Low loses nearby street furniture and the distant roof grid. The south quay end and loading-bay paving need investigation. Frame rate and crash work remain on hold.

## Decisions and drafts

Files in [handoff-patches](handoff-patches/) are alternatives against the checkpoint. They passed individual patch fit checks. Several touch the same files. Review each separately before integration.

- Choose between an open crossing, three shops using existing art (block-edge-shipping), or the coffee and workshop variant (shops-v3). The latter needs private w90_tenbucks_coffee.glb and w90_east_sash.glb.
- Choose existing or greener quay planting (quay-colors), teal or deeper blue pool with darker coping, and painted floor, shallow splash pad or swimming (pool-water). The blue option is a separate private park-blue.glb color variant. Swimming and save recovery need in-game checks before acceptance.
- Decide whether to extend the corrected markings island-wide (all-district-markings). The stop-text-extra and low-planters options reach beyond the preview. Neither is approved for ordinary streets.
- Hold west-paving pending review of the half-meter ramp overlap and possible missing row. The resource-rollback and downtown-pois drafts need failure tests.
- Review gate timing, both camera approaches, the visible roof transition and street furniture on Low before deciding whether to enable the district. The preview remains opt-in.

## Local art dependencies

The [asset index](../assets/downtown/INDEX.tsv) records the hashes and model relationships. Restore the following source files under assets/downtown before importing a fresh checkout. Git carries their import settings only.

- blue_steps.glb
- blue_steps_inland_bays.png
- bronze_fins.glb
- bronze_fins_inland_bays.png
- chased_bank.glb
- chased_bank_civic_masonry.png
- dulce.glb
- dulce_Bond.png
- dulce_far.glb
- dulce_far_Bond.png
- history_hall.glb
- history_hall_civic_masonry.png
- home.glb
- home_Running bond 18 x 48.png
- infill.glb
- infill_Running bond 18 x 48.png
- pale_grid.glb
- pale_grid_inland_bays.png
- park.glb
- park_Running bond 18 x 48.png
- red_panels.glb
- red_panels_inland_bays.png
- tanks.glb
