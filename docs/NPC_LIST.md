# Neon Theft Auto NPC list: shops and buildings

Status 2026-12-20, from main `91ab71e`. Every place below comes from the game itself (its places, interaction points and delivery jobs), not from a plan. Style follows [IMMERSION_LIST.md](IMMERSION_LIST.md) and [SOUND_LIST.md](SOUND_LIST.md): a person's voice and sounds belong to that person and play only while they are loaded and near the player.

## Status (2026-12-20)

The four shared setups are built (`core/ai/staff_manager.gd`, `staff_npc.gd`, `staff_props.gd`; test `tests/staff_npc_audit.tscn`): a **cargo contact** at every delivery job pickup and drop-off (only the offered job's contacts stand out), a **mechanic** at every speed shop and pit stop, the precinct **desk sergeant** and **two officers** outside, and a **counter clerk** at the diner, the corner market, every gas station and every store. 34 posts, each moved to the nearest dry spot off the road with room to stand (never on a counter). People are built only within 55 m of the player, at most 10 at once, from a pool per role. They follow [VOICE_NPC_CONTRACT.md](VOICE_NPC_CONTRACT.md) (group `voice_npc`, `voice_role`), count as witnesses for the police, and the voice bundle's stand-in clerks step aside where they stand. Bodies reuse `ubc` and `guard_suit` with colour tints; props are code-built (parcels, wrench). Every other role below is still to build.

**Still needed from the PC / art:** talk, lean, hand-over, hands-up, cower and crouch-with-wrench motions (only idle exists, so everyone idles for now; check Quaternius's CC0 Universal Animation Library first). The code already plays them by name: add `TALK_LOOP`, `POINT_LOOP`, `HANDS_UP_LOOP`, `COWER_LOOP`, `HAND_OVER_LOOP`, `CROUCH_WRENCH_LOOP` and `LEAN_LOOP` to `scripts/pedestrian_clips.gd` (see `core/ai/staff_motions.gd`), real parcel, wrench, clipboard, hi-vis and cap models, and a visual check of every post with the art.

## Summary

- **54 roles, about 90 people, at 34 places.** Apart from pedestrians walking past, the only people at any of these places are police officers, who spawn only when you are wanted. No shop, garage, diner, bank, hangar or job has a person yet.
- **Bodies:** 46 people (27 roles) can reuse a body the game already has, with colour changes only. 43 people (26 roles) reuse a body but need a new prop or outfit piece (overalls look, hi-vis vest, hard hat, apron, cap, headset, wrench, clipboard, parcel). 1 role (the DJ) needs a new outfit model.
- **What already exists to build on:** five rigged bodies (`ubc` male and female with hair, `vip_suit`, `guard_suit`, `nathan`; `peter` is the player and stays unique), skin, shirt, trouser and hat colour tinting, five motion clips (idle, walk, formal walk, jog, sprint), a sit pose, the police officer setup (guard_suit + pistol), and from the immersion pack the cardboard boxes, pallet, fishing rod and pug.
- **New motions most roles share:** talk gesture, lean on a counter, hand over an item, hands up (robbery), cower, crouch with a wrench, wave someone in, typing, carry a box. The five clips came from Quaternius's free (CC0) Universal Animation Library, so check that library first for these before making new ones.
- **Priority:** P1 = needed for Will's 5-minute drive (8 roles), P2 = makes the main loop feel alive (20), P3 = atmosphere (26).

### Top priority for the 5-minute drive (Hot Cargo, garage, police)

- **Dispatcher / cargo contact** (Downtown, Delivery pickups on the plaza (Express to Midtown, Hot Cargo to Harbor, Express to Marina, Plaza to Motorsport Parts)): beside each pickup marker, leaning on a parked van. Body: reuse a body + new prop or outfit piece, ubc body tinted work jacket + new cardboard parcel prop (boxes prop already in the immersion pack).
- **Mechanic** (Downtown, Voltwerks Underground Speed Shop): one under the lift, one at the tool bench. Body: reuse a body + new prop or outfit piece, ubc tinted overalls + new wrench and rag props.
- **Desk sergeant** (Civic and Old Town, Civic Police Precinct): behind the front desk. Body: reuse a body (colour only), guard_suit (police body, already in the game).
- **Officers on foot outside** (Civic and Old Town, Civic Police Precinct): front steps and car park, walking short loops. Body: reuse a body (colour only), Existing police officer (guard_suit + pistol), already in the game.
- **Cargo contact** (Civic and Old Town, Hot Cargo pickup (Civic -> Airfield)): by the pickup marker near the precinct. Body: reuse a body + new prop or outfit piece, Same as the Downtown dispatcher.
- **Cargo receiver** (Harbor and Industrial, Hot Cargo drop-off (Downtown -> Harbor)): at the warehouse loading bay marker. Body: reuse a body + new prop or outfit piece, Dock worker body.
- **Mechanic** (Harbor and Industrial, Apex Syndicate Speed Shop): lift bay and tyre wall. Body: reuse a body + new prop or outfit piece, ubc tinted overalls + wrench prop.
- **Cargo pilot / receiver** (Airfield, Hot Cargo drop-off (Civic -> Airfield) and Midnight Run drop-off): by the cargo plane at the drop-off marker. Body: reuse a body + new prop or outfit piece, ubc tinted pilot shirt + cap.

Build order suggestion: one shared **cargo contact** (reused at all six job pickups and drop-offs), one shared **mechanic** (all five speed shops and four pit stops), then the **desk sergeant** and **officers outside the precinct**, then one shared **counter clerk** (diner, corner market, gas stations and stores). Those four setups cover most people on the list.

Columns: **Count** is people at that place. **Body**: Reuse = an existing body with new colours; Reuse + prop = existing body plus a new prop or outfit piece; New = new model. **Exists** says what the game has at that place today.

## Downtown

District centre (0, 0). Four of the six delivery jobs start on the plaza here. Only one job is offered at a time, so one contact can walk to whichever pickup is active.

### Delivery pickups on the plaza (Express to Midtown, Hot Cargo to Harbor, Express to Marina, Plaza to Motorsport Parts)

Exists: Jobs exist (marker only, no person).

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Dispatcher / cargo contact | 1 | Beside each pickup marker, leaning on a parked van | Hands over the package and the deadline: "Harbor, ninety-five seconds, don't scratch it." Hot Cargo version looks over their shoulder and says the police are watching. | Idle, talk gesture, hand over box, point the way | Reuse + prop: ubc body tinted work jacket + new cardboard parcel prop (boxes prop already in the immersion pack) | P1 |

### Metro Reserve Bank

Exists: Building exists; bank vault action is defined in code but no interaction point is placed yet.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Bank teller | 2 | Behind the counter windows | Greets: "Next, please." Ducks behind the counter during a robbery. | Idle behind counter, typing, cower | Reuse: vip_suit tinted lighter | P3 |
| Security guard | 1 | By the vault door | Tells you to keep moving; draws a pistol if you rob the vault. | Idle stand, look around, aim | Reuse: guard_suit (same as police) recoloured grey | P3 |
| Bank manager | 1 | Office behind the tellers | Walks between desk and vault. | Walk formal, sit | Reuse: vip_suit | P3 |

### Central Ramp Garage (parking)

Exists: Building exists, no interaction.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Booth attendant | 1 | Ticket booth at the entrance ramp | Waves cars in, reads a paper. | Sit, wave | Reuse: ubc tinted uniform | P3 |

### Voltwerks Underground Speed Shop

Exists: Speed shop exists (mod menu); no staff.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Mechanic | 2 | One under the lift, one at the tool bench | "What are we doing to her today?" when you pull in; a wrench sound loop on the bench. | Crouch with wrench, idle with rag, thumbs up when you drive out | Reuse + prop: ubc tinted overalls + new wrench and rag props | P1 |
| Shop owner at the counter | 1 | Front desk beside the mod menu spot | Names the upgrade you bought; jokes about your driving. | Lean on counter, talk gesture | Reuse: nathan | P2 |

### Street vendor cart (Immersion list, new)

Exists: Not built yet.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Hot dog / coffee vendor | 1 | Plaza corner by the cart | Calls out: "Hot dogs, coffee!"; sells a snack that heals. | Idle, flip food, hand over | Reuse + prop: ubc tinted + new apron and cart prop | P3 |

## Midtown

Centre (0, -360). The Express job from downtown drops off here.

### 24/7 Corner Market

Exists: Browse and rob register actions exist; no clerk.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Store clerk | 1 | Behind the register | "Find everything okay?" When robbed: hands up, "Take it, take it!", then hides behind the counter. Hits the alarm, which the police code already treats as a 2.5 s alarm call. | Idle behind counter, scan item, hands up, cower | Reuse: ubc tinted shop polo | P2 |

### Starlight City Diner

Exists: Order meal (heal) action exists; no staff.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Server at the counter | 1 | Behind the counter where you order | Takes the order: "Coffee's fresh." Carries plates to booths. | Idle, walk with tray, talk gesture | Reuse + prop: ubc female tinted + new tray prop | P2 |
| Cook | 1 | Through the kitchen hatch | Rings the order bell. | Idle cooking loop | Reuse + prop: ubc tinted white + new chef hat | P3 |
| Diner customers | 3 | Seated in booths and at the counter | Eat and chat; leave if shots are fired. | Sit (exists), eat gesture | Reuse: Any civilian body (existing pedestrian mix) | P3 |

### Express drop-off (Downtown -> Midtown)

Exists: Job exists, no person.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Package receiver | 1 | At the drop-off marker | Signs for the package: "About time." | Idle, take box | Reuse: vip_suit office worker | P2 |

## Arts and Neon Strip

Centre (340, -180).

### Pulse Neon Lounge

Exists: DJ booth action exists; no people.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| DJ | 1 | In the DJ booth | Nods to the beat; shouts out the player when they use the booth. | DJ loop (hands on decks), head nod | New: New outfit (headphones, jacket); could start as ubc tinted + headphones prop | P3 |
| Bartender | 1 | Behind the bar | Pours drinks, wipes the bar. | Wipe counter, pour | Reuse: vip_suit tinted black | P3 |
| Bouncer | 1 | At the front door | Stops you after dark if wanted: "Not tonight." | Arms crossed idle, block door | Reuse: guard_suit tinted black | P3 |
| Club-goers and night queue (Immersion list) | 6 | Dance floor, and a queue outside after dark | Dance; queue chats and checks phones. | Dance loop, idle phone | Reuse: Existing civilian bodies | P3 |

### Kurogane Drift Speed Shop

Exists: Speed shop exists; no staff.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Mechanic / tuner | 2 | Lift bay and laptop tuning stand | Drift-shop talk: "She'll slide all day now." | Crouch with wrench, typing on laptop, thumbs up | Reuse + prop: ubc tinted overalls + wrench / laptop props | P2 |

### Afterhours Neon Liquor (roadside store)

Exists: Hold-up action exists; no clerk.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Night clerk | 1 | Behind the register | Bored late-night greeting; hands up on a hold-up. | Idle counter, hands up, cower | Reuse: ubc tinted | P2 |

## Civic and Old Town

Centre (340, 200). Hot Cargo to the Airfield starts next to the precinct.

### Civic Police Precinct

Exists: Desk action (clear wanted) exists; officers only appear when you are wanted.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Desk sergeant | 1 | Behind the front desk | Takes the fine when you clear your wanted level: "Pay up and stay out of trouble." | Sit at desk, typing, talk gesture | Reuse: guard_suit (police body, already in the game) | P1 |
| Officers on foot outside | 2 | Front steps and car park, walking short loops | Radio chatter; watch the street. With the new witness rules they report a crime they see at once. | Walk, idle, radio gesture | Reuse: Existing police officer (guard_suit + pistol), already in the game | P1 |
| Parked patrol car crew | 1 | Leaning on a cruiser in the car park | Drinks coffee; jumps in if a chase starts nearby. | Lean idle, enter car | Reuse: Existing police officer | P2 |

### Hot Cargo pickup (Civic -> Airfield)

Exists: Job exists, no person.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Cargo contact | 1 | By the pickup marker near the precinct | Nervous handover: "Cops are right there, go easy." | Idle, look around, hand over box | Reuse + prop: Same as the Downtown dispatcher | P1 |

### Ironclad Armory — East

Exists: Browse action exists; no dealer.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Gun dealer | 1 | Behind the glass counter | "Look, don't touch." Names the gun you are looking at. | Lean on counter, hand over weapon | Reuse: nathan or ubc tinted | P2 |
| Store security | 1 | By the door | Watches you; reacts if you draw a weapon. | Arms crossed idle, aim | Reuse: guard_suit recoloured | P3 |

### Old Town market stalls (Immersion list, new)

Exists: Not built yet.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Stall vendors | 3 | Weekend fruit and fish stalls on the square | Call out prices; pack up at dusk. | Idle, hand over, pack box | Reuse + prop: ubc tinted + apron prop | P3 |

## Harbor and Industrial

Centre (-50, 440). Hot Cargo from Downtown ends here.

### Harbor Freight Warehouse

Exists: Freight manifest (heist hook) action exists; no people.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Warehouse foreman | 1 | At the manifest desk | Hands over or guards the manifest: "That's not your paperwork." | Idle with clipboard, point, talk | Reuse + prop: ubc tinted + hi-vis vest, hard hat and clipboard props | P2 |
| Dock workers | 3 | Moving between pallets and containers | Carry boxes, shout warnings near forklifts. | Carry box walk, idle | Reuse + prop: ubc tinted + hi-vis vest and hard hat | P3 |
| Forklift driver (Immersion list) | 1 | Seated on a forklift on a fixed path | Reversing beeps; stops if you block the path. | Sit (exists) | Reuse + prop: Dock worker body + new forklift model | P3 |

### Hot Cargo drop-off (Downtown -> Harbor)

Exists: Job exists, no person.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Cargo receiver | 1 | At the warehouse loading bay marker | Pays you: "Clean run. Here's your cut." | Idle, take box, count cash | Reuse + prop: Dock worker body | P1 |

### Apex Syndicate Speed Shop

Exists: Mod vehicle action exists (the one speed shop with a placed interaction); no staff.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Mechanic | 2 | Lift bay and tyre wall | Same mechanic lines as the other speed shops, with Apex crew style. | Crouch with wrench, rag idle, thumbs up | Reuse + prop: ubc tinted overalls + wrench prop | P1 |
| Shop owner | 1 | Office door by the mod spot | Greets returning customers by their car. | Lean, talk gesture | Reuse: vip_suit | P2 |

### Dockworker Diesel & Gas (roadside)

Exists: See roadside stops below.

Staff are listed under Roadside stops.

## Marina and beach

Centre (440, 520). Express from Downtown ends here and the Midnight Run starts here.

### Marina and Boat Docks

Exists: Place exists, no interaction.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Dockmaster | 1 | Office hut at the head of the pier | Waves boats in; future boat rental. | Idle, wave, point | Reuse + prop: ubc tinted + cap | P3 |
| Fishermen | 2 | End of the pier | Fish, chat; fishing rod prop already in the immersion pack. | Sit (exists), cast | Reuse: Civilian bodies + existing fishing rod prop | P3 |

### Express drop-off and Midnight Run pickup

Exists: Jobs exist, no person.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Marina contact | 1 | Parking lot by the docks | Receives the Express parcel; hands over the Midnight Run cargo after dark. | Idle, hand over box | Reuse + prop: Same as the dispatcher | P2 |

## Suburbs East

Centre (640, -80). Eastside Park Plaza.

### Eastside Park Plaza

Exists: Place exists; ordinary pedestrians already walk here.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Joggers and dog walkers | 3 | Park paths | Jog laps; dog walker uses the pug from the immersion pack. | Jog (exists), walk (exists) | Reuse: Existing pedestrians; pug already in the game | P3 |

## Estates West

Centre (-560, -60). Safehouse, a speed shop and a gun store.

### Hillside Safehouse Villa

Exists: Place exists.

No NPC needed here.

### Veloce Corsa Speed Shop

Exists: Speed shop exists; no staff.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Mechanic | 1 | Lift bay | Italian supercar specialist lines. | Crouch with wrench, thumbs up | Reuse + prop: ubc tinted overalls + wrench | P2 |
| Sales host | 1 | Showroom floor | "Only the finest here." | Idle formal, talk gesture | Reuse: vip_suit | P3 |

### Ironclad Armory — West

Exists: Browse action exists; no dealer.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Gun dealer | 1 | Behind the counter | Same as the East store. | Lean on counter, hand over weapon | Reuse: nathan or ubc tinted | P2 |

## Highlands

Centre (-520, -540).

### Emerald Highlands Overlook

Exists: Place exists.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Tourists with cameras | 2 | At the viewpoint rail | Take photos, point at the view. | Idle, photo gesture | Reuse: Civilian bodies + camera prop (new) | P3 |

## Airfield

Centre (-560, 460). Hot Cargo from Civic and the Midnight Run end here.

### Horizon Airfield Hangar

Exists: Flight ops console action exists; no staff.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Flight ops controller | 1 | At the console | Clears you for take-off: "Runway's yours." | Sit, typing, headset talk | Reuse + prop: ubc tinted + headset prop | P2 |
| Ground crew marshaller | 1 | On the apron in front of the hangar | Waves aircraft out with light wands. | Marshalling wave loop | Reuse + prop: ubc tinted + hi-vis vest and wands | P3 |
| Aircraft mechanic | 1 | Under the parked plane | Works on the engine. | Crouch with wrench | Reuse + prop: Mechanic body | P3 |

### Hot Cargo drop-off (Civic -> Airfield) and Midnight Run drop-off

Exists: Jobs exist, no person.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Cargo pilot / receiver | 1 | By the cargo plane at the drop-off marker | Takes the cargo: "Wheels up in five, nice work." | Idle, take box, wave | Reuse + prop: ubc tinted pilot shirt + cap | P1 |

### Motorsport Parts drop-off (Plaza -> Motorsport Parts, at -460, 215)

Exists: Job exists, no person.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Parts counter receiver | 1 | At the drop-off marker | Signs for the parts: "Right on time." | Idle, take box | Reuse + prop: Mechanic body | P2 |

### Redline Outlaws Speed Shop

Exists: Speed shop exists; no staff.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Mechanic | 2 | Lift bay and engine stand | Street racer crew lines. | Crouch with wrench, thumbs up | Reuse + prop: ubc tinted overalls + wrench | P2 |

### Runway Approach Pit Stop (roadside)

Exists: See roadside stops below.

Staff are listed under Roadside stops.

## Roadside stops (16 around the island)

Each stop type uses the same staff, so one setup covers all of them.

### Gas stations x5: Northgate Fuel & Mart, Highlands Overlook Gas, Bridgeview River Gas, Dockworker Diesel & Gas, Eastgate Highway Fuel

Exists: Fuel, snacks and rob register actions exist at each; no staff.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Mini-mart cashier (one per station) | 5 | Behind the mini-mart register | "Pump three? That'll be it." Hands up on a hold-up. | Idle counter, hands up, cower | Reuse: ubc tinted station shirt | P2 |
| Pump attendant (optional, one per station) | 5 | Under the fuel canopy | Waves you to a pump; washes the windscreen while you fill up. | Wave, wipe | Reuse + prop: ubc tinted + cap | P3 |

### Pit stops x4: Summit Foothill, Runway Approach, Crossroads Service Bay, East Bluff Rest & Repair

Exists: Full repair and first-aid actions exist at each; no staff.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Pit mechanic (one per stop) | 4 | Repair bay | Rolls out on a creeper while you repair: "Good as new." | Crouch with wrench, thumbs up | Reuse + prop: Mechanic body (overalls tint + wrench) | P2 |

### Car washes x3: Canyon Dust Jet Wash, Salt-Spray Auto Wash, Parkway Foam & Shine

Exists: Drive-thru wash action exists (repair, -1 star); no staff.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Wash attendant (one per wash) | 3 | At the wash entrance | Waves you into the wash; points you out the other side. | Wave in, point | Reuse + prop: ubc tinted + hi-vis vest | P2 |

### Stores x4: Westgate Liquor & Lotto, Southside Cash & Pawn, Tidewater QuickStop, Afterhours Neon Liquor (listed under Arts)

Exists: Hold-up action exists at each; no clerk.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Store clerk (Westgate, Tidewater) | 2 | Behind the register | Same as the Midtown clerk. | Idle counter, hands up, cower | Reuse: ubc tinted | P2 |
| Pawn broker (Southside Cash & Pawn) | 1 | Behind a caged counter | Haggles: "I'll give you half." | Lean on counter, count cash, hands up | Reuse: nathan | P3 |

## Coastal landmarks

Ten scenic spots on the coast spurs; two have actions.

### Mystery Stilted Pier snack stand

Exists: Snack (heal) action exists; no vendor.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Snack stand vendor | 1 | Inside the stand | Sells snacks: "Best fries on the coast." | Idle counter, hand over | Reuse + prop: ubc tinted + apron | P3 |

### Smuggler's Echo Grotto stash

Exists: Loot stash action exists; nobody guards it.

| Role | Count | Where they stand | What they do and say | Motions | Body | Priority |
|---|---|---|---|---|---|---|
| Smuggler guards | 2 | At the cave mouth | Warn you off, then shoot if you take the stash. | Idle armed, aim | Reuse: guard_suit recoloured dark + existing pistol | P3 |

## Not people, but needed with them

- **Props:** parcel box (exists in the immersion pack), wrench, rag, clipboard, tray, laptop, headset, light wands, camera, hi-vis vest, hard hat, cap, apron, chef hat, DJ headphones, forklift, food cart.
- **Voices:** two or three short lines per role (greeting, the action line, a reaction to a crime). Following SOUND_LIST.md, each line plays from the person and only nearby.
- **Reactions with the new police code:** clerks and gas cashiers hit the alarm when robbed (the store alarm already calls the police after 2.5 s); any staff member who sees a crime counts as a civilian witness; staff should duck or flee with the existing pedestrian panic rules instead of standing still.
