class_name DowntownCivic
extends RefCounted
## ART-010. Render the five stand-alone landmarks through the district batches.
## HeroBankVault exclusively owns its facade, physics, lights and interaction.
const Batches := preload("res://core/world/downtown_batches.gd")
const BANK := &"bank_ref"
const HALL := &"civic_hall"
const TOE_Z := 13.12
const FILES := {
	BANK: "chased_bank", HALL: "history_hall",
	&"tower_bronze_fins": "bronze_fins", &"tower_pale_grid": "pale_grid",
	&"tower_blue_steps": "blue_steps", &"tower_red_panels": "red_panels",
}
const HEIGHT := {
	BANK: 27.692, HALL: 30.56, &"tower_bronze_fins": 188.0,
	&"tower_pale_grid": 76.0, &"tower_blue_steps": 84.0, &"tower_red_panels": 72.0,
}
# Local X, Z, width, depth, roof Y. The doors on these five solids are exterior
# destinations. Their apron stays clear of body collision and occlusion.
const TIERS := {
	HALL: [[0, 0, 21, 25, 20.306], [6.867, 8.697, 6.18, 6.38, 22.66],
		[6.867, 8.697, 4.6, 4.7, 25.5], [6.867, 8.697, 2.1, 2.1, 29.0]],
	&"tower_bronze_fins": [[0, -0.38, 20.88, 18.6, 9.45],
		[0, 0, 16.176, 16.176, 43.3], [-0.674, 0.674, 14.828, 14.828, 73.7],
		[0, 0, 13.48, 13.48, 108.4], [-0.674, 0.674, 12.132, 12.132, 137.5],
		[0, 0.674, 10.784, 12.132, 160.4], [0, 0, 10.784, 10.784, 181.2],
		[0, 0, 7.48, 7.48, 182.22]],
	&"tower_pale_grid": [[0, -0.38, 24.88, 16.6, 6.41],
		[-4.908, -0.37, 13.75, 13.27, 71.58], [-5.92, -1.131, 9.776, 9.305, 76.0]],
	&"tower_blue_steps": [[0, -0.38, 20.88, 17.6, 6.29],
		[0, -0.41, 19.19, 15.975, 35.92], [0.692, -0.38, 17.28, 15.71, 55.63],
		[1.48, -0.944, 15.05, 14.2, 68.77], [2.22, -0.8, 13.24, 12.6, 75.37],
		[2.65, -1.1, 10.96, 10.792, 78.91], [2.65, -1.26, 8.2, 8.143, 84.0]],
	&"tower_red_panels": [[0, -0.38, 22.88, 16.6, 7.44],
		[0, -0.34, 21.886, 15.82, 63.496], [2.06, -0.345, 17.65, 14.819, 66.955],
		[3.42, -0.67, 8.27, 9.264, 72.0]],
}


static func handles(kind: StringName) -> bool:
	return TIERS.has(kind)


## Load only when a Downtown swap is requested. Callers can supply their own
## preloaded dictionary instead. Keep it alive until the generation commits.
static func resources() -> Dictionary:
	var out := {}
	for kind: StringName in FILES:
		var path := "res://assets/downtown/%s.glb" % FILES[kind]
		if ResourceLoader.exists(path, "PackedScene"):
			out[kind] = ResourceLoader.load(path, "PackedScene") as PackedScene
	return out


static func _valid_part(node: MeshInstance3D, count: int) -> bool:
	if node.mesh == null or node.mesh.get_surface_count() != count:
		return false
	for i: int in count:
		if node.get_active_material(i) == null:
			return false
	# A single identity-space mesh can be batched without losing an authored
	# parent transform. Reject a changed hierarchy instead of silently recentering.
	var cursor: Node = node
	while cursor != null:
		if cursor is Node3D and not (cursor as Node3D).transform.is_equal_approx(Transform3D.IDENTITY):
			return false
		cursor = cursor.get_parent()
	return true


