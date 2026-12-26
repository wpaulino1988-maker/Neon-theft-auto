class_name VoiceRoleCatalog
extends RefCounted
## Central registry mapping all 54 NPC roles from docs/NPC_LIST.md into 8 Voice AI archetypes.
## Keeps VoiceNpcModule decoupled from 3D rigs/prefabs: any Node3D in group "voice_npc"
## (or "voice_npc_speakers") with meta/property "voice_role" or "npc_role" resolves here.

const GROUP_UNIVERSAL := &"voice_npc"
const GROUP_LEGACY := &"voice_npc_speakers"

## Role ID -> {archetype, display_name, voice_id, patience}
const ROLES: Dictionary = {
	# --- Police & Precinct (P1/P2) ---
	"cop": {"archetype": "cop", "display_name": "NCPD Officer", "voice_id": "am_adam", "patience": 3},
	"precinct_officer": {"archetype": "cop", "display_name": "NCPD Officer", "voice_id": "am_adam", "patience": 3},
	"patrol_crew": {"archetype": "cop", "display_name": "Patrol Officer", "voice_id": "am_adam", "patience": 3},
	"desk_sergeant": {"archetype": "desk_sergeant", "display_name": "Desk Sergeant", "voice_id": "am_adam", "patience": 3},
	"precinct_desk": {"archetype": "desk_sergeant", "display_name": "Desk Sergeant", "voice_id": "am_adam", "patience": 3},

	# --- Delivery & Cargo Jobs (P1/P2) ---
	"cargo_contact": {"archetype": "cargo_contact", "display_name": "Cargo Contact", "voice_id": "am_liam", "patience": 4},
	"dispatcher": {"archetype": "cargo_contact", "display_name": "Cargo Dispatcher", "voice_id": "am_liam", "patience": 4},
	"cargo_receiver": {"archetype": "cargo_contact", "display_name": "Cargo Receiver", "voice_id": "am_michael", "patience": 4},
	"cargo_pilot": {"archetype": "cargo_contact", "display_name": "Cargo Pilot", "voice_id": "af_bella", "patience": 4},
	"package_receiver": {"archetype": "cargo_contact", "display_name": "Package Receiver", "voice_id": "af_sarah", "patience": 4},
	"marina_contact": {"archetype": "cargo_contact", "display_name": "Marina Contact", "voice_id": "am_liam", "patience": 4},
	"parts_receiver": {"archetype": "cargo_contact", "display_name": "Parts Receiver", "voice_id": "am_michael", "patience": 4},

	# --- Mechanics & Speed Shops (P1/P2) ---
	"mechanic": {"archetype": "mechanic", "display_name": "Shop Mechanic", "voice_id": "am_michael", "patience": 4},
	"tuner": {"archetype": "mechanic", "display_name": "Drift Tuner", "voice_id": "am_liam", "patience": 4},
	"pit_mechanic": {"archetype": "mechanic", "display_name": "Pit Mechanic", "voice_id": "am_michael", "patience": 4},
	"aircraft_mechanic": {"archetype": "mechanic", "display_name": "Aircraft Mechanic", "voice_id": "am_michael", "patience": 4},
	"shop_owner": {"archetype": "mechanic", "display_name": "Shop Owner", "voice_id": "am_eric", "patience": 4},
	"sales_host": {"archetype": "store_clerk", "display_name": "Showroom Host", "voice_id": "af_nova", "patience": 4},

	# --- Counter Clerks, Cashiers, Gun Dealers, Vendors & Tellers (P2/P3) ---
	"store_clerk": {"archetype": "store_clerk", "display_name": "Store Clerk", "voice_id": "am_liam", "patience": 4},
	"night_clerk": {"archetype": "store_clerk", "display_name": "Night Clerk", "voice_id": "am_liam", "patience": 3},
	"cashier": {"archetype": "store_clerk", "display_name": "Station Cashier", "voice_id": "af_sarah", "patience": 4},
	"gun_dealer": {"archetype": "store_clerk", "display_name": "Armory Dealer", "voice_id": "am_eric", "patience": 3},
	"gun_clerk": {"archetype": "store_clerk", "display_name": "Armory Clerk", "voice_id": "am_eric", "patience": 3},
	"pawn_broker": {"archetype": "store_clerk", "display_name": "Pawn Broker", "voice_id": "am_eric", "patience": 3},
	"diner_server": {"archetype": "store_clerk", "display_name": "Diner Server", "voice_id": "af_sarah", "patience": 4},
	"cook": {"archetype": "ops_staff", "display_name": "Diner Cook", "voice_id": "am_michael", "patience": 3},
	"vendor": {"archetype": "store_clerk", "display_name": "Street Vendor", "voice_id": "am_liam", "patience": 4},
	"stall_vendor": {"archetype": "store_clerk", "display_name": "Market Vendor", "voice_id": "af_sarah", "patience": 4},
	"snack_vendor": {"archetype": "store_clerk", "display_name": "Pier Snack Vendor", "voice_id": "af_sarah", "patience": 4},
	"bank_teller": {"archetype": "store_clerk", "display_name": "Bank Teller", "voice_id": "af_sarah", "patience": 4},
	"bank_manager": {"archetype": "ops_staff", "display_name": "Bank Manager", "voice_id": "am_eric", "patience": 3},

	# --- Armed Security, Bouncers & Smugglers (P3) ---
	"security_guard": {"archetype": "armed_guard", "display_name": "Security Guard", "voice_id": "am_fenrir", "patience": 3},
	"store_security": {"archetype": "armed_guard", "display_name": "Armory Security", "voice_id": "am_fenrir", "patience": 3},
	"bouncer": {"archetype": "armed_guard", "display_name": "Club Bouncer", "voice_id": "am_fenrir", "patience": 3},
	"smuggler_guard": {"archetype": "armed_guard", "display_name": "Smuggler Guard", "voice_id": "am_fenrir", "patience": 2},

	# --- Nightlife & Lounge (P3) ---
	"dj": {"archetype": "nightlife_host", "display_name": "Pulse DJ", "voice_id": "af_nova", "patience": 4},
	"bartender": {"archetype": "nightlife_host", "display_name": "Bartender", "voice_id": "am_eric", "patience": 4},

	# --- Unique Market Brokers ---
	"fish_broker": {"archetype": "fish_broker", "display_name": "T-Whisk (Fish Broker)", "voice_id": "am_eric", "patience": 3},

	# --- Operations, Docks, Airfield, Car Wash & Ambient Staff (P2/P3) ---
	"warehouse_foreman": {"archetype": "ops_staff", "display_name": "Warehouse Foreman", "voice_id": "am_michael", "patience": 3},
	"dock_worker": {"archetype": "ops_staff", "display_name": "Dock Worker", "voice_id": "am_michael", "patience": 3},
	"forklift_driver": {"archetype": "ops_staff", "display_name": "Forklift Driver", "voice_id": "am_michael", "patience": 3},
	"dockmaster": {"archetype": "ops_staff", "display_name": "Dockmaster", "voice_id": "am_eric", "patience": 4},
	"flight_ops": {"archetype": "ops_staff", "display_name": "Flight Ops", "voice_id": "af_bella", "patience": 4},
	"ground_crew": {"archetype": "ops_staff", "display_name": "Ground Crew", "voice_id": "am_liam", "patience": 4},
	"booth_attendant": {"archetype": "ops_staff", "display_name": "Garage Attendant", "voice_id": "am_liam", "patience": 4},
	"pump_attendant": {"archetype": "ops_staff", "display_name": "Pump Attendant", "voice_id": "am_liam", "patience": 4},
	"wash_attendant": {"archetype": "ops_staff", "display_name": "Wash Attendant", "voice_id": "am_liam", "patience": 4},
	"tourist": {"archetype": "ops_staff", "display_name": "Tourist", "voice_id": "af_nova", "patience": 4},
	"fisherman": {"archetype": "ops_staff", "display_name": "Fisherman", "voice_id": "am_eric", "patience": 4},
	"club_goer": {"archetype": "nightlife_host", "display_name": "Club Patron", "voice_id": "af_nova", "patience": 4},
	"diner_customer": {"archetype": "ops_staff", "display_name": "Diner Patron", "voice_id": "af_sarah", "patience": 4},
}

