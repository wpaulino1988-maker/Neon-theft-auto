class_name FlightSuitModule
extends Node3D
## Optional Plug-In Valkyrie Exo-Suit Module (cleanly renamed & reskinned flying suit).
## Features:
## - Modular titanium-slate, amber-gold, and cyan-core procedural armor artwork
##   with articulated limbs (walks smoothly on foot, tilts dynamically in jet flight).
## - Summon / dismiss via `suit_toggle` (B / Sandbox Quick-Menu).
## - Full 3D Jolt flight (hover, jet boost, vertical climb/dive, rooftop landing)
##   and twin-palm pulse cannon alt-fire.

signal suit_state_changed(active: bool, flying: bool)

var enabled := true
var suit_active := false
var is_flying := false

var _suit_rig: Node3D = null
var _thruster_glow_l: MeshInstance3D = null
var _thruster_glow_r: MeshInstance3D = null
var _walk_phase := 0.0
var _pulse_cd := 0.0

func _ready() -> void:
	if has_node("/root/GameSession"):
		get_node("/root/GameSession").register_module("flight_suit", self)
	if has_node("/root/SettingsManager"):
		var sm = get_node("/root/SettingsManager")
		enabled = sm.module_flight_suit
		sm.changed.connect(func():
			enabled = sm.module_flight_suit
			if not enabled and suit_active:
				set_suit_active(false)
		)

func toggle_suit() -> void:
	if not enabled:
		return
	set_suit_active(not suit_active)

func set_suit_active(active: bool) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs == null or gs.player == null:
		return
	if active and gs.player.is_in_vehicle:
		gs.notify("Exit vehicle first to equip Valkyrie Exo-Suit.", 2.4, "warn")
		return

	suit_active = active
	if suit_active:
		if _suit_rig == null:
			_suit_rig = _build_valkyrie_armor()
			gs.player.get_visual_root().add_child(_suit_rig)
		_suit_rig.visible = true
		gs.player.set_human_visible(false)
		gs.notify("Valkyrie Exo-Suit Equipped — Double-Jump / Hold Space to Fly!", 3.2, "info")
	else:
		is_flying = false
		gs.player.flight_override = false
		if _suit_rig != null:
			_suit_rig.visible = false
			_suit_rig.rotation = Vector3.ZERO
		gs.player.set_human_visible(true)
		gs.notify("Valkyrie Exo-Suit Stowed.", 2.2, "info")
	suit_state_changed.emit(suit_active, is_flying)

