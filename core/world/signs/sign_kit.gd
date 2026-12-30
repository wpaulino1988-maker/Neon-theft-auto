class_name SignKit
extends RefCounted
## The city's shop signs. Every name is a joke of our own on a kind of company everybody knows;
## logos, colours and letters are ours. mount() hangs one on a building: one node, one draw, one
## material shared by all of them. Change a sign here and every shop of that chain follows.

const ART_SHEET := "res://assets/textures/signs/sign_art.png"
const ART_SHEET_4K := "res://assets/textures/signs/sign_art_4k.png" ## High and Ultra High, when it is there
const SHADER := "res://shaders/shop_sign.gdshader"
const SEE_M := 420.0 ## past this a sign is a few dots, so it isn't drawn

const METAL := Color(0.16, 0.17, 0.18)
const CREAM := Color(0.97, 0.93, 0.83)
const WHITE := Color(0.98, 0.98, 0.96)
const CORAL := Color(1.0, 0.350, 0.290)

## Name on the sign, by the shop it hangs on. The map, the menus and the prompts use the same.
const NAMES := {
	"bank": "Chased Bank", "parking": "Park 'n Cry", "club": "Liver", "diner": "Denial's", "guns": "Bass Pro Shots", "market": "Publicks",
	"warehouse": "Prime Suspect Logistics", "hangar": "Spite Airlines", "police": "Metro Police", "villa": "Zill-How?",
	"gas": "Taxaco", "wash": "Mister Meanor Car Wash", "pit": "Iffy Lube", "wine": "Totaled Wine", "pawn": "Sleazy Pawn", "six": "Six-Twelve", "liquor": "ABV Liquors",
	"hiccups": "Hiccups Power", "drift_hr": "Drift HR", "apex_ish": "Apex-ish", "cussco": "Cussco", "nein": "Nein Suspension",
}
const CREW_SIGNS := {
	"speed_shop_apex": "hiccups", "speed_shop_kurogane": "drift_hr", "speed_shop_volt": "apex_ish", "speed_shop_veloce": "cussco", "speed_shop_outlaws": "nein",
}
const CREW_BLADES := {"speed_shop_volt": "blade_apex_ish"}
const STORE_SIGNS := {"stop_store_westgate": "wine", "stop_store_pawn": "pawn", "stop_store_surf": "six", "stop_store_neon": "liquor"}

## Which sign stands at the road for which shop. Downtown and Midtown have no room for posts:
## there it hangs on the wall.
const ROAD_SIGNS := {
	"stop_gas_northgate": "road_gas", "stop_gas_lookout": "road_gas", "stop_gas_bridgeview": "road_gas", "stop_gas_dockside": "road_gas", "stop_gas_eastgate": "road_gas",
	"stop_wash_canyon": "road_wash", "stop_wash_bayfront": "road_wash", "stop_wash_parkway": "road_wash",
	"stop_pit_foothill": "road_pit", "stop_pit_tarmac": "road_pit", "stop_pit_junction": "road_pit", "stop_pit_bluffs": "road_pit",
	"stop_store_westgate": "road_wine", "stop_store_pawn": "road_pawn", "stop_store_surf": "road_six", "stop_store_neon": "road_liquor",
	"hero_gun_store_east": "road_guns", "hero_gun_store_west": "road_guns", "speed_shop_kurogane": "road_drift_hr",
	"speed_shop_veloce": "road_cussco", "speed_shop_outlaws": "road_nein", "hero_nightclub_lounge": "road_club", "hero_boat_shop": "road_boat",
}
const ROAD_Y := 6.4 ## height of the middle of a road sign's name
const ROAD_LOW := 4.5 ## under its lowest part
const BLADE_OUT := 0.86
const STEEL := Color(0.30, 0.32, 0.34)
const POSTS := {"road_gas": Color(0.86, 0.86, 0.82), "road_wash": Color(0.95, 0.66, 0.76), "road_pawn": Color(0.62, 0.10, 0.09), "road_six": Color(0.93, 0.52, 0.12), "road_guns": Color(0.30, 0.17, 0.09)}

static var _meshes: Dictionary = {}
static var _mat: ShaderMaterial = null


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load(SHADER) as Shader
		var fine: bool = not Engine.is_editor_hint() and SettingsManager.get_effective_quality() in ["high", "ultra_high"] and ResourceLoader.exists(ART_SHEET_4K)
		if fine or ResourceLoader.exists(ART_SHEET):
			_mat.set_shader_parameter(&"art", load(ART_SHEET_4K if fine else ART_SHEET))
			_mat.set_shader_parameter(&"has_art", true)
	return _mat


