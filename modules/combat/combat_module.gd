class_name CombatModule
extends Node3D
## Optional Plug-In Combat Module (toggleable via SettingsManager.module_combat).
## Enforces Gun-Store-only progression (starts strictly with ["fists"]),
## Socket_Grip alignment, magazine/reload foley, physical rocket/grenade projectiles,
## and Jolt 3D ballistics against NPCs and vehicles.

signal weapon_changed(weapon_name: String, index: int)

const ORDNANCE_PREWARM := 4
const VALID_AMMO_CATS: Array[String] = ["sidearms", "smgs", "shotguns", "rifles", "snipers", "heavy", "ordnance"]

var enabled := true
var _hands_full := false
var owned_weapons: Array[String] = ["fists"]
var current_index := 0
var ammo_reserve: Dictionary = {"sidearms": 0, "smgs": 0, "shotguns": 0, "rifles": 0, "snipers": 0, "heavy": 0, "ordnance": 0}
var mag_ammo: Dictionary = {}

var _fire_cd := 0.0
var _fire_needs_release := false
var _reload_timer := 0.0
var _weapon_mount: Node3D = null
var _muzzle_socket: Node3D = null
var _muzzle_flash: Node3D = null
var _flash_timer := 0.0
var _equipped_glb := ""
var _sfx_cache: Dictionary = {}
var _ahead := ReadAhead.new() # the guns one press away, and what the one in hand sounds like
var _reading_ahead := false
var _store_menu: GunStoreMenu = null
var _projectiles: Array[Dictionary] = []
var _grenade_pool: NodePool = null
var _rocket_pool: NodePool = null
var _explosion_query: PhysicsShapeQueryParameters3D = null
var _explosion_sphere: SphereShape3D = null
var _hitscan_query: PhysicsRayQueryParameters3D = null
var _hitscan_exclude: Array[RID] = []
var _warmup_frames: int = 2
var _warmup_active: bool = false
var _warmup_grenade: Node3D = null
var _warmup_rocket: Node3D = null
var _recoil_z: float = 0.0

func _ready() -> void:
	GameSession.register_module("combat", self)
	if GameSession.interaction_triggered.connect(_on_interaction_triggered) != OK:
		push_warning("CombatModule: failed to connect interaction_triggered")
	_sync_enabled()
	if SettingsManager.changed.connect(_sync_enabled) != OK:
		push_warning("CombatModule: failed to connect SettingsManager.changed")
	InputManager.register_action_group("On Foot", [
		{"name": "reload", "label": "Reload Weapon", "key": KEY_R, "mouse": 0, "pad": JOY_BUTTON_DPAD_LEFT},
	])
	_store_menu = GunStoreMenu.new()
	_store_menu.name = "GunStoreMenu"
	add_child(_store_menu)

	_ensure_muzzle_flash()
	_grenade_pool = NodePool.new(self, _create_grenade_node)
	_grenade_pool.prewarm(ORDNANCE_PREWARM)
	_rocket_pool = NodePool.new(self, _create_rocket_node)
	_rocket_pool.prewarm(ORDNANCE_PREWARM)

	_explosion_sphere = SphereShape3D.new()
	_explosion_query = PhysicsShapeQueryParameters3D.new()
	_explosion_query.shape = _explosion_sphere
	_explosion_query.collision_mask = PhysicsLayers.VEHICLE | PhysicsLayers.NPC | PhysicsLayers.PROP

	_hitscan_query = PhysicsRayQueryParameters3D.new()
	_hitscan_query.collision_mask = PhysicsLayers.HITSCAN_MASK

func _sync_enabled() -> void:
	enabled = SettingsManager.module_combat and not _hands_full

## Fishing holds the rod in both hands: no guns until it's put away, whatever changes in the settings.
func set_hands_full(full: bool) -> void:
	_hands_full = full
	_sync_enabled()

func _on_interaction_triggered(actor: Node3D, interactable: Node3D, action_id: StringName) -> void:
	if action_id == &"gun_store" and enabled:
		_store_id = _store_id_near(interactable.global_position if interactable != null else Vector3.INF)
		open_gun_store(actor)

func open_gun_store(_actor: Node3D = null) -> void:
	if _store_menu != null:
		_store_menu.open_store(self)

## The gun store the player is shopping in, for a discount agreed with its clerk.
var _store_id := ""

