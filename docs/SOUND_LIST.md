# Neon Theft Auto sound shopping list

**Source of truth.** This file is the master copy. The "Neon Theft Auto sound shopping list" page and the copy in the project folder must match it; update this file first.

Every sound the game needs from real recordings, grouped so you can work down the list: 29 core sounds plus 8 optional animal sounds. The procedural pack (`tools/gen_world_audio.py`) stays installed until real files replace it.

## How the sounds will play

These design decisions, agreed with Will on 2026-12-19, apply to every sound below.

- **Sounds belong to their objects:** each sound attaches to the thing that makes it: frogs on frog models, gulls on gulls, sirens on police cars, horns on traffic, splashes on your tyres. It plays only while that object is loaded and near you, so it disappears when the model does.
- **A few area loops:** sounds with no single source, like wind, distant city hum, surf and crickets, stay as background loops for the area.
- **Lots of sounds, kept cheap:** extra ambient sounds are welcome. Cost stays low with distance culling, a cap on how many play at once, OGG for long loops and small one-shot files.
- **Storms and rain:** birds and frogs fade down when rain starts, as real animals go quiet. Thunder stays rare. Rain volume swells and fades instead of sitting at one flat level.

The "Attached to" column in each table says which object or area plays the sound.

## Where to look

- **Freesound:** filter the licence to **Creative Commons 0** so there's nothing to credit. A free account is needed to download.
- **Pixabay (Sound Effects):** free to use in games under the Pixabay licence, no credit needed.
- Search with the terms below, and prefer recordings that say **loop** or **seamless** for the loop sounds.

## File rules

- **Format:** WAV or OGG is best. MP3 is fine too; it gets converted.
- **Names don't matter.** Send them with any name and say which is which. They get renamed to the slot names `tools/install_world_audio.py` expects (it matches on keywords such as `bird`, `seagull`, `siren`, `urban`, `wet_tire`).
- **Loops:** 30 seconds to 2 minutes, steady sound with no obvious single event, so the repeat isn't noticeable.
- **One-shots:** 1 to 4 seconds, little silence at the start, no music or voices.

## 1. Background beds (loops, play all the time)

These replace the AJ Labs pack, which is also computer-generated.

| Slot | Attached to | Search terms | Length |
|---|---|---|---|
| urban_loop | Area loop: downtown and city districts | city ambience loop, distant traffic ambience, urban street ambience | 1 to 2 min |
| beach_loop | Area loop: beaches, marina, coast | ocean waves beach ambience loop, gentle surf loop | 1 to 2 min |
| rural_day_loop | Area loop: countryside and hills by day | forest ambience daytime, countryside ambience loop (wind and leaves, few birds) | 1 to 2 min |
| rural_night_loop | Area loop: countryside at night | night crickets ambience loop, summer night insects | 1 to 2 min |

## 2. Place and driving loops

| Slot | Attached to | Search terms | Length |
|---|---|---|---|
| waterfall_loop | Each waterfall | waterfall close loop, waterfall ambience | 30 s to 1 min |
| edge_fall_wind | Falling off the edge of the world (not wired in yet: the fall is silent and the code needs a slot for it) | falling wind loop, skydive wind rush | 10 to 20 s |
| cave_interior_loop | Inside caves and tunnels | cave ambience drips loop, tunnel room tone | 30 s to 1 min |
| wet_tire_loop | Your vehicle on wet roads | car tires wet road loop, tire spray rain driving | 20 to 40 s |
| gravel_tire_loop | Your vehicle on dirt, sand, gravel | car tires gravel loop, driving on gravel road | 20 to 40 s |
| wind_rush_loop | Your vehicle at high speed | wind noise driving fast, car interior wind rush loop | 20 to 40 s |

## 3. Countryside wildlife (one-shots)

| Slot | How many | Attached to | Search terms | Length |
|---|---|---|---|---|
| bird | 4 different | Bird models and trees with birds, by day | songbird chirp single, bird call short, blackbird call | 1 to 3 s |
| owl | 2 different | Owl or night-tree spots, at night | owl hoot, tawny owl call | 2 to 4 s |
| frog | 2 different | Frog models at ponds, at night | frog croak, bullfrog croak single | 1 to 3 s |

## 4. Beach (one-shots)

| Slot | How many | Attached to | Search terms | Length |
|---|---|---|---|---|
| seagull | 3 different | The coastal seagull flock over beaches, marina and waterfalls | seagull call, gull cry single | 1 to 3 s |

## 5. City (one-shots)

| Slot | How many | Attached to | Search terms | Length |
|---|---|---|---|---|
| siren | 2 different | Police cars and ambulances | police siren passing distant, ambulance siren distant | 3 to 6 s |
| horn | 2 different | Traffic cars and trucks | car horn honk, truck horn | 0.5 to 2 s |

## 6. Driving (one-shots)

| Slot | How many | Attached to | Search terms | Length |
|---|---|---|---|---|
| splash | 3 different | Your vehicle's tyres in puddles | car driving through puddle splash, water splash tire | 0.5 to 2 s |
| boat_splashdown | 1 | A boat landing off the jetty after the fall (not wired in yet: the code plays splash, pitched down) | big water splash heavy object, boat slam into water | 1 to 3 s |

## 7. Extra: animals already in the game

The game has these animal models but no sounds for them yet. Two or three of each is plenty. There are no frog models yet, so frog calls play from pond spots until models are added. Seagulls already fly as a coastal flock.

| Animal | Attached to | Search terms | Length |
|---|---|---|---|
| crow | Crow models (highlands, suburbs, alleys) | crow caw single | 1 to 2 s |
| duck | Duck models at the marina | duck quack | 1 to 2 s |
| elk | Elk in the highlands | elk bugle, deer call | 2 to 4 s |
| bear | Bears in the highlands | bear growl | 1 to 3 s |
| fox | Foxes in the highlands | fox bark, fox scream | 1 to 2 s |
| chicken | Chickens in the suburbs | chicken cluck | 1 to 2 s |
| cat | Cats in suburbs and alleys | cat meow | 1 to 2 s |
| rat | Rats in alleys | rat squeak | 0.5 to 1 s |

## When the files arrive

1. Will drops the files into the chat, any names, saying which slot each is for if the name doesn't make it clear.
2. Claude converts, renames and trims them, then returns one zip.
3. Will puts that zip in `_audio_inbox/` in the game folder, runs `python tools/install_world_audio.py`, and opens the Godot editor once.

Files can come in batches; anything not yet found keeps the current sound.
