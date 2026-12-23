extends Node3D
## The people of the city (core/ai/people_cast.gd): who walks where, the six street cops
## and the desk sergeant, that nobody is doubled, and what a body costs to draw. The parts that need the built
## bodies (assets/characters/people) are skipped where the art is missing, and say so.
## Failures print "Assertion failed: ...".

const OLD_BODIES := ["vip_suit", "nathan", "ubc", "guard_suit", "peter"]
const DARKER := ["tan", "brown", "black"]

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	_cast_part()
	_pick_part()
	await _cops_part()
	var art := PeopleCast.available()
	if art:
		await _street_part() # first: only the game itself has asked for bodies so far
		await _bodies_part()
		_gone_part()
		await _detail_part()
	print("%s people_cast_audit: %d checks, %d failed%s" % ["PASS" if _failures == 0 else "FAIL", _checks, _failures, "" if art else " (no bodies here, their part skipped)"])
	get_tree().quit(1 if _failures > 0 else 0)


## The casting itself: Will's six cops and the mix of skin tones he asked for.
func _cast_part() -> void:
	var women := 0
	var darker := 0
	for id: String in PeopleCast.COPS:
		women += int(PeopleCast.is_woman(id))
		darker += int(str(PeopleCast.WHO[id]["skin"]) in DARKER)
	_check(PeopleCast.COPS.size() == 6 and women == 3, "six street cops, three of them women (%d of %d)" % [women, PeopleCast.COPS.size()])
	_check(darker >= 4, "at least four of the six cops are tan, brown or black (%d)" % darker)
	# The voices are cast already (look-plan/voices.md): sex and age by id.
	var cast := {"street_cop_1": [false, 45], "street_cop_2": [true, 35], "street_cop_3": [true, 26], "street_cop_4": [false, 30], "street_cop_5": [false, 60], "street_cop_6": [true, 42], "desk_sergeant": [false, 50]}
	for id: String in cast:
		var who: Dictionary = PeopleCast.WHO.get(id, {})
		_check(not who.is_empty() and bool(who["woman"]) == bool(cast[id][0]) and int(who["age"]) == int(cast[id][1]), "%s is the person the voice was made for" % id)
	for group: Array in [PeopleCast.walkers("downtown"), PeopleCast.walkers("marina_beach")]:
		var w := 0
		var d := 0
		var old := 0
		for id: String in group:
			w += int(PeopleCast.is_woman(id))
			d += int(str(PeopleCast.WHO[id]["skin"]) in DARKER)
			old += int(int(PeopleCast.WHO[id]["age"]) >= 48)
		_check(d * 2 > group.size(), "more than half of %d walkers are tan, brown or black (%d)" % [group.size(), d])
		_check(absf(w * 2.0 - group.size()) <= 2.0, "about half of %d walkers are women (%d)" % [group.size(), w])
		_check(old >= 1, "someone over 48 is among them")


func _pick_part() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var seen := {}
	var strangers := 0
	var town := PeopleCast.walkers("downtown")
	for i in 2000:
		var id := PeopleCast.pick("downtown", rng)
		strangers += int(not id in town)
		seen[id] = int(seen.get(id, 0)) + 1
	_check(strangers == 0, "downtown only gets people dressed for town")
	_check(seen.size() == town.size(), "everyone in town turns up (%d of %d)" % [seen.size(), town.size()])
	var most := 0
	for id: String in seen:
		most = maxi(most, int(seen[id]))
	_check(most < 2000 * 3 / town.size(), "nobody is everywhere (%d of 2000)" % most)
	# Two alike side by side is what gives a crowd away.
	var street: Array[String] = []
	for i in town.size():
		street.append(PeopleCast.pick("downtown", rng, street))
	var uniq := {}
	for id in street:
		uniq[id] = true
	_check(uniq.size() == town.size(), "nobody is doubled while someone else is free (%d of %d)" % [uniq.size(), town.size()])
	var fits := 0
	for id in town:
		fits += int(PeopleCast.fits(id, "midtown"))
	_check(fits == town.size(), "town clothes are fine in every part of town")
	var beach := PeopleCast.walkers("marina_beach")
	var beachwear := 0
	for i in 400:
		beachwear += int(bool(PeopleCast.WHO[PeopleCast.pick("marina_beach", rng)].get("swim", false)))
	_check(beachwear > 200 or not _any_swim(beach), "most of the beach is in swimwear (%d of 400)" % beachwear)
	for id in beach:
		if bool(PeopleCast.WHO[id].get("swim", false)):
			_check(not PeopleCast.fits(id, "downtown"), "%s changes before going downtown" % id)