func _store_id_near(pos: Vector3) -> String:
	var best := ""
	var best_d := 40.0
	for poi: Dictionary in WorldRegistry.pois:
		var id := str(poi.get("id", ""))
		if id.begins_with("hero_gun_store_"):
			var d := StaffManager._poi_pos(poi).distance_to(pos)
			if d < best_d:
				best_d = d
				best = id
	return best

## Price after any discount agreed with this store's clerk today (15% at most).
func store_price(base: int) -> int:
	var voice_mod := GameSession.get_module("voice_npc")
	if _store_id == "" or voice_mod == null or not voice_mod.has_method("get_negotiated_discount_mult"):
		return base
	return int(round(float(base) * float(voice_mod.call("get_negotiated_discount_mult", _store_id))))

func is_owned(wid: String) -> bool:
	return wid in owned_weapons

func get_ammo_reserve(slot_cat: String) -> int:
	return int(ammo_reserve.get(slot_cat, 0))

func get_current_weapon() -> Dictionary:
	if owned_weapons.is_empty():
		owned_weapons = ["fists"]
	current_index = clampi(current_index, 0, owned_weapons.size() - 1)
	return WeaponDB.get_weapon(owned_weapons[current_index])

func get_hud_status() -> String:
	var w := get_current_weapon()
	var wid := str(w.get("id", "fists"))
	var wname := str(w.get("name", "Unarmed"))
	if wid == "fists":
		return wname
	var mag := int(mag_ammo.get(wid, int(w.get("mag_size", 0))))
	var res := get_ammo_reserve(str(w.get("slot_category", "sidearms")))
	if _reload_timer > 0.0:
		return "%s [RELOADING...]" % wname
	return "%s [%d / %d]" % [wname, mag, res]

func buy_weapon(wid: String) -> bool:
	var w := WeaponDB.get_weapon(wid)
	if w.is_empty():
		return false
	var price := store_price(int(w.get("price", 500)))
	if not GameSession.spend_cash(price):
		GameSession.notify("Need %s to buy %s!" % [GameSession.format_money(price), w["name"]], 2.5, "warn")
		return false
	if not is_owned(wid):
		owned_weapons.append(wid)
	var msize := int(w.get("mag_size", 15))
	mag_ammo[wid] = msize
	var cat := str(w.get("slot_category", "sidearms"))
	ammo_reserve[cat] = int(ammo_reserve.get(cat, 0)) + msize * 2
	equip_weapon(wid)
	GameSession.notify("Purchased & Equipped: %s" % w["name"], 2.8, "info")
	return true

func buy_ammo(wid: String) -> bool:
	var w := WeaponDB.get_weapon(wid)
	if w.is_empty():
		return false
	var ap := store_price(int(w.get("ammo_price", 60)))
	if not GameSession.spend_cash(ap):
		GameSession.notify("Need %s for ammo!" % GameSession.format_money(ap), 2.2, "warn")
		return false
	var cat := str(w.get("slot_category", "sidearms"))
	var msize := maxi(1, int(w.get("mag_size", 15)))
	ammo_reserve[cat] = int(ammo_reserve.get(cat, 0)) + msize * 3
	GameSession.notify("Purchased %d %s rounds" % [msize * 3, cat], 2.0, "info")
	return true

func equip_weapon(wid: String) -> void:
	var idx := owned_weapons.find(wid)
	if idx < 0:
		return
	current_index = idx
	_reload_timer = 0.0
	var w := get_current_weapon()
	_sync_weapon_visual(w)
	_read_ahead()
	weapon_changed.emit(str(w["name"]), current_index)

func cycle_weapon(dir: int) -> void:
	if owned_weapons.is_empty():
		return
	current_index = posmod(current_index + dir, owned_weapons.size())
	_reload_timer = 0.0
	var w := get_current_weapon()
	_sync_weapon_visual(w)
	_read_ahead()
	weapon_changed.emit(str(w["name"]), current_index)
	GameSession.notify("Equipped: %s" % w["name"], 2.0, "info")

