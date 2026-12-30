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
var _wing_l: Node3D = null
var _wing_r: Node3D = null
var _thruster_glow_l: Node3D = null
var _thruster_glow_r: Node3D = null
var _thruster_phase := 0.0
var _pulse_cd := 0.0
var _torso_skel: Skeleton3D = null
var _torso_bone: int = -1
var _ref_torso_xf := Transform3D.IDENTITY

func _ready() -> void:
	GameSession.register_module("flight_suit", self)
	if GameSession.vehicle_entered.connect(_on_vehicle_entered) != OK:
		push_warning("FlightSuitModule: failed to connect vehicle_entered")
	if GameSession.new_game_started.connect(end_flight) != OK:
		push_warning("FlightSuitModule: failed to connect new_game_started")
	enabled = SettingsManager.module_flight_suit
	if SettingsManager.changed.connect(func() -> void:
		enabled = SettingsManager.module_flight_suit
		if not enabled and suit_active:
			set_suit_active(false)
	) != OK:
		push_warning("FlightSuitModule: failed to connect SettingsManager.changed")

func _on_vehicle_entered(_actor: Node3D, _vehicle: Node3D) -> void:
	end_flight()

## Back on foot with the suit still on: in a vehicle, after dying, in a loaded or a new game.
func end_flight() -> void:
	if is_flying:
		is_flying = false
		var p := GameSession.player as PlayerController
		if p != null:
			p.flight_override = false
			if p.get_visual_root() != null:
				p.get_visual_root().rotation.x = 0.0
		_set_thrusters(false)
		suit_state_changed.emit(suit_active, is_flying)

func _on_died(_cause: String) -> void:
	end_flight()

func toggle_suit() -> void:
	if not enabled:
		return
	set_suit_active(not suit_active)

func set_suit_active(active: bool) -> void:
	var p := GameSession.player as PlayerController
	if p == null:
		return
	if active and p.is_in_vehicle:
		GameSession.notify("Exit vehicle first to equip Valkyrie Exo-Suit.", 2.4, "warn")
		return

	suit_active = active
	if suit_active:
		if not p.died.is_connected(_on_died) and p.died.connect(_on_died) != OK:
			push_warning("FlightSuitModule: failed to connect died")
		if _suit_rig == null:
			_suit_rig = _build_valkyrie_armor()
			p.get_visual_root().add_child(_suit_rig)
		_bind_torso_tracker(p)
		_suit_rig.visible = true
		_sync_pack_to_torso(p)
		p.set_human_visible(true)
		GameSession.notify(fly_text(), 3.2, "info")
	else:
		is_flying = false
		p.flight_override = false
		if _suit_rig != null:
			_suit_rig.visible = false
			_suit_rig.transform = Transform3D.IDENTITY
		if p.get_visual_root() != null:
			p.get_visual_root().rotation.x = 0.0
		_set_thrusters(false)
		p.set_human_visible(true)
		GameSession.notify("Valkyrie Jetpack Stowed.", 2.2, "info")
	suit_state_changed.emit(suit_active, is_flying)


static func fly_text(device := "") -> String:
	var key := InputManager.action_label("jump") if device.is_empty() else InputManager.binding_text("jump", device)
	return "Valkyrie Jetpack Equipped — Double-Jump / Hold %s to Fly!" % key


func _bind_torso_tracker(p: PlayerController) -> void:
	_torso_skel = null
	_torso_bone = -1
	_ref_torso_xf = Transform3D.IDENTITY
	var rig := p.get_human_rig()
	var vr := p.get_visual_root()
	if not is_instance_valid(rig) or not is_instance_valid(vr):
		return
	var sk := rig.get_meta("skel") as Skeleton3D if rig.has_meta("skel") else null
	if not is_instance_valid(sk):
		return
	for cand: String in ["spine", "chest", "upperchest", "spine_02", "spine_01", "hips"]:
		var idx := sk.find_bone(cand)
		if idx >= 0:
			_torso_skel = sk
			_torso_bone = idx
			if vr.is_inside_tree() and sk.is_inside_tree():
				_ref_torso_xf = vr.global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_rest(idx)
			else:
				_ref_torso_xf = sk.get_bone_global_rest(idx)
			return


