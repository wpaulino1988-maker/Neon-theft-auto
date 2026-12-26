> **Historical draft at a0e3741.** Use [MASTER_PLAN.md](../../MASTER_PLAN.md) for current scope, sequence and assignments. Instructions below are superseded.

# 5. The missions, and how they're built

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 18 missions that tell [04-story.md](04-story.md) by stringing together what the game already does.

**Architecture:** one small module, the `StoryDirector`, reads missions from a data file and waits for goals. The goals listen to signals of today's modules. No module learns anything about the story.

**Tech Stack:** Godot 4.7.2, typed GDScript, JSON data as in `modules/fishing/catches.json`.

**Spec:** [04-story.md](04-story.md), its five rules above all.

**Nothing here starts before Will says "go" to the story, and before parts F and S1 to S4 are done.**

## Global Constraints

- No new verb for the player. The one new thing is the thread that ties missions together: Will asked for missions, and the game has only timed deliveries.
- No cutscenes. Talk happens on screen in the line the game uses today (`VoiceHud.show_bark`), while you can still move. Recorded voices come later, by the recorder that made the 296 lines.
- A line is 90 characters at most. The rules in 04-story.md hold for every one.
- The sandbox stays whole. A mission starts only when the player goes to it, can be left at any time, and starts again from its beginning.
- Free play is never locked behind the story.
- Names come from one table, so Will can rename anyone in one place.

## Review Focus

- Saving in the middle of a mission, then loading: the mission is offered again from its start, and nothing is left behind.
- The player brings the wrong vehicle, or loses it in the sea.
- Dying, getting busted or falling off the edge in a mission that isn't about that.
- A place that a mission needs is closed for the night (`ShopHours`), or its model isn't there.
- A New Game while a mission runs. (`GameSession.new_game_started`)

---

## The missions

**Uses** names what exists today. **A** marks the first set to build: if chapter 1 isn't good, the rest isn't built.

| # | Mission | What you do | Uses | It ends when |
|---|---|---|---|---|
| **1.1 A** | **Pancakes** | Wake at the Hillside safehouse. A stranger is Dad. He asks you to fetch the paper from the corner market | walk, drive, a shop's staff | you're back with it and say nothing |
| **1.2 A** | **Three Parcels** | A birthday shift on the scooter: Downtown, Midtown, Marina. Each customer says the same sentence | timed delivery x3 | the third is delivered. The fourth label reads *2,400 m, straight on* |
| **1.3 A** | **Last Chance** | Take a boat from the jetty. The current takes you. Go over, any speed | boats, the Edge, its bill | COAST RESCUE puts you back. The bill says *Frequent faller* |
| 2.1 | **Go Look at the Water** | Steve wants four finds from the lip for her wall. The last is the parcel from you | fishing at the edge, her wall | the parcel is hung |
| 2.2 | **Place on the Grid** | Race at Horizon. Someone with your face is in the lead and brakes where you braked last lap | the race, one rival in Kit's looks | you finish, in any place. He wins, or you do, and Dad praises him |
| 2.3 | **Exact Change** | The vending machine wants to talk. It takes one dollar, a crab, and the truth | the machine, the money | it gives you a parking ticket dated tomorrow |
| 3.1 | **That's Called Experience** | A cargo plane is down by the runway. Take the pilot across the island before the police ask him things | drive, lose two stars | "I'm your uncle. On the plane side" |
| 3.2 | **Flying Lesson** | Take off, climb to 400 m, look at the island. It's rounder than an island should be. Land | planes, the runway | you land in one piece, or in the sea, which he calls a pass |
| 3.3 | **Read the Signs** | Three billboards, three times of day. Read together they're a sentence | driving, the clock, the billboards | YOU / WERE / HAPPY |
| 4.1 | **Don't Tell Pips** | You tell Pips. Ride together to the tunnel in the hill, where her notes from every yesterday are on the wall | scooter with a passenger **(question 5)**, the tunnel | you find the page about the photo |
| 4.2 | **Tidy** | Pips doesn't know you. Win her back in one day: her long jump, her score at the pins, her song on the radio | Steve's ramp, Gutter Ball, the radio | "My arm says I trust you" |
| 4.3 | **Compliance** | Evermild wants the notes. Get them from the tunnel to the shipwreck with the whole NCPD behind you | four stars, the bridge, the creek bed under it, the shipwreck | the notes are safe. Moss lets you pass, and writes it down |
| 5.1 | **Open Ticket** | Rex says on air how the repairman went. Follow his way: the lip, at dusk, in a storm, slowly | the clock, the weather, the slow fall | you pass the skeleton and take his ticket |
| 5.2 | **Ask the Turtle** | Fall again, slowly. Its eyes follow you. The stars spell one date | the slow fall | you wake on the jetty beside the old man |
| 5.3 | **Anything Biting?** | Fish with him till sunset. Say nothing, catch anything. Then find Mayday at the airfield | jetty fishing, the clock | Mayday finishes your sentence, and you finish his |
| 6.1 | **Monday** | The Backup has your scooter, your parcels, your dad. Catch him without touching him. Then he stops by himself | a chase with no contact, deliveries | he asks how you decide things |
| 6.2 | **Dad Number Four** | He's due to be replaced at six. Hide him: the barn, the garage, a boat | driving a passenger **(question 5)**, the clock, no stars | six o'clock passes, and he's still there |
| 6.3 | **Seventeen** | Dusk, all six stations at once. Home on the scooter, the plane on the runway, or the boat at the jetty: where you go is your ending | boarding, planes, boats, the slow fall, the radio | the jetty, two rods |