func _sync_weapon_visual(w: Dictionary) -> void:
	var p := GameSession.player as PlayerController
	if p == null:
		return
	var rig: Node3D = p.get_human_rig()
	if rig == null:
		return
	if _weapon_mount == null or not is_instance_valid(_weapon_mount):
		var limbs: Variant = rig.get_meta("limbs", {})
		var arm_r: Node3D = ((limbs as Dictionary).get("armR", null) if limbs is Dictionary else null) as Node3D
		if arm_r == null:
			return
		_weapon_mount = Node3D.new()
		_weapon_mount.name = "WeaponMount"
		_weapon_mount.rotation.y = PI
		arm_r.add_child(_weapon_mount)

	var glb_path := str(w.get("glb", ""))
	if glb_path != _equipped_glb:
		_equipped_glb = glb_path
		for c in _weapon_mount.get_children():
			c.queue_free()
		_muzzle_socket = null
		if glb_path != "":
			var mesh := VehicleVisuals.instantiate_glb(glb_path)
			if mesh != null:
				_weapon_mount.add_child(mesh)
				var grip := mesh.find_child("Socket_Grip", true, false) as Node3D
				if grip != null:
					mesh.position = -grip.position
				_muzzle_socket = mesh.find_child("Socket_Muzzle", true, false) as Node3D
	_weapon_mount.visible = enabled and not p.is_in_vehicle and glb_path != ""

## Changing guns, the first shot and the first reload each read a file and held the picture up. Both
## neighbours are held, on Low only the next one: the one before was just in the hand.
func _read_ahead() -> void:
	var paths: Array[String] = []
	for dir: int in ([1] if VehicleVisuals.is_low_quality() else [1, -1]):
		var wid := owned_weapons[posmod(current_index + dir, owned_weapons.size())]
		paths.append(VehicleVisuals.Budget.scene_path(str(WeaponDB.get_weapon(wid).get("glb", ""))))
	var w := get_current_weapon()
	if str(w["id"]) != "fists" and not AudioManager.is_muted():
		for path: String in [str(w.get("sfx_close", "")), _reload_sound(w)]:
			if not _sfx_cache.has(path):
				paths.append(path)
	_ahead.want(paths)
	_reading_ahead = true

## While aiming the player's arm comes up (PlayerGait.apply_aim) and would tip the gun
## skyward with the hand, so the gun points where the camera looks; otherwise it sits in
## the hand as mounted.
func _orient_mount_for_aim() -> void:
	var rig := GameSession.camera_rig as CameraRig
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if rig != null and rig.aim_fov_override > 0.0 and cam != null and _weapon_mount.is_inside_tree():
		var sc := _weapon_mount.global_basis.get_scale()
		var look := -cam.global_basis.z
		if look.length_squared() > 0.0001 and absf(look.normalized().dot(Vector3.UP)) < 0.99:
			_weapon_mount.global_basis = Basis.looking_at(look, Vector3.UP).scaled_local(sc)
	else:
		_weapon_mount.transform.basis = Basis(Vector3.UP, PI)


func _ensure_muzzle_flash() -> void:
	if _muzzle_flash != null and is_instance_valid(_muzzle_flash):
		return
	_muzzle_flash = Node3D.new()
	_muzzle_flash.name = "MuzzleFlash"
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.78, 0.25)
	sm.material = mat
	mi.mesh = sm
	_muzzle_flash.add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.25)
	light.light_energy = 3.5
	light.omni_range = 4.5
	_muzzle_flash.add_child(light)
	_muzzle_flash.visible = false
	add_child(_muzzle_flash)

func _create_grenade_node() -> Node3D:
	var proj := Node3D.new()
	var vis: Node3D = VehicleVisuals.instantiate_glb("res://assets/weapons/extras/ammo/glb/ammo_40x46mm_m406_he.glb")
	if vis != null:
		proj.add_child(vis)
	else:
		Build.put_sphere(proj, 0.12, Vector3.ZERO, Build.glow(Color(1.0, 0.5, 0.1), 2.0))
	return proj

func _create_rocket_node() -> Node3D:
	var proj := Node3D.new()
	var vis: Node3D = VehicleVisuals.instantiate_glb("res://assets/weapons/extras/ammo/glb/ammo_pg7v_85mm_rocket.glb")
	if vis != null:
		proj.add_child(vis)
	else:
		Build.put_sphere(proj, 0.12, Vector3.ZERO, Build.glow(Color(1.0, 0.5, 0.1), 2.0))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.65, 0.2)
	l.light_energy = 3.0
	l.omni_range = 6.0
	proj.add_child(l)
	return proj

