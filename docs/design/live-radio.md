# RADIO-001 · Live vehicle radio
Design for review · Godot 4.8

## Approaches
The owner selected live stations with original built-in shows and optional personal tracks. Personal-only programming leaves new players without a soundtrack. Resume-on-select playlists lose the experience of catching a show in progress.

## First drive
Get in halfway through a song. The tuner briefly shows frequency, station, host and title. Switch to Metro Talk and catch a caller arguing about the price of a tow. Return three minutes later and hear whatever Neon is broadcasting now. Walk away and the sound stops. Return to that vehicle and it remembers the station, including Off, for its lifetime. New vehicles retain their existing defaults.

## Programming
| Dial | Show | Proposed identity |
| --- | --- | --- |
| Neon FM 107.9 | Honey B / DJ Zonk | Daytime synth-pop, late-night club sets |
| Metro Talk 92.3 | Rex Calder | Callers, local news, strange city disputes |
| Voltage 104.3 | Axel Vance | Rock and garage bands |
| Outlaw 98.5 | Boone Walker | Country and road stories |
| Calor 96.7 | Don Paco | Latin dance and Caribbean rhythms |
| Zion 101.1 | Ras Judah | Reggae and dub |

Each station ships with playable offline material. Start with one complete rotation per station, at least three distinct original songs or talk segments each, two station IDs and a fictional local spot. Review repetition over a 30-minute drive before content signoff. Keep speech between songs or over designated instrumental sections. Never talk over callers. Neon changes host at 06 and 18 game time, finishing the current item before the handover. Use existing recorded voices where appropriate. Optional local AI adds calls and reactions. No microphone, network or AI required for normal listening.

## Broadcast and library
Use one session clock in unpaused gameplay seconds, independent of accelerated city time. Advance on foot and while Off. Freeze on pause and start a fresh schedule next session. Maintain a duration-indexed sequence per station. Resolve item and offset at tune time and again after asynchronous loading. Only decode the tuned broadcast for playback. Cancel stale results on tuning, exit and Off, including delayed speech. Keep the HUD synchronized with confirmed playback.

Keep existing user://radio station folders and Neon day/night overrides. Scan MP3 and OGG Vorbis locally in the background. Add one personal item after every two built-in main items at a future boundary once durations are known. Keep IDs and spots. Never upload files or send personal metadata to AI. Reject unreadable or zero-length items, bound retries and fall back to a packaged station ID and the next valid item. No repeated loading loop or developer paths on the HUD.

## Controls and priorities
Keep [ and ] and add rebindable controller previous/next with Off in the cycle. Check conflicts in cars, bikes, boats and aircraft before choosing buttons. Show actual bindings, readable captions and an independent volume control. Respect mute for tuning effects. Route entertainment through main audio. Preserve dispatcher voice and its effects on the controller with main fallback. Dispatch and mission dialogue lower music and suppress DJ interruptions. Restore levels only after all priority sources finish. Discard expired chase remarks. Rate-limit reactions and avoid immediate repeats.

## Acceptance
- Use deterministic test durations of 10, 20 and 30 seconds. Leave at second 8 and return 25 seconds later to item three at second 3. Test exact boundaries, wrap, pause, Off, exit, vehicle swaps and both host changes.
- Exercise rapid tuning with delayed loads and calls, missing folders, corrupt files, all-invalid lists, mixed personal tracks and offline startup. Check title, sound and selected vehicle agree.
- Verify priority overlaps, captions, saved volume, mute, keyboard and pad conflicts. Run compile, radio and relevant voice audits in isolated profiles. Measure tuning stalls and memory during repeated swaps.
- Owner listening pass on main output and PS4 with fallback, including chase, host transition and a 30-minute repetition check. Track technical results separately from sound and content approval.

## Personal listening options
Add My Music to the dial. Choose a local folder in Audio settings, remember it locally, rescan on request and show playable and skipped counts. Reference originals read-only. Support MP3, Ogg Vorbis and compatible WAV. Allow shuffle, skip and a music-only mode without DJs or ads. Mixing into hosted stations is opt-in and uses the ratio above. Keep existing per-station folders working. If a drive disconnects, explain how to reconnect and leave the six built-in stations available.

Offer an explicit Open YouTube Music link to https://music.youtube.com/ in the default browser. External listening silences game radio only, preserving effects, dialogue and dispatch. The browser owns sign-in, playback and volume. Leaving this mode cannot stop external audio. Do not embed hidden playback or extract audio. See https://developers.google.com/youtube/terms/developer-policies section III.E.4.

Verify folder selection, rescan without duplicates, missing drives, private metadata, external launch only on a deliberate click, and return to the previous station without overlapping game radio sources.

## Implemented menu playtest • RADIO-001

Enter a vehicle and stop. Press U or the controller touchpad to open the full radio. Use the mouse to pick a tile or drag Music. The slider adjusts the game's RadioMusic bus. Press U again to dismiss. Keyboard [ and ] cycle in either layout. While moving, U or the touchpad advances one step. Both layouts share the same selection. The driving strip shows the previous, current and next stations and disappears within 2.6 seconds. Movement above 0.55 m/s collapses the panel. Below 0.22 m/s the player can open it again.

1. Check all six illustrations, transitions and titles. Tune rapidly in both directions. Confirm the meter moves with music or a DJ and settles in silence.
2. Select My Music. If empty, it opens the active profile's radio/my_music folder. Copy a test MP3, WAV or Ogg Vorbis file there and select My Music again to rescan. Use a disposable copy for short-lived test profiles. The full folder picker and custom hosted mixes are future work.
3. Move off with the panel open. Check sightlines, readability and automatic dismissal. Stop, leave and re-enter the vehicle. Verify station memory and controls with the PS4 pad.
4. YouTube Music explicitly opens the external player and switches in-game radio off. Stop browser audio separately before returning to FM. Confirm dispatch remains audible.
