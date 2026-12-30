extends Node3D
## AIR-002. GLB nose directions are measured in PlaneVisual local space.
const NeedArt := preload("res://tests/need_art.gd")
const NOSE := {
	"supermarine_spitfire": Vector3.LEFT,
	"f22_raptor": Vector3.FORWARD,
	"prop_plane": Vector3.BACK,
	"global_6000_jet": Vector3.BACK,
	"airliner_787": Vector3.BACK,
	"merc_hovercar": Vector3.BACK,
}
var failures := 0
var checks := 0
var runs := 0

func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("AIR002 " + msg)

func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	var quality := SettingsManager.graphics_quality
	SettingsManager.graphics_quality = "medium"
	var world := AuditRun.acquire_world(self)
	for i in 5:
		await get_tree().physics_frame
	_check(world.is_inside_tree(), "real island loaded")
	for key: String in NOSE:
		await _drive(key, "apron", Vector3(-646,2.06,473), Vector3.RIGHT, 14.0, 2.0)
		await _drive(key, "runway", Vector3(-650,2.14,508), Vector3.RIGHT, 20.0, 2.08)
		await _drive(key, "north lip", Vector3(-646,2.06,473), Vector3.BACK, 23.0, 2.08)
		await _drive(key, "south lip", Vector3(-411,2.06,543), Vector3.FORWARD, 23.0, 2.08)
		await _drive(key, "taxiway", Vector3(-646,2.06,473), Vector3.FORWARD, 23.0, 2.04)
	SettingsManager.graphics_quality = quality
	_check(runs == 30,"all six aircraft and five routes executed")
	if failures == 0:
		print("PASS fleet_taxi_audit: %d runs, %d checks" % [runs,checks])
	else:
		print("FAIL fleet_taxi_audit: %d failures of %d" % [failures,checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if failures else 0)

func _geometry(plane: PlaneVehicle, visual: Node3D, label: String) -> void:
	var bounds := AABB()
	var inv := plane.global_transform.affine_inverse()
	var models := 0
	for node in visual.find_children("*","MeshInstance3D",true,false):
		var part := node as MeshInstance3D
		if part.mesh == null or not part.visible:
			continue
		if part.mesh is ArrayMesh:
			models += 1
		var aabb := (inv * part.global_transform) * part.get_aabb()
		bounds = bounds.merge(aabb) if bounds.has_surface() else aabb
	_check(models > 0, label + " imported mesh present")
	var size := Vector3.ZERO
	for node in plane.get_children():
		if node is CollisionShape3D and node.shape is BoxShape3D and not node.disabled:
			size = (node.shape as BoxShape3D).size
			break
	print("FLEET geometry ",label," box=",size," visible=",bounds.size)
	_check(size.is_equal_approx(plane._size_m) and size.distance_to(bounds.size) < (0.25 if plane.model_id == "prop_plane" else 0.15), label + " collider matches fitted geometry")

func _drive(key: String, route: String, start: Vector3, direction: Vector3, distance: float, height: float) -> void:
	var label := key + " " + route
	var plane := VehicleSpawner.spawn(self,key,start,atan2(direction.x,direction.z)) as PlaneVehicle
	_check(plane != null and plane.model_id == key, label + " spawned")
	if plane == null:
		return
	for i in 8:
		await get_tree().physics_frame
	print("FLEET start ",label,plane.position,plane.is_on_floor())
	var visual := plane.get_node("PlaneVisual") as Node3D
	var axis: Vector3 = NOSE[key]
	var file := str(VehicleVisuals.load_vehicle_entry(key).get("body_glb", ""))
	if key == "airliner_787":
		file = PlaneVehicle.MODEL_PATH.get_base_dir().path_join("scene.bin")
	if not NeedArt.here(file):
		axis = Vector3.BACK # the plain plane that stands in points along the flight axis
	if route == "runway" and not NeedArt.skip_part("fleet_taxi_audit", "2 checks of the model's size on " + key, file):
		_geometry(plane, visual, label)
	var nose := (visual.global_basis * axis).normalized()
	_check(nose.dot(direction) > 0.999 and plane.global_basis.z.dot(direction) > 0.999,label + " aligned before taxi")
	_check(plane.is_on_floor() and absf(plane.position.y - start.y + 0.06) < 0.025, label + " settled on expected surface")
	var pilot := Node3D.new()
	add_child(pilot)
	var hover := key == "merc_hovercar"
	if not hover and route != "apron":
		plane.velocity = direction * 9.0
	plane.enter_seat(pilot)
	GameSession.set_active_pawn(plane)
	var cmd := PawnInput.new()
	var origin := plane.global_position
	var progress := 0.0
	var peak := 0.0
	for tick in 480:
		cmd.trigger_r = 0.065 if hover else (1.0 if plane.throttle < 0.85 else 0.0)
		plane.apply_pawn_input(cmd, 1.0 / 60.0)
		progress = (plane.position - origin).dot(direction)
		peak = maxf(peak,plane.velocity.length())
		if plane.hp < plane.max_hp or plane.wrecked:
			for i in plane.get_slide_collision_count():
				var contact := plane.get_slide_collision(i)
				var hit := contact.get_collider() as Node
				print("FLEET contact ",label," at=",contact.get_position()," normal=",contact.get_normal()," collider=",hit.get_path() if hit else "unknown")
			break
		if progress >= distance:
			break
		await get_tree().physics_frame
	var travel := plane.global_position - origin
	print("FLEET ",label," travel=",travel," y=",plane.position.y," peak=",peak," hp=",plane.hp," nose=",nose)
	_check(plane.hp == plane.max_hp and not plane.wrecked, label + " intact")
	_check(progress >= distance and absf(plane.position.y - height) < 0.022, label + " arrived on expected deck")
	_check(travel.normalized().dot(nose) > 0.999 and travel.slide(direction).length() < 0.25, label + " nose first along requested track")
	_check(peak > 3.0 and peak < (8.0 if hover else 22.0), label + " taxi speed")
	runs += 1
	if plane.driver == pilot:
		plane.exit_seat(pilot)
	GameSession.set_active_pawn(null)
	plane.queue_free()
	pilot.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
