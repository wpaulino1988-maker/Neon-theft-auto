# Neon Theft Auto | Approved direction

[Work register](../../MASTER_PLAN.md) · [Validation](../testing/team.md)

Use this document for design intent. Examples, proposed targets and unverified measurements are planning references. Assign work only in the register.

## Phase 4 • Verify faults and improve collisions

**Proposed order.** Check for newer evidence before running the two pending road checks. Group actual problem sites, confirm the Highlands approach stays open and review road crests against the current code. The old 32-count target is obsolete. The [current audit](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/tests/road_surface_audit.gd#L50) records three as its limit. Confirm actual findings before assigning repairs.

**Independent fixes.** Check misplaced vegetation clearings against the final landmark positions. Reproduce the pedestrian drift and blocked parking exit. Distinguish driver steering errors from road geometry. Check for existing weapon models under alternate paths before replacing anything. Keep the duplicate performance task under one ID.

**Use realistic selective destruction.** Extend the [existing movable prop system](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/core/world/knockable_prop_3d.gd). Loose signs and furniture move, fragile fences break under suitable impacts and damaged hydrants spray water. Heavy structures and protective guardrails stay solid. Limit debris and reset displaced props out of view. Keep collision and traversable routes consistent across all four graphics levels.

**Completion evidence.** Try a representative street and picnic area before expanding. Check walking clearance, low-speed contact, a faster impact and returning after the area unloads. Confirm no duplicate props or invisible barriers remain, and compare the cost on Low.

## Phase 5 • Loading, streaming and performance

**Measure first.** Keep the existing Low results as evidence for the conditions tested. Identify frame caps and separate CPU time, GPU time and waiting. Time startup through the first controllable frame. Treat the [branch’s 28 seconds](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/docs/master-plan/02-speed.md) as historical until verified.

**Proposed loading target.** Aim for repeat loads within 10 seconds without slowing the first launch. Cache only expensive, repeatable world data. Compare road points, ground heights and object locations with an uncached build. Rebuild stale or damaged data automatically. Use a separate disposable test profile per run with only the generated test cache copied for a warm load.

**Proposed driving target.** Count frames longer than 33 ms on a fixed ten-minute Low drive after the first minute. Investigate each cluster and aim for zero. Measure first appearances, fast district crossings and destruction effects. Prioritize the largest measured costs. Keep the five-site Low check separate from the storm chase and extreme Ultra measurements.

**Full cinematic benchmark for players and developers.** Offer a repeatable automated tour from the graphics menu with hardware details, performance results and reports saved locally. Use the same measurement code as the developer checks. Show the preset, output resolution, render scale, average FPS, 1% lows and frame times. Flag unavailable counters and incomplete runs. Keep results private.

**Proposed route and checks.** Travel from the coast at sunrise through busy Downtown, a police chase, a Highlands flyover, a storm at night and the Edge. Keep campaign reveals out of the tour. Fix the camera path, timing, weather and activity per scene. Test cancellation as well as completion. Restore the player’s settings and leave both modes’ saves untouched.

## Phase 6 • Polish the first ten minutes and the world

**Start with existing work.** Use one focused playtest route for the owner to review completed areas. Record problems against existing task IDs where possible. Keep vehicle handling unchanged until the owner has driven the current vehicles. Preserve the established realistic visual direction across all four presets.

**Proposed polish passes.** Check character movement, repeated faces, district sounds and lighting at representative times. Review prompts, menus and signage for clarity and the game’s dry humor. Prioritize recurring issues players can see or hear. Compare each change with the original evidence.

**Teach through play with optional guidance.** Let players move immediately in Free Roam. Show brief prompts when an action first becomes relevant and let players turn them off. Introduce Story Mode controls through Kit’s birthday errand and later missions. Keep controls available in the menu, skip lessons on returning saves and let players explore without mandatory training.

## Phase 7 • Make the first chapter playable

**Proposed order.** Prove the two save modes stay separate. Then build the smallest complete mission, Pancakes, from the Hillside safehouse to the market and back. Test optional prompts, abandoning the errand and resuming. Follow with Three Parcels and Last Chance. Have the owner play all three before building later chapters.

**Reuse existing systems.** Give the story one owner for mission progress, objectives and branching choices. Use existing movement, delivery, rescue and HUD systems. Keep ordinary jobs and story deliveries from competing for one objective. Preserve the player’s previous waypoint unless the player replaces it. Award each story reward once.

**Automatic checkpoints and manual saves.** Save after meaningful objectives. On a manual save, retain completed objectives, discoveries and decisions, and resume the active mission from the latest safe checkpoint. Players can restart the mission instead. In Three Parcels, saving after the second delivery resumes at the third. This replaces the [draft’s restart rule](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/docs/master-plan/05-missions.md#task-m1-the-director-and-its-data).

**Proposed recovery behavior.** If Kit fails a chase or loses a vehicle, restore the required mission setup at the checkpoint. Abandoning a mission clears temporary objectives and characters. Restarting preserves permanent rewards and prevents duplicate payouts.

**Proposed check.** Exit after parcel two, load Story Mode and finish the mission. Confirm the correct objective, one reward and one copy of each mission character. Test an explicit restart separately. Confirm Free Roam saves remain unchanged.

## Phase 8 • Later chapters and permanent endings

**Proposed sequence.** After the owner’s review of chapter one, expand one chapter at a time. Introduce the Backup and Steve’s collection in chapter two, Mayday in chapter three, Pips’ missing memories in chapter four and the island’s origin in chapter five. Use chapter six for the final missions. Map each unlock to an earlier action before writing dependent scenes.

**One permanent ending per playthrough.** Keep the selected outcome and let players explore afterward. A different ending requires a new campaign. This avoids maintaining a second save history and restoring alternate world states.

**Protect the final choice.** Explain when a decision becomes permanent. Let players back out before committing. Keep the outcome across manual saves, autosaves, reloads and mission retries. For example, completing Lost and Found keeps Steve’s memory counter available. Starting a new campaign requires a clear warning before replacing story progress. Free Roam remains separate.

## Phase 9 • Private Windows build for invited players

**Current state.** The [export settings](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/export_presets.cfg) include Windows and Android. The project’s current testing targets Windows. A preset alone does not establish that a build works.

**Build for the owner, friends and selected testers.** Package the Windows game with its runtime assets. Keep private working files, secrets, personal data and development tools outside the package. Record the code revision, asset versions, build number, known issues and recovery steps. Confirm which [asset permissions](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/docs/master-plan/03-polish.md#p8-ready-for-someone-elses-computer) remain unresolved before preparing a build for others.

**Completion evidence.** Test on a clean Windows environment without Godot, the development folders or Drive. Verify startup, input, an ordinary drive, both save modes, benchmark completion and cancellation, and loading a save after an update. Preserve the last working build. Report untested hardware and missing permissions. The owner chooses recipients and separately authorizes any distribution.

## Story direction

**Neon Theft Auto is the game. Sixteen Again is the Story Mode campaign.** Keep Neon City as the setting. Use the [draft’s names](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/docs/master-plan/04-story.md) for planning, artwork and dialogue. The company is Evermild and its AI is MINDER. The working cast includes Kit, Pips, Uncle Mayday, the Backup, Just Steve, Twitchy Whiskers (T-Whisk), Mr. Fenn and Officer Moss.

**Keep the family mystery and substantially improve the story and missions.** A corporation sells an artificial island where its AI keeps a sixteen-year-old’s birthday repeating. The player is a copy created for a father who could not let go. The pilot who offers to help is the original protagonist, now 47. The owner and the Lead Dev will develop this premise together.

**Creative proposal.** Let players notice Evermild’s slogan “Nothing’s wrong” in everyday places and discover contradictions while exploring. MINDER protects Kit by preventing change. Show what that costs through Kit’s friendship with Pips. Keep the Edge funny and every fall survivable.

**Proposed first chapter.** After the agreed fixes and performance work, offer three optional missions. A stranger in Dad’s jacket sends Kit on an errand. Three delivery customers repeat the same line. A fourth label leads to the Edge, where the rescue receipt hints that Kit has done this before. Keep free play available and wait for the owner’s playtest before developing chapter two.

**The receipt needs a story clue.** The [current bill](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/core/ui/edge_bill_card.gd#L16) already says “Frequent faller” after the first rescue. A player may have fallen before starting the story. A story-only line showing a prior rescue at the same time on the same birthday would work for both new and existing saves. Preserve the real fee and fall count.

**Banana 3 is approved for selected story artwork.** Use it where an image helps tell the story. The [art handoff](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/HANDOFF.md#L24) records an existing workflow for local originals, references and backups. Direct access from the lead workspace is unconfirmed.

**Proposed first use.** Keep a framed birthday photograph in the Hillside kitchen. On a later visit, only Dad’s face has changed. Reuse the same background and pose so players can spot the difference. Keep any essential clues available in dialogue too. Render dates, receipt amounts and other exact text in Godot.

## Story Mode and Free Roam

**Keep the modes separate.** Free Roam retains the adult character, all three existing saves and current progress. Story Mode follows Kit in a dedicated save. Players can explore freely between missions. Both modes use the same island and gameplay systems. Money, upgrades, mission progress and story changes stay with the save that earned them.

**Protect existing saves.** The [save system](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/core/autoload/save_system.gd#L33-L34) maps any slot above three to slot three. Use a separate story save path. The [startup code](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/core/main.gd#L158-L168) currently resumes the latest slot. Each mode needs to resume its own progress, including after an autosave or exit.

**Acceptance check.** In a fresh test profile, populate all three Free Roam slots with distinct progress. Start Story Mode, earn money, save, exit and resume. Confirm that all three original files are unchanged. Return to Free Roam and verify its character and progress. Check the reverse direction too.

**Kit is a sixteen-year-old boy.** He has a distinct appearance, personality and voice. Uncle Mayday is his older self. The [current adult character](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/core/player/player_controller.gd#L105-L123) stays in Free Roam.

**Character proposal.** Reuse the animation system where possible. Give Kit and Mayday the same unconscious habit of tapping a rhythm on the steering wheel. The Backup has Kit’s face and a tidier version of his clothes.

## Branching endings

**Six major endings replace the [three in the draft](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/docs/master-plan/04-story.md#the-ending).** Relationships, discoveries and earlier decisions unlock different final missions. Players choose among the paths they have earned. Individual character outcomes can vary independently of the main ending. All consequences stay in Story Mode.

**Give the cat and the fishing shop owner a shared ending.** The characters are [Twitchy Whiskers, or T-Whisk, and Just Steve](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/docs/superpowers/specs/2026-12-25-fish-broker-cat-design.md). Steve runs Knot My Boat at the South Beach jetty. T-Whisk has a voice role. His full fish market is still a separate proposal.

**Proposed locations for the six endings.** Give players two possible paths at each of three places. Show the differences through the characters and the island after the finale.

- **Home.** In *Forever Sixteen*, the birthday repeats. In *Room for Two*, Kit helps the Backup choose a name and introduces him to Dad. Tomorrow still repeats, but now there are two places set at breakfast.

- **Airfield.** In *Outside the Sky*, Kit leaves with Mayday. In *The Return Flight*, Kit uses the maintenance records and Mayday’s trust to open a route both ways. Islanders can visit the outside world and come home.

- **Jetty.** In *Seventeen*, Kit and Pips let time move forward for everyone. In *Lost and Found*, Steve and T-Whisk give islanders a way to reclaim memories while the birthday still repeats.

**Proposed setup for Lost and Found.** Steve keeps the strange things Kit fishes up. T-Whisk usually refuses to buy them. When he scans the [Unsinkable Parking Ticket](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/modules/fishing/catches.json) for Kit, his eyepiece shows a different date each time. Steve has been saving objects that survive the reset.

**Proposed payoff.** Pips matches her notes to the dates. Kit can help Steve turn her wall into a lost-and-found counter where people choose which memories they want back. T-Whisk reads each item and Steve returns it to its owner. The first customer is the cat. Steve saved a photograph of the day they met. The next morning he remembers. Keep the clue available through the story even if the player already sold the ticket.

**Proposed example of an independent outcome.** If Kit helps the Backup enter a race under his own name, that name can appear on the race results board even if Kit leaves with Mayday. Keep the player’s choices through save and reload. Test each ending and confirm that changing this one decision changes the board without switching the ending.

## Mission passengers and Pips

**Mission passengers.** The [mission outline](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/docs/master-plan/05-missions.md#the-missions) has Kit driving Mayday from the airfield and helping Dad Number Four hide. The [bike](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/core/vehicles/bike_vehicle.gd#L55) and [car](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/core/vehicles/car_vehicle.gd#L42) scripts track a driver. A visible passenger needs separate seating and animation work.

**Keep other companions specific to missions.** They ride along during designated Story Mode missions, with seating, animations and dialogue. Preserve existing vehicle handling.

**Pips can follow the player in both modes.** Players can invite her to explore or dismiss her outside missions. This works with Kit in Story Mode and the adult character in Free Roam. Keep her availability in Free Roam independent of campaign progress.

**Pips always gets there first.** When invited, she follows on foot and mysteriously meets the player at the destination in both modes, including scripted missions. She never rides as a passenger. In mission 4.1, Kit finds her already at the tunnel. Her impossible arrivals start as a running joke and become a clue to her origin. Dismissing her cancels optional arrivals.

**Proposed checks.** Drive past several stops, exit beside water and then walk onto land. Pips should appear once, on safe ground. Check that dismissing her, reloading or starting a scripted encounter cannot create a duplicate. Free Roam dialogue should avoid spoilers and leave campaign decisions untouched.

## Raised roads

The [road audit](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/tests/road_surface_audit.gd#L224-L256) samples points along both edges. Its recorded limit of 208 counts samples with gaps over 1.2 m. Several samples can describe one stretch. Group the current findings by location before assigning work.

**Match the surroundings.** Blend shallow rural gaps into grassy banks. Use rock faces on mountain roads, concrete or stone retaining walls in built-up areas and supported spans across deep ravines. Preserve bridges, waterways, tunnels, shortcuts and the Highlands bike crossing. Match visible surfaces to collision and check clearance from the road and below.

**Proposed trial.** Compare a short stretch near Southside with a tall scenic approach in the Highlands. The [handoff](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/HANDOFF.md#L275) reports gaps of 2–3 m and up to 14 m respectively. Verify current conditions before choosing the sample sites.

## Four graphics levels

**Low, Medium, High and Ultra must each serve a clear purpose.** the owner wants the range of the original Crysis. Make the full game accessible on modest hardware and make Ultra demanding enough to challenge an RTX 5090. Both game modes use the same levels. Auto selects a level and Ultra remains a manual choice.

**Proposed targets.** Keep output resolution selectable independently of detail. The resolutions below are test conditions. Hardware targets need measurements before they become claims about performance.

- **Low • integrated graphics.** Protect responsive play and readable roads, people and mission clues. Use the existing 1600 × 900 laptop test at 65% internal resolution per axis. Aim for 60 FPS. Preserve the [current thresholds](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/tests/fps_gate.gd#L38-L39) of at least 58 FPS on average and 95% of frames within 20 ms at each of five sites.

- **Medium • mainstream 1080p.** Target 60 FPS on an RTX 3050 class card. Prioritize crisp native rendering, better contact shadows, modest glow, storm fog and more street detail.

- **High • detailed everyday play.** Keep 1080p at 60 FPS on an RTX 3060 class card as the first target. Test 1440p on faster cards. Add reflections, indirect lighting, smoother shadows, richer vegetation and longer views.

- **Ultra • extreme graphics and hardware testing.** Aim beyond what an RTX 5090 can comfortably render at native 4K. There is no minimum FPS requirement for Ultra. Keep High practical for everyday play. Offer optional resolution scaling on Ultra and label scaled results separately. Spend extra rendering time on visible lighting, reflections, volumetric weather, fine geometry and distant detail.

**Preserve what already works.** [Current Ultra](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/core/autoload/graphics_preset_rules.gd#L82-L91) renders at native scale at 1440p and above, although the [menu](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/core/ui/pause_settings_menu.gd#L150) describes 150% scaling across the board. Correct the wording, keep existing saved settings compatible and make each step visible at a matched resolution.

**Proposed benchmark.** Keep the five existing Low checks. Add a repeatable wet Downtown drive and a fast Highlands flyover to catch visible objects appearing late and hitches. [District props](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/core/world/district_chunk_3d.gd#L253-L278) currently start loading at 220 m on every tier. The [stationary benchmark](https://github.com/wpaulino1988-maker/Neon-theft-auto/blob/a0e3741/tests/fps_gate.gd#L47-L59) waits five seconds before measuring at each site, so it can miss this work.

**Evidence for Ultra.** Compare matched views at the same resolution, time and weather across all four levels. Keep controls, physics, mission clues and routes consistent. Measure Ultra on a real RTX 5090 at 3840 × 2160, 100% render scale, with uncapped frames and frame generation off. Confirm all scenes and assets loaded. Record GPU and CPU frame times, slow frames, hitches and video memory. Require a visible improvement for each added cost. Treat stalls, crashes and memory leaks as defects at every level.

**Hardware limits.** The local adapter reports AMD Radeon Graphics. Ultra’s performance on a 5090 remains unverified. Keep uncapped results separate from capped measurements or estimates.
