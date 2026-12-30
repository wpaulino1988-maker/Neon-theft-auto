class_name VehicleSpawner
extends Object
## Factory and shared lifecycle helpers for all 5 core vehicle classes.

const MAX_CARJACKED_VEHICLES := 4
const CAR_PRESETS := {
	"sedan": ["bmw_e34", "sedan", 0x3b82f6, 3400.0, 0.0],
	"sports": ["porsche_911_carrera_4s", "sports", 0xe11d48, 4600.0, 50.0],
	"suv": ["toyota_hilux", "suv", 0x1e293b, 4800.0, 0.0],
	"hyper": ["audi_r8_v10", "hyper", 0xf59e0b, 5800.0, 58.0],
	"f1": ["mclaren_f1_1993", "hyper", 0xff8000, 6800.0, 66.0],
}

const KEY_MODELS := {"bike": "motorcycle_street", "plane": "f22_raptor"}

const PRE_SCORCH_META := &"pre_scorch_material"

static var _scorched_mat: StandardMaterial3D = null

## What the ride behind a key is called, before there is one.
static func name_of(vehicle_key: String) -> String:
	var id: String = str((CAR_PRESETS[vehicle_key] as Array)[0]) if CAR_PRESETS.has(vehicle_key) else str(KEY_MODELS.get(vehicle_key, vehicle_key))
	return VehicleNames.of(id, vehicle_key.capitalize())


static func spawn(parent: Node, vehicle_key: String, world_pos: Vector3, yaw := 0.0) -> Node3D:
	var v: Node3D = null
	if CAR_PRESETS.has(vehicle_key):
		var p: Array = CAR_PRESETS[vehicle_key] as Array
		var c := CarVehicle.new()
		c.model_id = str(p[0])
		c.style = str(p[1])
		c.paint_hex = int(p[2])
		c.engine_power = float(p[3])
		if float(p[4]) > 0.0:
			c.max_speed_mps = float(p[4])
		v = c
	else:
		match vehicle_key:
			"bike":
				var b := BikeVehicle.new()
				b.model_id = KEY_MODELS[vehicle_key]
				b.paint_hex = 0x16a34a
				v = b
			"speedboat", "jetski", "submarine":
				var w := WatercraftVehicle.new()
				w.craft_kind = vehicle_key
				if vehicle_key == "jetski":
					w.accent_color = Color(0.96, 0.42, 0.14)
				v = w
			"helicopter":
				var h := HelicopterVehicle.new()
				v = h
			"plane":
				var p := PlaneVehicle.new()
				p.model_id = KEY_MODELS[vehicle_key]
				v = p
			_:
				if VehicleVisuals.has_vehicle(vehicle_key):
					var entry := VehicleVisuals.load_vehicle_entry(vehicle_key)
					var vclass := str(entry.get("vehicle_class", "car"))
					match vclass:
						"bike":
							var b := BikeVehicle.new()
							b.model_id = vehicle_key
							v = b
						"watercraft":
							var w := WatercraftVehicle.new()
							w.model_id = vehicle_key
							w.craft_kind = "speedboat"
							v = w
						"plane":
							var p := PlaneVehicle.new()
							p.model_id = vehicle_key
							v = p
						_:
							var c := CarVehicle.new()
							c.model_id = vehicle_key
							c.style = str(entry.get("category", "sedan"))
							v = c
				else:
					var c := CarVehicle.new()
					c.style = "sedan"
					v = c
	var model := str(v.get("model_id")) if v.get("model_id") else vehicle_key
	v.set(&"display_name", VehicleNames.of(model, str(v.get("display_name"))))
	# Aircraft capture heading in _ready, so set it before entering the tree.
	v.rotation.y = (yaw + PI) if (v is CarVehicle) else yaw
	parent.add_child(v)
	v.global_position = world_pos
	if v is CarVehicle:
		var cv := v as CarVehicle
		cv.linear_velocity = Vector3.ZERO
		cv.angular_velocity = Vector3.ZERO
		cv.sleeping = false
		cv.sync_physics_origin()
	return v

## A car standing at the kerb, in its light copy where it has one and in this paint. It is an ordinary
## car in every other way.
static func spawn_parked(parent: Node, model_id: String, world_pos: Vector3, yaw: float, paint_hex: int) -> CarVehicle:
	var entry := VehicleVisuals.load_vehicle_entry(model_id)
	var car := CarVehicle.new()
	car.display_name = str(entry.get("display_name", "Metro Sedan"))
	car.model_id = model_id
	car.style = str(entry.get("category", "sedan"))
	if TrafficCarLibrary.may_drive(model_id) and TrafficCarLibrary.takes_paint(model_id):
		car.paint_hex = paint_hex
	car.wears_light = true
	car.rotation.y = yaw + PI
	parent.add_child(car)
	car.global_position = world_pos
	car.sync_physics_origin()
	return car

static func find_safe_exit(veh: Node3D, lat: float, roof_y: float, origin_y := 1.0, lat_y := 0.8) -> Vector3:
	var origin := veh.global_position + Vector3(0.0, origin_y, 0.0)
	var space := veh.get_world_3d().direct_space_state
	var bx := veh.global_transform.basis.x * lat
	var candidates: Array[Vector3] = [
		veh.global_position + bx + Vector3(0.0, lat_y, 0.0),
		veh.global_position - bx + Vector3(0.0, lat_y, 0.0),
		veh.global_position + Vector3(0.0, roof_y, 0.0),
	]
	var q := PhysicsRayQueryParameters3D.new()
	q.from = origin
	q.collision_mask = PhysicsLayers.WORLD_SOLID
	for cand in candidates:
		q.to = cand
		if space.intersect_ray(q).is_empty():
			return cand
	return candidates[2]

