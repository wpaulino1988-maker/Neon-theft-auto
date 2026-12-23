extends Node
## End-to-end headless runtime audit verifying scenes/main.tscn boots cleanly
## and exercises driving, Speed Shop modding, Gun Store purchase/fire/ordnance,
## 3-star Police Cruiser pursuit, Track Crew Racing, and Save/Load round-trips.
## Fails when a wall check had no police or traffic car to look at.

const TRAFFIC_WAIT_FRAMES := 600

var _shapes_checked := 0 # collision shapes _overlaps_static really tested

func _ready() -> void:
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	assert(main_scene != null, "Failed to load scenes/main.tscn")
	var inst := main_scene.instantiate()
	add_child(inst)
	for _i in 4:
		await get_tree().physics_frame

	var gs: Node = get_node("/root/GameSession")
	var cm: Node = gs.get_module("combat")
	var pm: Node = gs.get_module("police")
	var rm: Node = gs.get_module("racing")
	var fm: Node = gs.get_module("flight_suit")
	var gm: Node = gs.get_module("garage")
	assert(cm != null, "CombatModule missing")
	assert(pm != null, "PoliceModule missing")
	assert(rm != null, "RacingModule missing")
	assert(fm != null, "FlightSuitModule missing")
	assert(gm != null, "GarageModule missing")

	var player: Node3D = gs.player
	assert(player != null, "Player missing")
	gs.cash = 50000

	# 1) Enter vehicle, tick driving physics, open Speed Shop, apply mods & save Personal Ride
	var wr: Node = get_node("/root/WorldRegistry")
	assert(wr.active_vehicles.size() >= 2, "Starter fleet missing")
	# 1a) Enter & ride starter motorcycle (wr.active_vehicles[1]) inside full main.tscn
	var moto: Node3D = wr.active_vehicles[1]
	player.enter_vehicle(moto)
	assert(bool(player.get("is_in_vehicle")), "Failed to enter starter motorcycle")
	var moto_start := moto.global_position
	for _i in 10:
		await get_tree().physics_frame
		await get_tree().process_frame
	assert(moto.global_position.is_finite() and absf(moto.global_position.y - moto_start.y) < 3.0, "Starter motorcycle flung! pos=%s" % str(moto.global_position))
	player.exit_current_vehicle()

	var car: Node3D = wr.active_vehicles[0]
	player.enter_vehicle(car)
	assert(bool(player.get("is_in_vehicle")), "Failed to enter starter vehicle")
	for _i in 3:
		await get_tree().physics_frame

	gm.open_shop("speed_shop_volt", player)
	assert(gs.is_modal_open("speed_shop"), "SpeedShopMenu failed to open")
	gm.sign_with_crew("speed_shop_volt")
	car.apply_mod_state({
		"paint_hex": 0x22c55e,
		"apply_paint": true,
		"wheel_pack_glb": "res://assets/vehicles/wheels/pack/wheel_02.glb",
		"underglow_color": [0.18, 0.96, 0.48, 1.0],
		"perf_stage": {"engine": 2, "ecu": 3, "handling": 1, "brakes": 1, "armor": 1},
	})
	gm.save_personal_ride(car)
	gm._menu.close_menu()
	assert(not gs.has_open_modal(), "Modal stack should be empty after SpeedShop close")

	# 2) Start & tick Track Crew Race while in vehicle, then clean up
	rm.start_crew_race("street")
	for _i in 3:
		await get_tree().physics_frame
	assert(rm._rivals.size() == 4, "Crew race failed to spawn 4 rivals")
	rm.cleanup_racers()
	rm._finish_event()

	# 3) Save & Load while seated inside vehicle (regression check for invisible player bug)
	var ss: Node = get_node("/root/SaveSystem")
	assert(ss.save_slot(3), "SaveSystem.save_slot(3) failed")
	assert(ss.load_slot(3), "SaveSystem.load_slot(3) failed")
	assert(not bool(player.get("is_in_vehicle")) and player.visible, "Player must exit vehicle cleanly on load_slot")
	ss.delete_slot(3)

	# 4) Open Gun Store, buy & equip rifle + frag grenade, fire both
	cm.open_gun_store(player)
	assert(gs.is_modal_open("gun_store"), "GunStoreMenu failed to open")
	assert(cm.buy_weapon("gun_rifle_ak47_akm"), "Failed to buy AK-47 at Gun Store")
	assert(cm.buy_weapon("frag_grenade"), "Failed to buy frag_grenade at Gun Store")
	cm._store_menu.close_menu()
	assert(not gs.has_open_modal(), "Modal stack should be empty after GunStore close")
	cm.equip_weapon("gun_rifle_ak47_akm")
	cm._fire_weapon(cm.get_current_weapon(), player as PlayerController)
	cm.equip_weapon("frag_grenade")
	cm._fire_weapon(cm.get_current_weapon(), player as PlayerController)
	for _i in 3:
		await get_tree().process_frame

	# 5) Trigger 3-star Police Cruiser pursuit, tick AI, then clear
	pm.report_crime(3, player.global_position)
	pm._spawn_officer(player.global_position)
	pm._spawn_cruiser(player.global_position)
	pm._spawn_cruiser(player.global_position + Vector3(40.0, 0.0, -30.0))
	for _i in 3:
		await get_tree().physics_frame
	# A spawn finds no clear road now and then: try again so there is a car to check.
	for _try in 10:
		if not (pm.call("get_active_cruisers") as Array).is_empty():
			break
		pm._spawn_cruiser(player.global_position)
		await get_tree().physics_frame
	# Police cars must never appear inside buildings or walls.
	var cruisers_checked := 0
	_shapes_checked = 0
	for cr: Node in pm.call("get_active_cruisers"):
		if cr is CollisionObject3D and is_instance_valid(cr):
			cruisers_checked += 1
			assert(not _overlaps_static(cr as CollisionObject3D), "Police cruiser spawned inside a wall at %s" % str((cr as Node3D).global_position))
	print("[SPAWN] police cars checked for walls: %d (%d shapes)" % [cruisers_checked, _shapes_checked])
	if cruisers_checked == 0 or _shapes_checked == 0:
		_fail_nothing_checked("police cars in walls: %d cars, %d shapes" % [cruisers_checked, _shapes_checked])
		return
	pm.clear_wanted()
	assert(int(pm.wanted_stars) == 0, "Failed to clear wanted level")

	# 6) Milestone 1-5 integration checks (Weather, Traffic, Economy, Jobs, Pursuit, Garage Upgrades, Handling)
	var td: Node = inst.get_node_or_null("TrafficDirector")
	var econ: Node = inst.get_node_or_null("PlayerEconomy")
	var jd: Node = inst.get_node_or_null("JobDirector")
	var gus: Node = gs.get_module("garage")
	var wd: Node = inst.get_node_or_null("Modules/WeatherDirector")
	var vr: Node = inst.get_node_or_null("Modules/VehicleRecovery")
	assert(td != null and econ != null and jd != null and gus != null and wd != null and vr != null, "Missing Milestone 1-5 directors")

	var hcfg: Variant = car.get("handling_config")
	assert(hcfg is Resource, "CarVehicle missing VehicleHandlingConfig")
	assert(float((hcfg as Resource).call("get_wet_grip_scale", 1.0)) < 1.0, "Wet grip penalty not applied")
	assert(float((hcfg as Resource).call("get_steer_limit", 45.0)) < float((hcfg as Resource).call("get_steer_limit", 0.0)), "Speed-sensitive steering clamp failed")

	econ.call("add_cash", 2000)
	assert(gs.cash == int(econ.get("cash")), "PlayerEconomy failed to sync cash with GameSession")
	econ.call("grant_upgrade", "ecu_stage_1")
	econ.call("grant_upgrade", "all_weather_tires")
	econ.call("grant_upgrade", "nitrous_system")
	gus.call("apply_owned_upgrades_to_vehicle", car)
	assert(is_equal_approx(float((hcfg as Resource).get("speed_mult")), 1.15), "ECU upgrade speed_mult not applied")
	assert(is_equal_approx(float((hcfg as Resource).get("wet_penalty_mult")), 0.40), "All-weather tires wet_penalty_mult not applied")
	assert(bool((hcfg as Resource).get("nitro_unlocked")), "Nitrous unlock not applied")

	jd.call("start_nearest_job")
	assert(int(jd.call("get_state")) == 1, "JobDirector failed to enter ACTIVE_DELIVERY")
	jd.call("fail_active_job")
	assert(int(jd.call("get_state")) == 2, "JobDirector failed to transition to COOLDOWN")

	# Risky jobs raise police heat (PursuitDirector was merged into PoliceModule)
	pm.report_crime(1, player.global_position)
	assert(int(pm.wanted_stars) >= 1, "PoliceModule failed to raise wanted level")
	pm.clear_wanted()
	assert(int(pm.wanted_stars) == 0, "PoliceModule failed to clear wanted level")

	# 7) Verify PBR textures are actually loaded & bound on terrain, roads, sidewalks, and buildings
	# The texture files are art kept on Will's PC, not in Git: the cloud skips only this block,
	# so the police, traffic, job and garage checks still run there.
	var art_on_disk := FileAccess.file_exists("res://assets/textures/terrain/grass_lush/albedo.png") \
		and FileAccess.file_exists("res://assets/textures/roads/asphalt_worn/albedo.png")
	if not art_on_disk:
		print("[ART] texture files not on disk: PBR texture checks skipped")
	else:
		var t_mat := Build.terrain_mat() as ShaderMaterial
		assert(t_mat != null and bool(t_mat.get_shader_parameter("has_grass")) and bool(t_mat.get_shader_parameter("has_cliff")), "Terrain PBR textures failed to bind")
		var r_mat := Build.road_mat() as ShaderMaterial
		assert(r_mat != null and bool(r_mat.get_shader_parameter("has_albedo")) and bool(r_mat.get_shader_parameter("has_normal")), "Highway road PBR textures failed to bind")
		var dr_mat := Build.district_road_mat()
		assert(dr_mat.albedo_texture != null and dr_mat.uv1_triplanar, "District road PBR texture or triplanar missing")
		var fp_mat := Build.footpath_mat()
		assert(fp_mat.albedo_texture != null and fp_mat.uv1_triplanar, "Footpath PBR texture or triplanar missing")
		for st: String in ["concrete", "brick", "stucco", "industrial", "roof"]:
			var bm := BuildingArchitect._get_style_mat(st) as StandardMaterial3D
			assert(bm != null and bm.albedo_texture != null and bm.uv1_triplanar, "BuildingArchitect style '%s' missing PBR texture" % st)
		for fs: String in ["concrete", "brick", "stucco", "industrial", "sidewalk"]:
			var fm_mat := Build.facade(Color.WHITE, fs) as StandardMaterial3D
			# Industrial walls are flat paint over the metal's ridges: its photo is dark green and made them black.
			var fm_tex: Texture2D = null
			if fm_mat != null:
				fm_tex = fm_mat.normal_texture if fs == "industrial" else fm_mat.albedo_texture
			assert(fm_tex != null and fm_mat.uv1_triplanar, "Hero facade style '%s' missing PBR texture" % fs)

	# Ambient traffic must never sit inside buildings or walls.
	var waited := 0
	while _visible_traffic(td).is_empty() and waited < TRAFFIC_WAIT_FRAMES:
		await get_tree().physics_frame
		waited += 1
	var traffic_checked := 0
	_shapes_checked = 0
	for tcar in _visible_traffic(td):
		traffic_checked += 1
		assert(not _overlaps_static(tcar), "Traffic car inside a wall at %s" % str(tcar.global_position))
	print("[SPAWN] traffic cars checked for walls: %d (%d shapes)" % [traffic_checked, _shapes_checked])
	if traffic_checked == 0 or _shapes_checked == 0:
		_fail_nothing_checked("traffic cars in walls: %d cars, %d shapes" % [traffic_checked, _shapes_checked])
		return

	print("PASS visual_audit: full runtime integration + %s" % ("PBR texture binding verified." if art_on_disk else "PBR texture checks skipped (no art on disk)."))
	get_tree().quit(0)


