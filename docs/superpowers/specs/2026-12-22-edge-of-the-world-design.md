# Edge of the World: design

Status: approved by Will and built, 2026-12-22. Will hasn't played it, and the frame rate at the lip
has not been measured.

## What and why

The sea pours off a giant waterfall into the stars, like an old flat-earth map. It replaces the
invisible current that stops boats today with a joke worth driving to. The speedboat does 100 mph
and reaches the end of the sea in about 45 seconds, so the run out is part of the joke.

Will asked for it on 2026-12-22 and picked "Speed picks the joke". It is his own exception to that
day's "no new features" rule in `LEAD_DEV.md`; the rule still holds for everything else.

## Goals

- How fast you go over the edge decides which of three endings you get.
- The fastest ending needs the speedboat and a good run, and gives a distance to beat.
- It looks as good as the models Will supplied, and keeps the game's frame rate on Low.
- You are back at the jetty, in your boat, within about 20 seconds of going over.

## Non-goals

- No police boats or chase over the edge (option C). Wanted stars are left as they are.
- No working shop, job or mission at the shack. It is scenery you can visit.
- No change to how boats handle anywhere before the edge.

## Anti-goals

- Going over by accident with no warning.
- A long unskippable scene on the tenth go.
- Losing the boat, dying, or a save that loads you in mid-air.

## The run

Straight out from the speedboat's berth (x 466, heading south), measured back from the lip:

| Distance to lip | At 100 mph | What is there |
|---|---|---|
| 600 m | 13 s | Sign: "Turn back" |
| 300 m | 7 s | Sign: "Seriously". The current turns and draws you outward |
| 100 m | 2 s | Sign: "We ran out of ocean" |
| 0 m | 0 s | The lip. Last Chance Bait & Tackle, with the fishing skeleton, 25 m to one side |

- Signs are four times the size of the models (about 13 m tall), 20 m to the side of the line.
- The same three signs stand at seven more places round the sea, so every direction is warned.
  There is only one shack.
- The outward current carries a drifting boat at up to 4 m/s and adds nothing to a faster one, so it
  can't turn a slow approach into a fast one. Any boat can still turn round and drive out of it.
- The skeleton never reacts. That is the joke.

## The three endings

Speed is the boat's outward speed as it crosses the lip.

| Ending | Speed | What happens | Length |
|---|---|---|---|
| Slow | under 22 mph (10 m/s) | The boat stops half over the lip, teeters, tips, and drops with a sad little plop | about 8 s |
| Medium | 22 to 85 mph | The full fall | about 10 s |
| Flat out | 85 mph (38 m/s) and up | A slow-motion leap off the lip, then the full fall. Distance on the bill | about 14 s |

Only the speedboat can reach flat out: the other small boats top out at 45 to 55 mph.

**The full fall:** the engine revs in empty air, then cuts to quiet. You pass the waterfall, the
stars, and the skeleton's bobber hanging far down on its line. The turtle comes into view holding up
the island, and its eye follows you down.

**Distance:** how far out from the lip the boat gets before it has dropped 60 m. About 155 m at
100 mph straight on. Crossing at an angle loses distance; riding up a wave gains some.

**Skipping:** the first fall plays in full. After that, the interact button skips to the splash.

## The return

- You splash down in open water about 30 m south of the jetty, in the same boat with the same damage.
- The bill shows as a card: "Edge of the World rescue: $50".
- Each later fall costs $25 more, up to $200, and reads "Frequent faller: $75" and so on.
- If you can't afford it, nothing is taken: "We'll bill the turtle."
- Flat out adds your distance and best, and "New record" when you beat it.
- The fall count and best distance save with the game. In the demo they don't, as with demo cash.

## Rules that protect the game

- Autosave waits until the splash. Any other save made mid-fall (pause menu, quitting, New Game) puts
  you on the jetty, so nothing is lost and no save sits in mid-air.
- No damage, getting out, docking or respawn during the fall. Pausing works.
- A swimmer who goes over gets the medium fall without a boat, and lands by the jetty.
- Aircraft may fly past the edge. One that drops 30 m below the sea out there counts as a fall: the
  player returns to the dock on foot and the aircraft is gone.
- An empty boat that drifts over is removed.

## Constraints found in the game and models

- The game's sea is a square 5,200 m across. The waterfall ring is 1,230 m in radius, but the land
  reaches 1,200 m from the middle on each side, so at that size the ring cuts the corners. At twice
  the width it is 2,460 m in radius at the outermost spray (2,400 m at the lip) and fits inside the sea.
- Water beyond the lip must stop existing for boats and swimmers as well as to the eye.
- Low draws only 800 m ahead, Medium 1,400 m, High 2,400 m.
- The full-detail turtle has 183,000 triangles, and a full ring of near waterfall pieces about
  1.5 million.
- None of the models have animations. All movement comes from code.
- Model files stay out of Git. They go in the game's assets folder and are backed up with
  `tools\sync_assets.cmd Push`. The game must still run without them.

## Approaches

**What it plays like** (Will picked B):

- A. The same long fall every time. Simplest, but the joke wears off.
- **B. Speed picks the joke.** Three endings and a distance to beat, a reason to go back.
- C. B plus a police getaway. Funniest in a chase, most work, and makes escaping too easy.

**How the fall is built** (my call):

- **Staged fall (chosen).** From the lip, code moves the boat along a set path, starting with its
  real speed and direction. Reliable timing, slow motion for the boat alone, and the turtle can be
  placed close enough to see on Low.
- Real physics all the way down. It needs a drop of a kilometre or more, tumbles differently each
  time, and the turtle would be out of view on Low.
- A separate scene. It needs a cut or fade at the lip, which kills the best moment.

## Calls made without asking

- Speeds of 22 and 85 mph for the endings, and the lengths of each.
- The bill rising by $25 up to $200, and stars left alone.
- Eight sets of signs, one shack.
- The turtle and island underside are shown only during a fall, sized and placed to look enormous.
- The waterfall's water moves; a still one would look like a painting.
- Existing game sounds are used. Any that are missing go on `docs/SOUND_LIST.md` for Will.

## Left to the builder

- How the round sea is cut from the square one, and how it blends into the waterfall pieces.
- Which waterfall pieces show at which distance, near or light version.
- Camera moves, the teeter, and how the sky darkens to stars on a daytime fall.

## Done when

- One check covers: each ending at its speed, the way back to the jetty, the bill (including broke
  and capped), a save made mid-fall, and a boat able to escape the current.
- The existing boat check is updated for the new edge and passes.
- One pass in the real window on Low: the run, all three endings, and the frame rate at the lip.
- `HANDOFF.md` is updated. No full test suite unless Will asks.
