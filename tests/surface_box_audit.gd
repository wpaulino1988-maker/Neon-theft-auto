extends Node3D
## Walls and pavements that read each picture once instead of three times (plan Stage 1, Task 1.3).
## The new material must be today's material in every way a player can see:
## (a) same tint, picture, bumps, shine, scale and building colour as the StandardMaterial3D it replaces;
## (b) Low keeps its version without the roughness picture; rain reaches every ground material;
## (c) the Service Bay wall (painted sheet) is left alone; shop walls are still merged into few meshes;
## (d) with a real window: the picture is the same, pixel by pixel, on straight walls and flat ground.
## Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 65

var _failures: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var was: String = SettingsManager.graphics_quality
	var wet_before: float = Build._world_wetness
	SettingsManager.graphics_quality = "medium"
	_audit_same_material("medium")
	_audit_rain()
	SettingsManager.graphics_quality = "low"
	_audit_same_material("low")
	SettingsManager.graphics_quality = "medium"
	_clear()
	_audit_left_alone()
	_audit_merging()
	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran (a script error stopped one part)" % [_checks + 1, EXPECTED_CHECKS])
	var seen := "no window: pixels not compared"
	if DisplayServer.get_name() != "headless":
		seen = await _audit_pixels()
	Build.set_world_wetness(wet_before)
	SettingsManager.graphics_quality = was
	_clear()
	if _failures == 0:
		print("PASS surface_box_audit: %d checks (%s)" % [_checks, seen])
	else:
		print("FAIL surface_box_audit: %d of %d checks failed (%s)" % [_failures, _checks, seen])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _clear() -> void:
	SurfaceBox.enabled = true
	Build._surface_cache.clear()
	BuildingArchitect._mat_cache.clear()


## Every material Task 1.3 moves over, by name, built fresh with the new shader on or off.
func _all(on: bool) -> Dictionary:
	_clear()
	SurfaceBox.enabled = on
	var out := {"pavement": Build.footpath_mat(), "forecourt": Build.district_road_mat(), "plaza": Build.plaza_mat()}
	for st: String in ["concrete", "brick", "stucco", "sidewalk"]:
		out["shop " + st] = Build.facade(Color(0.8, 0.7, 0.6), st)
	for st: String in ["concrete", "brick", "stucco", "industrial", "roof"]:
		out["block " + st] = BuildingArchitect._get_style_mat(st)
	SurfaceBox.enabled = true
	return out


func _audit_same_material(quality: String) -> void:
	var old := _all(false)
	var new := _all(true)
	for k: String in old:
		var a := old[k] as StandardMaterial3D
		var b := new[k] as ShaderMaterial
		_check(a != null and SurfaceBox.is_box(b), "%s: %s uses the one-read shader, and the old material when it is switched off" % [quality, k])
		if a == null or b == null:
			continue
		var col: Color = b.get_shader_parameter("albedo")
		var same: bool = col.is_equal_approx(a.albedo_color) \
			and b.get_shader_parameter("texture_albedo") == a.albedo_texture \
			and (not a.normal_enabled or (b.get_shader_parameter("texture_normal") == a.normal_texture and is_equal_approx(b.get_shader_parameter("normal_depth"), a.normal_scale))) \
			and is_equal_approx(b.get_shader_parameter("roughness"), a.roughness) and is_equal_approx(b.get_shader_parameter("metallic"), a.metallic) \
			and is_equal_approx(b.get_shader_parameter("scale"), a.uv1_scale.x) \
			and is_equal_approx(b.get_shader_parameter("building_colour"), 1.0 if a.vertex_color_use_as_albedo else 0.0)
		_check(same, "%s: %s keeps its tint, pictures, shine, scale and building colour" % [quality, k])
		if quality == "low" and k.begins_with("block"):
			_check(a.roughness_texture == null and b.shader == SurfaceBox.LOW, "low: %s skips the roughness picture" % k)


