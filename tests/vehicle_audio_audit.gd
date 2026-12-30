extends Node
## Headless checks for Will's per-vehicle audio (v3): every one of the 30 catalog vehicles
## (plus the sandbox speedboat, jetski, Mini-Sub and helicopter) gets the sound profile from
## his table, speed-shop turbo layering only with an engine or ECU stage of 1 or more, an
## electric car never gets a turbo, and AudioManager has a loop for every profile. When the
## .ogg recordings are installed (they are not in Git), all 19 must load.
## Failures print "Assertion failed: ...".

const EXPECTED := {
	"tesla_model_3": "car_ev",
	"town_bus": "car_truck_diesel", "gmc_motorhome": "car_truck_diesel", "toyota_hilux": "car_truck_diesel",
	"oldsmobile_cutlass_71": "car_v8_muscle", "police_crown_vic": "car_v8_muscle",
	"audi_r8_v10": "car_exotic", "lamborghini_countach": "car_exotic", "mclaren_f1_1993": "car_exotic",
	"bmw_e36_m3": "car_sports", "bmw_m3_e30": "car_sports", "porsche_911_930": "car_sports",
	"porsche_911_carrera_4s": "car_ev", "toyota_celica": "car_sports",
	"bmw_e34": "car_stock", "toyota_ae86": "car_stock", "mercedes_maybach_2022": "car_stock",
	"motorcycle_sport": "bike_sport", "spy_hypersport": "bike_sport",
	"jawa_custom_bike": "bike_cruiser", "motorcycle_street": "bike_cruiser",
	"scooter": "bike_scooter",
	"f22_raptor": "plane_jet", "global_6000_jet": "plane_jet", "prop_plane": "plane_jet",
	"supermarine_spitfire": "plane_prop", "merc_hovercar": "plane_hover",
	"boat_fishing": "boat_skiff", "boat_fishing_ship": "boat_trawler", "boat_old_rowboat": "boat_rowboat",
}
const PROFILES := ["car_stock", "car_sports", "car_v8_muscle", "car_exotic", "car_truck_diesel", "car_ev",
	"car_turbo", "bike_sport", "bike_cruiser", "bike_scooter", "boat_outboard", "boat_diesel", "boat_quiet",
	"plane_jet", "plane_prop", "plane_hover", "helicopter"]
const RECORDINGS := ["bike_cruiser_loop", "bike_scooter_loop", "bike_sport_loop", "boat_diesel_loop",
	"boat_outboard_loop", "car_exotic_loop", "car_sports_loop", "car_stock_loop", "car_truck_diesel_loop",
	"car_turbo_loop", "car_v8_muscle_loop", "exhaust_pop_01", "exhaust_pop_02", "heli_rotor_loop",
	"plane_jet_loop", "plane_prop_loop", "turbo_bov_01", "turbo_bov_02", "turbo_spool_loop"]
