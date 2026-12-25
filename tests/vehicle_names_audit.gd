extends Node3D
## Every car, bike, boat and plane goes by its own funny name wherever the player reads one, and no
## real maker or model name is left. Run: godot --headless --path . res://tests/vehicle_names_audit.tscn

## Makers, models and numbers that may not show. Whole words, any case.
const REAL := ["audi", "r8", "lamborghini", "countach", "lpi", "toyota", "hilux", "celica", "ae86", "trueno", "sprinter", "bmw", "m3", "e30", "e34", "e36",
	"porsche", "carrera", "911", "930", "mclaren", "f1", "mercedes", "merc", "maybach", "oldsmobile", "cutlass", "crown victoria", "crown vic", "ford", "tesla", "model 3",
	"jawa", "yamaha", "kawasaki", "ducati", "vespa", "honda", "harley", "suzuki", "global 6000", "bombardier", "cessna", "lockheed", "raptor", "f-22", "supermarine", "spitfire",
	"gmc", "boeing", "787", "dreamliner", "uh-60", "black hawk", "blackhawk", "sikorsky", "bayliner", "sea-doo", "aquajet", "boston whaler"]

var _fails := 0
var _checks := 0


func _ready() -> void:
	_test_table()
	_test_everything_you_can_drive()
	_test_taken_from_somebody()
	_test_cheat_menu()
	print("%s vehicle_names_audit: %d checks" % ["PASS" if _fails == 0 else "FAIL", _checks])
	AuditRun.finish(get_tree(), 1 if _fails > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		push_error("Assertion failed: " + what)


func _real_word(text: String) -> String:
	var words := " " + text.to_lower() + " "
	for mark: String in [",", ".", "!", "?", "'", "\"", "(", ")", "\n", ":"]:
		words = words.replace(mark, " ")
	for r: String in REAL:
		if words.contains(" " + r + " "):
			return r
	return ""


func _test_table() -> void:
	var seen := {}
	for id: String in VehicleNames.OF:
		var name := VehicleNames.of(id)
		_check(VehicleVisuals.has_vehicle(id), "%s is a vehicle in the game" % id)
		_check(name.length() >= 5 and name.length() <= 28, "%s fits on a button (%d letters)" % [name, name.length()])
		_check(not seen.has(name), "%s is one vehicle's name only" % name)
		seen[name] = true
		_check(_real_word(name).is_empty(), "%s has no real name in it (%s)" % [name, _real_word(name)])
		_check(RegEx.create_from_string("[0-9]").search(name) == null, "%s has no model number" % name)
		var line := VehicleNames.line(id)
		_check(line.length() >= 8 and line.length() <= 52 and _real_word(line).is_empty(), "%s has a line to go with it: %s" % [name, line])
	for entry in VehicleVisuals.list_all_vehicles():
		var id := str(entry.get("id"))
		_check(VehicleNames.OF.has(id), "%s has a name of its own" % id)
		_check(str(entry.get("display_name")) == VehicleNames.of(id), "%s is called %s in the lists" % [id, VehicleNames.of(id)])
	_check(VehicleNames.of("no_such_car", "Borrowed Car") == "Borrowed Car", "a car without a name keeps the one it was given")


func _test_everything_you_can_drive() -> void:
	var keys: Array[String] = ["bike", "speedboat", "jetski", "submarine", "helicopter", "plane", "airliner_787", "no_such_car"]
	for k: String in VehicleSpawner.CAR_PRESETS:
		keys.append(k)
	for entry in VehicleVisuals.list_all_vehicles():
		keys.append(str(entry.get("id")))
	for key in keys:
		var v := VehicleSpawner.spawn(self, key, Vector3(0.0, 150.0, 0.0), 0.0)
		var shown := str(v.get("display_name"))
		_check(_real_word(shown).is_empty(), "%s shows no real name: %s" % [key, shown])
		var id := str(v.get("model_id")) if v.get("model_id") != null else ""
		if VehicleNames.OF.has(id):
			_check(shown == VehicleNames.of(id), "%s is the same car by any way in: %s, not %s" % [key, VehicleNames.of(id), shown])
		v.free()
	for fresh: Node in [CarVehicle.new(), BikeVehicle.new(), WatercraftVehicle.new(), HelicopterVehicle.new(), PlaneVehicle.new()]:
		_check(_real_word(str(fresh.get("display_name"))).is_empty(), "a new one shows no real name: %s" % fresh.get("display_name"))
		fresh.free()


## You pull a driver out, or take a police car: the car keeps its name.
func _test_taken_from_somebody() -> void:
	for pair: Array in [["bmw_e36_m3", "Traffic bmw_e36_m3"], ["police_crown_vic", "Police Cruiser"], ["town_bus", "City Traffic Car"]]:
		var src := Node3D.new()
		add_child(src)
		var had := find_children("*", "CarVehicle", true, false).size()
		VehicleSpawner.convert_agent_to_car(src, null, str(pair[1]), str(pair[0]), "sedan", -1, 0)
		var cars := find_children("*", "CarVehicle", true, false)
		_check(cars.size() == had + 1, "the car is there to drive")
		var car := cars[-1] as CarVehicle
		_check(car.display_name == VehicleNames.of(str(pair[0])), "a taken %s is a %s, not %s" % [pair[0], VehicleNames.of(str(pair[0])), car.display_name])
		car.free()
		if is_instance_valid(src):
			src.queue_free()


func _test_cheat_menu() -> void:
	var menu := SandboxQuickMenu.new()
	add_child(menu)
	var labels := 0
	for b: Node in menu.find_children("*", "Button", true, false):
		var text := (b as Button).text
		labels += 1 if text != "" else 0
		_check(_real_word(text).is_empty(), "the cheat menu shows no real name: %s" % text)
		if b is OptionButton:
			for i in (b as OptionButton).item_count:
				labels += 1
				_check(_real_word((b as OptionButton).get_item_text(i)).is_empty(), "the list of rides shows no real name: %s" % (b as OptionButton).get_item_text(i))
	_check(labels > 40, "the cheat menu was read (%d buttons)" % labels)
	menu.queue_free()