func _step_shader_warmup() -> void:
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return
	var pos: Vector3 = cam.global_position - cam.global_transform.basis.z * 2.0
	if not _warmup_active:
		_warmup_active = true
		_ensure_muzzle_flash()
		_muzzle_flash.scale = Vector3.ONE * 0.001
		_muzzle_flash.global_position = pos
		_muzzle_flash.visible = true
		if _grenade_pool != null:
			_warmup_grenade = _grenade_pool.acquire() as Node3D
			if _warmup_grenade != null:
				_warmup_grenade.scale = Vector3.ONE * 0.001
				_warmup_grenade.global_position = pos
				_warmup_grenade.visible = true
		if _rocket_pool != null:
			_warmup_rocket = _rocket_pool.acquire() as Node3D
			if _warmup_rocket != null:
				_warmup_rocket.scale = Vector3.ONE * 0.001
				_warmup_rocket.global_position = pos
				_warmup_rocket.visible = true
		return
	if _muzzle_flash != null and is_instance_valid(_muzzle_flash):
		_muzzle_flash.global_position = pos
	if _warmup_grenade != null and is_instance_valid(_warmup_grenade):
		_warmup_grenade.global_position = pos
	if _warmup_rocket != null and is_instance_valid(_warmup_rocket):
		_warmup_rocket.global_position = pos
	_warmup_frames -= 1
	if _warmup_frames <= 0:
		if _muzzle_flash != null and is_instance_valid(_muzzle_flash):
			_muzzle_flash.visible = false
			_muzzle_flash.scale = Vector3.ONE
		if _warmup_grenade != null and is_instance_valid(_warmup_grenade):
			_warmup_grenade.scale = Vector3.ONE
			if _grenade_pool != null:
				_grenade_pool.release(_warmup_grenade)
		_warmup_grenade = null
		if _warmup_rocket != null and is_instance_valid(_warmup_rocket):
			_warmup_rocket.scale = Vector3.ONE
			if _rocket_pool != null:
				_rocket_pool.release(_warmup_rocket)
		_warmup_rocket = null
		_warmup_active = false

func _trigger_muzzle_flash(profile: String) -> void:
	var anchor: Node3D = _muzzle_socket if (_muzzle_socket != null and is_instance_valid(_muzzle_socket)) else _weapon_mount
	if anchor == null or not is_instance_valid(anchor):
		return
	_ensure_muzzle_flash()
	var s := 0.85
	if profile in ["mf_launcher_backblast", "mf_sniper_heavy_50bmg"]:
		s = 1.8
	elif profile in ["mf_shotgun_12ga", "mf_lmg_minigun_sustained"]:
		s = 1.4
	elif profile == "mf_rifle_bare_fireball":
		s = 1.2
	_muzzle_flash.scale = Vector3.ONE * s
	_muzzle_flash.global_position = anchor.global_position
	_muzzle_flash.visible = true
	_flash_timer = 0.055

func _trigger_fp_muzzle_flash(profile: String) -> void:
	if not (GameSession.camera_rig is CameraRig):
		return
	var cam: Camera3D = (GameSession.camera_rig as CameraRig).get_camera()
	if cam == null:
		return
	_ensure_muzzle_flash()
	var s := 0.55
	if profile in ["mf_launcher_backblast", "mf_sniper_heavy_50bmg"]:
		s = 1.05
	elif profile in ["mf_shotgun_12ga", "mf_lmg_minigun_sustained"]:
		s = 0.8
	var cb := cam.global_transform.basis
	_muzzle_flash.scale = Vector3.ONE * s
	_muzzle_flash.global_position = cam.global_position - cb.z * 0.58 + cb.x * 0.22 - cb.y * 0.16
	_muzzle_flash.visible = true
	_flash_timer = 0.045

func _play_wav(path: String, vol := -3.0) -> bool:
	if path == "":
		return false
	if AudioManager.is_muted():
		return true
	var stream: AudioStream = _sfx_cache.get(path, null) as AudioStream
	if stream == null and ResourceLoader.exists(path):
		stream = load(path) as AudioStream
		if stream != null:
			_sfx_cache[path] = stream
	if stream != null:
		AudioManager.play_stream_2d(stream, vol, randf_range(0.96, 1.05), &"SFX")
		return true
	return false