static func _parts(node: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.find_children("*", "MeshInstance3D", true, false):
		out.append(child as MeshInstance3D)
	return out


static func _instance(art: Dictionary, kind: StringName) -> Node3D:
	var scene := art.get(kind) as PackedScene
	if scene == null or not scene.can_instantiate():
		return null
	var instance := scene.instantiate()
	if not instance is Node3D:
		if instance != null:
			instance.free()
		return null
	return instance as Node3D


static func _bank(chunk: DistrictChunk3D) -> HeroBankVault:
	return chunk.get_node_or_null("HeroBankVault") as HeroBankVault


## Both directions require a live facade. During unload the district may be
## leaving the tree, so do not require is_inside_tree() for a restore.
static func _replaceable_bank(chunk: DistrictChunk3D) -> HeroBankVault:
	if not is_instance_valid(chunk):
		return null
	var bank := _bank(chunk)
	if not is_instance_valid(bank) or bank.live_front() == null:
		return null
	return bank


static func _grade(chunk: DistrictChunk3D, bank: HeroBankVault) -> float:
	var toe := bank.transform * Vector3(0, 0, TOE_Z)
	var top := DistrictPaving.top_over(chunk, Vector2(toe.x, toe.z))
	if not is_finite(top):
		top = chunk.sample_local_terrain_y(toe.x, toe.z)
	return top - bank.position.y


static func _legend(shell: Node3D) -> MeshInstance3D:
	var parts := _parts(shell)
	if parts.size() != 2:
		return null
	var legend := parts[0] if parts[0].name == &"BankLegend" else parts[1]
	var body := parts[1] if legend == parts[0] else parts[0]
	if legend.name != &"BankLegend" or not _valid_part(legend, 1) or not _valid_part(body, 2):
		return null
	if absf(body.mesh.get_aabb().end.y - float(HEIGHT[BANK])) > 0.05:
		return null
	return legend


## Empty means all six resources and placements passed source-contract preflight.
## No meshes, transforms or colliders are submitted until every asset is present.
static func prepare(blocks: Array[Dictionary], art: Dictionary, chunk: DistrictChunk3D) -> String:
	if not is_instance_valid(chunk) or chunk.is_queued_for_deletion():
		return "Missing Downtown chunk"
	var bank := _replaceable_bank(chunk)
	if bank == null:
		return "Missing active HeroBankVault front"
	var grade := _grade(chunk, bank)
	if not is_finite(grade) or absf(0.4 - grade) > (TOE_Z - 10.0) / 4.0:
		return "Bank approach exceeds 1 in 4"
	var lots := {}
	for block: Dictionary in blocks:
		for lot: Dictionary in block["lots"]:
			var kind := StringName(lot["kind"])
			if not FILES.has(kind):
				continue
			if lots.has(kind) or bool(lot["solid"]) == (kind == BANK):
				return "Duplicate or invalid civic lot %s" % kind
			lots[kind] = lot
	var meshes: Dictionary[StringName, Mesh] = {}
	for kind: StringName in FILES:
		if not lots.has(kind):
			return "Missing civic lot %s" % kind
		var lot: Dictionary = lots[kind]
		var xf: Transform3D = lot["transform"]
		if not xf.is_finite() or not xf.basis.is_equal_approx(Basis(Vector3.UP, float(lot["yaw"]))):
			return "Unexpected civic transform %s" % kind
		if kind == BANK:
			if not xf.basis.is_equal_approx(bank.basis) or Vector2(xf.origin.x, xf.origin.z).distance_to(Vector2(bank.position.x, bank.position.z)) > 0.005:
				return "Bank reference moved away from the vault"
		var node := _instance(art, kind)
		if node == null:
			return "Missing civic resource %s" % kind
		var valid := false
		if kind == BANK:
			valid = _legend(node) != null
		else:
			var parts := _parts(node)
			if parts.size() == 1 and _valid_part(parts[0], 2):
				var mesh := parts[0].mesh
				var box := mesh.get_aabb()
				valid = absf(box.position.y) < 0.04 and absf(box.end.y - float(HEIGHT[kind])) < 0.05
				if valid:
					meshes[kind] = mesh
		node.free()
		if not valid:
			return "Unexpected civic mesh, material or origin %s" % kind
	# The POI is hand placed. Its slab height wins over a terrain sample at the
	# middle of the overhanging envelope. This dictionary stays in chunk space.
	var ref: Dictionary = lots[BANK]
	ref["transform"] = bank.transform
	ref["base_y"] = bank.position.y
	ref["door"] = bank.transform * Vector3(0, 0.4, 10)
	var bounds: AABB = ref["bounds"]
	bounds.position.y = bank.position.y
	ref["bounds"] = bounds
	for kind: StringName in meshes:
		var far := BuildingArchitect.get_world_cull_dist() if kind == HALL else BuildingArchitect.VISIBILITY_END
		if not Batches.register_asset(kind, meshes[kind], [], null, null, far):
			return "Could not register %s" % kind
	return ""


static func _volume(arch: BuildingArchitect, xf: Transform3D, row: Array, bottom: float, inset: float = 0.8) -> void:
	var h := float(row[4]) - bottom
	var p := xf * Vector3(row[0], bottom + h * 0.5, row[1])
	var size := Vector3(row[2], h, row[3])
	var yaw := xf.basis.get_euler().y
	arch._colliders.append({"center": p, "size": size, "rot_y": yaw})
	if h > 5.0 and minf(size.x, size.z) > inset * 2.0 + 4.0:
		var occ := size - Vector3(inset * 2.0, 0.5, inset * 2.0)
		arch._occluder_boxes.append({"center": p, "size": occ, "rot_y": yaw})


## Called instead of the generic full-envelope collider for these five solids.
static func stage_lot(arch: BuildingArchitect, lot: Dictionary) -> bool:
	var kind := StringName(lot["kind"])
	var xf: Transform3D = lot["transform"]
	if not handles(kind) or not Batches.add(arch, kind, xf, Color.WHITE, false):
		return false
	var floor_y := 0.0
	for row: Array in TIERS[kind]:
		_volume(arch, xf, row, floor_y, 1.75 if kind == &"tower_bronze_fins" else 0.8)
		floor_y = float(row[4])
	match kind:
		&"tower_pale_grid":
			_volume(arch, xf, [6.986, -0.707, 9.31, 13.503, 37.27], 6.41)
		&"tower_red_panels":
			_volume(arch, xf, [-3.69, -0.26, 4.454, 6.852, 69.79], 66.955)
		&"tower_bronze_fins":
			# Leave the crown hollow. Four narrow rails guard its open fins.
			for side: float in [-1.0, 1.0]:
				_volume(arch, xf, [side * 5.34, 0, 0.3, 6.0, 188], 181.2)
				_volume(arch, xf, [0, side * 5.34, 6.0, 0.3, 188], 181.2)
	return true


## Alternative bulk path. Call after prepare() and skip these kinds in the
## generic emitter. The caller owns the single shared flush for this generation.
static func emit(arch: BuildingArchitect, blocks: Array[Dictionary], _quality: String) -> bool:
	for block: Dictionary in blocks:
		for lot: Dictionary in block["lots"]:
			if handles(StringName(lot["kind"])) and not stage_lot(arch, lot):
				Batches.discard(arch)
				return false
	return true


static func _roof(root: Node3D, points: PackedVector3Array) -> void:
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var shape := CollisionShape3D.new()
	shape.shape = hull
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.add_child(shape)
	root.add_child(body)


## Roof extension begins exactly above the existing solid ceiling at Y 7.8.
## No volume crosses the teller room, front colonnade or van apron.
static func bank_details(root: Node3D, has_bank_front: bool) -> void:
	if not has_bank_front:
		return
	root.add_child(Build.static_box_body(Vector3(24.8, 7.76, 20.8), Vector3(0, 11.68, 0), PhysicsLayers.STATIC))
	root.add_child(Build.static_box_body(Vector3(25.9, 3.218, 23.94), Vector3(0, 17.169, 0.985), PhysicsLayers.STATIC))
	var gable := PackedVector3Array()
	for z: float in [9.75, 12.84]:
		gable.append(Vector3(-12.8, 18.778, z))
		gable.append(Vector3(12.8, 18.778, z))
		gable.append(Vector3(0, 24.42, z))
	_roof(root, gable)
	var dome := PackedVector3Array()
	for ring: Vector2 in [Vector2(5.26, 18.778), Vector2(5.26, 23.35), Vector2(3.72, 25.64), Vector2(0.58, 26.62)]:
		for i: int in 12:
			var a := i * TAU / 12.0
			dome.append(Vector3(6.803 + ring.x * cos(a), ring.y, 4.127 + ring.x * sin(a)))
	_roof(root, dome)
	for x: float in [-9.0, -5.0, 5.0, 9.0]:
		# Preserve the original 1.1 m core. Four skirts close the plinth around it.
		for side: float in [-1.0, 1.0]:
			root.add_child(Build.static_box_body(Vector3(0.34, 1.73, 1.78), Vector3(x + side * 0.72, 0.865, 11.4), PhysicsLayers.STATIC))
			root.add_child(Build.static_box_body(Vector3(1.1, 1.73, 0.34), Vector3(x, 0.865, 11.4 + side * 0.72), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(1.45, 8.36, 1.45), Vector3(x, 11.38, 11.4), PhysicsLayers.STATIC))
	for side: float in [-1.0, 1.0]:
		root.add_child(Build.static_box_body(Vector3(1.52, 0.4, 2.48), Vector3(side * 3.13, 0.2, 11.88), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(0.09, 1.2, 2.36), Vector3(side * 2.487, 0.84, 11.9), PhysicsLayers.STATIC))


static func _approach(root: Node3D, grade: float) -> void:
	var top := Vector3(0, 0.4, 10)
	var toe := Vector3(0, grade, TOE_Z)
	var tilt := Basis(Vector3.RIGHT, atan2(top.y - toe.y, toe.z - top.z))
	var center := (top + toe) * 0.5 - tilt.y * 0.11
	var stone := Build.facade(Color(0.88, 0.84, 0.76), "sidewalk")
	var ramp := Build.add_solid_box(root, Vector3(4.4, 0.22, top.distance_to(toe)), center, stone, PhysicsLayers.STATIC)
	ramp.name = "BankApproach"
	ramp.basis = tilt


## Last fallible step of a district swap. A rejected replacement leaves the
## current front in place, even if the current front is already civic.
static func commit_bank(chunk: DistrictChunk3D, art: Dictionary) -> bool:
	var bank := _replaceable_bank(chunk)
	if bank == null or chunk.is_queued_for_deletion():
		return false
	var grade := _grade(chunk, bank)
	if not is_finite(grade) or absf(grade - 0.4) > (TOE_Z - 10.0) / 4.0:
		return false
	var shell := _instance(art, BANK)
	if shell == null:
		return false
	var legend := _legend(shell)
	if legend == null:
		shell.free()
		return false
	legend.name = "Sign_bank"
	legend.add_to_group(&"shop_signs")
	legend.set_meta(&"no_stop_batch", true)
	legend.visibility_range_end = SignKit.SEE_M
	shell.name = "CivicShell"
	bank_details(shell, true)
	_approach(shell, grade)
	return bank.replace_front(shell)


## Only for unload or disable. Never call this to roll back a failed commit.
## False means the caller must not retire the current district as restored.
static func restore_bank(chunk: DistrictChunk3D) -> bool:
	var bank := _replaceable_bank(chunk)
	if bank == null:
		return false
	if not bank.civic_active():
		return true
	return bank.replace_front(null)