func _sync_pack_to_torso(p: PlayerController) -> void:
	if not is_instance_valid(_suit_rig) or not _suit_rig.visible:
		return
	if is_flying or p.is_in_vehicle:
		_suit_rig.transform = Transform3D.IDENTITY
		return
	if not is_instance_valid(_torso_skel) or _torso_bone < 0:
		_bind_torso_tracker(p)
	if not is_instance_valid(_torso_skel) or _torso_bone < 0:
		return
	var vr := p.get_visual_root()
	if not is_instance_valid(vr) or not vr.is_inside_tree() or not _torso_skel.is_inside_tree():
		return
	var cur_torso := vr.global_transform.affine_inverse() * _torso_skel.global_transform * _torso_skel.get_bone_global_pose(_torso_bone)
	_suit_rig.transform = cur_torso * _ref_torso_xf.affine_inverse()


func _process(_delta: float) -> void:
	if not suit_active or not enabled:
		return
	var p := GameSession.player as PlayerController
	if p != null:
		_sync_pack_to_torso(p)

## Sculpted dorsal Valkyrie jetpack worn on the rigged player character:
## contoured titanium fuselage pack, twin tapered turbine nacelles,
## 3D cambered swept airfoil wings, chest harness, and plasma exhaust plumes.
func _build_valkyrie_armor() -> Node3D:
	var root := Node3D.new()
	root.name = "ValkyrieExoSuit"

	var titanium := Build.metal(Color(0.22, 0.26, 0.32), 0.85, 0.24)
	var dark_alloy := Build.metal(Color(0.11, 0.13, 0.16), 0.80, 0.32)
	var trim := Build.metal(Color(0.92, 0.68, 0.20), 0.88, 0.22)
	var core := Build.glow(Color(0.16, 0.90, 1.0), 3.2)
	var flame_inner := Build.glow(Color(0.75, 0.96, 1.0), 4.5)
	var flame_outer := StandardMaterial3D.new()
	flame_outer.albedo_color = Color(0.12, 0.78, 1.0, 0.55)
	flame_outer.emission_enabled = true
	flame_outer.emission = Color(0.12, 0.78, 1.0)
	flame_outer.emission_energy_multiplier = 2.6
	flame_outer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_outer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Contoured central dorsal fuselage pack (capsule spine + reactor core ring)
	var spine := MeshInstance3D.new()
	var spine_mesh := CapsuleMesh.new()
	spine_mesh.radius = 0.115
	spine_mesh.height = 0.52
	spine_mesh.radial_segments = 16
	spine_mesh.rings = 6
	spine.mesh = spine_mesh
	spine.material_override = titanium
	spine.position = Vector3(0.0, 1.24, -0.20)
	spine.scale = Vector3(1.15, 1.0, 0.72)
	root.add_child(spine)

	# Upper dorsal aero cowling
	var cowl := MeshInstance3D.new()
	var cowl_mesh := SphereMesh.new()
	cowl_mesh.radius = 0.13
	cowl_mesh.height = 0.18
	cowl_mesh.radial_segments = 16
	cowl_mesh.rings = 8
	cowl.mesh = cowl_mesh
	cowl.material_override = trim
	cowl.position = Vector3(0.0, 1.46, -0.21)
	cowl.scale = Vector3(1.25, 0.85, 0.85)
	root.add_child(cowl)

	# Dorsal cyan reactor core housing (facing -Z)
	var reactor_ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.055
	ring_mesh.outer_radius = 0.088
	ring_mesh.rings = 16
	ring_mesh.ring_segments = 10
	reactor_ring.mesh = ring_mesh
	reactor_ring.material_override = dark_alloy
	reactor_ring.position = Vector3(0.0, 1.27, -0.285)
	reactor_ring.rotation.x = PI * 0.5
	root.add_child(reactor_ring)

	var reactor_core := MeshInstance3D.new()
	var core_mesh := CylinderMesh.new()
	core_mesh.top_radius = 0.055
	core_mesh.bottom_radius = 0.055
	core_mesh.height = 0.03
	core_mesh.radial_segments = 16
	reactor_core.mesh = core_mesh
	reactor_core.material_override = core
	reactor_core.position = Vector3(0.0, 1.27, -0.285)
	reactor_core.rotation.x = PI * 0.5
	root.add_child(reactor_core)

	# Contoured shoulder & chest harness straps + front chest badge
	for side: float in [-1.0, 1.0]:
		var strap := MeshInstance3D.new()
		var strap_mesh := TorusMesh.new()
		strap_mesh.inner_radius = 0.13
		strap_mesh.outer_radius = 0.165
		strap_mesh.rings = 16
		strap_mesh.ring_segments = 8
		strap.mesh = strap_mesh
		strap.material_override = dark_alloy
		strap.position = Vector3(side * 0.14, 1.38, -0.02)
		strap.rotation.y = PI * 0.5
		strap.scale = Vector3(1.0, 0.92, 0.55)
		root.add_child(strap)

	# Sleek chest harness buckle & arc core (facing +Z)
	var chest_ring := MeshInstance3D.new()
	chest_ring.mesh = ring_mesh
	chest_ring.material_override = trim
	chest_ring.position = Vector3(0.0, 1.30, 0.155)
	chest_ring.rotation.x = PI * 0.5
	chest_ring.scale = Vector3(0.75, 0.75, 0.75)
	root.add_child(chest_ring)

	var chest_core := MeshInstance3D.new()
	chest_core.mesh = core_mesh
	chest_core.material_override = core
	chest_core.position = Vector3(0.0, 1.30, 0.158)
	chest_core.rotation.x = PI * 0.5
	chest_core.scale = Vector3(0.72, 0.72, 0.72)
	root.add_child(chest_core)

	# Twin tapered turbine thruster pods + vectoring nozzles + plasma plumes
	for side: float in [-1.0, 1.0]:
		var pod := Node3D.new()
		pod.name = "ThrusterPod_%s" % ("L" if side < 0.0 else "R")
		pod.position = Vector3(side * 0.185, 1.24, -0.23)
		pod.rotation.z = side * -0.08
		pod.rotation.x = 0.06
		root.add_child(pod)

		var body_mi := MeshInstance3D.new()
		var body_mesh := CylinderMesh.new()
		body_mesh.top_radius = 0.082
		body_mesh.bottom_radius = 0.068
		body_mesh.height = 0.44
		body_mesh.radial_segments = 16
		body_mi.mesh = body_mesh
		body_mi.material_override = titanium
		pod.add_child(body_mi)

		var intake_mi := MeshInstance3D.new()
		var intake_mesh := CylinderMesh.new()
		intake_mesh.top_radius = 0.092
		intake_mesh.bottom_radius = 0.084
		intake_mesh.height = 0.065
		intake_mesh.radial_segments = 16
		intake_mi.mesh = intake_mesh
		intake_mi.material_override = trim
		intake_mi.position = Vector3(0.0, 0.23, 0.0)
		pod.add_child(intake_mi)

		var nozzle_mi := MeshInstance3D.new()
		var nozzle_mesh := CylinderMesh.new()
		nozzle_mesh.top_radius = 0.068
		nozzle_mesh.bottom_radius = 0.052
		nozzle_mesh.height = 0.11
		nozzle_mesh.radial_segments = 16
		nozzle_mi.mesh = nozzle_mesh
		nozzle_mi.material_override = dark_alloy
		nozzle_mi.position = Vector3(0.0, -0.26, 0.0)
		pod.add_child(nozzle_mi)

		# Dual-cone plasma exhaust plume
		var plume := Node3D.new()
		plume.position = Vector3(0.0, -0.32, 0.0)
		plume.visible = false
		pod.add_child(plume)

		var inner_mi := MeshInstance3D.new()
		var inner_mesh := CylinderMesh.new()
		inner_mesh.top_radius = 0.044
		inner_mesh.bottom_radius = 0.004
		inner_mesh.height = 0.42
		inner_mesh.radial_segments = 12
		inner_mi.mesh = inner_mesh
		inner_mi.material_override = flame_inner
		inner_mi.position = Vector3(0.0, -0.21, 0.0)
		plume.add_child(inner_mi)

		var outer_mi := MeshInstance3D.new()
		var outer_mesh := CylinderMesh.new()
		outer_mesh.top_radius = 0.064
		outer_mesh.bottom_radius = 0.006
		outer_mesh.height = 0.68
		outer_mesh.radial_segments = 12
		outer_mi.mesh = outer_mesh
		outer_mi.material_override = flame_outer
		outer_mi.position = Vector3(0.0, -0.34, 0.0)
		plume.add_child(outer_mi)

		if side < 0.0:
			_thruster_glow_l = plume
		else:
			_thruster_glow_r = plume

	# Sculpted 3D cambered swept airfoil wings (folded on foot, deployed in flight)
	_wing_l = _build_sculpted_wing(-1.0, titanium, trim, core)
	_wing_l.position = Vector3(-0.18, 1.38, -0.24)
	root.add_child(_wing_l)

	_wing_r = _build_sculpted_wing(1.0, titanium, trim, core)
	_wing_r.position = Vector3(0.18, 1.38, -0.24)
	root.add_child(_wing_r)

	return root