func _start_reload(w: Dictionary) -> void:
	var wid := str(w["id"])
	if wid == "fists":
		return
	var msize := int(w.get("mag_size", 15))
	var cur := int(mag_ammo.get(wid, msize))
	var cat := str(w.get("slot_category", "sidearms"))
	var res := get_ammo_reserve(cat)
	if cur >= msize or res <= 0 or _reload_timer > 0.0:
		return
	_reload_timer = float(w.get("reload_sec", 1.5))
	_play_wav(_reload_sound(w), -4.0)

static func _reload_sound(w: Dictionary) -> String:
	match str(w.get("slot_category", "sidearms")):
		"shotguns":
			return "res://assets/audio/weapons/audio/foley_mechanics/wav/foley_shotgun_pump_forward.wav"
		"smgs":
			return "res://assets/audio/weapons/audio/foley_mechanics/wav/foley_smg_m45_load.wav"
	return "res://assets/audio/weapons/audio/foley_mechanics/wav/foley_ak_mag_or_bolt_release.wav"

func _finish_reload(w: Dictionary) -> void:
	var wid := str(w["id"])
	var msize := int(w.get("mag_size", 15))
	var cur := int(mag_ammo.get(wid, 0))
	var cat := str(w.get("slot_category", "sidearms"))
	var res := get_ammo_reserve(cat)
	var take := mini(msize - cur, res)
	mag_ammo[wid] = cur + take
	ammo_reserve[cat] = res - take

func _reset_aim() -> void:
	if GameSession.camera_rig is CameraRig:
		var rig := GameSession.camera_rig as CameraRig
		rig.aim_fov_override = 0.0
		rig.aim_sens_scale = 1.0

func _process(delta: float) -> void:
	if _reading_ahead:
		_reading_ahead = _ahead.step()
	if _warmup_frames > 0 and GameSession.started:
		_step_shader_warmup()
	if not GameSession.paused:
		_step_projectiles(delta)
	if _flash_timer > 0.0: # also for a shooter who gets into a car: nothing below runs there
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _muzzle_flash != null and is_instance_valid(_muzzle_flash):
			_muzzle_flash.visible = false
	var fire_held := Input.is_action_pressed("fire")
	if not enabled:
		_fire_needs_release = fire_held
		if _weapon_mount != null and is_instance_valid(_weapon_mount):
			_weapon_mount.visible = false
		_reset_aim()
		return
	if GameSession.paused or GameSession.has_open_modal() or not GameSession.started:
		_fire_needs_release = fire_held
		_reset_aim()
		return
	var p := GameSession.player as PlayerController
	if p == null or p.is_in_vehicle or p.flight_override:
		_fire_needs_release = fire_held
		if _weapon_mount != null and is_instance_valid(_weapon_mount):
			_weapon_mount.visible = false
		_reset_aim()
		return
	if _weapon_mount == null or (not _weapon_mount.visible and str(get_current_weapon().get("glb", "")) != ""):
		_sync_weapon_visual(get_current_weapon())

	_recoil_z = move_toward(_recoil_z, 0.0, 1.8 * delta)
	if _weapon_mount != null and is_instance_valid(_weapon_mount):
		_weapon_mount.position.z = _recoil_z
		_orient_mount_for_aim()

	_fire_cd = maxf(0.0, _fire_cd - delta)

	var w := get_current_weapon()
	if _reload_timer > 0.0:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload(w)

	# In a plane L1/R1 and Q/E work the rudder, so they don't switch weapons there.
	var cv: Variant = GameSession.player.get("current_vehicle") if GameSession.player != null else null
	var flying := cv is PlaneVehicle or cv is HelicopterVehicle # L1/R1 fly the aircraft
	if flying:
		pass
	elif Input.is_action_just_pressed("weapon_next"):
		cycle_weapon(1)
	elif Input.is_action_just_pressed("weapon_prev"):
		cycle_weapon(-1)
	elif Input.is_action_just_pressed("reload"):
		_start_reload(w)

	if str(w.get("id", "fists")) != "fists" and Input.is_action_pressed("aim") and GameSession.camera_rig is CameraRig:
		var zfov := float(w.get("zoom_fov", 0.0))
		var target_fov := zfov if zfov > 1.0 else 54.0
		var rig := GameSession.camera_rig as CameraRig
		rig.aim_fov_override = target_fov
		rig.aim_sens_scale = clampf(target_fov / 72.0, 0.28, 0.8)
	else:
		_reset_aim()

	# A held accelerator or a press made in a menu cannot carry into combat.
	if _fire_needs_release:
		if not fire_held:
			_fire_needs_release = false
		return
	var wants_fire := fire_held if bool(w.get("auto", false)) else Input.is_action_just_pressed("fire")
	if wants_fire and _fire_cd <= 0.0 and _reload_timer <= 0.0:
		_fire_weapon(w, p)