const ACTION_FALLBACK_BARKS: Dictionary = {
	"shop_mod": [
		"What are we doing to her today?",
		"Pull her onto the lift — let's make her scream.",
	],
	"precinct_clear": [
		"Pay up and stay out of trouble.",
		"Fine's logged. Don't make me see you back here tonight.",
	],
	"job_pickup": [
		"Clock's ticking — don't scratch the cargo.",
		"Keep it clean and watch for NCPD cruisers.",
	],
	"job_dropoff": [
		"Clean run. Here's your cut.",
		"Right on time — pleasure doing business.",
	],
	"robbery_alarm": [
		"Take it, take it! Don't shoot!",
		"Hands are up! Just leave me alone!",
	],
	"store_browse": [
		"Find everything okay?",
		"Look all you want, cash talks at the counter.",
	],
	"diner_order": [
		"Coffee's fresh — coming right up.",
		"Order up! Sit wherever you like.",
	],
	"flight_ops": [
		"Runway's yours — clear for takeoff.",
		"Tower copied. Keep your wings level out there.",
	],
	"car_wash": [
		"Pull straight in — we'll wash that heat right off.",
		"Roll through slow, good as new on the other side.",
	],
	"fish_broker": [
		"T-Whisk don't touch trash! Fresh food fish ONLY — dump that weird ocean junk on Steve!",
		"Scouter says snapper's screaming! Pitch T-Whisk a number before my whiskers twitch.",
	],
}

static func resolve_npc_profile(npc: Node3D) -> Dictionary:
	var role: String = _read_str(npc, &"voice_role", "npc_role", "store_clerk")
	var spec_var: Variant = ROLES.get(role, ROLES["store_clerk"])
	var spec: Dictionary = spec_var as Dictionary if spec_var is Dictionary else ROLES["store_clerk"]

	var archetype: String = str(spec.get("archetype", "store_clerk"))
	var default_name: String = str(spec.get("display_name", "Staff"))
	var default_voice: String = str(spec.get("voice_id", "am_michael"))
	var default_patience: int = int(spec.get("patience", 4))

	var disp: String = _read_str(npc, &"display_name", "display_name", default_name)
	var shop: String = _read_str(npc, &"shop_name", "shop_name", "")
	var sid: String = _read_str(npc, &"shop_id", "shop_id", shop)
	var vid: String = _read_str(npc, &"voice_id", "voice_id", default_voice)

	return {
		"role": role,
		"archetype": archetype,
		"display_name": disp,
		"shop_name": shop,
		"shop_id": sid,
		"voice_id": vid,
		"patience": default_patience,
	}

static func _read_str(npc: Node3D, meta_key: StringName, prop_name: String, fallback: String) -> String:
	if npc.has_meta(meta_key):
		var mv: String = str(npc.get_meta(meta_key)).strip_edges()
		if mv != "":
			return mv
	var pv: Variant = npc.get(prop_name)
	if pv != null:
		var ps: String = str(pv).strip_edges()
		if ps != "":
			return ps
	return fallback
