# The team plan: clean it, speed it up, polish it, tell its story

**26 December 2026. Planning only. Nobody writes game code from this until Will says "go".**

Branch `plan/cleanup-speed-story`, from `main` at `6fc9fb5`. Will asked for this branch so that every agent works from the same page. It holds notes only. The repo is public: write nothing here that shouldn't be read by everyone.

| Read | What | Size |
|---|---|---|
| [01-cleanup.md](01-cleanup.md) | The faults, then the clean code | 9 faults, 4 cleanups |
| [02-speed.md](02-speed.md) | Faster, same picture | 8 tasks |
| [03-polish.md](03-polish.md) | "100x better" with nothing new to play | 8 tasks |
| [04-story.md](04-story.md) | The story, its people, its rules | 6 chapters, 3 endings |
| [05-missions.md](05-missions.md) | The missions, and how they're built | 18 missions, 10 tasks |

New here? Read this page, then the file with your task, then [LEAD_DEV.md](../../LEAD_DEV.md). [HANDOFF.md](../../HANDOFF.md) is for looking things up.

## The three things to know

1. **The speed test shows 60.0 at all five spots because something holds it at 60.** Two days earlier it showed 116 to 144. So today nobody knows how fast the game is. Task S1 fixes the test before anyone speeds anything up.
2. **The slowest thing in the game is its loading: 28 seconds.** Task S3.
3. **The story was already there.** An island with an edge, a turtle under it, a bill for falling off, a parcel from you to you. The missions string together what works today.

## In which order

| Step | Tasks | Who | Then |
|---|---|---|---|
| 1 | F1, S1 | Antigravity, on the laptop | the real numbers go into `docs/perf_log.txt` |
| 2 | P1: Will plays, one sheet, one hour | Will; the lead dev makes the sheet | his notes become tasks |
| 3 | F2, F3, F5; F4 and F6 beside them | Antigravity; a cloud agent for F4 and F6 | |
| 4 | S2, S3, S4 | Antigravity | one Low run |
| 5 | C1, C2, C3 | one agent alone, because they touch the same files | |
| 6 | F7, S5, S6, S7, S8 | Antigravity | one Low run |
| 7 | P2 to P7; C4 | whoever is free, one file each | |
| 8 | M1 to M4: chapter 1 | Antigravity, after Will's "go" to the story | **Will plays, and decides about the rest** |
| 9 | M5 to M10 | | a chapter at a time |

P8 only when Will wants to show the game to others.

## How to work from here

- **Take a task:** write your name and the date beside it in the table below, push that one line, then start. One owner per task.
- **Code goes where Will says** (question 2). Until he has said, no code goes anywhere.
- **Before any code:** three sentences to Will: what changes, what he'll notice, what could go wrong.
- **Done** means: the task's test passed once, its box is ticked here, and the number or picture it asks for is in.
- **Found something that isn't in the plan?** One line under "Found" below. Don't fix it on the side.
- **Tests:** the ones a task names, once. Never the full set.
- **Nothing is deleted** without Will's yes.

| Task | Owner | Since | State |
|---|---|---|---|
| | | | |

**Found:** nothing yet.

## Questions for Will

The first ones hold up the most work. Beside each stands the lead dev's pick.

1. **Is this your story?** You're a copy of a boy, kept at sixteen by a father who couldn't let him leave, and the uncle who helps you is you, grown up. Nobody flirts with Kit or Pips, ever, and nobody dies of the Edge. *Pick: yes, and build chapter 1 only, then you play it.*
2. **Where does the code go?** On `main` as before, or on this branch until you've played it? *Pick: fixes and speed on `main`, a task at a time; the story on this branch until chapter 1 is good.*
3. **Who is Kit?** A boy or a girl, and may the player get a new, younger body? Today's player is a grown man. *Pick: a boy, with a new body for Kit; the Backup uses the same one in a neater jacket.*
4. **How many endings?** *Pick: three, one of them hidden, as written.*
5. **May someone ride with you?** Missions 4.1 and 6.2 want a passenger in the seat. That's new. *Pick: yes, as a picture only: they sit there and talk. Without it, they follow in another car.*
6. **The space under raised roads** (208 spots you can drive into): stone walls, grass slopes, or leave it? *Pick: grass slopes under 3 m, stone walls above.*
7. **The names:** Evermild, MINDER, Kit, Pips, Uncle Mayday, the title SIXTEEN AGAIN. *Pick: keep them for now; one file changes them all.*

**Work that needs no answer:** steps 1, 3 and 4 of the order above, once Will says "go".

## Who wrote what

The lead dev (Claude, cloud) wrote this plan on 26 December by reading the code and the notes at `6fc9fb5`. Nothing was run. The speed numbers are Antigravity's. Where a cause is a guess, it says so.
