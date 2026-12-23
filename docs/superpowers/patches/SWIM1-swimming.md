# SWIM1-swimming: you swim like a swimmer (10:16Z)

On main `903c6cf`, also after the whole pile. **Goes before BEACH1**, which uses its motion player.

**What the player gets:** treading water, crawl, a faster crawl on sprint, breaststroke when slow or under water, head down in a dive, leaning into turns, waves that carry the body, wading on your feet up to about a metre deep, and a climb out onto docks, boats and walls. **How fast you swim is unchanged,** and the test checks it. The climb out now takes 1.2 seconds, it was 0.3.

**New files:** `scripts/body_motion.gd` (plays recorded moves on any body), `assets/motion/body_motions.json` (42 moves, 1.7 MB, in Git, nothing to download), `assets/motion/CREDITS.md` (sources and licences), `tools/motion/` (makes the file again). `export_presets.cfg` takes the json along.

**Test:** `swim_audit`, 64 checks, areas foot, sea, people. Broken 15 ways one at a time, caught 15 times. With BEACH1 on the whole pile: all 28 tests of foot, sea and people pass.

**Only tested in the cloud.** To look at on the laptop: swim from the South Beach jetty, climb out, one Low run.