func _any_swim(ids: Array[String]) -> bool:
	for id in ids:
		if bool(PeopleCast.WHO[id].get("swim", false)):
			return true
	return false



## Six officers on the street are six people; one that comes back is the same person, unless
## somebody else has that face on right now.
func _cops_part() -> void:
	var beat: Array[PedestrianAgent] = []
	for i in 6:
		var cop := PedestrianAgent.new()
		cop.is_civilian = false
		cop._pooled = true
		add_child(cop)
		beat.append(cop)
	await get_tree().process_frame
	var ids := {}
	for cop in beat:
		ids[cop.model_kind] = true
		_check(cop.model_kind in PeopleCast.COPS or not PeopleCast.available(), "an officer wears the uniform, not %s" % cop.model_kind)
	if PeopleCast.available():
		_check(ids.size() == 6, "six officers at once are six different people (%d)" % ids.size())
		for cop in beat:
			_check(cop._female == PeopleCast.is_woman(cop.model_kind), "%s: the body's sex is the officer's" % cop.model_kind)
			var voice := PeopleCast.voice_for(cop, "am_adam")
			_check(voice.substr(1, 1) == ("f" if cop._female else "m"), "%s speaks with a voice of the same sex (%s)" % [cop.model_kind, voice])
		var was := beat[2].model_kind
		remove_child(beat[2])
		add_child(beat[2])
		beat[2].reset_for_spawn(Vector3.ZERO, 60.0, false)
		_check(beat[2].model_kind == was, "an officer who comes back is the same person")
		# Two officers with one face: the second to come on duty changes.
		beat[3].use_model(was)
		_check(beat[3].model_kind == was, "a test officer takes a face on")
		beat[3].reset_for_spawn(Vector3.ZERO, 60.0, false)
		_check(beat[3].model_kind != was, "nobody comes on duty with a face that is already on the street")
		# With one face left over, that's the one who comes on duty, wherever the turn stands.
		for i in 6:
			beat[i].use_model(PeopleCast.COPS[i])
		for i in 6:
			beat[i].visible = false
			_check(PeopleCast.cop_for(self, "") == PeopleCast.COPS[i], "the only face not on the street comes on duty (%s)" % PeopleCast.COPS[i])
			beat[i].visible = true
		# The station: the sergeant at the desk and officers beside them wear the uniform too.
		for role: StringName in [StaffManager.ROLE_SERGEANT, StaffManager.ROLE_OFFICER]:
			var npc := StaffNPC.new()
			add_child(npc)
			npc.setup(role, StaffManager.LOOKS[role])
			_check(npc.model_kind == PeopleCast.SERGEANT if role == StaffManager.ROLE_SERGEANT else npc.model_kind in PeopleCast.COPS, "at the station a %s wears the uniform, not %s" % [role, npc.model_kind])
			npc.free()
	for cop in beat:
		cop.free()


