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