func _fire_weapon(w: Dictionary, player_node: PlayerController) -> void:
	var wid := str(w["id"])
	if wid != "fists":
		var cur_mag := int(mag_ammo.get(wid, int(w.get("mag_size", 15))))
		if cur_mag <= 0:
			_start_reload(w)
			return
		mag_ammo[wid] = cur_mag - 1

	_fire_cd = 60.0 / float(w.get("rpm", 240.0))
	if not _play_wav(str(w.get("sfx_close", "")), -3.0):
		AudioManager.play_gunshot(str(w.get("sfx", "pistol")))

	var muzzle_prof := str(w.get("muzzle_profile", ""))
	if muzzle_prof != "":
		if _weapon_mount != null and is_instance_valid(_weapon_mount) and _weapon_mount.is_visible_in_tree():
			_trigger_muzzle_flash(muzzle_prof)
		elif GameSession.camera_rig is CameraRig and (GameSession.camera_rig as CameraRig).first_person:
			_trigger_fp_muzzle_flash(muzzle_prof)
	player_node.lock_combat_facing(0.85)
	var rec := _recoil_for_weapon(w)
	var is_aiming := Input.is_action_pressed("aim")
	var aim_mult := 0.75 if is_aiming else 1.0
	if GameSession.camera_rig != null:
		var rig_node: Node3D = GameSession.camera_rig
		if rig_node.has_method("add_recoil"):
			rig_node.call("add_recoil", rec.x * aim_mult, randf_range(-rec.y, rec.y) * aim_mult)
		if rec.z > 0.0 and rig_node.has_method("shake_to"):
			rig_node.call("shake_to", rec.z)
	_recoil_z = minf(0.14, _recoil_z + (0.09 if w.has("blast_radius") else (0.065 if rec.x >= 1.5 else 0.042)))

	var cam: Camera3D = (GameSession.camera_rig as CameraRig).get_camera() if (GameSession.camera_rig is CameraRig) else null
	if cam == null:
		return
	GameSession.weapon_fired.emit(player_node, StringName(wid), cam.global_position)

	if w.has("blast_radius"):
		_spawn_ordnance_projectile(w, cam, player_node)
		return

	var space := get_world_3d().direct_space_state
	var origin := cam.global_position
	var fwd := -cam.global_transform.basis.z
	var max_range := float(w.get("range", 100.0))
	var pellets := int(w.get("pellets", 1))
	var spread := float(w.get("spread", 0.01))
	if Input.is_action_pressed("aim"):
		spread *= 0.45
	var dmg := float(w.get("damage", 20.0))

	if _hitscan_query == null:
		_hitscan_query = PhysicsRayQueryParameters3D.new()
		_hitscan_query.collision_mask = PhysicsLayers.HITSCAN_MASK
	var prid := player_node.get_rid()
	if _hitscan_exclude.size() != 1 or _hitscan_exclude[0] != prid:
		_hitscan_exclude.clear()
		_hitscan_exclude.append(prid)
		_hitscan_query.exclude = _hitscan_exclude
	_hitscan_query.from = origin

	var hit_target := false
	for _p in pellets:
		var dir := (fwd + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		_hitscan_query.to = origin + dir * max_range
		var hit := space.intersect_ray(_hitscan_query)
		if hit.is_empty():
			continue
		var hit_pos: Vector3 = hit["position"]
		var collider: Variant = hit.get("collider")
		if collider is RigidBody3D:
			(collider as RigidBody3D).apply_impulse(dir * 18.0, hit_pos - (collider as RigidBody3D).global_position)
		if collider is Object and (collider as Object).has_method("take_damage"):
			(collider as Object).call("take_damage", dmg)
			hit_target = true
			GameSession.crime_committed.emit(&"gunshot", hit_pos, 1)
			GameSession.hit_confirmed.emit(collider as Node3D if collider is Node3D else null, dmg)
	if hit_target:
		AudioManager.play_sfx("hit", -5.0)

func _spawn_ordnance_projectile(w: Dictionary, cam: Camera3D, p_node: CollisionObject3D) -> void:
	var is_grenade: bool = str(w["id"]) == "frag_grenade"
	var pool: NodePool = _grenade_pool if is_grenade else _rocket_pool
	if pool == null:
		return
	var proj: Node3D = pool.acquire() as Node3D
	if proj == null:
		return
	proj.scale = Vector3.ONE
	var dir: Vector3 = -cam.global_transform.basis.z
	var start_pos: Vector3 = p_node.global_position + Vector3(0.0, 1.5, 0.0) + dir * 1.1
	proj.global_position = start_pos
	proj.look_at(start_pos + dir, Vector3.UP)
	_projectiles.append({
		"node": proj,
		"pool": pool,
		"vel": dir * (22.0 if is_grenade else 54.0) + (Vector3.UP * 5.0 if is_grenade else Vector3.ZERO),
		"gravity": 16.0 if is_grenade else 0.0,
		"life": 3.2,
		"radius": float(w.get("blast_radius", 8.0)),
		"damage": float(w.get("damage", 130.0)),
		"exclude": p_node.get_rid(),
	})

func _release_projectile(p: Dictionary) -> void:
	var n: Node3D = p.get("node", null) as Node3D
	var pool: NodePool = p.get("pool", null) as NodePool
	if pool != null and is_instance_valid(n):
		pool.release(n)
	elif is_instance_valid(n):
		n.queue_free()

func _step_projectiles(delta: float) -> void:
	if _projectiles.is_empty():
		return
	var space := get_world_3d().direct_space_state
	for i in range(_projectiles.size() - 1, -1, -1):
		var p: Dictionary = _projectiles[i]
		var n: Node3D = p["node"]
		p["life"] = float(p["life"]) - delta
		if not is_instance_valid(n) or float(p["life"]) <= 0.0:
			if is_instance_valid(n):
				_do_explosion(n.global_position, float(p["radius"]), float(p["damage"]))
				_release_projectile(p)
			_projectiles.remove_at(i)
			continue
		p["vel"] = (p["vel"] as Vector3) + Vector3(0.0, -float(p["gravity"]) * delta, 0.0)
		var next_pos: Vector3 = n.global_position + (p["vel"] as Vector3) * delta
		var q := PhysicsRayQueryParameters3D.create(n.global_position, next_pos, PhysicsLayers.HITSCAN_MASK)
		q.exclude = [p["exclude"]]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			_do_explosion(hit["position"], float(p["radius"]), float(p["damage"]))
			_release_projectile(p)
			_projectiles.remove_at(i)
		else:
			n.global_position = next_pos

static func _recoil_for_weapon(w: Dictionary) -> Vector3:
	# Returns (up_deg, side_max_deg, min_shake_trauma) per weapon category.
	var wid := str(w.get("id", "fists"))
	if wid == "fists":
		return Vector3(0.30, 0.25, 0.08)
	if wid == "frag_grenade":
		return Vector3(0.35, 0.0, 0.0)
	var wcls := str(w.get("class", ""))
	var cat := str(w.get("slot_category", "sidearms"))
	var cal := str(w.get("caliber_id", ""))
	match wcls:
		"firearms_pistols_iconic_modern", "firearms_pistols_historic_classics":
			return Vector3(0.85, 0.18, 0.08)
		"firearms_revolvers_magnums", "firearms_western_blackpowder":
			return Vector3(1.65, 0.28, 0.16)
		"firearms_machine_pistols_compact", "firearms_smgs_tactical_pdw", "firearms_wwii_smgs_lmgs":
			return Vector3(0.48, 0.32, 0.07)
		"firearms_shotguns_tactical_pump", "firearms_shotguns_exotic_sporting":
			return Vector3(2.10, 0.45, 0.22)
		"firearms_rifles_assault_iconic", "firearms_bullpups_modern_rifles":
			return Vector3(0.78, 0.28, 0.10)
		"firearms_wwii_rifles_bolts":
			return Vector3(1.55, 0.20, 0.16)
		"firearms_battle_rifles_dmrs":
			return Vector3(1.25, 0.24, 0.14)
		"firearms_snipers_modern_heavy":
			var heavy := "50" in cal or "408" in cal
			return Vector3(2.35 if heavy else 1.90, 0.22, 0.24 if heavy else 0.20)
		"firearms_lmgs_heavy_machineguns":
			return Vector3(0.62, 0.42, 0.11)
		"firearms_launchers_heavy_ordnance":
			return Vector3(1.80, 0.20, 0.32)
	match cat:
		"shotguns":
			return Vector3(2.10, 0.45, 0.22)
		"rifles":
			return Vector3(0.78, 0.28, 0.10)
		"smgs":
			return Vector3(0.48, 0.32, 0.07)
		"snipers":
			return Vector3(1.90, 0.22, 0.20)
		"heavy":
			return Vector3(0.62, 0.42, 0.11)
		"ordnance":
			return Vector3(1.80, 0.20, 0.32)
	return Vector3(0.85, 0.18, 0.08)

func _do_explosion(center: Vector3, radius: float, damage: float) -> void:
	AudioManager.play_explode()
	if GameSession.camera_rig != null and GameSession.camera_rig.has_method("add_blast"):
		GameSession.camera_rig.call("add_blast", center, radius)
	var space := get_world_3d().direct_space_state
	if _explosion_sphere == null:
		_explosion_sphere = SphereShape3D.new()
	if _explosion_query == null:
		_explosion_query = PhysicsShapeQueryParameters3D.new()
		_explosion_query.shape = _explosion_sphere
		_explosion_query.collision_mask = PhysicsLayers.VEHICLE | PhysicsLayers.NPC | PhysicsLayers.PROP
	_explosion_sphere.radius = radius
	_explosion_query.transform = Transform3D(Basis.IDENTITY, center)
	for h in space.intersect_shape(_explosion_query, 24):
		var c: Variant = h.get("collider")
		if c is RigidBody3D:
			var push := ((c as Node3D).global_position - center).normalized() + Vector3.UP * 0.4
			(c as RigidBody3D).apply_central_impulse(push * 180.0)
		if c is Object and (c as Object).has_method("take_damage"):
			(c as Object).call("take_damage", damage * 0.85)
			GameSession.hit_confirmed.emit(c as Node3D if c is Node3D else null, damage * 0.85)
	GameSession.crime_committed.emit(&"explosion", center, 2)

func get_pool_stats() -> Dictionary:
	var active: int = (_grenade_pool.active_count() if _grenade_pool != null else 0) + (_rocket_pool.active_count() if _rocket_pool != null else 0)
	var pooled: int = (_grenade_pool.pooled_count() if _grenade_pool != null else 0) + (_rocket_pool.pooled_count() if _rocket_pool != null else 0)
	return {
		"active": active,
		"pooled": pooled,
	}

func serialize_state() -> Dictionary:
	return {
		"owned_weapons": owned_weapons.duplicate(),
		"current_index": current_index,
		"ammo_reserve": ammo_reserve.duplicate(),
		"mag_ammo": mag_ammo.duplicate(),
	}

func deserialize_state(data: Variant) -> void:
	if not (data is Dictionary):
		return
	for shot in _projectiles: # they belong to the game on screen, not to the one being loaded
		_release_projectile(shot)
	_projectiles.clear()
	var d: Dictionary = data as Dictionary
	var ow: Variant = d.get("owned_weapons", ["fists"])
	if ow is Array and not (ow as Array).is_empty():
		owned_weapons.clear()
		for wid: Variant in (ow as Array):
			var wid_s: String = str(wid)
			if wid_s == "fists" or str(WeaponDB.get_weapon(wid_s).get("id", "")) == wid_s:
				if not (wid_s in owned_weapons):
					owned_weapons.append(wid_s)
	if not ("fists" in owned_weapons):
		owned_weapons.insert(0, "fists")
	current_index = clampi(int(d.get("current_index", 0)), 0, owned_weapons.size() - 1)
	var ar: Variant = d.get("ammo_reserve", {})
	if ar is Dictionary:
		for k: Variant in (ar as Dictionary).keys():
			var ks: String = str(k)
			if ks in VALID_AMMO_CATS:
				ammo_reserve[ks] = maxi(0, int((ar as Dictionary)[k]))
	var ma: Variant = d.get("mag_ammo", {})
	if ma is Dictionary:
		mag_ammo.clear()
		for k: Variant in (ma as Dictionary).keys():
			var ks: String = str(k)
			if str(WeaponDB.get_weapon(ks).get("id", "")) == ks:
				mag_ammo[ks] = maxi(0, int((ma as Dictionary)[k]))
	_sync_weapon_visual(get_current_weapon())
	_read_ahead()