**Weirdness budget.** Each chapter has one thing that nobody explains, and it's small: every clock in 1 says 11:30; in 2 a cone with legs waits at each crossing; in 3 the gulls fly backwards for a minute; in 4 one house has two front doors; in 5 the vending machine is in your kitchen; in 6 it rains upward at the jetty. All of these reuse a model or effect that's there. Each waits for Will's nod, because each is a look.

**The way each chapter sounds.** Its station's host opens it and closes it, one line each, on the radio you already have. The songs stay the stations' own.

---

## How it's built

### Task M1: the director and its data

**Files:** Create: `modules/story/story_director.gd`, `modules/story/story_goal.gd`, `modules/story/missions.json`, `modules/story/names.json`. Modify: `core/main.gd` (one line that adds the module). Test: create `tests/story_audit.gd/.tscn`

**Interfaces, Produces:**
- `class_name StoryDirector extends Node`, registered as `GameSession.register_module("story", self)`
- `signal mission_started(id: String)`, `signal mission_done(id: String)`, `signal goal_changed(text: String)`
- `func offered() -> Array[String]`, `func start(id: String) -> bool`, `func leave() -> void`, `func flag(name: String) -> bool`
- `func serialize_state() -> Dictionary` with `done`, `flags`, `notes`; `func deserialize_state(d: Variant) -> void`. A running mission isn't saved.
- `class_name StoryGoal extends RefCounted`: `func begin(d: StoryDirector, data: Dictionary) -> void`, `func finished() -> bool`, `func text() -> String`, `func end() -> void`

One mission in `missions.json`:

```json
{"id": "three_parcels", "chapter": 1, "after": ["pancakes"], "start": {"poi": "hero_safehouse_villa"},
 "goals": [
   {"kind": "say", "who": "dad_1", "lines": ["Three stops, champ. Big day!"]},
   {"kind": "deliver", "from": "downtown", "to": "midtown", "seconds": 90}
 ],
 "gives": {"cash": 550, "flag": "label_edge"}}
```

- [ ] **Step 1: failing test** `story_audit`: a test file with two missions; the second is offered only when the first is done; `leave()` puts beacons, waypoint and spawned people back to zero; save, load, and `done` is the same; New Game empties it; an old save without `story` loads.
- [ ] **Step 2:** Implement. The goal text goes to the objective panel the HUD has (`core_hud.gd`, `_update_objective`).
- [ ] **Step 3:** `story_audit` and `save_load_audit` once each. Commit.

### Task M2: the goals

One class per kind in `modules/story/goals/`, 60 lines at most each.

| Kind | Done when | Listens to | New in the other module |
|---|---|---|---|
| `say` | the lines have been shown | `VoiceHud.show_bark` | nothing |
| `go` | you're within `radius` of a place, on foot, in a kind of vehicle, or either | `GameSession.active_pawn`, 4 times a second | nothing |
| `deliver` | the parcel is there in time | `JobDirector.job_completed`, `job_failed` | `func start_given(job: JobData) -> void` |
| `lose_police` / `stars` | no stars left / that many stars given | `PoliceModule.wanted_evaded` | nothing |
| `fall` | you went over, at a given speed or any | `EdgeModule.fall_ended(ending, leap_m)` | nothing |
| `catch` | a find or any fish is landed, or hung on the wall | fishing | `signal landed(id: String)`, `signal hung(id: String)` |
| `race` | the race is over | racing | `signal finished(place: int)` |
| `jump` / `pins` | far enough / enough down | `ToyRamp.jumped`, `ToyPins.scored` | nothing |
| `coin` | you've paid the machine | toys | `signal paid(count: int)` |
| `height` | you've been that high, or landed | `active_pawn` | nothing |
| `clock` / `station` | that hour has come / that station is on | `GameSession.time_hours`, `get_active_station_info()` | nothing |

- [ ] **Step 1: failing test:** for each kind, `story_audit` fires the signal or moves the pawn, and expects `finished()` to turn true, and not before.
- [ ] **Step 2:** Implement each. The four new signals and one function are the only changes outside `modules/story`.
- [ ] **Step 3:** `story_audit` once. Commit per kind.

### Task M3: the people

- [ ] **Step 1:** `names.json`: id, shown name, body from `PeopleCast`, voice. Dad One to Four are four different walkers, same jacket colour. The man on the jetty is `fisher_vest_man`.
- [ ] **Step 2:** `StoryDirector.place(id: String, poi: String) -> Node3D` borrows a body from the pool and gives it back in `leave()`. A person of the story never walks in the crowd at the same time.
- [ ] **Step 3: test:** the same body is never in view twice; every body and voice in `names.json` exists; everyone in the story who is an adult has an age over 18 in the cast.
- [ ] **Waits on Will:** what Kit, Pips and the Backup look like (question 3). Today's player is a grown man.

### Task M4: chapter 1, and stop

- [ ] **Step 1:** Write missions 1.1, 1.2 and 1.3 in `missions.json`, every line in full.
- [ ] **Step 2: test:** `story_audit` plays each from start to end by script.
- [ ] **Step 3:** The lead dev checks every line against the five rules.
- [ ] **Step 4: Will plays chapter 1.** Nothing of chapter 2 is built before he says it's his game.

### Tasks M5 to M9: chapters 2 to 6

One chapter, one task, the same four steps as M4. After each one Will plays it.

### Task M10: voices

- [ ] When the words are final: each speaker gets a voice Will picks, recorded with `tools/voice_lab/record_lines.py`. Kit and Pips sound like teenagers and are voiced by the AI, never by a recording of a real child.