## What was built: one skeleton, few draws, a light far body, feet on the ground, hands that hold.
func _bodies_part() -> void:
	PeopleCast.load_all()
	var late := PeopleCast.late_loads
	for id: String in PeopleCast.WHO:
		while not PeopleCast.ready_to_show(id): # workers aren't held in memory
			await get_tree().process_frame
		var body := Human.build_model(id)
		add_child(body)
		Human.prepare_pedestrian(body)
		var near := 0
		var far := 0
		var far_tris := 0
		var near_end := -1.0
		var far_begin := -2.0
		for n: Node in body.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.name == &"Far":
				far += mi.mesh.get_surface_count()
				far_tris = _tris(mi.mesh)
				far_begin = mi.visibility_range_begin
			else:
				near += mi.mesh.get_surface_count()
				if mi.name == &"Body":
					near_end = mi.visibility_range_end
			var paint := mi.mesh.surface_get_material(0) as BaseMaterial3D
			for tex: Texture2D in [paint.albedo_texture, paint.normal_texture]:
				_check(tex == null or tex is CompressedTexture2D, "%s: %s keeps its pictures packed for the graphics card (tools/people/README.md)" % [id, mi.name])
			_check(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or mi.name != &"Hair", "%s: hair casts no shadow" % id)
		_check(near >= 1 and near <= 2 and far == 1, "%s: at most two draws near and one far (%d, %d)" % [id, near, far])
		_check(far_tris > 400 and far_tris < 3000, "%s: the far body is under 3,000 triangles (%d)" % [id, far_tris])
		_check(near_end > 0.0 and is_equal_approx(near_end, far_begin), "%s: the far body takes over where the near one ends (%.0f, %.0f)" % [id, near_end, far_begin])
		var sk := body.get_meta("skel") as Skeleton3D
		_check(sk.get_bone_count() == 42, "%s: the shared 42 bones (%d)" % [id, sk.get_bone_count()])
		_check(HumanArm.of(body, 0) != null and HumanArm.of(body, 1) != null, "%s: both hands can hold something" % id)
		var finger := sk.find_bone("index_01_l")
		_check(sk.get_bone_pose_rotation(finger).angle_to(sk.get_bone_rest(finger).basis.get_rotation_quaternion()) > 0.2, "%s: the hands hang relaxed, not stretched flat" % id)
		for i in 60:
			Human.animate_clip(body, Human.Gaits.IDLE_LOOP, i * 0.04, 1.0 / 60.0)
		var low := INF
		var head := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head"))).origin.y
		for b in ["foot_l", "foot_r"]:
			low = minf(low, (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b))).origin.y)
		_check(low > 0.02 and low < 0.16 and head > 1.3 and head < 1.8, "%s: stands on the ground (foot %.2f, head %.2f)" % [id, low, head])
		var hand_l := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_l"))).origin
		_check(hand_l.y < head - 0.5 and absf(hand_l.x) < 0.45, "%s: the arms hang down (hand at %s)" % [id, hand_l])
		var worst := _fingers_in_hips(body, sk)
		_check(worst > 1.0, "%s: no finger goes through the hips, standing (%.2f)" % [id, worst])
		body.free()
		PeopleCast.let_go(id)
	_check(PeopleCast.late_loads == late, "nobody is read from disk once the loading screen is gone (%d)" % (PeopleCast.late_loads - late))
	await get_tree().process_frame


## A copy where one body didn't arrive: that person stays home, nobody walks about invisible.
func _gone_part() -> void:
	var kept: Variant = PeopleCast._scenes.get("denim_man")
	PeopleCast._scenes["denim_man"] = null
	_check(not "denim_man" in PeopleCast.walkers("downtown"), "somebody whose body is missing isn't sent out")
	PeopleCast._scenes["denim_man"] = kept
	_check("denim_man" in PeopleCast.walkers("downtown"), "and is back once it's there")


