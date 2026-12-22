class_name WeaponDB
extends Object
## Runtime-cached 135-entry Weapon Catalog (Fists + Frag Grenade + 128 ARSENAL_INDEX guns + 5 extra_firearms).
## Zero hardcoded asset tables: parses res://assets/weapons/ARSENAL_INDEX.tsv and INDEX.tsv once.

const ARSENAL_TSV := "res://assets/weapons/ARSENAL_INDEX.tsv"
const EXTRA_TSV := "res://assets/weapons/INDEX.tsv"

static var _loaded := false
static var _weapons: Array[Dictionary] = []
static var _by_id: Dictionary = {}
static var _categories: Array[String] = []

static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_weapons.clear()
	_by_id.clear()
	_categories.clear()

	_add_entry({
		"id": "fists", "name": "Unarmed", "class": "melee", "slot_category": "melee",
		"caliber_id": "none", "damage": 20.0, "rpm": 140.0, "range": 2.4, "pellets": 1,
		"spread": 0.0, "auto": false, "mag_size": 0, "reload_sec": 0.0, "zoom_fov": 0.0,
		"price": 0, "ammo_price": 0, "sfx": "punch", "glb": "", "sfx_close": "", "muzzle_profile": "",
	})
	_add_entry({
		"id": "frag_grenade", "name": "M406 Frag Grenade", "class": "ordnance", "slot_category": "ordnance",
		"caliber_id": "40x46mm_he", "damage": 125.0, "rpm": 55.0, "range": 42.0, "pellets": 1,
		"spread": 0.015, "auto": false, "mag_size": 3, "reload_sec": 1.2, "zoom_fov": 0.0,
		"blast_radius": 7.5, "price": 350, "ammo_price": 180, "sfx": "explosion",
		"glb": "res://assets/weapons/extras/ammo/glb/ammo_40x46mm_m406_he.glb",
		"sfx_close": "", "muzzle_profile": "",
	})

	if FileAccess.file_exists(ARSENAL_TSV):
		var f := FileAccess.open(ARSENAL_TSV, FileAccess.READ)
		if f != null:
			var first := true
			while not f.eof_reached():
				var line := f.get_line().strip_edges()
				if first or line == "":
					first = false
					continue
				var cols := line.split("\t")
				if cols.size() >= 8:
					var wid := cols[0]
					var wname := cols[1]
					var wcls := cols[2]
					var cal := cols[3]
					var feed := cols[4]
					var mf := cols[6]
					var sfx_id := cols[7]
					var glb := "res://assets/weapons/guns/models/%s/%s.glb" % [wcls, wid]
					_add_entry(_build_stats(wid, wname, wcls, cal, feed, mf, sfx_id, glb))

	if FileAccess.file_exists(EXTRA_TSV):
		var f2 := FileAccess.open(EXTRA_TSV, FileAccess.READ)
		if f2 != null:
			var first2 := true
			while not f2.eof_reached():
				var line := f2.get_line().strip_edges()
				if first2 or line == "":
					first2 = false
					continue
				var cols := line.split("\t")
				if cols.size() >= 6 and cols[2] == "extra_firearms":
					var wid := cols[0]
					if _by_id.has(wid):
						continue
					var wcls := "firearms_pistols_iconic_modern" if "pistol" in wid else ("firearms_shotguns_exotic_sporting" if "shotgun" in wid else "firearms_rifles_assault_iconic")
					var sfx_id := "pistol_9x19_ppq_close" if "pistol" in wid else ("shotgun_12ga_nova_close" if "shotgun" in wid else "rifle_556x45_ar15_close")
					var mf := "mf_pistol_compact" if "pistol" in wid else ("mf_shotgun_12ga" if "shotgun" in wid else "mf_rifle_flash_hider_a2")
					var wname := str(EXTRA_NAMES.get(wid, wid.replace("gun_", "").replace("_", " ").capitalize()))
					_add_entry(_build_stats(wid, wname, wcls, "custom", "double_stack", mf, sfx_id, cols[5], "extra_firearms"))

