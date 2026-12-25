extends Node3D
## Building fronts: windows set into the wall and real shop fronts (plan Stage 1, Task 1.4).
## (a) switched off, the builder makes exactly the boxes it made before (a fingerprint of main 55709e9);
## (b) switched on, a street takes fewer draws, has no window slabs, and every wall a player can touch,
##     every roof he can land on and everything hidden behind a wall is the same to the millimetre;
## (c) what the shader reads from the colour's alpha (kind, seed, upper box) survives the trip to the card;
## (d) shops: neighbours never share a sign board, every face has one house door, about one in six is shut;
## (e) awnings hang over open shops only, outside the wall, above head height, below the sign;
## (f) ledges and balconies sit on the floor lines, so they never cut a window in half;
## (g) Medium and Low each get their own shader; without pictures it still draws a plain front;
## (h) with a real window: windows are darker than the wall, shops light up at night, and the board the
##     shader draws over a shop is the board the builder says it is.
## Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 65
const TODAY := 1389165201 # fingerprint of the six buildings below on main 55709e9
const ROWS: Array = [
	[-40.0, 14.0, 21.0, "concrete", Color(0.8, 0.75, 0.68)], [-24.0, 16.0, 15.0, "stucco", Color(0.95, 0.80, 0.72)],
	[-7.0, 16.0, 24.0, "brick", Color(0.85, 0.5, 0.36)], [10.0, 16.0, 13.0, "stucco", Color(0.80, 0.88, 0.82)],
	[27.0, 16.0, 28.0, "concrete", Color(0.86, 0.82, 0.74)], [44.0, 16.0, 17.0, "brick", Color(0.62, 0.36, 0.30)]]

var _failures: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var was: String = SettingsManager.graphics_quality
	SettingsManager.graphics_quality = "medium"
	BuildingArchitect._mat_cache.clear()
	_audit_street()
	_audit_code()
	_audit_shops()
	_audit_awnings()
	_audit_floor_lines()
	_audit_materials()
	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran (a script error stopped one part)" % [_checks + 1, EXPECTED_CHECKS])
	var seen := "no window: picture not checked"
	if DisplayServer.get_name() != "headless":
		seen = await _audit_picture()
	BuildingArchitect.facade_enabled = true
	BuildingArchitect._mat_cache.clear()
	SettingsManager.graphics_quality = was
	if _failures == 0:
		print("PASS facade_audit: %d checks (%s)" % [_checks, seen])
	else:
		print("FAIL facade_audit: %d of %d checks failed (%s)" % [_failures, _checks, seen])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _street(on: bool) -> BuildingArchitect:
	BuildingArchitect.facade_enabled = on
	var arch := BuildingArchitect.new()
	add_child(arch)
	for r: Array in ROWS:
		arch.add_building(Vector3(r[0], 0, -18), r[1], 14.0, r[2], r[3], r[4])
	arch.commit()
	return arch


func _one(style: String, w: float, d: float, h: float, rot := 0.0, shops := true) -> BuildingArchitect:
	BuildingArchitect.facade_enabled = true
	var arch := BuildingArchitect.new()
	add_child(arch)
	arch.add_building(Vector3(30, 2, 30), w, d, h, style, Color(0.8, 0.7, 0.6), rot, false, shops)
	return arch


func _draws(arch: BuildingArchitect) -> PackedStringArray:
	var out := PackedStringArray()
	for n: Node in arch.get_node("BuildingChunks").get_children():
		if not String(n.name).begins_with("RoofMM_"):
			out.append(String(n.name))
	out.sort()
	return out


## Every box of one bucket style, over all chunks.
func _boxes(arch: BuildingArchitect, style: String) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for b: Dictionary in arch._buckets.values():
		if b["style"] == style:
			out.append_array(b["transforms"])
	return out