## Builds a volumetric 3D cambered swept airfoil wing with a rounded leading edge,
## tapered tip, angled winglet, and glowing nav strip (no flat sheets or plain boxes).
func _build_sculpted_wing(side: float, plate_mat: Material, trim_mat: Material, nav_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "AirfoilWing_%s" % ("L" if side < 0.0 else "R")

	# 4 spanwise stations: [span_x, chord, thickness, sweep_z, dihedral_y]
	var stations := [
		[0.00, 0.42, 0.088,  0.00,  0.00],
		[0.28, 0.36, 0.072, -0.09,  0.03],
		[0.58, 0.27, 0.052, -0.20,  0.07],
		[0.86, 0.16, 0.032, -0.32,  0.11],
	]
	# Closed 8-point cambered airfoil profile in (chord_t in [-0.5..0.5], thick_t in [-0.5..0.5])
	var prof: Array[Vector2] = [
		Vector2( 0.50,  0.00),  # leading edge
		Vector2( 0.25,  0.48),  # upper front
		Vector2(-0.10,  0.42),  # upper mid
		Vector2(-0.50,  0.05),  # trailing edge top
		Vector2(-0.50, -0.05),  # trailing edge bottom
		Vector2(-0.10, -0.26),  # lower mid
		Vector2( 0.25, -0.30),  # lower front
		Vector2( 0.50,  0.00),  # close loop
	]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[Array] = []
	for s_idx in stations.size():
		var st_arr: Array = stations[s_idx]
		var sx: float = float(st_arr[0]) * side
		var chord: float = float(st_arr[1])
		var thick: float = float(st_arr[2])
		var sweep: float = float(st_arr[3])
		var dy: float = float(st_arr[4])
		var ring: Array[Vector3] = []
		for pt: Vector2 in prof:
			ring.append(Vector3(sx, dy + pt.y * thick, sweep + pt.x * chord))
		rings.append(ring)

	var pcount := prof.size() - 1
	for r_idx in range(rings.size() - 1):
		var r0: Array = rings[r_idx]
		var r1: Array = rings[r_idx + 1]
		for k in pcount:
			var v00: Vector3 = r0[k]
			var v01: Vector3 = r0[k + 1]
			var v10: Vector3 = r1[k]
			var v11: Vector3 = r1[k + 1]
			if side > 0.0:
				st.add_vertex(v00)
				st.add_vertex(v10)
				st.add_vertex(v11)
				st.add_vertex(v00)
				st.add_vertex(v11)
				st.add_vertex(v01)
			else:
				st.add_vertex(v00)
				st.add_vertex(v11)
				st.add_vertex(v10)
				st.add_vertex(v00)
				st.add_vertex(v01)
				st.add_vertex(v11)

	# Cap the wingtip cleanly
	var tip_ring: Array = rings[rings.size() - 1]
	var tip_center := Vector3(0.86 * side, 0.11, -0.32)
	for k in pcount:
		var a: Vector3 = tip_ring[k]
		var b: Vector3 = tip_ring[k + 1]
		if side > 0.0:
			st.add_vertex(tip_center)
			st.add_vertex(a)
			st.add_vertex(b)
		else:
			st.add_vertex(tip_center)
			st.add_vertex(b)
			st.add_vertex(a)

	st.generate_normals()
	var wing_mi := MeshInstance3D.new()
	wing_mi.mesh = st.commit()
	wing_mi.material_override = plate_mat
	pivot.add_child(wing_mi)

	# Upturned sculptural winglet fin at the tip
	var winglet := MeshInstance3D.new()
	var wl_mesh := PrismMesh.new()
	wl_mesh.size = Vector3(0.032, 0.17, 0.16)
	winglet.mesh = wl_mesh
	winglet.material_override = trim_mat
	winglet.position = Vector3(0.86 * side, 0.19, -0.32)
	winglet.rotation.z = side * -0.20
	pivot.add_child(winglet)

	# Flush-mounted wingtip navigation beacon nestled into the winglet base
	var nav := MeshInstance3D.new()
	var nav_mesh := SphereMesh.new()
	nav_mesh.radius = 0.022
	nav_mesh.height = 0.044
	nav_mesh.radial_segments = 10
	nav_mesh.rings = 6
	nav.mesh = nav_mesh
	nav.material_override = nav_mat
	nav.position = Vector3(0.86 * side, 0.125, -0.25)
	pivot.add_child(nav)

	return pivot

func _physics_process(delta: float) -> void:
	if not enabled:
		return
	if GameSession.paused or not GameSession.started:
		return
	var p := GameSession.player as PlayerController
	if p == null:
		return

	if Input.is_action_just_pressed("suit_toggle"):
		toggle_suit()

	if not suit_active or p.is_in_vehicle:
		return

	_pulse_cd = maxf(0.0, _pulse_cd - delta)

	# Smoothly fold wings on foot and sweep them out during flight
	var target_fold := 0.0 if is_flying else 0.72
	var target_droop := 0.0 if is_flying else -0.42
	if _wing_l != null:
		_wing_l.rotation.y = lerpf(_wing_l.rotation.y, -target_fold, 7.0 * delta)
		_wing_l.rotation.z = lerpf(_wing_l.rotation.z, -target_droop, 7.0 * delta)
	if _wing_r != null:
		_wing_r.rotation.y = lerpf(_wing_r.rotation.y, target_fold, 7.0 * delta)
		_wing_r.rotation.z = lerpf(_wing_r.rotation.z, target_droop, 7.0 * delta)

	# Engage flight when pressing Jump while airborne
	if not is_flying:
		if not p.is_on_floor() and Input.is_action_just_pressed("jump"):
			is_flying = true
			p.flight_override = true
			suit_state_changed.emit(suit_active, is_flying)
		else:
			if p.get_visual_root() != null:
				p.get_visual_root().rotation.x = lerpf(p.get_visual_root().rotation.x, 0.0, 8.0 * delta)
			_set_thrusters(false)
			return

	# Active 3D Jolt Flight Mode
	_set_thrusters(true)
	_thruster_phase += delta * 28.0
	var flicker := 0.88 + sin(_thruster_phase) * 0.14
	if _thruster_glow_l != null:
		_thruster_glow_l.scale = Vector3(1.0, flicker, 1.0)
	if _thruster_glow_r != null:
		_thruster_glow_r.scale = Vector3(1.0, 0.88 + cos(_thruster_phase * 1.13) * 0.14, 1.0)

	if p.get_human_rig() != null:
		Human.animate(p.get_human_rig(), 0.0, false)

	var cam_yaw: float = float(GameSession.camera_rig.call("get_yaw")) if (GameSession.camera_rig != null and GameSession.camera_rig.has_method("get_yaw")) else 0.0
	var ix := Input.get_axis("move_left", "move_right")
	var iz := Input.get_axis("move_forward", "move_back")
	var ls: Vector2 = Gamepad.left_stick()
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
	p.get_visual_root().rotation.x = lerpf(p.get_visual_root().rotation.x, clampf(move_dir.length() * (0.72 if boost > 1.2 else 0.38), 0.0, 0.85), 6.0 * delta)

	# Touchdown back to walking mode when descending onto solid ground/rooftop
	if p.is_on_floor() and climb < 0.0:
		is_flying = false
		p.flight_override = false
		p.get_visual_root().rotation.x = 0.0
		_set_thrusters(false)
		suit_state_changed.emit(suit_active, is_flying)

	# Repulsor pulse alt-fire
	if Input.is_action_just_pressed("fire") and _pulse_cd <= 0.0:
		_pulse_cd = 0.35
		AudioManager.play_sfx("repulsor", -4.0)
		var cam: Camera3D = GameSession.camera_rig.call("get_camera") as Camera3D if (GameSession.camera_rig != null and GameSession.camera_rig.has_method("get_camera")) else null
		if cam != null:
			var origin := cam.global_position
			var dir := -cam.global_transform.basis.z
			GameSession.weapon_fired.emit(p, &"repulsor", origin)
			if GameSession.camera_rig != null:
				if GameSession.camera_rig.has_method("add_recoil"):
					GameSession.camera_rig.call("add_recoil", 0.75, randf_range(-0.12, 0.12))
				if GameSession.camera_rig.has_method("shake_to"):
					GameSession.camera_rig.call("shake_to", 0.12)
			var space := get_world_3d().direct_space_state
			var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 140.0, PhysicsLayers.HITSCAN_MASK)
			q.exclude = [p.get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var hit_pos: Vector3 = hit["position"]
				var collider: Variant = hit.get("collider")
				if collider is RigidBody3D:
					(collider as RigidBody3D).apply_impulse(dir * 18.0, hit_pos - (collider as RigidBody3D).global_position)
				if collider is Object and (collider as Object).has_method("take_damage"):
					(collider as Object).call("take_damage", 48.0)
					GameSession.crime_committed.emit(&"repulsor", hit_pos, 1)
					GameSession.hit_confirmed.emit(collider as Node3D if collider is Node3D else null, 48.0)
					AudioManager.play_sfx("hit", -5.0)

func _set_thrusters(on: bool) -> void:
	if _thruster_glow_l != null:
		_thruster_glow_l.visible = on
	if _thruster_glow_r != null:
		_thruster_glow_r.visible = on