## Changing the graphics setting in the pause menu reaches the people already on the street.
func _detail_part() -> void:
	var was := SettingsManager.graphics_quality
	var body := Human.build_model("denim_man")
	add_child(body)
	var near := body.find_child("Body", true, false) as MeshInstance3D
	var far := body.find_child("Far", true, false) as MeshInstance3D
	for q: String in PeopleCast.NEAR_M:
		SettingsManager.graphics_quality = q
		SettingsManager.changed.emit()
		await get_tree().process_frame
		_check(is_equal_approx(near.visibility_range_end, PeopleCast.NEAR_M[q]) and is_equal_approx(far.visibility_range_begin, PeopleCast.NEAR_M[q]), "on %s the light body takes over at %.0f m (%.0f, %.0f)" % [q, PeopleCast.NEAR_M[q], near.visibility_range_end, far.visibility_range_begin])
		var widest := 0
		var mb := 0.0
		for id: String in PeopleCast.WHO:
			if PeopleCast.streams(id):
				continue # at most eight at once: staff_npc_audit
			for paint: BaseMaterial3D in PeopleCast.paints(id):
				for tex: Texture2D in [paint.albedo_texture, paint.normal_texture]:
					if tex != null:
						widest = maxi(widest, tex.get_width())
						mb += tex.get_image().get_data().size() / 1048576.0
						_check(tex.get_image().is_compressed() and tex.get_image().has_mipmaps(), "%s: %s stays packed and keeps its smaller copies" % [q, id])
		_check(widest <= 1024 if q == "low" else widest == 2048, "on %s the widest picture is %d" % [q, widest])
		if PeopleCast.WHO.size() > 30:
			_check(mb < 36.0 if q == "low" else mb < 150.0, "on %s all people's pictures take %.0f MB" % [q, mb])
	SettingsManager.graphics_quality = was
	SettingsManager.changed.emit()
	body.free()


## The real city at noon: everyone out there is one of the new people, and they are different people.
func _street_part() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for _i in 20:
		await get_tree().physics_frame
	GameSession.time_hours = 12.0
	GameSession.day_speed_hours_per_min = 0.0
	SettingsManager.pedestrian_density = 1.0
	_check(PeopleCast._all_loaded, "the game reads every body while it loads")
	var late := PeopleCast.late_loads
	var mgr: PedestrianManager = main.ped_mgr
	_check(PedestrianManager.pick_model("downtown", mgr._peds[0].rng if not mgr._peds.is_empty() else RandomNumberGenerator.new()) in PeopleCast.walkers("downtown"), "a new walker is made with a new body at once")
	for _round in 10:
		mgr._sync_population()
		await get_tree().physics_frame
	var ids := {}
	var old := 0
	for p: PedestrianAgent in mgr._peds:
		ids[p.model_kind] = true
		old += int(not p.model_kind in PeopleCast.walkers(PedestrianManager.district_id_at(p.global_position)))
	var out := mgr._peds.size()
	_check(out >= 6 and old == 0, "everyone on the street is one of the new people (%d of %d are not)" % [old, out])
	_check(ids.size() >= mini(out, 12) - 1, "and they are different people (%d faces on %d walkers)" % [ids.size(), out])
	_check(PeopleCast.late_loads == late, "nobody was read from disk for it (%d)" % (PeopleCast.late_loads - late))
	main.queue_free()
	await get_tree().process_frame


## How far the deepest finger is from the middle of the hips, 1 being the cloth: the hips as an ellipse at the
## height of that finger.
func _fingers_in_hips(body: Node3D, sk: Skeleton3D) -> float:
	var mi := body.find_child("Body", true, false) as MeshInstance3D
	var arrays := mi.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var hips := {}
	for b in ["pelvis", "thigh_l", "thigh_r", "spine_01"]:
		for i in mi.skin.get_bind_count():
			if mi.skin.get_bind_name(i) == b or mi.skin.get_bind_bone(i) == sk.find_bone(b):
				hips[i] = true
	var worst := INF
	for side in ["l", "r"]:
		for f in ["thumb_02_", "index_02_", "middle_02_", "ring_02_", "pinky_02_"]:
			var idx := sk.find_bone(f + side)
			if idx < 0:
				continue
			var at := body.global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_pose(idx).origin
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for v in points.size():
				if absf(points[v].y - at.y) < 0.03 and weights[v * 4] > 0.5 and hips.has(bones[v * 4]):
					lo = lo.min(Vector2(points[v].x, points[v].z))
					hi = hi.max(Vector2(points[v].x, points[v].z))
			if lo.x < hi.x:
				var mid := (lo + hi) * 0.5
				var half := (hi - lo) * 0.5
				worst = minf(worst, Vector2((at.x - mid.x) / half.x, (at.z - mid.y) / half.y).length())
	return worst


func _tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n
