class_name VehicleNames
## The one list of what every car, bike, boat and plane is called in the game: menus, the speed shop,
## "Enter ...", the driving display, radio and mission lines all read it here. The ids, the files and
## the saves keep the old names, so nothing else has to change when a name does.
## Parodies only: no real maker's name and no model number (tests/vehicle_names_audit).

const OF := { # id: [name, the line under it]
	"reheat_88": ["Reheat Eighty-Eight", "The past is catching up."],
	"four_sight": ["Four Sight", "Four lights. No hindsight."],
	"pocket_mustard": ["Pocket Mustard", "Small hatch. Extra bite."],
	"rattle_cage": ["Rattle Cage", "Doors sold separately."],
	"fender_blender": ["Fender Blender", "The fan belt is the least of your worries."],
	"lime_and_punishment": ["Lime and Punishment", "When life hands you limes, find a dune."],
	"passenger_compact": ["Puddle Pip", "Small enough to park in the puddle."],
	"passenger_hatchback": ["Puddle Skip", "The rear door is the best door."],
	"passenger_sedan": ["Parcel Borough", "A sensible place to spend your commute."],
	"passenger_wagon": ["Parcel Longbox", "The whole family fits. Allegedly."],
	"passenger_minivan": ["Parcel Schoolrun", "Cup holders for the entire class."],
	"passenger_coupe": ["Rook Velvet", "Two doors and an expensive opinion."],
	"passenger_sport": ["Rook Fuse", "A short fuse on a long road."],
	"passenger_suv": ["Boulder Bluff", "Built for the school pickup line."],
	"passenger_offroad": ["Boulder Scramble", "The scenic route is a suggestion."],
	"passenger_pickup": ["Boulder Loadout", "The bed has more miles than the cab."],
	"ferrari_f40": ["Ferrocci Flashfry", "Hot enough to toast the toll ticket."],
	"mclaren_elva": ["McLoaner Open Tab", "No roof. The bill keeps climbing."],
	"ghs_sports_car": ["Ghasper Hot Ghost", "An apparition with a loud exhaust."],
	"audi_r8_v10": ["Outtie Overdraft", "Four rings. All of them the bank."],
	"lamborghini_countach": ["Lamborrowini Can't Touch", "Doors go up. So does the rent."],
	"toyota_hilux": ["Toyoughta Haul-It", "Survived a flood, a fire and two owners."],
	"bmw_e34": ["B.M. Trouble-U Lowlife", "Scrapes on paint, lines and small coins."],
	"bmw_e36_m3": ["B.M. Trouble-U No Signal", "Turn signals sold separately."],
	"bmw_m3_e30": ["B.M. Trouble-U Boxtop", "Your uncle had one. He still talks about it."],
	"toyota_celica": ["Toyoughta Celery", "Mostly water. Good for you."],
	"porsche_911_930": ["Poorsche Widowbaker", "Lift off in a corner and find out."],
	"porsche_911_carrera_4s": ["Poorsche Carrotera", "You'll be poor in a very nice seat."],
	"mclaren_f1_1993": ["McLoaner Center Seat", "Two friends. No armrests."],
	"mercedes_maybach_2022": ["Merciless Maybe-Back", "The driver might come back for you."],
	"oldsmobile_cutlass_71": ["Oldsmoldy Gutless Supreme", "Big engine. Bigger ashtray."],
	"police_crown_vic": ["Crown Victim", "Now with working handles in the back."],
	"tesla_model_3": ["Testla Model Beta", "Drives itself. Mostly into things."],
	"toyota_ae86": ["Toyoughta Tofu Express", "Don't spill the water."],
	"gmc_motorhome": ["GeeZzz Rest-In-Place", "Sleeps six. Turns for none."],
	"town_bus": ["Metro Eventually", "The next one is right behind it."],
	"motorcycle_sport": ["Kawasorry Ninjury", "Zero to sorry in three seconds."],
	"spy_hypersport": ["Dukaputti Hyperspill", "Handmade. Hand-repaired."],
	"jawa_custom_bike": ["Java Decaf Custom", "Looks fast. Sleeps fine."],
	"motorcycle_street": ["Yamahaha Street", "It laughs at every pothole."],
	"scooter": ["Vexpa Buzzkill", "Top speed: embarrassing."],
	"merc_hovercar": ["Merciless Overhead", "No roads, no potholes, no brakes."],
	"global_6000_jet": ["Bombed-Ear Global Warmer", "Skips traffic. Skips winter too."],
	"prop_plane": ["Cessnope Tax Write-Off", "It's for the business."],
	"f22_raptor": ["Lockjaw Rapture", "Invisible until the bill comes."],
	"supermarine_spitfire": ["Supermarinate Spitwad", "Older than the airport."],
	"boat_fishing": ["Boston Failer", "Floats on most days."],
	"boat_fishing_ship": ["The Codfather", "Makes you an offer. It's cod."],
	"boat_old_rowboat": ["Unsinkable II", "Don't ask about the first one."],
	"speedboat": ["Bayliability", "Fast enough to regret it at sea."],
	"jetski": ["Sea-Don't", "The rental waiver is nine pages."],
	"submarine": ["Subpar Mini-Sub", "Goes down easily."],
	"helicopter": ["Sickorsky Slack Hawk", "Chops the air. And hats."],
	"airliner_787": ["Boing Screamliner", "Lands with a boing."],
}


static func of(id: String, otherwise := "") -> String:
	return str(OF[id][0]) if OF.has(id) else otherwise


static func line(id: String) -> String:
	return str(OF[id][1]) if OF.has(id) else ""
