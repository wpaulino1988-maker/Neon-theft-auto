class_name RoadsideLook
extends RefCounted
## Old Florida's roadside (US 1, Highway A1A) for the buildings along the roads that BuildingArchitect
## doesn't make: Southside Pawn, the Crossroads stop and the bait shop on Mystery Pier.
## The shapes are CityBits', so they share its one picture and one material.

const CREAM := Color(0.95, 0.92, 0.84)
const TURQUOISE := Color(0.22, 0.62, 0.62)
const CORAL := Color(0.90, 0.42, 0.33)
const FADED := Color(0.50, 0.66, 0.64)

## The stops that get it. The rest of the coast's stops keep the look they have.
const STOPS := {"stop_store_pawn": CORAL, "stop_pit_junction": TURQUOISE}
## Will's moving motel signs, which point at the building next door.
const MOTELS := {"stop_store_pawn": &"gator_motel", "stop_pit_junction": &"sleepish_motel"}
const BAIT_SHEET := "res://assets/textures/signs/wall_art.png"


static func wears(poi_id: String) -> bool:
	return STOPS.has(poi_id)


## A store in its own metres (HeroRoadsideStop): the front wall stands at z = 3, the roof ends at y = 4.83.
static func dress_store(root: Node3D, poi_id: String) -> void:
	if not wears(poi_id):
		return
	for i: int in 4:
		_put(root, &"zigzag_roof", Transform3D(Basis.IDENTITY, Vector3((float(i) - 1.5) * 3.35, 4.80, 3.86)), CREAM if i % 2 == 0 else STOPS[poi_id])
	for x: float in [-5.6, -3.9, 3.9, 5.6]: # pierced blocks on the front, clear of the door
		_put(root, &"breeze_screen", Transform3D(Basis(Vector3.UP, -PI * 0.5).scaled(Vector3.ONE), Vector3(x + 0.8, 0.28, 3.30)), CREAM)
	_motel(root, poi_id, Vector3(-11.0, 0.12, 8.2))


## A pit stop keeps its own front; only the motel sign by the road and the block walls beside it are new.
static func dress_pit(root: Node3D, poi_id: String) -> void:
	if not wears(poi_id):
		return
	for side: float in [-1.0, 1.0]:
		for z: float in [-5.4, -3.8, -2.2]:
			_put(root, &"breeze_screen", Transform3D(Basis.IDENTITY, Vector3(side * 7.85, 0.12, z - 0.8)), CREAM)
	_motel(root, poi_id, Vector3(-11.0, 0.12, 8.2))


## A motel sign on two posts, the same on both sides.
static func _motel(root: Node3D, poi_id: String, at: Vector3) -> void:
	_put(root, &"sign_post", Transform3D(Basis.IDENTITY, at), CREAM)
	root.add_child(Build.static_box_body(Vector3(1.5, 7.0, 0.4), at + Vector3(0.0, 3.5, 0.0), PhysicsLayers.STATIC))
	if not CityBits.has_moving():
		return
	var sign_: StringName = MOTELS[poi_id]
	var size := CityBits.moving_size(sign_, 4.4 if sign_ == &"gator_motel" else 3.2)
	for side: float in [0.0, PI]:
		var turn := Basis(Vector3.UP, side)
		_put(root, &"moving_sign", Transform3D(turn.scaled_local(size), at + Vector3(0.0, 3.3, 0.0) + turn.z * 0.10), CREAM, CityBits.moving_number(sign_))


## The bait shop: floor at y = 0 of `at`, its counter along the +Z of `at`. False without the pieces.
static func bait_shop(root: Node3D, at: Transform3D) -> bool:
	if not _put(root, &"bait_shack", at, FADED):
		return false
	var sheet := Build._load_tex(BAIT_SHEET)
	if sheet != null: # worms over the counter, the cooler on the side towards the beach
		_board(root, at * Transform3D(Basis.IDENTITY, Vector3(0.0, 4.08, 2.92)), 2.55, sheet, 0.0)
		_board(root, at * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(2.62, 1.55, 0.6)), 1.9, sheet, 768.0)
	return true


## One of Will's two bait signs from the sheet of wall paint, 3 : 2, on its own boards.
static func _board(root: Node3D, at: Transform3D, wide: float, sheet: Texture2D, from: float) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(wide, wide / 1.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = sheet
	mat.uv1_offset = Vector3(from / 4096.0, 1536.0 / 4096.0, 0.0)
	mat.uv1_scale = Vector3(768.0 / 4096.0, 512.0 / 4096.0, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.9
	quad.material = mat
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.transform = at
	node.visibility_range_end = 260.0
	root.add_child(node)


static func _put(root: Node3D, what: StringName, at: Transform3D, colour: Color, number := -1.0) -> bool:
	var node := CityBits.single(what, colour, number if number >= 0.0 else fposmod(at.origin.x * 0.37 + at.origin.z * 0.23, 1.0))
	if node == null:
		return false
	node.transform = at
	root.add_child(node)
	return true
