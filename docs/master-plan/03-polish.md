> **Historical draft at a0e3741.** Use [MASTER_PLAN.md](../../MASTER_PLAN.md) for current scope, sequence and assignments. Instructions below are superseded.

# 3. 100 times better, with nothing new to play

Will, 26 December: make the game "100x without adding anymore gameplay features. I like where we are." He turned down new job types on 22 December for the same reason. So this page adds no verb, no shop, no vehicle and no system.

**What "100x" means here.** No game gets 100 times the frame rate. What can change that much is how often the game gets in its own way. We count that:

| Score | Today | Goal | From |
|---|---|---|---|
| Loading | 28 s | 10 s | S3 |
| Frames over 33 ms in a 10 minute drive | not counted | 0 after the first minute | S4 |
| Known faults on the list | about 20 | 0, or parked by Will | 01 |
| Things Will marks as wrong in one play | not counted | 3 or fewer | P1 |
| Built things that Will hasn't judged | steps 2 to 7, 10 and most of the request list | 0 | P1 |

## The tasks, in order

### P1. Will plays, one sheet, one hour

The most useful hour in this plan. Everything since 22 December waits for his eyes, and guessing what he'd say costs more than asking.

- [ ] The lead dev cuts HANDOFF.md section 6 down to one sheet of 12 stops on one drive: Downtown, a chase, the harbor, the jetty and a boat, the Edge, Estates, the airfield, the tunnel, the bridge from above and below, a shop, night in rain.
- [ ] At each stop two words are enough: "good", or what's wrong.
- [ ] Each "wrong" becomes one line in LATER.md the same day.

### P2. The first ten minutes

- [ ] Play from New Game with no knowledge. Write down each moment where it isn't clear what to do, where to go or which button.
- [ ] Fix with what's there: a prompt, a sign, a light, a radio line, the start point. No tutorial system.
- [ ] The loading screen shows something worth looking at: one still per load, from the shots in `C:\Dev\nta-look`, with one line in the game's own voice.

### P3. The feel of driving

It's what the player does most. Handling numbers stay as they are until Will has driven them.

- [ ] F3 (roads that don't throw cars) comes first. No camera or handling change can hide a road that kicks.
- [ ] Then one pass on camera, rumble, engine and tyre sound together, per class of vehicle, scooter first. Each number that changes goes to Will as "was, is, why".

### P4. A city that hears itself

- [ ] One ear pass per district, noon and midnight, with `docs/SOUND_LIST.md` beside it. Three faults to listen for: the same sound twice within ten seconds, a sound with nothing there that makes it, silence.
- [ ] Real recordings only, as Will decided. Levels: speech over radio over engine over city.

### P5. People who are worth looking at

- [ ] Walk one block of each district at walking height, at noon, 18:00 and 22:30. List feet that slide, hands inside things, two of the same person in one view, and faces that look past you.
- [ ] Fix by count: whatever shows up most often first.
- [ ] The cat that walks on two legs leaves the wild. Its model stays for Twitchy Whiskers, which stays parked.

### P6. Light at the four hours that sell it

- [ ] Fixed camera spots in `tools/visual_shots.txt`: Downtown, South Beach, Estates, Harbor. Dawn, noon, dusk, rain at 22:30. One sheet per district, for Will.
- [ ] Only exposure, colour and fog values change. No new effect.

### P7. Words, signs, menus

The humour is the game's best and most original part ("Unsinkable Parking Ticket. Even here. Even now."). It should be everywhere a player reads.

- [ ] List every line of text on screen: prompts, messages, shop menus, pause menu, police panel. Mark each that could come from any game, and rewrite those in the same dry voice, 60 characters at most.
- [ ] Will reads the list once.

### P8. Ready for someone else's computer

Only when Will wants to show the game to people.

- [ ] About 40 models have no license on file; one deer is marked non-commercial. Replace or clear each.
- [ ] The dumpster's real logo and phone number, the shop photos and the shop names after real brands (HANDOFF.md section 8 has the substitutes).
- [ ] One start on a computer that has never seen the game.

## Not in this plan

Twitchy Whiskers' market, voices for 33 walkers, steps 8 and 9 (new vehicles), new jobs, a bigger map. They stay parked until Will asks.
