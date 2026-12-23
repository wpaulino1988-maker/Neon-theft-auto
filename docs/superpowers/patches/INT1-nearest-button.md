# INT1: the interact button offers what you stand at

**What Will notices:** standing in front of a counter, one press never robs the shop by accident any more. No look changes.

**What it does** (`core/player/player_controller.gd`, one function used on foot and from a vehicle's seat):
- The nearest thing in reach wins. Before, the engine's own order decided, so it was luck.
- A robbery only wins within 1.6 m of the till, or when the till is the only thing in reach.
- One step stricter than asked: on foot, "the only thing in reach" also means within the till's own reach (2.2 to 2.8 m). Without that, in the Corner Market's doorway the till is the only thing in reach, 3.9 m away, and one press robbed the shop from the door.
- From a vehicle the plain rule holds, so the smuggler's stash can still be taken from a boat.

**Test:** `interact_button_audit` (16 checks, 10 s, no art needed), in the real world with the real player: the Corner Market from the doorway, just inside the door, the end of the counter, the shop side and behind the counter; a car between the player and the shop, and its driver's seat; and every till in the world can still be robbed from somewhere you can stand. Seven ways to break it, all seven caught.

**Goes on:** main 903c6cf by itself. BOAT1 comes after it.

**Not tested:** with the PS4 pad on the PC.
