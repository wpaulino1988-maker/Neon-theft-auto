extends Node
## Headless checks that every shop category reads as a proper name (PC demo note: the gun
## store showed "Wwii Rifles Bolts"): each gun store category has its own label, none shows
## the raw class words, the extra guns have names, and speed shop rims and stages read well.
## Failures print "Assertion failed: ...".

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var missing: Array[String] = []
	for cat: String in WeaponDB.get_categories():
		if not WeaponDB.CATEGORY_LABELS.has(cat):
			missing.append(cat)
	_check(WeaponDB.get_categories().size() >= 17, "the catalogue loaded its categories (%d)" % WeaponDB.get_categories().size())
	var empty: Array[String] = []
	for cat: String in WeaponDB.get_categories():
		if WeaponDB.weapons_in_category(cat).is_empty():
			empty.append(cat)
	_check(empty.is_empty(), "every gun store shelf has something on it (empty: %s)" % ", ".join(empty))
	_check(missing.is_empty(), "every gun store category has a shop name (missing: %s)" % ", ".join(missing))
	_check(WeaponDB.category_label("firearms_wwii_rifles_bolts") == "WWII Bolt-Action Rifles", "the WWII rifles read as 'WWII Bolt-Action Rifles'")
	var raw := false
	for cat: String in WeaponDB.get_categories():
		var label := WeaponDB.category_label(cat)
		raw = raw or label.contains("_") or label.to_lower().contains("firearms") or label.contains("Wwii") or label.contains("Smgs")
	_check(not raw, "no category label shows raw class words")
	var unnamed := false
	for w: Dictionary in WeaponDB.weapons_in_category("extra_firearms"):
		unnamed = unnamed or not WeaponNames.OF.has(str(w["id"]))
	_check(not unnamed, "the extra guns have proper names")
	var SpeedShop := load("res://modules/garage/speed_shop_menu.gd")
	_check(SpeedShop.rim_label("wheel_07") == "Rim Style 7", "rims read as 'Rim Style 7'")
	_check(SpeedShop.stage_label("ecu") == "ECU Tune" and SpeedShop.stage_label("brakes") == "Brakes", "speed shop stages read as names, not shouting ids")
	print("PASS shop_labels_audit: %d checks" % _checks if _failures == 0 else "FAIL shop_labels_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