func _fail_nothing_checked(what: String) -> void:
	print("FAIL visual_audit: nothing was checked (%s)" % what)
	get_tree().quit(1)


func _visible_traffic(td: Node) -> Array[CollisionObject3D]:
	var out: Array[CollisionObject3D] = []
	var active: Variant = td.get("_active")
	if active is Array:
		for tcar: Variant in (active as Array):
			if is_instance_valid(tcar) and tcar is CollisionObject3D and (tcar as Node3D).visible:
				out.append(tcar as CollisionObject3D)
	return out


## True if any of the body's own collision shapes overlaps a building, wall or other static solid.
func _overlaps_static(body: CollisionObject3D) -> bool:
	var space := body.get_world_3d().direct_space_state
	for c in body.get_children():
		var cs := c as CollisionShape3D
		if cs == null or cs.disabled or cs.shape == null:
			continue
		_shapes_checked += 1
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cs.shape
		# Shrink slightly so touching the ground or a kerb is not an overlap.
		q.transform = cs.global_transform.scaled_local(Vector3(0.85, 0.7, 0.85)).translated(Vector3(0.0, 0.25, 0.0))
		q.collision_mask = PhysicsLayers.STATIC
		q.collide_with_areas = false
		q.exclude = [body.get_rid()]
		if not space.intersect_shape(q, 1).is_empty():
			return true
	return false