func _fingerprint(arch: BuildingArchitect) -> int:
	var lines := PackedStringArray()
	for key: String in arch._buckets:
		var b: Dictionary = arch._buckets[key]
		for i: int in (b["transforms"] as Array).size():
			var t: Transform3D = b["transforms"][i]
			var c: Color = b["colors"][i]
			lines.append("%s %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f %.3f" % [key, t.origin.x, t.origin.y, t.origin.z,
				t.basis.x.length(), t.basis.y.length(), t.basis.z.length(), c.r, c.g, c.b])
	lines.sort()
	return "\n".join(lines).hash()


func _top(arch: BuildingArchitect) -> float:
	var top := 0.0
	for b: Dictionary in arch._buckets.values():
		for t: Transform3D in b["transforms"]:
			top = maxf(top, t.origin.y + t.basis.y.length() * 0.5)
	return top


func _audit_street() -> void:
	var off := _street(false)
	var on := _street(true)
	print("facade_audit: draws off %d, on %d; today's fingerprint %d" % [_draws(off).size(), _draws(on).size(), _fingerprint(off)])
	_check(_fingerprint(off) == TODAY, "switched off, every box is where main 55709e9 put it (fingerprint %d)" % _fingerprint(off))
	_check(_draws(on).size() <= _draws(off).size() * 0.75, "a street of six takes at least a quarter fewer draws (%d, was %d)" % [_draws(on).size(), _draws(off).size()])
	_check(_boxes(on, "facade").size() > 0 and _boxes(on, "concrete").is_empty() and _boxes(on, "brick").is_empty() and _boxes(on, "stucco").is_empty(), "every wall is in the one front bucket")
	_check(_boxes(off, "facade").is_empty(), "switched off, nothing uses the new front")
	var rails := true
	for t: Transform3D in _boxes(on, "glass:win"):
		rails = rails and t.basis.y.length() < 0.8
	_check(rails, "the only glass slabs left are balcony rails")
	_check(on._colliders == off._colliders, "every wall and roof a player can touch is the same")
	_check(on._occluder_boxes == off._occluder_boxes, "the same things are hidden behind the walls")
	_check(is_equal_approx(_top(on), _top(off)), "the skyline is as high as before (%.3f, was %.3f)" % [_top(on), _top(off)])
	_check(on._prop_buckets.keys() == off._prop_buckets.keys(), "the same things stand on the roofs")
	for m: Node in on.get_node("BuildingChunks").get_children():
		if String(m.name).ends_with("_facade"):
			_check((m as MultiMeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "%s throws the building's shadow" % m.name)
	off.free()
	on.free()
	# Glass towers keep today's front in every way.
	var a := _tower(true)
	var b := _tower(false)
	_check(_fingerprint(a) == _fingerprint(b), "a glass tower is not touched")
	a.free()
	b.free()


func _tower(on: bool) -> BuildingArchitect:
	BuildingArchitect.facade_enabled = on
	var arch := BuildingArchitect.new()
	add_child(arch)
	arch.add_building(Vector3(30, 0, 30), 18.0, 16.0, 44.0, "glass", Color(0.7, 0.8, 0.9), 0.0, true)
	return arch


## The colour's alpha carries kind, seed and "upper box" to the shader. MultiMesh keeps colours as
## 16-bit floats, so the value has to survive that exactly.
func _audit_code() -> void:
	var half := PackedByteArray()
	half.resize(2)
	var wrong := 0
	var seen := {}
	for kind: int in 16:
		for up: bool in [false, true]:
			for s: int in 64:
				var a := BuildingArchitect.facade_code(kind, s, up)
				half.encode_half(0, a)
				if BuildingArchitect.facade_read(half.decode_half(0)) != Vector3i(kind, 1 if up else 0, s):
					wrong += 1
				seen[a] = true
	_check(wrong == 0, "%d codes arrive changed" % wrong)
	_check(seen.size() == 16 * 2 * 64, "every building kind and seed has its own code (%d)" % seen.size())
	var arch := _one("concrete", 16.0, 14.0, 44.0)
	var upper := 0
	var ground := 0
	for b: Dictionary in arch._buckets.values():
		if b["style"] == "facade":
			for i: int in (b["transforms"] as Array).size():
				var code := BuildingArchitect.facade_read((b["colors"][i] as Color).a)
				if code.x != BuildingArchitect.FACADE_AWNING:
					upper += code.y
					ground += 1 - code.y
	_check(ground == 1 and upper == 2, "a stepped tower has one box with shops and two without (%d, %d)" % [ground, upper])
	arch.free()


func _audit_shops() -> void:
	var same := 0
	var shut := 0
	var doors := {}
	var boards := {}
	var total := 0
	var no_entrance := 0
	for s: int in 64:
		for w: float in [12.0, 16.0, 20.0, 27.0]:
			var row := BuildingArchitect.shop_row(w)
			var n := int(row.x)
			for face: int in 4:
				var last := -1
				var entrances := 0
				for bay: int in n:
					var shop := BuildingArchitect.shop_at(s, face, bay, n)
					if shop["entrance"]:
						entrances += 1
						last = -1
						continue
					total += 1
					shut += 1 if shop["shut"] else 0
					doors[shop["door"]] = true
					boards[shop["board"]] = true
					if shop["board"] == last:
						same += 1
					last = shop["board"]
				if entrances != (1 if n >= 3 else 0):
					no_entrance += 1
	_check(same == 0, "%d neighbours share a sign board" % same)
	_check(boards.size() == 64 and boards.keys().min() == 0 and boards.keys().max() == 63, "all 64 boards get used (%d)" % boards.size())
	_check(doors.size() == 3, "doors stand left, middle and right")
	_check(shut > total * 0.10 and shut < total * 0.24, "about one shop in six is shut (%d of %d)" % [shut, total])
	_check(no_entrance == 0, "%d faces without exactly one house door" % no_entrance)
	for w: float in [6.0, 9.0, 12.0, 16.0, 22.0, 28.0]:
		var row := BuildingArchitect.shop_row(w)
		_check(row.x >= 1.0 and row.y >= 3.9 and row.y <= 8.8 and absf(row.x * row.y - (w - 1.2)) < 0.001, "a %.0f m front holds %d shops of %.2f m" % [w, int(row.x), row.y])


func _audit_awnings() -> void:
	for spec: Array in [["brick", 16.0, 14.0, 20.0, 0.0], ["concrete", 22.0, 18.0, 30.0, 0.6]]:
		var arch := _one(spec[0], spec[1], spec[2], spec[3], spec[4])
		var inv := Transform3D(Basis(Vector3.UP, spec[4]), Vector3(30, 2, 30)).affine_inverse()
		var plates := 0
		var bad := 0
		var under := 0
		for b: Dictionary in arch._buckets.values():
			if b["style"] != "facade":
				continue
			for i: int in (b["transforms"] as Array).size():
				if BuildingArchitect.facade_read((b["colors"][i] as Color).a).x != BuildingArchitect.FACADE_AWNING:
					continue
				var t: Transform3D = inv * (b["transforms"][i] as Transform3D)
				var box: AABB = t * AABB(Vector3.ONE * -0.5, Vector3.ONE)
				var c := box.get_center()
				plates += 1
				if box.position.y < 2.4 or box.end.y > BuildingArchitect.BOARD_BOTTOM + 0.001:
					under += 1
				if absf(c.x) < spec[1] * 0.5 and absf(c.z) < spec[2] * 0.5:
					bad += 1
		_check(plates > 0 and plates % 2 == 0, "%s: awnings hang there, each with its front flap (%d)" % [spec[0], plates])
		_check(under == 0, "%s: %d awnings hang below head height or over the sign" % [spec[0], under])
		_check(bad == 0, "%s: %d awnings are inside the wall" % [spec[0], bad])
		arch.free()
	var wanted := 0
	for face: int in 4:
		var wide: float = 16.0 if face < 2 else 14.0
		var n := int(BuildingArchitect.shop_row(wide).x)
		for bay: int in n:
			var shop := BuildingArchitect.shop_at(BuildingArchitect.facade_seed(Vector3(30, 2, 30), 20.0), face, bay, n)
			wanted += 1 if shop["awning"] else 0
			_check(not (shop["awning"] and (shop["shut"] or shop["entrance"])), "no awning over a shut shop or a house door (face %d, bay %d)" % [face, bay])
	var arch2 := _one("brick", 16.0, 14.0, 20.0)
	var got := 0
	for b: Dictionary in arch2._buckets.values():
		if b["style"] == "facade":
			for c: Color in b["colors"]:
				got += 1 if BuildingArchitect.facade_read(c.a).x == BuildingArchitect.FACADE_AWNING else 0
	_check(got == wanted * 2, "the builder hangs an awning where the shop list says so (%d boxes for %d shops)" % [got, wanted])
	arch2.free()


## The builder's ledges and balconies and the shader's windows use the same floors.
func _audit_floor_lines() -> void:
	for spec: Array in [["stucco", 21.0], ["stucco", 13.0], ["brick", 24.0], ["concrete", 61.0]]:
		var arch := _one(spec[0], 16.0, 14.0, spec[1])
		var fl := BuildingArchitect.floors_of(BuildingArchitect.FACADE_KINDS[spec[0]], spec[1], false)
		var worst := 0.0
		var n := 0
		for t: Transform3D in _boxes(arch, "concrete:trim"):
			if t.basis.x.length() < 14.0:
				continue # corner posts
			var y := t.origin.y - 2.0
			if y < fl.x + 0.5:
				continue # the band over the shops
			var k := roundf((y - fl.x) / fl.y)
			worst = maxf(worst, absf(y - fl.x - k * fl.y))
			n += 1
		_check(n > 0 and worst < 0.02, "%s %.0f m: %d ledges sit on floor lines (off by %.3f m)" % [spec[0], spec[1], n, worst])
		_check(fl.y >= 2.8 and fl.y <= 4.8 and absf(fl.x + fl.y * fl.z - (spec[1] - 0.9)) < 0.001, "%s %.0f m: %d floors of %.2f m" % [spec[0], spec[1], int(fl.z), fl.y])
		arch.free()
	var house := BuildingArchitect.floors_of(BuildingArchitect.FACADE_KINDS["stucco"], 6.5, false)
	_check(house.x == 0.0 and house.z == 2.0, "a 6.5 m house has two floors and no shop (%s)" % house)
	var office := _one("concrete", 10.0, 10.0, 24.0, 0.0, false)
	var with_shops := 0
	for b: Dictionary in office._buckets.values():
		if b["style"] == "facade":
			for c: Color in b["colors"]:
				with_shops += 1 - BuildingArchitect.facade_read(c.a).y
	_check(with_shops == 0, "the airport tower gets no shops")
	office.free()


func _audit_materials() -> void:
	for q: String in ["medium", "low"]:
		SettingsManager.graphics_quality = q
		BuildingArchitect._mat_cache.clear()
		var m := BuildingArchitect._get_style_mat("facade") as ShaderMaterial
		_check(m != null and m.shader != null, "%s: the front has its shader" % q)
		if m == null:
			continue
		_check(m.shader.resource_path.ends_with("facade_low.gdshader" if q == "low" else "facade.gdshader"), "%s: its own version (%s)" % [q, m.shader.resource_path])
		var has_art := Build._load_tex("res://assets/textures/architecture/Bricks051_1K-JPG_Color.jpg") != null
		_check(bool(m.get_shader_parameter("has_pictures")) == has_art, "%s: uses the wall pictures only when they are there" % q)
		_check(bool(m.get_shader_parameter("has_boards")) == (Build._load_tex(BuildingArchitect.BOARDS_PATH) != null), "%s: uses the sign boards only when they are there" % q)
	SettingsManager.graphics_quality = "medium"
	BuildingArchitect._mat_cache.clear()
	# A shop's woodwork and awning are painted to go with its own board.
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for i: int in 64:
		img.fill_rect(Rect2i((i % 4) * 16, (i / 4) * 4, 16, 4), _board_colour(i))
	var paints := BuildingArchitect.board_paints(img)
	var off_hue := 0
	for i: int in 64:
		var w := _board_colour(i)
		var p := paints[i]
		if p.get_luminance() > 0.55 or p.get_luminance() < 0.015 or (w.s > 0.9 and w.v > 0.5 and absf(angle_difference(w.h * TAU, p.h * TAU)) > 0.35):
			off_hue += 1
	_check(paints.size() == 64 and off_hue == 0, "each shop is painted in its board's colour, never glaring or pitch black (%d are not)" % off_hue)
	var plain := BuildingArchitect.board_paints(null)
	var twins := 0
	for i: int in 64:
		twins += 1 if plain[i].is_equal_approx(plain[(i + 7) % 64]) and i + 7 < 64 else 0
	_check(plain.size() == 64 and twins == 0, "without boards, neighbours still get different paint (%d twins)" % twins)
	_check(BuildingArchitect._get_style_mat("concrete:trim") == BuildingArchitect._get_style_mat("concrete"), "ledges keep today's material")


# ---------------------------------------------------------------------------- with a real window

const VIEW := Vector2i(640, 360)

var _vp: SubViewport
var _cam: Camera3D


func _audit_picture() -> String:
	_vp = SubViewport.new()
	_vp.size = VIEW
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_vp.add_child(_cam)
	_cam.current = true
	var night_before: Variant = RenderingServer.global_shader_parameter_get("world_night")
	RenderingServer.global_shader_parameter_set("world_night", 0.0)

	# Every board in its own colour: what the shader hangs over a shop is what the builder's list says.
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for i: int in 64:
		img.fill_rect(Rect2i((i % 4) * 16, (i / 4) * 4, 16, 4), _board_colour(i))
	var mat := BuildingArchitect._get_style_mat("facade") as ShaderMaterial
	mat.set_shader_parameter("has_boards", true)
	mat.set_shader_parameter("shop_boards", ImageTexture.create_from_image(img))
	var right := 0
	var wrong := 0
	for x: float in [3.0, 11.0, 26.0]:
		var pos := Vector3(x, 0, 0)
		var arch := BuildingArchitect.new()
		_vp.add_child(arch)
		arch.add_building(pos, 22.0, 18.0, 14.0, "brick", Color(0.8, 0.5, 0.4))
		arch.commit()
		var s := BuildingArchitect.facade_seed(pos, 14.0)
		var n := int(BuildingArchitect.shop_row(22.0).x)
		for face: int in 2:
			var out := Vector3.BACK if face == 0 else Vector3.FORWARD
			_cam.look_at_from_position(pos + out * 26.0 + Vector3.UP * 3.5, pos + Vector3.UP * 3.5)
			var pic := await _picture()
			for bay: int in n:
				var shop := BuildingArchitect.shop_at(s, face, bay, n)
				if shop["entrance"]:
					continue
				var at := pos + Vector3.UP.cross(out) * (-10.4 + 5.2 * (float(bay) + 0.5)) + out * 9.0 + Vector3.UP * 3.53
				var c := pic.get_pixelv(Vector2i(_cam.unproject_position(at)))
				var w := _board_colour(int(shop["board"]))
				if absf(c.r - w.r) < 0.13 and absf(c.g - w.g) < 0.13 and absf(c.b - w.b) < 0.13:
					right += 1
				else:
					wrong += 1
		arch.free()
	_check(wrong == 0 and right >= 12, "the boards in the picture are the boards on the list (%d right, %d wrong)" % [right, wrong])
	BuildingArchitect._mat_cache.clear()

	# Windows by day, light by night.
	var day := await _front(18.0, 0.0, "medium")
	var glass := _patch(day, Rect2(-1.0, 1.6, 2.0, 0.6))
	var stone := _patch(day, Rect2(-9.6, 5.0, 0.4, 4.0))
	_check(glass < stone * 0.6, "by day the shop glass is darker than the wall (%.3f, wall %.3f)" % [glass, stone])
	env.ambient_light_energy = 0.04
	var night := await _front(18.0, 1.0, "medium")
	glass = _patch(night, Rect2(-9.0, 1.0, 18.0, 1.8))
	stone = _patch(night, Rect2(-9.6, 5.0, 0.4, 4.0))
	_check(glass > stone * 2.5, "at night the shops light the street front (%.3f, wall %.3f)" % [glass, stone])
	env.ambient_light_energy = 1.0

	# Depth near by only: from 90 m on Medium draws what Low draws.
	var near_diff := _differ(await _front(12.0, 0.0, "medium", 14.0), await _front(12.0, 0.0, "low", 14.0))
	var far_diff := _differ(await _front(96.0, 0.0, "medium", 14.0, 12.0), await _front(96.0, 0.0, "low", 14.0, 12.0))
	_check(near_diff > 0.03, "up close the windows and doors sit back in the wall (%.1f%% of the picture differs from flat)" % (near_diff * 100.0))
	_check(far_diff < 0.002, "beyond 90 m there is no depth work left (%.2f%% differs)" % (far_diff * 100.0))
	RenderingServer.global_shader_parameter_set("world_night", 0.0 if night_before == null else night_before)
	SettingsManager.graphics_quality = "medium"
	_vp.queue_free()
	return "%d boards read, depth moves %.1f%% of a near picture" % [right, near_diff * 100.0]


func _board_colour(i: int) -> Color:
	return Color((i % 4) / 3.0, (i / 4 % 4) / 3.0, (i / 16) / 3.0, 1.0)


## A 20 m plaster front, `dist` metres away, seen from `aside` metres to the right. No wall pictures.
func _front(dist: float, night: float, quality: String, aside := 0.0, fov := 60.0) -> Image:
	RenderingServer.global_shader_parameter_set("world_night", night)
	SettingsManager.graphics_quality = quality
	BuildingArchitect._mat_cache.clear()
	var arch := BuildingArchitect.new()
	_vp.add_child(arch)
	arch.add_building(Vector3.ZERO, 20.0, 14.0, 17.0, "stucco", Color(0.9, 0.85, 0.75))
	arch.commit()
	(BuildingArchitect._get_style_mat("facade") as ShaderMaterial).set_shader_parameter("has_pictures", false)
	_cam.fov = fov
	_cam.look_at_from_position(Vector3(aside, 4.0, 7.0 + dist), Vector3(0, 4.5, 7.0))
	var pic := await _picture()
	arch.free()
	return pic


func _picture() -> Image:
	for i: int in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return _vp.get_texture().get_image()


## Mean light of a patch of the front, given in metres on the wall.
func _patch(pic: Image, metres: Rect2) -> float:
	var sum := 0.0
	for iy: int in 6:
		for ix: int in 12:
			var at := metres.position + metres.size * Vector2((ix + 0.5) / 12.0, (iy + 0.5) / 6.0)
			sum += pic.get_pixelv(Vector2i(_cam.unproject_position(Vector3(at.x, at.y, 7.0))).clamp(Vector2i.ZERO, VIEW - Vector2i.ONE)).srgb_to_linear().get_luminance()
	return sum / 72.0


func _differ(a: Image, b: Image) -> float:
	var n := 0
	for y: int in range(0, VIEW.y, 2):
		for x: int in range(0, VIEW.x, 2):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if maxf(absf(p.r - q.r), maxf(absf(p.g - q.g), absf(p.b - q.b))) > 0.03:
				n += 1
	return float(n) / (VIEW.x * VIEW.y / 4.0)
