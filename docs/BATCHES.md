# The batches after the city, ready to go

Lead dev's file, 2026-12-23 10:55Z. For the plan see `docs/superpowers/plans/2026-12-23-look-and-sound.md`, for the state of each patch `docs/superpowers/patches/README.md`, for what the PC does now `docs/PC_JOBS.md`.

Every batch is packed as **one** patch file on top of the batches before it, from the newest helper patches, with `look-plan/work/lead/pack.sh`. They lie in `look-plan/patches/batches/` in the project files. A batch's patch and art come into this repo only when it's its turn, packed again that minute, because the helpers still improve them.

## The same steps for every batch

1. The batch before it is on `main` and `main` is green.
2. Will has said yes to its picture. No yes, no batch: take the next one if it doesn't build on this one.
3. Lead dev: `pack.sh`, whole test run in the cloud (`tools/audits.sh main`), patch and art up, "go" in the top line of `PC_JOBS.md`.
4. PC, in the throwaway copy, never the game folder: today's `main`, `git apply --3way <batch>`, art in its place, import (twice when many files are new: the first can crash), `.\tools\check.cmd -Area <areas>`, then the tests that need real art.
5. **One Low run, full traffic, calm, nothing else on the machine.** Pass: 58 or more on average and 20 ms or less for the slowest 5% at all four spots. Also write down any frame over 33 ms, scripts and physics together (16.7 ms at most), all memory (3,000 MB) and picture memory.
6. Pictures in the real game, on Low and Medium. Two minutes by hand on Low.
7. "passed": the lead dev puts it on `main`, one commit, then hands the art to the art folder the usual way. "failed": the batch waits, the next one may go.

## The list

| Batch | Patches inside | Will's yes | Areas to test | Extra on the PC |
|---|---|---|---|---|
| **B3 Road** | T1 T2 T4 T3 SIGN4 | traffic and parked cars: yes (2:31 AM). His slider to 35%: yes (4:30 AM). Real names off the cars: yes (3:00 AM). Pictures of the light cars and the funny badges: still to see | cars, traffic, roads, boats, planes | the light cars first, see Art. Then `traffic_load` on Low before and after: scripts and physics may not cost more than today |
| **B4 People** | COP1 P1 P2 | cops, skin tones, "Replace the walkers": yes. Picture: still to see | people, police, voice, city | the 75 people |
| **B5 Signs** | SIGN1 SIGN2 UI3 PLAYER1 (SIGN4, real names off the vehicles, when ready) | asked for, picture still to see. Funny car names: yes, list still to see | city, roads, menus, cars, police | sign art, dumpster, roof billboards, the player's own clothes |
| **B6 Sound** | SND1 to SND6 (VOICE1 when ready) | waits for his ears: ten samples | sound, cars, boats | the sound files: SND-C |
| **B7 Water and beach** | SWIM1 SND7 BEACH1 T5 (P3 when ready) | asked for. He drives the burnout himself first | people, sea, cars, sound | one more Low run at South Beach at noon |
| **B8 Shops** | SHOP1 BOAT1 FISH1 FISH2 | shop and fishing: yes. Pictures, insides of the shops too: still to see | city, menus, sea, people, edge | the shops' art. FISH2 stays out if he doesn't like the sheet of the 20 odd finds |
| **B9 Levels** | T09 (rooms behind the tower glass), G1, then the rest of stages 5 and 6 one by one | yes to the stage, a picture before each | graphics | Low must be the same to the pixel |

B3 changes no picture memory worth naming on Low, B4 takes 29 MB for the street people and 2.8 MB for each shop worker who is near: mostly 1 to 3, at most 5 on Low (the harbor), so 43 MB at worst. That's more than the 30 set aside for people. It fits as long as everything new together stays under Low's 100 MB: city 25, people 43, signs 11, shops about 6, so 85, counted here and not yet measured. **There's little room left after that:** the Low run of B4 reads picture memory at the harbor too, and nothing else gets more pictures on Low without asking the lead dev. B7 and G1 take none.

## Art, batch by batch

