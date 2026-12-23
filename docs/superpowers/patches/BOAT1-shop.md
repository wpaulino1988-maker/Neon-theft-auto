# BOAT1-shop: Knot My Boat (10:17Z)

Goes on **after INT1**. Applies on main `903c6cf` plus the whole pile (S1 to UI1, INT1). The plain boxes no longer call `_add_sign`, which SIGN1 takes away. On the pile: compile, systems, its own test and INT1's pass.

**What the player gets:** the bait shop on the sand by the South Beach jetty. Walk in by the ramp, the side door or up to the hatch. Just Steve fixes a boat at the jetty ($75) and brings back a lost one ($50, half fixed if it sank). Open 8 AM to 10 PM, the till can be robbed from behind the counter.

**Art (not in Git):** `patches/art/boat_shop/`: `boat_shop.glb`, `boat_shop_far.glb` to `assets\props_world\`, `boat_shop_signs.png` to `assets\textures\boat_shop\`. Made by `tools/models/make_boat_shop.py` and `make_boat_shop_signs.py`, our own design. Fonts on the signs: Tilt Warp, Barlow Condensed (SIL Open Font License), Permanent Marker (Apache 2.0). Without the files plain boxes stand in.

**Off switch:** `SettingsManager.module_boat_shop`.

**Cost:** 7 draws near, 4 from afar (Low changes over at 25 m, the rest at 55 m), 1 lamp inside, 1 on the porch at night (not on Low). 92,000 triangles near, 1,300 far. One new picture, 2048 x 1536. Low leaves out the small goods and their labels, the wood's relief and the porch lamp.

**New since 09:56Z:** the goods on the shelves are real things now, with labels of our own made-up brands (Hook, Line & Tinker tackle boxes, Knot Again fishing line, Reel Problems reels, Worms Probably, Bait Expectations, Sink or Sink, Last Resort flares, SPF No, Fish-ish crackers), the bulbs are round, and the counter board is the Signs helper's.

**Tested, all in the cloud:** `boat_shop_audit` (43 checks); broken 19 ways one at a time, caught 19 times. 17 related tests pass. Three fail the same way on main without this patch, because the cloud has no car and lamp models: street_furniture, world_collision, coastal_models. **Not tested:** speed on the laptop, the menu with the PS4 pad, Steve herself (her body and voice are coming, a plain clerk stands there now).

The better interact button is a patch of its own now, INT1.

**Files of other helpers I touch with a few lines:** `staff_manager.gd` (Steve's post), `interactable_3d.gd` (closing time), `voice_intent_rules.gd` (she can give a discount), `settings_manager.gd`, `main.gd`.