const CATALOG_PATH := "res://assets/vehicles/vehicle_catalog.json"

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	_check_catalog_profiles()
	_check_turbo_rules()
	await get_tree().process_frame
	_check_audio_manager()
	_check_left_while_paused()
	var installed := _check_recordings()
	_check(_checks == 78 + installed, "expected 78 checks (+%d for installed recordings), ran %d" % [installed, _checks])
	if _failures == 0:
		print("PASS vehicle_audio_audit: %d checks, recordings installed: %s" % [_checks, "yes" if installed > 0 else "no (not in Git)"])
	else:
		print("FAIL vehicle_audio_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _profile_for(id: String, category: String) -> String:
	match category:
		"car", "truck", "bus":
			# Traffic styles a car at random; the catalog car must keep its own sound.
			var plain := CarVehicle.base_audio_profile_for(id, "")
			for st: String in ["sedan", "coupe", "suv", "sports"]:
				if CarVehicle.base_audio_profile_for(id, st) != plain:
					return "%s when styled %s" % [CarVehicle.base_audio_profile_for(id, st), st]
			return plain
		"bike":
			return BikeVehicle.audio_profile_for(id)
		"aircraft", "flying_car":
			return PlaneVehicle.audio_profile_for(id)
		"boat":
			return WatercraftVehicle.audio_profile_for(id, "speedboat")
	return "unknown category " + category


# 30 vehicles + the count = 31 checks.
func _check_catalog_profiles() -> void:
	var f := FileAccess.open(CATALOG_PATH, FileAccess.READ)
	var data: Variant = JSON.parse_string(f.get_as_text()) if f != null else null
	var items: Array = []
	if data is Array:
		items = data
	elif data is Dictionary:
		var vs: Variant = (data as Dictionary).get("vehicles", [])
		if vs is Array:
			items = vs
	var seen := 0
	for it: Variant in items:
		if not (it is Dictionary):
			continue
		var entry := it as Dictionary
		var id := str(entry.get("id", ""))
		if not EXPECTED.has(id):
			continue
		seen += 1
		var got := _profile_for(id, str(entry.get("category", "")))
		_check(got == str(EXPECTED[id]), "%s should sound like %s, got %s" % [id, EXPECTED[id], got])
	_check(seen == EXPECTED.size(), "catalog should list all %d vehicles from Will's table, found %d" % [EXPECTED.size(), seen])


# 4 sandbox + 4 factory turbo + 5 shop turbo + 7 active profile = 20 checks.
func _check_turbo_rules() -> void:
	_check(WatercraftVehicle.audio_profile_for("", "submarine") == "boat_minisub", "Mini-Sub should have its own sound")
	_check(WatercraftVehicle.audio_profile_for("", "speedboat") == "boat_speedboat", "speedboat should have its own sound")
	_check(WatercraftVehicle.audio_profile_for("", "jetski") == "boat_jetski", "jetski should have its own sound")
	_check(BikeVehicle.audio_profile_for("") == "bike_sport", "an unknown bike should use the sport bike")
	for id: String in ["porsche_911_930", "toyota_celica"]:
		_check(id in CarVehicle.FACTORY_TURBO_IDS, "%s should get its factory turbo spool" % id)
	for id: String in ["bmw_e34", "tesla_model_3"]:
		_check(not (id in CarVehicle.FACTORY_TURBO_IDS), "%s has no factory turbo" % id)
	_check(CarVehicle.turbo_tuned_for("bmw_e34", {"engine": 1, "ecu": 0}), "engine stage 1 should add the turbo")
	_check(CarVehicle.turbo_tuned_for("bmw_e34", {"engine": 0, "ecu": 1}), "ECU stage 1 should add the turbo")
	_check(not CarVehicle.turbo_tuned_for("bmw_e34", {"engine": 0, "ecu": 0}), "a stock car should have no turbo")
	_check(not CarVehicle.turbo_tuned_for("bmw_e34", {}), "a car with no stages should have no turbo")
	for ev: String in ["tesla_model_3", "porsche_911_carrera_4s"]:
		_check(not CarVehicle.turbo_tuned_for(ev, {"engine": 3, "ecu": 2}), "%s should never get a turbo" % ev)
	_check(CarVehicle.active_audio_profile("car_stock", true) == "car_turbo", "a tuned stock car should switch to the turbo-back loop")
	_check(CarVehicle.active_audio_profile("car_sports", true) == "car_turbo", "a tuned sports car should switch to the turbo-back loop")
	_check(CarVehicle.active_audio_profile("car_v8_muscle", true) == "car_v8_muscle", "a tuned V8 should keep its V8 note")
	_check(CarVehicle.active_audio_profile("car_exotic", true) == "car_exotic", "a tuned exotic should keep its V10 note")
	_check(CarVehicle.active_audio_profile("car_truck_diesel", true) == "car_truck_diesel", "a tuned diesel should keep its diesel note")
	_check(CarVehicle.active_audio_profile("car_ev", true) == "car_ev", "an electric car should keep its motor whine")
	_check(CarVehicle.active_audio_profile("car_stock", false) == "car_stock", "an untuned stock car should keep the stock loop")


# 17 profiles + 2 one-shot banks + 3 turbo layering + 2 stop = 24 checks.
func _check_audio_manager() -> void:
	var am: Node = AudioManager
	var loops: Dictionary = am.get("_vehicle_loops")
	for prof: String in PROFILES:
		_check(loops.has(prof) and loops[prof] is AudioStream, "AudioManager should have a loop for %s" % prof)
	var shots: Dictionary = am.get("_vehicle_oneshots")
	for bank: String in ["turbo_bov", "exhaust_pop"]:
		_check(shots.has(bank) and not (shots[bank] as Array).is_empty(), "AudioManager should have %s sounds" % bank)
	var was_muted: bool = am.get("_muted")
	am.set("_muted", false)
	var turbo: AudioStreamPlayer = am.get("_turbo_player")
	am.set_vehicle_engine(true, "car_v8_muscle", 0.5, 0.9)
	_check(turbo.playing, "a V8 with boost should layer the turbo spool")
	_check(str(am.get("_engine_profile")) == "car_v8_muscle", "the V8 should keep its own loop under boost")
	am.set_vehicle_engine(true, "car_ev", 0.5, 1.0)
	_check(not turbo.playing, "an electric car should never play the turbo spool")
	am.set_vehicle_engine(true, "car_stock", 0.5, 0.0)
	_check(not turbo.playing, "no boost should mean no turbo spool")
	am.set_vehicle_engine(false)
	_check(str(am.get("_engine_profile")) == "", "turning the engine off should clear its profile")
	am.set("_muted", was_muted)


## A save loaded from the pause menu takes you out of the car while its engine is held.
func _check_left_while_paused() -> void:
	var was_muted: bool = AudioManager._muted
	AudioManager._muted = false
	var loops: Array[AudioStreamPlayer] = [AudioManager._engine_player, AudioManager._turbo_player]
	AudioManager.set_vehicle_engine(true, "car_v8_muscle", 0.5, 0.9)
	GameSession.set_paused(true)
	AudioManager.set_vehicle_engine(false)
	GameSession.set_paused(false)
	_check(not loops[0].playing and not loops[1].playing, "a car left while the game was paused should stay silent after it")
	AudioManager.set_vehicle_engine(true, "car_v8_muscle", 0.5, 0.9)
	_check(loops[0].playing and loops[1].playing, "and the next car should be heard")
	AudioManager.set_vehicle_engine(false)
	AudioManager._muted = was_muted


# 19 checks when any recording is installed, none otherwise. Returns the count.
func _check_recordings() -> int:
	var any := false
	for stem: String in RECORDINGS:
		if FileAccess.file_exists("res://assets/audio/vehicles/%s.ogg" % stem): # ResourceLoader says yes to a bare .import file
			any = true
			break
	if not any:
		return 0
	for stem: String in RECORDINGS:
		var path := "res://assets/audio/vehicles/%s.ogg" % stem
		_check(ResourceLoader.exists(path) and load(path) is AudioStream, "recording %s should be installed and load" % stem)
	return RECORDINGS.size()
