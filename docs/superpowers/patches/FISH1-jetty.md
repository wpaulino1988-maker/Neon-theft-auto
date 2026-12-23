# FISH1-jetty: fishing off the South Beach jetty (10:10Z)

Goes on **after INT1 and BOAT1**. Applies on main `903c6cf` plus the whole pile as of 10:08Z.

**What the player gets:** two places on the pier, one on each side. Square to start. Hold R2 to swing back, let go to throw. Little taps tease you, the big thump is the bite: pull. Then a tug of war: reel while it rests, let go and lean the other way when it runs, and keep the line under the mark. You hold the catch up: Square keeps it, Circle throws it back. 11 things live here (7 fish, an eel, a crab, a volleyball, a bag of trash). A rod costs $60 at Knot My Boat, a better one $250, shrimp $5 and squid $20 for ten. Steve buys the catch. Everything the rumble says is on the screen too.

**Not in the game with this patch:** the 20 odd finds. They stand in `catches.json` for the edge of the world, but nothing at the jetty can catch them. Will sees the sheet with all 20 first.

**Art (not in Git):** `patches/art/fishing/fishing_kit.glb` to `assets\props_world\` (rod, float, five fish shapes, 288 KB). Made by `tools/models/make_fishing_kit.py`, our own design.

**Off switch:** `SettingsManager.module_fishing`.

**Cost:** nothing runs until you fish, then four draws: rod, float, line, catch.

**Sound:** the names from `audio.md`, section H. Silent until those recordings are there.

**Tested, all in the cloud:** `fishing_rules_audit` (12 checks: a good player lands 100% of small ones in about 15 s and big ones in about a minute, holding R2 all the time snaps the strong ones) and `fishing_audit` (33 checks, the real world and player: spots, deep water, nothing in the line's way, no rod no fishing, player held and let go again, guns off and back, bait, bag, selling, saving, a punch ends it). 19 ways to break it, 19 caught. On the pile: compile, systems, boat_shop, interact_button pass too.

**Not tested:** the PS4 pad and its rumble in the hand, speed on the laptop. The numbers for how hard it pulls stand at the top of `fishing_run.gd`; Will should feel it before it counts as finished.