## Clean modular procedural armor artwork (titanium charcoal + amber gold + cyan core)
## with named limb pivots so Human.animate() articulates walk/run cleanly.
func _build_valkyrie_armor() -> Node3D:
	var root := Node3D.new()
	root.name = "ValkyrieExoSuit"

	var plate := Build.metal(Color(0.20, 0.24, 0.30), 0.85, 0.24)
	var trim := Build.metal(Color(0.92, 0.68, 0.20), 0.88, 0.22)
	var core := Build.glow(Color(0.16, 0.90, 1.0), 3.0)

	# Torso & chest arc core
	Build.put_box(root, Vector3(0.56, 0.64, 0.34), Vector3(0.0, 1.24, 0.0), plate)
	Build.put_box(root, Vector3(0.60, 0.14, 0.36), Vector3(0.0, 1.48, 0.0), trim)
	Build.put_cyl(root, 0.10, 0.06, Vector3(0.0, 1.32, 0.18), core)
	# Twin dorsal jetpack nacelles
	Build.put_box(root, Vector3(0.16, 0.48, 0.18), Vector3(-0.16, 1.28, -0.24), plate)
	Build.put_box(root, Vector3(0.16, 0.48, 0.18), Vector3(0.16, 1.28, -0.24), plate)
	_thruster_glow_l = Build.put_cyl(root, 0.07, 0.24, Vector3(-0.16, 0.96, -0.24), core)
	_thruster_glow_r = Build.put_cyl(root, 0.07, 0.24, Vector3(0.16, 0.96, -0.24), core)
	_thruster_glow_l.visible = false
	_thruster_glow_r.visible = false

	# Visored Valkyrie Helmet
	Build.put_box(root, Vector3(0.30, 0.32, 0.32), Vector3(0.0, 1.74, 0.0), plate)
	Build.put_box(root, Vector3(0.26, 0.10, 0.06), Vector3(0.0, 1.76, 0.16), core)

	# Articulated limbs compatible with Human.animate() fallback
	var arm_l := Node3D.new()
	arm_l.position = Vector3(-0.38, 1.48, 0.0)
	Build.put_box(arm_l, Vector3(0.18, 0.62, 0.18), Vector3(0.0, -0.28, 0.0), plate)
	Build.put_box(arm_l, Vector3(0.20, 0.16, 0.20), Vector3(0.0, -0.02, 0.0), trim)
	root.add_child(arm_l)

	var arm_r := Node3D.new()
	arm_r.position = Vector3(0.38, 1.48, 0.0)
	Build.put_box(arm_r, Vector3(0.18, 0.62, 0.18), Vector3(0.0, -0.28, 0.0), plate)
	Build.put_box(arm_r, Vector3(0.20, 0.16, 0.20), Vector3(0.0, -0.02, 0.0), trim)
	root.add_child(arm_r)

	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.15, 0.90, 0.0)
	Build.put_box(leg_l, Vector3(0.20, 0.88, 0.22), Vector3(0.0, -0.44, 0.0), plate)
	Build.put_box(leg_l, Vector3(0.22, 0.16, 0.26), Vector3(0.0, -0.82, 0.04), trim)
	root.add_child(leg_l)

	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.15, 0.90, 0.0)
	Build.put_box(leg_r, Vector3(0.20, 0.88, 0.22), Vector3(0.0, -0.44, 0.0), plate)
	Build.put_box(leg_r, Vector3(0.22, 0.16, 0.26), Vector3(0.0, -0.82, 0.04), trim)
	root.add_child(leg_r)

	root.set_meta("limbs", {"armL": arm_l, "armR": arm_r, "legL": leg_l, "legR": leg_r})
	return root

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	var gs = get_node_or_null("/root/GameSession")
	if gs == null or gs.paused or not gs.started or gs.player == null:
		return

	if Input.is_action_just_pressed("suit_toggle"):
		toggle_suit()

	if not suit_active or gs.player.is_in_vehicle:
		return

	var p: PlayerController = gs.player
	_pulse_cd = maxf(0.0, _pulse_cd - delta)

	# Engage flight when pressing Jump while airborne or holding Jump for lift
	if not is_flying:
		if not p.is_on_floor() and Input.is_action_just_pressed("jump"):
			is_flying = true
			p.flight_override = true
			suit_state_changed.emit(suit_active, is_flying)
		else:
			# Animate Exo-Suit walking on foot
			var spd := Vector2(p.velocity.x, p.velocity.z).length()
			_walk_phase += spd * delta * 1.4
			Human.animate(_suit_rig, _walk_phase, clampf(spd / 5.5, 0.0, 1.5))
			_set_thrusters(false)
			return

	# Active 3D Jolt Flight Mode
	_set_thrusters(true)
	var cam_yaw: float = gs.camera_rig.get_yaw() if (gs.camera_rig != null and gs.camera_rig.has_method("get_yaw")) else 0.0
	var ix := Input.get_axis("move_left", "move_right")
	var iz := Input.get_axis("move_forward", "move_back")
	if has_node("/root/Gamepad"):
		var ls: Vector2 = get_node("/root/Gamepad").left_stick()
		if ls.length() > 0.05:
			ix = ls.x
			iz = ls.y
	var fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	var move_dir := right * ix + fwd * (-iz)
	if move_dir.length() > 1.0:
		move_dir = move_dir.normalized()

	var boost := 2.0 if Input.is_action_pressed("sprint") else 1.0
	var climb := 0.0
	if Input.is_action_pressed("jump"):
		climb += 1.0
	if Input.is_action_pressed("crouch"):
		climb -= 1.0

	var target_vel := move_dir * (24.0 * boost) + Vector3(0.0, climb * 16.0, 0.0)
	p.velocity = p.velocity.lerp(target_vel, minf(1.0, 5.5 * delta))
	p.move_and_slide()

	if move_dir.length_squared() > 0.02:
		p.get_visual_root().rotation.y = lerp_angle(p.get_visual_root().rotation.y, atan2(move_dir.x, move_dir.z), 8.0 * delta)
	_suit_rig.rotation.x = lerpf(_suit_rig.rotation.x, clampf(move_dir.length() * (0.85 if boost > 1.2 else 0.45), 0.0, 1.0), 6.0 * delta)

	# Touchdown back to walking mode when descending onto solid ground/rooftop
	if p.is_on_floor() and climb < 0.0:
		is_flying = false
		p.flight_override = false
		_suit_rig.rotation.x = 0.0
		_set_thrusters(false)
		suit_state_changed.emit(suit_active, is_flying)

	# Repulsor pulse alt-fire
	if Input.is_action_just_pressed("fire") and _pulse_cd <= 0.0:
		_pulse_cd = 0.35
		if has_node("/root/AudioManager"):
			get_node("/root/AudioManager").play_sfx("repulsor", -4.0)
		var cm = gs.get_module("combat")
		if cm != null and cm.has_method("_fire_weapon"):
			cm._fire_weapon({"damage": 48.0, "rpm": 180.0, "range": 140.0, "pellets": 1, "spread": 0.008, "sfx": "repulsor"}, gs)

func _set_thrusters(on: bool) -> void:
	if _thruster_glow_l != null:
		_thruster_glow_l.visible = on
	if _thruster_glow_r != null:
		_thruster_glow_r.visible = on
