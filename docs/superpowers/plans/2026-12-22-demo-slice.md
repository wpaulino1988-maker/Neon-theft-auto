# Demo Slice Plan: Downtown to the Water, about 15 minutes

> Plan only. Nothing here is built until Will says go. Will's choices are at the end, each with lead dev's pick.

**Goal:** one stretch of the island that plays well and looks finished for about 15 minutes: walk Downtown, steal a car, get chased, get away. Everything else on the island stays as it is.

**Why this stretch:** it uses what is already strongest on main (Downtown streets and people, traffic, police pursuit, the South Beach jetty and its boats) and none of the big road gaps left on the island are on it. It is short enough to polish properly.

**Based on:** main at `5c43827` (2026-12-22) and the PC session's two real-window plays today (the first found 11 problems, the replay checked the fixes).

## The route

1. **Downtown Plaza** (0, 14). New Game and respawn already start on the sidewalk here.
2. **The Downtown avenue and Central Boulevard south**, past Southside Cash & Pawn (-175, 175).
3. **Crossroads Service Bay** (155, 340), the junction where the chase picks its way out.
4. **Harbor and the bayfront**, past Salt-Spray Auto Wash (175, 548).
5. **South Beach jetty** (x 466 to 486), with the speedboat, jetski and submarine moored bow out.

About 1 km of road, Downtown grid to open coast.

## The 15 minutes, beat by beat

| Minutes | Beat | Already on main |
| --- | --- | --- |
| 0 to 3 | Walk the plaza and the avenue. People wait at kerbs, cross on the walk light, chat, phone, look in windows. | NPC plan Tasks 0 to 7, start spot `a9643c6` |
| 3 to 4 | Steal a car: carjack one at the lights or take a parked one. Witnesses run, film or call it in. | carjack, witness calls, traffic honk and swerve |
| 4 to 10 | Chase: cruisers arrive, follow, box in, roadblocks on the way south. | police sight 65 / 115 m, called units head for you (`6139ccf`), roadblocks, PIT |
| 10 to 13 | Get away, three ways: break sight in the Harbor streets until the timer runs out, the Salt-Spray wash (one star off while unseen), or a boat from the jetty. | evade timer, car wash, boats fixed (`8263bf8`). Police have no rule for a player on water yet. |
| 13 to 15 | Stars clear on the water or the beach as the sun goes down. | day and night cycle, night fixes (`201bf73`) |

## Polish first: gameplay (cloud, each with a headless test)

1. **Demo start.** New Game for the demo starts at the plaza at a set time and people density (choices 2 and 4). Test: boot puts the player on the plaza sidewalk at that hour with at least the chosen number of people within 60 m.
2. **A car to take.** At least one unlocked parked car within 40 m of the start, from a short list of the best-looking models, and steady traffic on the avenue. Test: a car from the list stands within 40 m, off the road, every boot.
3. **Getting wanted.** A carjack seen by a witness reliably ends in a call and one star; driving off hard through the plaza raises it to two. Test: a scripted carjack in front of two walkers ends in one star within 15 s.
4. **The chase on this route.** Cruisers keep up along the boulevard and through Crossroads without sticking at junctions, roadblocks land on the route ahead, and PIT feels fair. Test: a scripted two-star drive down the route counts stuck cruisers (0), roadblocks ahead of the player (at least 1) and busts (0 at full speed).
5. **Three ways out.** Each one works and takes about the same time:
   - break sight in the Harbor streets: the evade timer runs out in about 30 s at two stars;
   - the Salt-Spray wash takes a star off only while no unit sees you;
   - on water: police need a rule (choice 5). Test for each: the wanted level reaches 0.
6. **An end.** When the stars clear past Salt-Spray or on the water, the demo shows its ending (choice 6). Test: clearing the stars in the end zone shows the card once.

## Polish first: look (cloud builds, PC judges)

1. **The first view.** The plaza and the avenue are the first thing anyone sees: shop fronts, street furniture, people, no bare spots. Lead dev lists what is missing from a camera tour; the PC session takes the pictures.
2. **The cars.** The parked car and the traffic on the route come from models that look right. The PC play found the Hilux and E30 models off, so leave them out of the demo list until they are fixed.
3. **Dusk on the route.** The light at the chosen hour, headlights, police light bars and the wet look if rain is chosen.
4. **Harbor and South Beach.** The quay, the jetty and the boats as the chase ends, and the beach at sunset.
5. **The HUD in a chase.** Stars, the evade bar and messages read at a glance; the pop-ups no longer overlap (`976e96e`).

## Needs Will's PC

- A real-window play of the whole slice after each round, and the FPS gate along the route on Medium and Low (`tools\fps_gate.cmd -Police chase`).
- Art: more civilian looks (the city has two), the sit, phone and umbrella poses, a real crouch and aim clip, and the Hilux and E30 fixes.
- Pictures for the look list, and judging the dusk light.

## Will's choices

1. **The stretch.** Downtown to the South Beach jetty, as above, or Downtown up the Highlands mountain road. Pick: **Downtown to the water**, since the boats and Harbor are ready and the road there is clean.
2. **Time and weather.** Dusk and dry, or night in the rain. Pick: **dusk and dry**, so the chase starts in daylight and ends at sunset.
3. **Goals on screen.** Three light goals ("Find a ride", "Lose the police", "Reach the water") or pure free play. Pick: **the three light goals**, so a first-time player knows what to do.
4. **People.** The density slider starts at 30%, which is why the streets felt empty. Pick: **60% for the demo**, checked against the FPS gate.
5. **Police and boats.** Shore units lose you once you are out past their sight range, or a police boat joins the chase. Pick: **shore units lose you**; a police boat is a bigger job for later.
6. **The ending.** A card with your time and how you got away, or just keep playing. Pick: **the card, then keep playing**.

## Not in this demo

The rest of the island, planes and the helicopter, shops beyond the car wash, jobs other than the chase, voice chat (it stays opt-in), and new map areas.

## Order of work

Gameplay 1 to 6 in the cloud first, each pushed once its test passes. Then the look list, built in the cloud and judged on the PC. A PC play of the slice after each round, and Will's notes go first.