## Hangs a tall narrow sign on a front wall: `wall` is where its middle meets the wall, which looks to +Z.
static func mount_blade(root: Node3D, id: String, wall: Vector3) -> MeshInstance3D:
	return mount(root, id, wall + Vector3(0.0, 0.0, BLADE_OUT), -PI * 0.5)


## Hangs sign `id` with its back at `pos`, facing `rot_y`.
static func mount(root: Node3D, id: String, pos: Vector3, rot_y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Sign_" + id
	mi.mesh = mesh_for(id)
	mi.material_override = material()
	mi.position = pos
	mi.rotation.y = rot_y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.visibility_range_end = SEE_M
	mi.set_meta(&"no_stop_batch", true)
	mi.add_to_group(&"shop_signs")
	root.add_child(mi)
	return mi


## Every sign there is, for the audit.
static func all_ids() -> PackedStringArray:
	return PackedStringArray(["road_gas", "road_wash", "road_pit", "road_pawn", "road_wine", "road_liquor", "road_six", "road_guns", "road_hiccups", "road_drift_hr", "road_cussco", "road_nein", "road_club", "road_boat", "blade_bank", "blade_parking", "blade_apex_ish", "blade_hiccups", "blade_market", "blade_diner", "bank", "parking", "apex_ish", "hiccups", "drift_hr", "cussco", "nein", "pawn", "wine", "six", "liquor", "pit", "wash", "wash_offer", "wash_end", "gas", "club", "diner", "guns", "market", "warehouse", "hangar", "police", "villa"])


static func mesh_for(id: String) -> ArrayMesh:
	if not _meshes.has(id):
		var b := SignBuilder.new()
		_design(id, b)
		if id.begins_with("road_") or id.begins_with("blade_"): # read from both directions
			var back := b
			if not b.same_behind:
				back = SignBuilder.new()
				_design(id, back, true)
			b.add_back(back)
			if id.begins_with("road_"):
				b.post(Vector2.ZERO, -1.4, ROAD_Y + 0.4, 0.16, POSTS.get(id, STEEL))
				b.post(Vector2.ZERO, -0.05, 0.14, 0.42, Color(0.50, 0.50, 0.47))
		_meshes[id] = b.mesh()
	return _meshes[id] as ArrayMesh


## A lit face with the logo at its left end, the name beside it and the joke under it.
static func _classic(b: SignBuilder, size: Vector2, face: Color, lip: Color, pic: String, pic_m: Vector2, words: String, font: String, cap: float, ink: Color, joke: String, joke_ink: Color, lit := 0.55) -> void:
	b.cabinet(size, 0.30, face, lip, Vector2.ZERO, 0.0, lit)
	var left := -size.x * 0.5 + 0.35
	if not pic.is_empty():
		b.art(pic, pic_m, Vector2(left + pic_m.x * 0.5, 0.0), 0.28, 0.12)
		left += pic_m.x + 0.25
	var room := size.x * 0.5 - 0.35 - left
	var mid := left + room * 0.5
	b.letters(words, font, cap, Vector2(mid, size.y * 0.13), 0.28, 0.13, ink, ink.darkened(0.45), 0.0, room)
	b.letters(joke, "text", cap * 0.30, Vector2(mid, -size.y * 0.32), 0.27, 0.03, joke_ink, joke_ink.darkened(0.4), 0.0, room)


## A dark board with bent tube on it.
static func _neon(b: SignBuilder, size: Vector2, words: String, font: String, cap: float, color: Color, joke: String, joke_color: Color, border := true) -> void:
	var back := Color(0.045, 0.05, 0.06)
	b.cabinet(size, 0.26, back, METAL)
	b.neon(words, font, cap, Vector2(0.0, size.y * 0.10), 0.24, color, size.x - 0.9)
	b.letters(joke, "text", minf(0.27, cap * 0.32), Vector2(0.0, -size.y * 0.33), 0.24, 0.03, joke_color, joke_color.darkened(0.4), 0.85, size.x - 1.0)
	if border:
		b.tube(SignBuilder.rounded(size - Vector2(0.34, 0.34), 0.20), true, 0.026, 0.31, joke_color)


## A store's sign at the road: read from both sides, on one post. The foot of the post is y 0.
## A cabinet with logo and name, and under it the board with the letters somebody changes on Mondays.
static func _roadside(b: SignBuilder, face: Color, lip: Color, pic: String, words: String, font: String, cap: float, ink: Color, lit: float, line_a: String, line_b: String, neon := Color.BLACK) -> void:
	const W := 4.6
	var y := ROAD_Y + 0.5
	b.same_behind = true
	b.cabinet(Vector2(W, 1.86), 0.28, face, lip, Vector2(0.0, y), 0.0, lit, 0.16)
	var mid := 0.0
	var room := W - 0.5
	if not pic.is_empty():
		b.art(pic, Vector2(1.72, 1.72), Vector2(-W * 0.5 + 0.72, y + 0.14), 0.26, 0.10)
		mid = 0.72
		room = W - 1.95
	var parts := words.split("|")
	for i in parts.size():
		var at := Vector2(mid, y + (0.0 if parts.size() == 1 else (0.40 - 0.80 * i)))
		if neon != Color.BLACK:
			b.neon(parts[i], font, cap, at, 0.25, neon, room)
		else:
			b.letters(parts[i], font, cap, at, 0.26, 0.09, ink, ink.darkened(0.5), 0.9 if lit < 0.05 else 0.0, room)
	b.cabinet(Vector2(W - 0.7, 1.06), 0.24, Color(0.95, 0.93, 0.86), lip.darkened(0.2), Vector2(0.0, y - 1.62), 0.0, 0.42, 0.05)
	b.letters(line_a, "block", 0.32, Vector2(-0.02, y - 1.62 + 0.22), 0.22, 0.0, Color(0.10, 0.10, 0.11), Color.BLACK, 0.0, W - 1.1, 0.04)
	b.letters(line_b, "block", 0.32, Vector2(0.03, y - 1.62 - 0.22), 0.22, 0.0, Color(0.72, 0.10, 0.08), Color.BLACK, 0.0, W - 1.1, 0.04)
	for s: float in [-0.5, 0.5]: # the straps between the two
		b.bar(Vector3(s * 2.4, y - 0.95, 0.0), Vector3(s * 2.4, y - 1.12, 0.0), 0.10, METAL)


## The old Florida kind: an arrow full of bulbs that swings down to the driveway, name in tube.
static func _arrow(b: SignBuilder, flip: bool, paint: Color, words: String, font: String, cap: float, tube: Color, line_a: String, line_b: String, star := Color(1.0, 0.82, 0.30)) -> void:
	var y := ROAD_Y + 0.62
	var out := PackedVector2Array([Vector2(-2.30, y + 0.86), Vector2(2.30, y + 0.86), Vector2(2.30, y - 0.10), Vector2(1.62, y - 0.72),
		Vector2(1.62, y - 1.30), Vector2(2.05, y - 1.30), Vector2(1.22, y - 2.18), Vector2(0.39, y - 1.30), Vector2(0.82, y - 1.30), Vector2(0.82, y - 0.72), Vector2(-2.30, y - 0.72)])
	var side := -1.0 if flip else 1.0 # seen from behind the arrow hangs on the other hand
	for i in out.size():
		out[i].x *= side
	if not flip:
		out.reverse()
	b.plate(out, 0.0, 0.24, paint, paint.darkened(0.55), 0.18)
	b.bulbs(SignBuilder.along(out, 0.36), 0.24, 0.055, Color(1.0, 0.88, 0.62))
	var parts := words.split("|")
	for i in parts.size():
		b.neon(parts[i], font, cap, Vector2(0.0, y + (0.08 if parts.size() == 1 else (0.46 - 0.76 * i))), 0.22, tube, 4.1)
	b.cabinet(Vector2(2.75, 1.02), 0.22, Color(0.95, 0.93, 0.86), paint.darkened(0.3), Vector2(-1.02 * side, y - 1.42), 0.0, 0.42, 0.05)
	b.letters(line_a, "block", 0.29, Vector2(-1.02 * side, y - 1.42 + 0.21), 0.20, 0.0, Color(0.10, 0.10, 0.11), Color.BLACK, 0.0, 2.45, 0.04)
	b.letters(line_b, "block", 0.29, Vector2(-1.02 * side, y - 1.42 - 0.21), 0.20, 0.0, Color(0.72, 0.10, 0.08), Color.BLACK, 0.0, 2.45, 0.04)
	var top := SignBuilder.star(0.62, 0.20, 8, Vector2(-1.55 * side, y + 1.28))
	b.plate(top, 0.0, 0.10, star, star.darkened(0.5), 0.75)


## Downtown and Midtown: a tall narrow sign that stands out from the wall, letters under each
## other. x points away from the wall, the wall is at x = -BLADE_OUT.
static func _blade(b: SignBuilder, flip: bool, face: Color, lip: Color, pic: String, words: String, font: String, cap: float, ink: Color, lit: float, tube: Color) -> void:
	var tall := words.length() * cap * 1.24 + 0.34
	var w := 1.0
	var top := tall * 0.5
	b.cabinet(Vector2(w, tall), 0.15, face, lip, Vector2.ZERO, 0.0, lit, 0.10)
	for i in words.length():
		var at := Vector2(0.0, top - 0.17 - cap * 0.62 - i * cap * 1.24)
		b.letters(words[i], font, cap, at, 0.14, 0.05, ink, ink.darkened(0.5), 0.95 if lit < 0.2 else 0.0, w - 0.26)
	b.tube(SignBuilder.rounded(Vector2(w - 0.13, tall - 0.13), 0.07), true, 0.022, 0.17, tube)
	if pic.is_empty():
		var tip := SignBuilder.star(0.60, 0.24, 8, Vector2(0.0, top + 0.42))
		b.plate(tip, 0.0, 0.14, tube, tube.darkened(0.5), 0.85)
	else:
		b.art(pic, Vector2(1.36, 1.36), Vector2(0.0, top + 0.56), 0.02, 0.17)
	if flip:
		return
	for y: float in [top - 0.35, -top + 0.35]:
		b.bar(Vector3(-BLADE_OUT, y, 0.0), Vector3(-w * 0.5, y, 0.0), 0.09, METAL)
	b.bar(Vector3(-BLADE_OUT + 0.05, -top, 0.0), Vector3(-BLADE_OUT + 0.05, top, 0.0), 0.11, METAL) # the mast on the wall


## Finished size of a sign: its box in its own space.
static func box_of(id: String) -> AABB:
	return mesh_for(id).get_aabb()


## `flip` builds the side that is seen from behind.
static func _design(id: String, b: SignBuilder, flip := false) -> void:
	match id:
		"road_gas":
			_roadside(b, Color(0.95, 0.93, 0.86), Color(0.09, 0.36, 0.28), "coin", "TAXACO", "fat", 0.62, Color(0.08, 0.40, 0.30), 0.50, "HONK IF", "IT HURTS")
		"road_wash":
			_roadside(b, Color(0.10, 0.45, 0.66), WHITE, "bubble", "MISTER|MEANOR", "round", 0.52, WHITE, 0.04, "HOT WAX $9", "WE SAW NOTHING")
		"road_pit":
			_roadside(b, Color(0.96, 0.75, 0.22), Color(0.09, 0.20, 0.27), "drop", "IFFY|LUBE", "race", 0.62, Color(0.07, 0.19, 0.27), 0.50, "THAT NOISE", "IS NORMAL")
		"road_pawn":
			_arrow(b, flip, Color(0.62, 0.10, 0.09), "SLEAZY|PAWN", "tube", 0.52, Color(1.0, 0.80, 0.30), "WE BUY", "REGRETS")
		"road_wine":
			_arrow(b, flip, Color(0.27, 0.07, 0.16), "Totaled|Wine", "script", 0.48, Color(1.0, 0.42, 0.52), "DRINK LOCAL", "CALL YOUR EX")
		"road_liquor":
			_arrow(b, flip, Color(0.06, 0.23, 0.20), "ABV|LIQUORS", "tube", 0.52, Color(0.45, 1.0, 0.62), "ICE COLD", "WARM ADVICE")
		"road_boat":
			_arrow(b, flip, Color(0.05, 0.17, 0.20), "KNOT|MY BOAT", "round", 0.52, Color(1.0, 0.45, 0.34), "LIVE BAIT", "SHY WORMS", Color(0.50, 0.95, 0.82))
		"road_six":
			_roadside(b, Color(0.97, 0.95, 0.89), Color(0.93, 0.52, 0.12), "", "SIX-|TWELVE", "fat", 0.56, Color(0.11, 0.26, 0.50), 0.55, "HOT DOGS", "SINCE TUESDAY")
		"road_guns":
			_roadside(b, Color(0.30, 0.17, 0.09), Color(0.17, 0.09, 0.05), "", "BASS PRO|SHOTS", "west", 0.52, CREAM, 0.0, "WORMS AND AMMO", "SAME FRIDGE")
		"road_hiccups":
			_roadside(b, Color(0.075, 0.075, 0.085), Color(0.95, 0.45, 0.12), "", "HICCUPS|POWER", "race", 0.60, Color(1.0, 0.47, 0.12), 0.0, "DYNO DAY", "HOLD YOUR BREATH")
		"road_drift_hr":
			_arrow(b, flip, Color(0.13, 0.08, 0.20), "DRIFT|HR", "tube", 0.56, Color(1.0, 0.36, 0.76), "MY DOOR IS", "SIDEWAYS", Color(0.55, 0.92, 1.0))
		"road_cussco":
			_roadside(b, Color(0.13, 0.14, 0.155), Color(0.66, 0.86, 0.20), "", "CUSSCO", "fat", 0.70, Color(0.76, 0.95, 0.25), 0.0, "BRAKES 2 FOR 1", "FRONT ONLY")
		"road_nein":
			_roadside(b, Color(0.96, 0.72, 0.10), Color(0.10, 0.10, 0.11), "", "NEIN", "army", 0.92, Color(0.09, 0.09, 0.10), 0.42, "SPEED BUMPS?", "NEIN")
		"road_club":
			_arrow(b, flip, Color(0.10, 0.03, 0.13), "LIVER", "club", 0.80, Color(1.0, 0.22, 0.60), "NO SNEAKERS", "NO MERCY", Color(0.46, 0.88, 1.0))
		"blade_bank":
			_blade(b, flip, Color(0.87, 0.32, 0.22), Color(0.72, 0.60, 0.36), "runner", "CHASED", "deco", 0.56, WHITE, 0.10, Color(1.0, 0.92, 0.75))
		"blade_parking":
			_blade(b, flip, Color(0.10, 0.25, 0.46), WHITE, "crying_p", "PARK", "round", 0.62, WHITE, 0.10, Color(0.55, 0.85, 1.0))
		"blade_apex_ish":
			_blade(b, flip, Color(0.05, 0.07, 0.09), Color(0.32, 0.86, 1.0), "", "APEX-ISH", "race", 0.46, Color(0.42, 0.90, 1.0), 0.0, CORAL)
		"blade_hiccups":
			_blade(b, flip, Color(0.075, 0.075, 0.085), Color(0.95, 0.45, 0.12), "", "HICCUPS", "race", 0.52, Color(1.0, 0.47, 0.12), 0.0, Color(1.0, 0.85, 0.55))
		"blade_market":
			_blade(b, flip, Color(0.95, 0.93, 0.98), Color(0.38, 0.24, 0.62), "bag", "PUBLICKS", "round", 0.44, Color(0.36, 0.22, 0.62), 0.50, Color(0.75, 0.55, 1.0))
		"blade_diner":
			_blade(b, flip, Color(0.80, 0.13, 0.16), Color(0.70, 0.72, 0.74), "ostrich", "DENIALS", "deco", 0.46, CREAM, 0.10, Color(0.35, 0.90, 0.95))
		"bank":
			b.cabinet(Vector2(11.8, 1.62), 0.32, Color(0.87, 0.32, 0.22), Color(0.72, 0.60, 0.36), Vector2.ZERO, 0.0, 0.42, 0.06)
			b.art("runner", Vector2(1.95, 1.95), Vector2(-5.0, 0.0), 0.30, 0.14)
			b.letters("CHASED BANK", "deco", 0.84, Vector2(0.75, 0.20), 0.30, 0.16, WHITE, Color(0.30, 0.30, 0.31), 0.95, 8.9)
			b.letters("Please stop running", "text", 0.25, Vector2(0.75, -0.54), 0.29, 0.03, CREAM, CREAM.darkened(0.4), 0.55, 8.0)
		"parking":
			b.cabinet(Vector2(10.4, 1.62), 0.26, Color(0.10, 0.25, 0.46), WHITE, Vector2(0.4, 0.0), 0.0, 0.25, 0.16)
			b.art("crying_p", Vector2(2.35, 2.35), Vector2(-4.75, 0.05), 0.24, 0.16, 0.32)
			b.letters("PARK 'N CRY", "round", 0.80, Vector2(1.05, 0.20), 0.24, 0.13, WHITE, Color(0.30, 0.33, 0.38), 0.95, 7.6)
			b.letters("First 10 minutes $28", "text", 0.27, Vector2(1.05, -0.52), 0.24, 0.03, Color(1.0, 0.80, 0.28), Color(0.5, 0.4, 0.1), 0.7, 7.4)
		"apex_ish":
			_neon(b, Vector2(12.6, 1.85), "APEX-ISH", "speed", 0.98, Color(0.32, 0.86, 1.0), "Close enough to the apex", CREAM)
			for s: float in [-1.0, 1.0]:
				for i in 3:
					var x := s * (5.75 - i * 0.42)
					b.tube(PackedVector2Array([Vector2(x - s * 0.28, 0.46), Vector2(x, 0.08), Vector2(x - s * 0.28, -0.30)]), false, 0.032, 0.30, CORAL, 1.0)
		"hiccups":
			b.cabinet(Vector2(12.6, 1.85), 0.30, Color(0.075, 0.075, 0.085), Color(0.95, 0.45, 0.12))
			var x := -5.55
			for part: Array in [["HI", 0.02], ["CC", 0.24], ["UPS", 0.02]]: # it jumps where a hiccup would
				var w := SignBuilder.width_of(str(part[0]), "race", 0.94)
				b.letters(str(part[0]), "race", 0.94, Vector2(x + w * 0.5, 0.20 + float(part[1])), 0.28, 0.16, Color(1.0, 0.47, 0.12), Color(0.35, 0.14, 0.04), 0.95)
				x += w + 0.10
			b.letters("POWER", "race", 0.94, Vector2(3.05, 0.20), 0.28, 0.16, WHITE, Color(0.32, 0.32, 0.34), 0.95, 4.9)
			b.letters("It's not a misfire, it's a personality", "text", 0.26, Vector2(0.0, -0.58), 0.28, 0.03, CREAM, CREAM.darkened(0.4), 0.6, 11.0)
		"drift_hr":
			_neon(b, Vector2(12.6, 1.85), "DRIFT HR", "tube", 0.98, Color(1.0, 0.36, 0.76), "We need to talk about your angle", Color(0.55, 0.92, 1.0), false)
			for lane: float in [0.0, 0.17]: # two skid marks
				var skid := PackedVector2Array()
				for i in 25:
					var t := i / 24.0
					skid.append(Vector2(lerpf(-5.8, 5.8, t), -0.34 - lane + sin(t * PI * 1.5) * 0.10 * (1.0 - t)))
				b.tube(skid, false, 0.024, 0.29, Color(0.55, 0.92, 1.0))
		"cussco":
			b.cabinet(Vector2(12.6, 1.85), 0.30, Color(0.13, 0.14, 0.155), Color(0.66, 0.86, 0.20))
			b.letters("CUSSCO", "fat", 0.98, Vector2(1.35, 0.20), 0.28, 0.18, Color(0.76, 0.95, 0.25), Color(0.22, 0.30, 0.06), 0.95, 8.4)
			b.letters("Brakes you can swear by", "text", 0.27, Vector2(1.35, -0.58), 0.28, 0.03, CREAM, CREAM.darkened(0.4), 0.6, 8.4)
			b.plate(SignBuilder.ellipse(Vector2(0.80, 0.80), Vector2(-4.75, 0.0)), 0.28, 0.08, Color(0.62, 0.64, 0.66), Color(0.25, 0.26, 0.27)) # a brake disc
			b.plate(SignBuilder.ellipse(Vector2(0.36, 0.36), Vector2(-4.75, 0.0)), 0.36, 0.05, Color(0.20, 0.21, 0.22), Color(0.12, 0.12, 0.13))
			for i in 12:
				var a := TAU * i / 12.0
				b.plate(SignBuilder.ellipse(Vector2(0.045, 0.045), Vector2(-4.75 + cos(a) * 0.58, sin(a) * 0.58), 8), 0.36, 0.004, Color(0.09, 0.09, 0.10), METAL)
			b.plate(SignBuilder.rounded(Vector2(0.56, 1.0), 0.16, Vector2(-4.05, 0.32)), 0.34, 0.16, Color(0.76, 0.95, 0.25), Color(0.22, 0.30, 0.06), 0.6)
		"nein":
			b.cabinet(Vector2(12.6, 1.85), 0.30, Color(0.96, 0.72, 0.10), Color(0.10, 0.10, 0.11), Vector2.ZERO, 0.0, 0.42)
			b.letters("NEIN SUSPENSION", "army", 0.80, Vector2(0.0, 0.20), 0.28, 0.16, Color(0.09, 0.09, 0.10), Color(0.02, 0.02, 0.02), 0.0, 11.4)
			b.letters("Is it comfortable? Nein.", "text", 0.28, Vector2(0.0, -0.56), 0.28, 0.03, Color(0.12, 0.10, 0.06), Color(0.05, 0.05, 0.05), 0.0, 11.0)
		"pawn":
			b.cabinet(Vector2(9.8, 1.80), 0.32, Color(0.98, 0.76, 0.20), Color(0.62, 0.10, 0.09), Vector2.ZERO, 0.0, 0.48)
			b.letters("SLEAZY PAWN", "slab", 0.82, Vector2(0.95, 0.20), 0.30, 0.15, Color(0.70, 0.09, 0.08), Color(0.28, 0.03, 0.03), 0.0, 7.2)
			b.letters("CASH FOR YOUR REGRETS", "text", 0.26, Vector2(0.95, -0.55), 0.30, 0.03, Color(0.16, 0.09, 0.05), Color(0.05, 0.03, 0.02), 0.0, 7.0)
			for p: Vector2 in [Vector2(-4.32, 0.34), Vector2(-3.42, 0.34), Vector2(-3.87, -0.38)]: # the pawnbroker's three balls
				b.plate(SignBuilder.ellipse(Vector2(0.37, 0.37), p), 0.30, 0.12, Color(0.86, 0.58, 0.12), Color(0.45, 0.28, 0.04))
				b.tube(SignBuilder.ellipse(Vector2(0.37, 0.37), p, 20), true, 0.034, 0.45, Color(1.0, 0.36, 0.14))
			b.bulbs(SignBuilder.along(SignBuilder.rounded(Vector2(9.62, 1.62), 0.10), 0.42), 0.32, 0.055, Color(1.0, 0.92, 0.70))
		"wine":
			_neon(b, Vector2(9.8, 1.85), "Totaled Wine", "script", 0.72, Color(1.0, 0.33, 0.45), "& more. Always more.", Color(1.0, 0.82, 0.55))
			b.art("bottle", Vector2(1.5, 1.5), Vector2(-4.55, 0.55), 0.26, 0.12)
		"six":
			b.cabinet(Vector2(9.8, 1.75), 0.30, Color(0.97, 0.95, 0.89), Color(0.55, 0.57, 0.60), Vector2.ZERO, 0.0, 0.55)
			for band: Array in [[-0.60, 0.17, Color(0.93, 0.52, 0.12)], [-0.40, 0.10, Color(0.12, 0.30, 0.55)]]:
				b.plate(SignBuilder.rounded(Vector2(9.60, band[1]), 0.02, Vector2(0.0, band[0])), 0.27, 0.012, band[2], band[2], 0.55)
			b.letters("SIX-TWELVE", "fat", 0.72, Vector2(0.0, 0.34), 0.27, 0.13, Color(0.11, 0.26, 0.50), Color(0.05, 0.10, 0.2), 0.0, 8.8)
			b.letters("Open 6 to 12. We never say which.", "text", 0.17, Vector2(0.0, -0.61), 0.28, 0.02, WHITE, WHITE.darkened(0.3), 0.6, 8.8)
		"liquor":
			_neon(b, Vector2(9.8, 1.85), "ABV LIQUORS", "tube", 0.86, Color(0.40, 1.0, 0.58), "Learn your ABVs", Color(1.0, 0.72, 0.60))
		"pit":
			_classic(b, Vector2(9.4, 1.78), Color(0.96, 0.75, 0.22), Color(0.09, 0.20, 0.27), "drop", Vector2(1.95, 1.95), "IFFY LUBE", "race", 0.90, Color(0.07, 0.19, 0.27), "Probably fine.", Color(0.10, 0.16, 0.20))
		"wash":
			b.cabinet(Vector2(10.2, 1.70), 0.30, Color(0.10, 0.45, 0.66), WHITE, Vector2(0.55, 0.0), 0.0, 0.34, 0.42)
			b.art("bubble", Vector2(2.75, 2.75), Vector2(-4.75, 0.32), 0.28, 0.18)
			b.letters("MISTER MEANOR", "round", 0.76, Vector2(1.55, 0.24), 0.28, 0.15, WHITE, Color(0.22, 0.36, 0.44), 0.95, 7.3)
			b.letters("CAR WASH", "round", 0.30, Vector2(1.55, -0.50), 0.28, 0.06, Color(1.0, 0.76, 0.86), Color(0.5, 0.25, 0.34), 0.8, 7.0)
		"wash_offer":
			b.cabinet(Vector2(6.2, 0.66), 0.10, Color(0.99, 0.62, 0.74), WHITE, Vector2.ZERO, 0.0, 0.5, 0.2)
			b.letters("JET WASH  −1★ HEAT", "round", 0.31, Vector2.ZERO, 0.09, 0.05, Color(0.09, 0.27, 0.40), Color(0.04, 0.12, 0.2), 0.0, 5.7)
		"wash_end":
			b.cabinet(Vector2(6.1, 1.02), 0.16, Color(0.10, 0.45, 0.66), WHITE, Vector2.ZERO, 0.0, 0.34, 0.2)
			b.letters("WASHES OFF MISDEMEANORS", "round", 0.36, Vector2.ZERO, 0.15, 0.06, WHITE, Color(0.22, 0.36, 0.44), 0.9, 5.6)
		"gas":
			b.cabinet(Vector2(9.6, 1.52), 0.30, Color(0.95, 0.93, 0.86), Color(0.09, 0.36, 0.28), Vector2(0.2, 0.0), 0.0, 0.50, 0.10)
			b.art("coin", Vector2(2.2, 2.2), Vector2(-4.55, 0.10), 0.28, 0.16)
			b.letters("TAXACO", "fat", 0.86, Vector2(-0.05, 0.14), 0.28, 0.16, Color(0.08, 0.40, 0.30), Color(0.03, 0.18, 0.13), 0.0, 5.6)
			b.letters("Mostly tax", "text", 0.23, Vector2(-0.05, -0.53), 0.28, 0.03, Color(0.86, 0.38, 0.14), Color(0.4, 0.16, 0.05), 0.0, 5.4)
			b.art("prices", Vector2(1.72, 1.72), Vector2(4.05, 0.05), 0.28, 0.10, 0.08)
		"club":
			b.cabinet(Vector2(9.4, 2.30), 0.22, Color(0.035, 0.025, 0.045), Color(0.20, 0.08, 0.17))
			b.neon("LIVER", "club", 1.34, Vector2(0.0, 0.24), 0.20, Color(1.0, 0.22, 0.60), 8.2)
			b.letters("BOTTLE SERVICE. LAST CALL WAS A SUGGESTION.", "text", 0.20, Vector2(0.0, -0.84), 0.20, 0.03, Color(0.50, 0.90, 1.0), Color(0.1, 0.3, 0.4), 0.9, 8.2)
		"diner":
			b.cabinet(Vector2(9.0, 2.05), 0.34, Color(0.96, 0.93, 0.86), Color(0.70, 0.72, 0.74), Vector2.ZERO, 0.0, 0.42, 1.0)
			b.art("ostrich", Vector2(2.25, 2.25), Vector2(-3.75, 0.10), 0.32, 0.14)
			b.letters("Denial's", "diner", 0.98, Vector2(0.85, 0.24), 0.32, 0.16, Color(0.80, 0.13, 0.16), Color(0.32, 0.04, 0.05), 0.5, 6.0)
			b.letters("OPEN 24 HOURS. ALLEGEDLY.", "text", 0.22, Vector2(0.85, -0.66), 0.32, 0.03, Color(0.10, 0.36, 0.40), Color(0.04, 0.15, 0.17), 0.0, 5.6)
			b.tube(SignBuilder.rounded(Vector2(9.22, 2.27), 1.1, Vector2.ZERO, 12), true, 0.045, 0.24, Color(0.35, 0.90, 0.95))
		"guns":
			b.cabinet(Vector2(9.6, 1.85), 0.30, Color(0.30, 0.17, 0.09), Color(0.17, 0.09, 0.05), Vector2.ZERO, 0.0, 0.0, 0.05)
			for y: float in [-0.45, 0.0, 0.45]:
				b.plate(SignBuilder.rounded(Vector2(9.44, 0.022), 0.008, Vector2(0.0, y)), 0.27, 0.004, Color(0.10, 0.055, 0.03), Color(0.1, 0.05, 0.03))
			b.art("bass", Vector2(2.9, 1.45), Vector2(-3.25, 0.02), 0.28, 0.14, 0.10)
			b.letters("BASS PRO SHOTS", "west", 0.62, Vector2(1.45, 0.24), 0.28, 0.14, CREAM, Color(0.36, 0.28, 0.16), 0.75, 6.2)
			b.letters("Fishing. Hunting. Poor judgment.", "text", 0.24, Vector2(1.45, -0.46), 0.28, 0.03, Color(0.98, 0.72, 0.34), Color(0.4, 0.25, 0.1), 0.6, 6.0)
		"market":
			_classic(b, Vector2(9.6, 1.55), Color(0.95, 0.93, 0.98), Color(0.38, 0.24, 0.62), "bag", Vector2(1.75, 1.75), "PUBLICKS", "round", 0.80, Color(0.36, 0.22, 0.62), "Subs. Also groceries.", Color(0.86, 0.38, 0.12))
		"warehouse":
			_classic(b, Vector2(15.0, 2.30), Color(0.16, 0.18, 0.21), Color(0.93, 0.62, 0.20), "box", Vector2(2.5, 2.5), "PRIME SUSPECT", "text", 1.05, WHITE, "LOGISTICS.  It said delivered.", Color(1.0, 0.68, 0.24), 0.0)
		"hangar":
			_classic(b, Vector2(18.0, 2.90), Color(0.96, 0.83, 0.22), Color(0.12, 0.13, 0.15), "plane", Vector2(5.0, 2.5), "SPITE AIRLINES", "race", 1.15, Color(0.10, 0.11, 0.13), "You can stand.", Color(0.16, 0.15, 0.13), 0.35)
		"police":
			b.cabinet(Vector2(11.4, 1.75), 0.24, Color(0.07, 0.12, 0.20), Color(0.72, 0.74, 0.77), Vector2.ZERO, 0.0, 0.0, 0.04)
			b.art("police", Vector2(1.95, 1.95), Vector2(-4.75, 0.0), 0.22, 0.12)
			b.letters("METRO POLICE", "block", 0.86, Vector2(0.95, 0.20), 0.22, 0.14, WHITE, Color(0.35, 0.37, 0.4), 0.85, 8.2, 0.06)
			b.letters("To serve, mostly", "text", 0.27, Vector2(0.95, -0.56), 0.22, 0.03, Color(0.95, 0.80, 0.48), Color(0.4, 0.3, 0.15), 0.5, 8.0)
		"villa":
			b.art("yard", Vector2(3.6, 1.8), Vector2.ZERO, 0.0, 0.10, 0.10, CREAM.darkened(0.2))

