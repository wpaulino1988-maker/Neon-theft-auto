extends Node
## Every weapon goes by its own funny name wherever the player reads one, and no real maker, model or
## caliber is left. Run: godot --headless --path . res://tests/weapon_names_audit.tscn

## Makers, models and calibers that may not show. Whole words, any case.
const REAL := ["famas", "fn", "iwi", "imi", "tavor", "norinco", "enfield", "steyr", "aug", "dragunov", "svd", "fal", "heckler & koch", "koch", "hk", "springfield", "garand", "scar", "kac", "knight's",
	"stoner", "vintorez", "browning", "luger", "makarov", "mauser", "nambu", "tokarev", "walther", "welrod", "vulcan", "saw", "kalashnikov", "ak", "akm", "rpk", "pkm", "saab", "china lake", "stinger", "thumper",
	"milkor", "panzerfaust", "rpg", "stechkin", "beretta", "raffica", "glock", "uzi", "skorpion", "scorpion", "cz", "desert eagle", "sig", "sauer", "colt", "python", "chiappa", "rhino 60ds", "manurhin",
	"mateba", "unica", "ruger", "smith & wesson", "smith", "wesson", "taurus", "raging bull", "bren", "galil", "ar", "sopmod", "benelli", "auto-5", "fostech", "franchi", "spas", "ithaca", "kel-tec", "mossberg",
	"remington", "saiga", "crye", "armsel", "striker", "street sweeper", "daewoo", "winchester", "brugger", "thomet", "kriss", "vector", "bizon", "accuracy", "barrett", "cheytac", "mcmillan", "orsis", "buntline",
	"walker 1847", "henry", "sharps", "spencer", "volcanic", "arisaka", "degtyaryov", "gewehr", "karabiner", "inland", "mosin", "nagant", "erma", "ppsh", "sten", "thompson", "auto-ordnance", "nato", "parabellum",
	"lapua", "acp", "bmg", "casull", "magnum", "tac", "sage"]

var _fails := 0
var _checks := 0


func _ready() -> void:
	_test_table()
	_test_catalogue()
	_test_gun_store()
	print("%s weapon_names_audit: %d checks" % ["PASS" if _fails == 0 else "FAIL", _checks])
	AuditRun.finish(get_tree(), 1 if _fails > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		push_error("Assertion failed: " + what)


func _real_word(text: String) -> String:
	var words := " " + text.to_lower() + " "
	for mark: String in [",", ".", "!", "?", "\"", "(", ")", "\n", ":"]:
		words = words.replace(mark, " ")
	for r: String in REAL:
		if words.contains(" " + r + " "):
			return r
	return ""


func _test_table() -> void:
	var seen := {}
	var digit := RegEx.create_from_string("[0-9]")
	for id: String in WeaponNames.OF:
		var name := WeaponNames.of(id)
		var line := WeaponNames.line(id)
		_check(name.length() >= 4 and name.length() <= 28, "%s fits on the rack (%d letters)" % [name, name.length()])
		_check(not seen.has(name), "%s is one weapon's name only" % name)
		seen[name] = true
		_check(_real_word(name).is_empty(), "%s has no real name in it (%s)" % [name, _real_word(name)])
		_check(digit.search(name) == null, "%s has no model number" % name)
		_check(line.length() >= 8 and line.length() <= 52 and _real_word(line).is_empty(), "%s has a line to go with it: %s" % [name, line])


func _test_catalogue() -> void:
	var all := WeaponDB.all_weapons()
	_check(all.size() >= 133, "the catalogue is whole (%d)" % all.size())
	var ids := {}
	for w: Dictionary in all:
		var id := str(w["id"])
		ids[id] = true
		_check(WeaponNames.OF.has(id), "%s has a name of its own" % id)
		_check(str(w["name"]) == WeaponNames.of(id), "%s is called %s in the lists, not %s" % [id, WeaponNames.of(id), w["name"]])
		_check(WeaponNames.AMMO.has(str(w["slot_category"])) or id == "fists", "%s takes a kind of ammunition with a name" % id)
	for id: String in WeaponNames.OF:
		_check(ids.has(id), "%s is a weapon in the game" % id)


## What the shop really writes: the rack, the card and the line under it.
func _test_gun_store() -> void:
	var combat := CombatModule.new()
	var menu := GunStoreMenu.new()
	add_child(menu)
	menu.set("_combat", combat)
	var cats: Array[String] = []
	for c: String in WeaponDB.get_categories():
		if c != "melee":
			cats.append(c)
	menu.set("_cats", cats)
	for i: int in cats.size():
		menu.call("_on_cat_selected", i)
		var rack := menu.get("_gun_list") as ItemList
		for g: int in rack.item_count:
			menu.call("_on_gun_selected", g)
			var id := str((menu.get("_sel_weapon") as Dictionary)["id"])
			var card := (menu.get("_name_lbl") as Label).text
			var info := (menu.get("_info_lbl") as Label).text
			_check(card == WeaponNames.of(id) and rack.get_item_text(g).ends_with(card), "the rack and the card both say %s" % WeaponNames.of(id))
			_check(info.begins_with(WeaponNames.line(id)), "%s has its line on the card: %s" % [card, info])
			_check(_real_word(info).is_empty() and not info.contains("_"), "no real caliber on the card of %s: %s" % [card, info])
	menu.free()
	combat.free()