static func _add_entry(d: Dictionary) -> void:
	_weapons.append(d)
	_by_id[str(d["id"])] = d
	var cat := str(d.get("class", "misc"))
	if not _categories.has(cat):
		_categories.append(cat)

static func _resolve_sfx_path(sfx_id: String) -> String:
	if sfx_id == "":
		return ""
	if sfx_id.begins_with("suppressed_"):
		return "res://assets/audio/weapons/audio/suppressed/wav/%s.wav" % sfx_id
	if "_burst_" in sfx_id:
		return "res://assets/audio/weapons/audio/bursts/wav/%s.wav" % sfx_id
	return "res://assets/audio/weapons/audio/fire_close/wav/%s.wav" % sfx_id

static func _build_stats(wid: String, wname: String, wcls: String, cal: String, feed: String, mf: String, sfx_id: String, glb: String, cat_override := "") -> Dictionary:
	var dmg := 24.0
	var rpm := 320.0
	var rng := 95.0
	var pellets := 1
	var spread := 0.016
	var is_auto := false
	var mag := 15
	var reload_s := 1.5
	var zoom := 0.0
	var price := 750
	var ammo_price := 60
	var slot_cat := "sidearms"
	var blast := 0.0
	var sfx_fallback := "pistol"

	match wcls:
		"firearms_pistols_iconic_modern", "firearms_pistols_historic_classics":
			dmg = 26.0; rpm = 330.0; rng = 85.0; spread = 0.014; mag = 15; price = 650; ammo_price = 45; slot_cat = "sidearms"
		"firearms_revolvers_magnums", "firearms_western_blackpowder":
			dmg = 52.0; rpm = 145.0; rng = 105.0; spread = 0.010; mag = 6; reload_s = 2.0; price = 1100; ammo_price = 75; slot_cat = "sidearms"
		"firearms_machine_pistols_compact":
			dmg = 17.0; rpm = 820.0; rng = 68.0; spread = 0.032; is_auto = true; mag = 24; price = 1350; ammo_price = 65; slot_cat = "smgs"; sfx_fallback = "smg"
		"firearms_smgs_tactical_pdw", "firearms_wwii_smgs_lmgs":
			dmg = 19.0; rpm = 740.0; rng = 80.0; spread = 0.026; is_auto = true; mag = 32; price = 1950; ammo_price = 80; slot_cat = "smgs"; sfx_fallback = "smg"
		"firearms_shotguns_tactical_pump", "firearms_shotguns_exotic_sporting":
			dmg = 15.0; rpm = 82.0; rng = 42.0; pellets = 8; spread = 0.065; mag = 8; reload_s = 2.1; price = 2100; ammo_price = 90; slot_cat = "shotguns"; sfx_fallback = "shotgun"
		"firearms_rifles_assault_iconic", "firearms_bullpups_modern_rifles":
			dmg = 29.0; rpm = 600.0; rng = 155.0; spread = 0.017; is_auto = true; mag = 30; reload_s = 1.8; price = 3400; ammo_price = 120; slot_cat = "rifles"; sfx_fallback = "rifle"
		"firearms_wwii_rifles_bolts":
			dmg = 64.0; rpm = 65.0; rng = 240.0; spread = 0.006; mag = 8; reload_s = 2.2; zoom = 36.0; price = 2800; ammo_price = 110; slot_cat = "rifles"; sfx_fallback = "sniper"
		"firearms_battle_rifles_dmrs":
			dmg = 46.0; rpm = 260.0; rng = 230.0; spread = 0.008; mag = 20; reload_s = 1.9; zoom = 32.0; price = 4600; ammo_price = 150; slot_cat = "snipers"; sfx_fallback = "rifle"
		"firearms_snipers_modern_heavy":
			dmg = 145.0 if ("50" in cal or "408" in cal) else 98.0
			rpm = 46.0; rng = 390.0; spread = 0.002; mag = 6; reload_s = 2.5; zoom = 20.0; price = 7200; ammo_price = 220; slot_cat = "snipers"; sfx_fallback = "sniper"
		"firearms_lmgs_heavy_machineguns":
			dmg = 24.0; rpm = 880.0 if "minigun" not in wid else 1200.0
			rng = 145.0; spread = 0.034; is_auto = true; mag = 120; reload_s = 3.2; price = 8800; ammo_price = 260; slot_cat = "heavy"; sfx_fallback = "smg"
		"firearms_launchers_heavy_ordnance":
			dmg = 155.0; rpm = 30.0; rng = 220.0; spread = 0.008; mag = 1 if "single" in feed or "exposed" in feed else 4
			reload_s = 2.8; blast = 9.0; price = 11500; ammo_price = 450; slot_cat = "ordnance"; sfx_fallback = "explosion"

	var d := {
		"id": wid, "name": wname, "class": cat_override if cat_override != "" else wcls,
		"slot_category": slot_cat, "caliber_id": cal, "damage": dmg, "rpm": rpm,
		"range": rng, "pellets": pellets, "spread": spread, "auto": is_auto,
		"mag_size": mag, "reload_sec": reload_s, "zoom_fov": zoom,
		"price": price, "ammo_price": ammo_price, "sfx": sfx_fallback,
		"glb": glb, "sfx_close": _resolve_sfx_path(sfx_id), "muzzle_profile": mf,
	}
	if blast > 0.0:
		d["blast_radius"] = blast
	return d

