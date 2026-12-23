# BEACH1-beach-people: people at the beach (10:16Z)

Order: COP1, P1, SWIM1, then this. Made on main `903c6cf` plus the whole pile of 10:03Z.

**What the player gets:** see `look-plan/beach.md`. Nobody is added: the beach takes its people from the crowd that is there.

**Files:** new `core/ai/beach_life.gd` (who, where, when) and `core/ai/beach_activity.gd` (what one person does). A few lines each in `pedestrian_agent.gd`, `pedestrian_manager.gd`, `body_motion.gd`.

**One fault mended on the way:** loungers, umbrellas and people stood up to 30 cm above or in the sand, because the beach is laid out before the roads are cut into the ground. `IslandTerrain3D.drawn_height` gives the ground as it is drawn, `ground_settled` says when it is final, and the beach things are set down again then. Loungers no longer switch to the 71-triangle far model, whose distance counted from the middle of the batch.

**Needs:** the swimwear people that came with P1. Without them the stand-in body does the same things.

**Test:** `beach_life_audit`, 131 checks, areas people, sea. Broken 24 ways one at a time, caught 24 times.

**Cost:** somebody lying still is moved 10 times a second near you, 3 times farther off, once a second from 80 m (45 m on Low). Same number of people as today. **Only measured in the cloud:** one Low run at South Beach at noon, please.

**Low:** the same people, no extra.
