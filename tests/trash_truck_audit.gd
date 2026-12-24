extends Node3D
## The parked trash truck (TrashTruck): it stands by its dumpster on level paving, out of the way of traffic,
## walkers and doors, touching nothing, on Low as well; without its model nothing stands there.
## Runs without art: a plain box as big as the room kept for it stands in. Failures print "Assertion failed: ...".

const Spots := preload("res://tests/parked_spots_audit.gd")

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for i in 20:
		await get_tree().physics_frame
	var chunk := main.world.get_node("Districts/DistrictDowntown") as DistrictChunk3D
	var there := chunk._gen_root.get_node_or_null("TrashTruck") as Node3D
	_check((there != null) == (ResourceLoader.exists(TrashTruck.PATH) and load(TrashTruck.PATH) != null), "the truck stands there only with its model")
	var rules := Spots.SpotRules.new(self)
	var ground := TrashTruck._ground(chunk, TrashTruck.AT)
	var at := chunk.to_global(Vector3(TrashTruck.AT.x, ground + 0.1, TrashTruck.AT.z))
	if there == null: # the rules measure a car: slide it over the truck's whole length and width
		var faults := PackedStringArray()
		for along: float in [-2.2, -1.1, 0.0, 1.1, 2.2]:
			for side: float in [-0.5, 0.5]:
				var fault := rules.fault(at + Basis(Vector3.UP, TrashTruck.YAW) * Vector3(side, 0.0, along), TrashTruck.YAW)
				if fault != "":
					faults.append(fault)
		_check(faults.is_empty(), "a bad spot: %s" % ", ".join(faults))
		var room := BoxShape3D.new()
		room.size = TrashTruck.MOST_M
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = room
		q.transform = Transform3D(Basis(Vector3.UP, TrashTruck.YAW), at + Vector3.UP * (TrashTruck.MOST_M.y * 0.5 + 0.2))
		q.collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.PROP
		_check(get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty(), "something stands in the truck's room")
	else:
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 8.0, at, PhysicsLayers.WORLD_SOLID))
		_check(not hit.is_empty() and (hit["position"] as Vector3).y > at.y + 2.0, "you can walk through the truck")
		_check(absf(there.position.y - ground) < 0.02, "it floats or sinks")
	_check(TrashTruck.AT.distance_to(TrashTruck.DUMPSTER) < 7.0, "it stands by the dumpster")
	for low: bool in [false, true]:
		var bare := DistrictChunk3D.new()
		bare.district_id = "downtown"
		add_child(bare)
		bare._gen_root = Node3D.new()
		bare.add_child(bare._gen_root)
		bare._low_quality = low
		var box := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(2.5, 3.4, 8.0)
		box.mesh = mesh
		TrashTruck.put(bare, box)
		_check(box.is_inside_tree() and box.visibility_range_end > 0.0 and (box.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) == low, "Low %s: one draw that ends somewhere, a shadow only above Low" % low)
		bare.free()
	print("%s trash_truck_audit: %d checks, %d failed (%s)" % ["PASS" if _failures == 0 else "FAIL", _checks, _failures, "with the model" if there != null else "no model"])
	get_tree().quit(1 if _failures > 0 else 0)