static func all_weapons() -> Array[Dictionary]:
	_ensure_loaded()
	return _weapons

static func get_weapon(wid: String) -> Dictionary:
	_ensure_loaded()
	var w: Variant = _by_id.get(wid, null)
	if w is Dictionary:
		return w
	return _weapons[0] if not _weapons.is_empty() else {}

static func get_categories() -> Array[String]:
	_ensure_loaded()
	return _categories

static func weapons_in_category(cat: String) -> Array[Dictionary]:
	_ensure_loaded()
	var out: Array[Dictionary] = []
	for w in _weapons:
		if str(w.get("class", "")) == cat:
			out.append(w)
	return out

## Shop names for the catalogue's classes (the gun store lists these). A class missing
## here still reads as words, without the "firearms_" prefix.
const CATEGORY_LABELS := {
	"melee": "Melee",
	"ordnance": "Grenades",
	"extra_firearms": "Specials",
	"firearms_pistols_iconic_modern": "Modern Pistols",
	"firearms_pistols_historic_classics": "Classic Pistols",
	"firearms_revolvers_magnums": "Revolvers and Magnums",
	"firearms_western_blackpowder": "Old West Guns",
	"firearms_machine_pistols_compact": "Machine Pistols",
	"firearms_smgs_tactical_pdw": "SMGs",
	"firearms_wwii_smgs_lmgs": "WWII SMGs and Machine Guns",
	"firearms_shotguns_tactical_pump": "Pump Shotguns",
	"firearms_shotguns_exotic_sporting": "Sporting Shotguns",
	"firearms_rifles_assault_iconic": "Assault Rifles",
	"firearms_bullpups_modern_rifles": "Bullpup Rifles",
	"firearms_wwii_rifles_bolts": "WWII Bolt-Action Rifles",
	"firearms_battle_rifles_dmrs": "Battle Rifles and DMRs",
	"firearms_snipers_modern_heavy": "Sniper Rifles",
	"firearms_lmgs_heavy_machineguns": "Machine Guns",
	"firearms_launchers_heavy_ordnance": "Launchers",
}
## Names for the five extra guns, whose index gives only an id.
const EXTRA_NAMES := {
	"gun_pistol_9mm_extra": "9mm Service Pistol",
	"gun_pistol_type64_compact": "Type 64 Compact Pistol",
	"gun_rifle_ar15_anime": "AR-15 Custom Rifle",
	"gun_shotgun_double_barrel": "Double-Barrel Shotgun",
	"gun_shotgun_single_barrel": "Single-Barrel Shotgun",
}


static func category_label(cat: String) -> String:
	if CATEGORY_LABELS.has(cat):
		return str(CATEGORY_LABELS[cat])
	return cat.replace("firearms_", "").replace("_", " ").capitalize()