static func eject_and_scorch(drv: Node3D, visual_root: Node, dmg: float) -> void:
	if drv != null:
		var veh := drv.get("current_vehicle") as Node3D
		var spd := (veh as RigidBody3D).linear_velocity.length() if veh is RigidBody3D else 0.0
		var vhp := float(veh.get("hp")) if veh != null and veh.get("hp") != null else -1.0
		var exit_pressed := Input.is_action_pressed("enter_exit") if InputMap.has_action("enter_exit") else false
		print("EJECT wreck driver=%s model=%s hp=%.1f speed=%.1f dmg=%.1f enter_exit=%s" % [
			drv.name, str(veh.get("model_id")) if veh != null else "?", vhp, spd, dmg, str(exit_pressed)])
		if drv is PlayerController:
			(drv as PlayerController).exit_current_vehicle()
			(drv as PlayerController).take_damage(dmg, "crash")
		else:
			if drv.has_method("exit_current_vehicle"):
				drv.call("exit_current_vehicle")
			if drv.has_method("take_damage"):
				drv.call("take_damage", dmg)
	AudioManager.play_explode()
	if visual_root != null:
		if _scorched_mat == null:
			_scorched_mat = StandardMaterial3D.new()
			_scorched_mat.albedo_color = Color(0.12, 0.12, 0.13)
			_scorched_mat.roughness = 0.95
		for ch in visual_root.find_children("*", "MeshInstance3D", true, false):
			var mi := ch as MeshInstance3D
			if mi.material_override == _scorched_mat:
				continue
			if mi.material_override != null:
				mi.set_meta(PRE_SCORCH_META, mi.material_override)
			mi.material_override = _scorched_mat

## Undoes the scorch for repair_full(). Only scorched meshes change: vehicles built in code keep
## their one colour in material_override, so clearing it everywhere turned them white.
static func unscorch(visual_root: Node) -> void:
	if visual_root == null or _scorched_mat == null:
		return
	for ch in visual_root.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi.material_override != _scorched_mat:
			continue
		mi.material_override = null
		if mi.has_meta(PRE_SCORCH_META):
			mi.material_override = mi.get_meta(PRE_SCORCH_META) as Material
			mi.remove_meta(PRE_SCORCH_META)

static func convert_agent_to_car(src: Node3D, actor: Node3D, dname: String, mid: String, style_s: String, paint: int, severity: int) -> void:
	var scene := src.get_tree().current_scene if src.get_tree() != null else null
	var target_parent: Node = scene.get_node_or_null("Vehicles") if scene != null else null
	if target_parent == null:
		target_parent = src.get_parent()
	_trim_carjacked_vehicles(target_parent, actor.global_position if actor != null else src.global_position)
	var tf := src.global_transform
	var car := CarVehicle.new()
	car.display_name = VehicleNames.of(mid, dname)
	car.model_id = mid
	car.style = style_s
	# A light copy wore this colour on the street, so the full model gets it too.
	var wore_it: bool = src.get("_light_copy") == true and TrafficCarLibrary.takes_paint(mid)
	if paint >= 0 and (wore_it or src.get("_light_copy") != true):
		car.paint_hex = paint
	car.set_meta("carjacked_temp", true)
	target_parent.add_child(car)
	if paint >= 0 and wore_it:
		car._apply_paint_tint(paint)
	var clean_basis := tf.basis.orthonormalized() if not is_zero_approx(tf.basis.determinant()) else Basis.IDENTITY
	if clean_basis.determinant() < 0.0:
		clean_basis = clean_basis.scaled_local(Vector3(-1.0, 1.0, 1.0))
	var clean_tf := Transform3D(clean_basis, tf.origin)
	car.global_transform = clean_tf * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.sleeping = false
	car.sync_physics_origin()
	if actor is PlayerController:
		var pc := actor as PlayerController
		pc.is_in_vehicle = false
		pc.current_vehicle = null
		pc.enter_vehicle(car)
	elif actor != null and actor.has_method("enter_vehicle"):
		actor.set("is_in_vehicle", false)
		actor.set("current_vehicle", null)
		actor.call("enter_vehicle", car)
	if GameSession.started:
		GameSession.crime_committed.emit(&"carjack", tf.origin, severity)

static func _trim_carjacked_vehicles(parent_node: Node, ref_pos: Vector3) -> void:
	if parent_node == null:
		return
	var gm := GameSession.get_module("garage") as GarageModule
	var personal: Node3D = gm.spawned_personal_vehicle if gm != null else null
	var cands: Array[CarVehicle] = []
	for ch in parent_node.get_children():
		if ch is CarVehicle and ch.has_meta("carjacked_temp"):
			var cv := ch as CarVehicle
			if cv.driver == null and cv != personal:
				cands.append(cv)
	while cands.size() >= MAX_CARJACKED_VEHICLES:
		var victim: CarVehicle = cands[0]
		for cand: CarVehicle in cands:
			if cand.global_position.distance_squared_to(ref_pos) > 3600.0:
				victim = cand
				break
		cands.erase(victim)
		victim.queue_free()
