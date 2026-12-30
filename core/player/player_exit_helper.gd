class_name PlayerExitHelper
extends RefCounted
## Grounded vehicle exit spot solver extracted from PlayerController (Sprint 06 / Task 1.9).

const EXIT_MAX_DROP_M := 2.0


static func grounded_exit_spot(player: PlayerController, v: Node3D, spot: Vector3) -> Vector3:
	var boat := v is WatercraftVehicle
	var flat := spot - v.global_position
	flat.y = 0.0
	var lat := maxf(flat.length(), 2.2)
	var b := v.global_transform.basis
	var half_len := 2.6
	if v.get("_size_m") is Vector3:
		half_len = maxf((v.get("_size_m") as Vector3).z * 0.5 + 1.0, 1.8)
	var front := -b.z * half_len
	if v is RigidBody3D and (v as RigidBody3D).linear_velocity.dot(-b.z) > 1.0:
		front = -front # rolling: out at the trailing end, not in its way
	var side := flat.normalized() if flat.length_squared() > 0.01 else b.x
	var up := Vector3(0.0, clampf(spot.y - v.global_position.y, 0.6, 1.2), 0.0)
	var cands: Array[Vector3] = [spot]
	for offset: Vector3 in [-side * lat, front, -front, side * (lat + 1.0), -side * (lat + 1.0)]:
		cands.append(v.global_position + offset + up)
	for cand in cands:
		var ground := exit_ground(player, v, cand, boat)
		if ground.is_finite():
			return ground
	return spot


static func exit_ground(player: PlayerController, v: Node3D, cand: Vector3, dry_only: bool) -> Vector3:
	var space := player.get_world_3d().direct_space_state
	var chest := maxf(cand.y, v.global_position.y) + 1.2
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(v.global_position.x, chest, v.global_position.z),
		Vector3(cand.x, chest, cand.z),
		PhysicsLayers.WORLD_SOLID
	)
	if not space.intersect_ray(q).is_empty():
		return Vector3.INF
	var down := PhysicsRayQueryParameters3D.create(
		cand + Vector3.UP * 1.2,
		cand + Vector3.DOWN * (EXIT_MAX_DROP_M + 0.3),
		PhysicsLayers.WORLD_SOLID
	)
	var hit := space.intersect_ray(down)
	if hit.is_empty():
		return Vector3.INF
	var feet := (hit["position"] as Vector3) + Vector3.UP * 0.05
	if dry_only:
		var wl: float = WorldRegistry.get_water_level_at(feet)
		if is_finite(wl) and feet.y < wl + 0.05:
			return Vector3.INF
	if player._col_shape != null:
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = player._col_shape.shape
		sq.transform = Transform3D(Basis.IDENTITY, feet + player._col_shape.position + Vector3.UP * 0.04)
		sq.collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE
		sq.exclude = [player.get_rid()]
		sq.margin = -0.02
		if not space.intersect_shape(sq, 1).is_empty():
			return Vector3.INF
	return feet


static func exit_spot_grounded(player: PlayerController, spot: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(
		spot + Vector3.UP * 0.3,
		spot + Vector3.DOWN * (EXIT_MAX_DROP_M + 0.3),
		PhysicsLayers.WORLD_SOLID
	)
	return not player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


static func serialize_state(player: PlayerController) -> Dictionary:
	# Vehicles aren't saved, so a save made while seated stores where the player would stand
	# (Task 1.9): beside the vehicle, under a flying plane, or the nearest shore from a boat.
	var at := SeatedSaveSpot.find(player, player.current_vehicle) if player.is_in_vehicle and player.current_vehicle != null else player.global_position
	# Past the island there is only sea and the bait shop, and a load would leave you there without a boat.
	if EdgeModule.is_falling() or maxf(absf(at.x), absf(at.z)) > WorldRegistry.MAP_HALF_SIZE:
		at = EdgeModule.DOCK_STAND
	return {
		"pos": [at.x, at.y, at.z],
		"yaw": player._facing_yaw,
		"hp": player.hp,
		"armor": player.armor,
	}


static func deserialize_state(player: PlayerController, d: Dictionary) -> void:
	if player.is_in_vehicle:
		player.exit_current_vehicle()
	player._reset_knockdown_state()
	var p: Variant = d.get("pos", null)
	if p is Array and (p as Array).size() >= 3:
		var arr: Array = p as Array
		var candidate := Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
		if candidate.is_finite():
			player.global_position = candidate
		else:
			player.global_position = Vector3(0.0, 3.0, 14.0)
	if d.has("yaw"):
		var y_val: float = float(d.get("yaw", 0.0))
		player._facing_yaw = y_val if is_finite(y_val) else 0.0
		if player._visual_root != null:
			player._visual_root.rotation.y = player._facing_yaw
	var raw_hp: float = float(d.get("hp", player.max_hp))
	player.hp = clampf(raw_hp if is_finite(raw_hp) else player.max_hp, 1.0, player.max_hp)
	var raw_armor: float = float(d.get("armor", 0.0))
	player.armor = clampf(raw_armor if is_finite(raw_armor) else 0.0, 0.0, player.max_armor)
	player.velocity = Vector3.ZERO
	player.stats_changed.emit(player.hp, player.armor, player.stamina)