**B3.** In this order, all in the test copy first:
1. `patches/art/badges/*.png` (49 small pictures, 12 MB) to `assets\vehicles\badges\`. Without them the cars keep the real names and `vehicle_badges_audit` says so.
2. The repaired bodies of the Hilux, E30, Tesla and Maybach, once they're ready and Will has seen them. Copies of today's first.
3. The light cars once more, with the maker in this batch: `tools/blender/make_traffic_cars.py -- --all <test copy> C:\Dev\nta-look\A5\traffic`, about 10 minutes. A4's cars still wear the real names. `assets\vehicles\traffic\` is emptied of its old `.glb` and `.png` files first, with a copy kept: the Porsche no longer has a relief picture, and an old one left there gives wrong shading. The `.import` files come with the patch and stay as they are.
4. `traffic_light_car_audit` and `vehicle_badges_audit` run with the real cars there, not SKIP.

**B4.** 75 people (42 police, walkers and beach people, 32 shop and dock workers, Just Steve), about 310 MB with their pictures, too big for this repo. Two ways, the lead dev picks on the day:
- ready made, from the project files (`look-plan/work/models/people/bodies/`), over Will's own Drive in ten files of about 30 MB, or
- built on the PC with `tools/people/make_people.py` (in the patch): downloads 2.5 GB from github.com/microsoft/Microsoft-Rocketbox (MIT) outside the game, 5 to 10 minutes. **That download needs Will's yes.** Good: `PEOPLE 75 of 75 built`.

Then `--import`, `git checkout -- assets/characters/people`, `--import` once more. `people_cast_audit`, `ped_hold_audit`, `people_look_audit`, `shop_people_audit`, `staff_npc_audit` must PASS. Drive past the harbor and into three shops: nobody pops up in front of you, and no hitch when a worker is read from disk. Pictures: a clerk, Just Steve if the boat shop is in, Downtown at noon with ten walkers, the police station inside, South Beach at noon.

**B5.** Copies of what is replaced go to `C:\Dev\nta-look\originals\` first, and the copies are compared.

| From `look-plan/` | To | Replaces something |
|---|---|---|
| `patches/art/signs/sign_art.png`, `billboard_ads.png` and their `_4k` versions | `assets\textures\signs\` | no |
| `patches/art/props/billboard_atlas.png` | `assets\textures\props\` | yes, the old roof ads |
| `patches/art/props/rooftop_billboard.glb` | `assets\props_world\` | yes: today both ad faces look inwards and the roof billboards are blank |
| `patches/art/characters/peter/` (new names only: `scene_own.*`, `textures_own\`) | `assets\characters\peter\` | no, the first clothes stay beside them |
| `../signs-menus/waste-mismanagement/` two dumpster pictures | `assets\props_env\` | yes. If the model still shows the old one, its picture is baked in: stop and say so |

Pictures on Medium: the pawn shop from the road at 3 PM, Downtown at 10 PM with a digital billboard, an old paper billboard at 3 PM, Downtown's roofs by day and at 10 PM. **Every sign must read the right way round from both sides.**

**B6.** The sound files are built on the PC with Blender: job SND-C in `look-plan/audio.md`. Build any time; install only after Will has listened. His 19 vehicle recordings are never replaced. Every file it replaces is kept in `before`. Afterwards `tools/immersion_manifest.txt` needs new check numbers.

**B7.** No art of its own; the beach people come with B4. By hand: walk along the beach at noon, swim out and climb back, fire a shot, drive onto the sand.

**B8.** Insides of the shops (SHOP1): `patches/art/shop_fittings/shop_fittings.glb` (10 MB) to `assets\props_world\`, its `albedo.png`, `normal.png`, `orm.png` to `assets\textures\shop_fittings\`. By hand: walk to the till, the clerk and the back shelves in the pawn shop, drive a car into the Service Bay and out again. The Service Bay's back wall must look as it does today.

Boat shop: `patches/art/boat_shop/boat_shop.glb` and `boat_shop_far.glb` to `assets\props_world\`, `boat_shop_signs.png` to `assets\textures\boat_shop\` as the patch's `.import` names it, `patches/art/fishing/fishing_kit.glb` and `odd_finds.glb` (8 MB) to `assets\props_world\`. By hand with the pad: does the tap, the bite and the pull feel right? The numbers stand at the top of `modules/fishing/fishing_run.gd`; Will feels it before it counts as finished.

**B9.** `patches/art/buildings/interior_atlas.png` for T09, to `assets\textures\buildings\`. It replaces the picture of the same name: copy the old one to `C:\Dev\nta-look\originals\` first. Same view on all four levels, one picture each. Low before and after, pixel against pixel.

## What must stay true whatever goes in

- Off switches: every new thing has one, and with it off the game is as it was.
- Nothing old is deleted before Will says so.
- Will's nos: no cheaper far-off sea, no slower sky reflections, his shop photos stay, South Beach's sand and the Service Bay's wall stay.