func _audit_rain() -> void:
	for on: bool in [false, true]:
		var mats := _all(on)
		SurfaceBox.enabled = on
		var seen: Array = []
		for k: String in ["pavement", "forecourt", "plaza"]:
			Build.set_world_wetness(0.0)
			var dry := SurfaceBox.tint(mats[k])
			Build.set_world_wetness(0.9)
			seen.append([dry, SurfaceBox.tint(mats[k]), SurfaceBox.shine(mats[k])])
			_check(SurfaceBox.tint(mats[k]).get_luminance() < dry.get_luminance() * 0.9, "%s darkens in the rain (one-read %s)" % [k, on])
		Build.set_world_wetness(0.0)
		if on:
			_check(_same_rain(seen, _rain_before), "rain changes the new materials exactly as it changed the old ones")
		_rain_before = seen


var _rain_before: Array = []


func _same_rain(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if not (a[i][0] as Color).is_equal_approx(b[i][0]) or not (a[i][1] as Color).is_equal_approx(b[i][1]) or not is_equal_approx(a[i][2], b[i][2]):
			return false
	return true


func _audit_left_alone() -> void:
	_check(Build.facade(Color(0.9, 0.9, 0.9), "industrial_painted") is StandardMaterial3D, "the Service Bay wall keeps its own painted sheet")
	_check(BuildingArchitect._get_style_mat("glass") is ShaderMaterial and not SurfaceBox.is_box(BuildingArchitect._get_style_mat("glass")), "glass towers keep their glass")
	var bare := StandardMaterial3D.new()
	_check(SurfaceBox.from(bare) == bare, "a material without world mapping is handed back as it is")


func _audit_merging() -> void:
	var root := Node3D.new()
	add_child(root)
	for i in 5:
		Build.put_box(root, Vector3(1.0, 2.0, 0.5), Vector3(i * 2.0, 0.0, 0.0), Build.facade(Color(0.7, 0.7, 0.7), "brick"))
	var saved: int = Build.merge_static_meshes(root)
	_check(saved == 4 and root.get_child_count() == 1, "five shop walls still become one mesh (saved %d, %d left)" % [saved, root.get_child_count()])
	root.queue_free()


## Draws boxes with the old and the new material and counts pixels that differ by more than 2 of 255.
func _audit_pixels() -> String:
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 360)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(7.0, 3.0, 14.0), Vector3(-1.0, 3.0, 0.0))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	vp.add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.5, 0.6, 0.8)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.5, 0.55, 0.7)
	vp.add_child(we)
	var boxes: Array[MeshInstance3D] = []
	for b: Array in [[Vector3(8, 8, 8), Vector3(0, 4, 0), 0.0], [Vector3(6, 6, 6), Vector3(-9, 3, 3), PI * 0.5], [Vector3(4, 5, 4), Vector3(8, 2.5, -4), PI], [Vector3(60, 1, 60), Vector3(0, -0.5, 0), 0.0]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[0]
		mi.mesh = bm
		mi.position = b[1]
		mi.rotation.y = b[2]
		vp.add_child(mi)
		boxes.append(mi)
	var old := _all(false)
	var new := _all(true)
	var worst := 0
	SurfaceBox.set_slabs(new["pavement"], 0.0) # its joints are new, everything else about it is as before
	for k: String in ["pavement", "forecourt", "shop brick", "block stucco", "block industrial"]:
		var shots: Array[Image] = []
		for m: Material in [old[k], new[k]]:
			for mi in boxes:
				mi.material_override = m
			for i in 4:
				await RenderingServer.frame_post_draw
			shots.append(vp.get_texture().get_image())
		var bad := 0
		for y in shots[0].get_height():
			for x in shots[0].get_width():
				var p := shots[0].get_pixel(x, y)
				var q := shots[1].get_pixel(x, y)
				if maxf(maxf(absf(p.r - q.r), absf(p.g - q.g)), absf(p.b - q.b)) > 2.5 / 255.0:
					bad += 1
		worst = maxi(worst, bad)
		_check(bad == 0, "%s looks the same, pixel by pixel (%d differ)" % [k, bad])
		if k == "pavement":
			SurfaceBox.set_slabs(new[k], 1.5)
			for i in 4:
				await RenderingServer.frame_post_draw
			var slabs := vp.get_texture().get_image()
			var joints := 0
			for y in slabs.get_height():
				for x in slabs.get_width():
					joints += 1 if slabs.get_pixel(x, y).get_luminance() < shots[1].get_pixel(x, y).get_luminance() - 0.02 else 0
			_check(joints > 500, "and shows the joints of its slabs (%d pixels)" % joints)
	vp.queue_free()
	return "worst picture: %d pixels differ" % worst
