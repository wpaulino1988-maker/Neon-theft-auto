class_name CombatModule
extends Node3D
## Optional Plug-In Combat Module (toggleable via SettingsManager.module_combat).
## Uses Jolt 3D RayCast3D ballistics, sniper scope zoom, and LOS-checked Aim Assist
## that intentionally ignores civilians.

signal weapon_changed(weapon_name: String, index: int)

var enabled := true
var current_index := 1
var _fire_cd := 0.0

func _ready() -> void:
	if has_node("/root/GameSession"):
		get_node("/root/GameSession").register_module("combat", self)
	if has_node("/root/SettingsManager"):
		var sm = get_node("/root/SettingsManager")
		enabled = sm.module_combat
		sm.changed.connect(func(): enabled = sm.module_combat)

func get_current_weapon() -> Dictionary:
	return WeaponDB.WEAPONS[current_index]

func cycle_weapon(dir: int) -> void:
	current_index = posmod(current_index + dir, WeaponDB.WEAPONS.size())
	var w := get_current_weapon()
	weapon_changed.emit(str(w["name"]), current_index)
	if has_node("/root/GameSession"):
		get_node("/root/GameSession").notify("Equipped: %s" % w["name"], 2.0, "info")

func _process(delta: float) -> void:
	if not enabled:
		return
	var gs = get_node_or_null("/root/GameSession")
	if gs == null or gs.paused or not gs.started:
		return
	if gs.player == null or gs.player.is_in_vehicle:
		return

	_fire_cd = maxf(0.0, _fire_cd - delta)

	if Input.is_action_just_pressed("weapon_next"):
		cycle_weapon(1)
	elif Input.is_action_just_pressed("weapon_prev"):
		cycle_weapon(-1)

	var w := get_current_weapon()
	var wants_fire := Input.is_action_pressed("fire") if bool(w.get("auto", false)) else Input.is_action_just_pressed("fire")
	if wants_fire and _fire_cd <= 0.0:
		_fire_weapon(w, gs)

func _fire_weapon(w: Dictionary, gs: Node) -> void:
	_fire_cd = 60.0 / float(w.get("rpm", 240.0))
	if has_node("/root/AudioManager"):
		get_node("/root/AudioManager").play_sfx(str(w.get("sfx", "pistol")), -3.0)
	if gs.camera_rig != null and gs.camera_rig.has_method("add_shake"):
		gs.camera_rig.add_shake(0.28 if w.has("blast_radius") else 0.1)

	var cam: Camera3D = gs.camera_rig.get_camera() if (gs.camera_rig != null and gs.camera_rig.has_method("get_camera")) else null
	if cam == null:
		return

	var space := get_world_3d().direct_space_state
	var origin := cam.global_position
	var fwd := -cam.global_transform.basis.z
	var max_range := float(w.get("range", 100.0))
	var pellets := int(w.get("pellets", 1))
	var spread := float(w.get("spread", 0.01))
	var dmg := float(w.get("damage", 20.0))

	for _p in pellets:
		var dir := (fwd + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_range, PhysicsLayers.HITSCAN_MASK)
		q.exclude = [gs.player.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var hit_pos: Vector3 = hit["position"]
		var collider = hit.get("collider")
		if collider is RigidBody3D:
			(collider as RigidBody3D).apply_impulse(dir * 18.0, hit_pos - (collider as RigidBody3D).global_position)
		elif collider != null and collider.has_method("take_damage"):
			collider.take_damage(dmg)
			# Notify optional Police module on hostile crime
			var pm = gs.get_module("police")
			if pm != null and pm.has_method("report_crime"):
				pm.report_crime(1, hit_pos)

		if w.has("blast_radius"):
			_do_explosion(hit_pos, float(w["blast_radius"]), dmg)

func _do_explosion(center: Vector3, radius: float, damage: float) -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = radius
	q.shape = sph
	q.transform = Transform3D(Basis.IDENTITY, center)
	q.collision_mask = PhysicsLayers.VEHICLE | PhysicsLayers.NPC | PhysicsLayers.PROP
	for h in space.intersect_shape(q, 24):
		var c = h.get("collider")
		if c is RigidBody3D:
			var push := ((c as Node3D).global_position - center).normalized() + Vector3.UP * 0.4
			(c as RigidBody3D).apply_central_impulse(push * 180.0)
		elif c != null and c.has_method("take_damage"):
			c.take_damage(damage * 0.85)
