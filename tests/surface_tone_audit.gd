extends Node3D
## Ground brightness, evening shade and lamp hours (plan Stage 1, Task 1.1). Runs without art; with
## the art on disk it also checks what each real ground picture gives back.
## (a) SurfaceTone measures a picture in linear light and works out the tint for a target;
## (b) rain darkens pavement, plaza and forecourt by about the same share as the road;
## (c) the road shader takes its tone from Build, not from a fixed number;
## (d) street lamps wait for sunset, the Service Bay wall lamps keep the hours Will approved;
## (e) the shade light belongs to the low sun only: midday and night stay as they were.
## Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 85

var _failures: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var wet_before: float = Build._world_wetness
	_audit_average()
	_audit_tint()
	_audit_rain()
	Build.set_world_wetness(wet_before)
	_audit_road()
	await _audit_lamps()
	await _audit_shade()
	_audit_banding()
	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran (a script error stopped one part)" % [_checks + 1, EXPECTED_CHECKS])
	if _failures == 0:
		print("PASS surface_tone_audit: %d checks%s" % [_checks, "" if _has_art() else " (no art on disk: made-up pictures only)"])
	else:
		print("FAIL surface_tone_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _has_art() -> bool:
	return SurfaceBox.photo(Build.footpath_mat()) != null


func _picture(a: Color, b: Color, size := 8) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			img.set_pixel(x, y, a if (x + y) % 2 == 0 else b)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _plain(c: Color, size := 8) -> ImageTexture:
	return _picture(c, c, size)


func _light(c: Color) -> float:
	return c.srgb_to_linear().get_luminance()


func _audit_average() -> void:
	var grey := SurfaceTone.average(_plain(Color(0.5, 0.5, 0.5)))
	_check(absf(grey.get_luminance() - 0.2140) < 0.005, "a plain half grey gives back 0.214 of the light, got %.3f" % grey.get_luminance())
	# Half white, half black gives back half the light. Averaging the stored values would say 21%.
	var mixed := SurfaceTone.average(_picture(Color.WHITE, Color.BLACK, 64))
	_check(absf(mixed.get_luminance() - 0.5) < 0.02, "half white, half black gives back half the light, got %.3f" % mixed.get_luminance())
	# A contrasty photo with mipmaps, like asphalt with pale stones: small mipmaps are averaged in stored
	# values and read too dark (0.214 for black and white grains instead of 0.5).
	var grains := Image.create(1024, 1024, false, Image.FORMAT_RGB8)
	var truth := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for y: int in 256: # grains of 4 x 4 pixels
		for x: int in 256:
			if rng.randf() < 0.45:
				grains.fill_rect(Rect2i(x * 4, y * 4, 4, 4), Color.WHITE)
				truth += 1.0 / 65536.0
	grains.generate_mipmaps()
	var read := SurfaceTone.average(ImageTexture.create_from_image(grains)).get_luminance()
	_check(absf(read - truth) < 0.05, "a contrasty photo is measured before its mipmaps blur it dark (%.3f, really %.3f)" % [read, truth])
	var brown := SurfaceTone.average(_plain(Color(0.35, 0.28, 0.22)))
	_check(brown.r > brown.g and brown.g > brown.b, "the average keeps the picture's colour (%s)" % brown)
	var packed := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	packed.fill(Color(0.6, 0.5, 0.4))
	packed.generate_mipmaps()
	packed.compress(Image.COMPRESS_S3TC)
	var small := SurfaceTone.average(ImageTexture.create_from_image(packed))
	_check(packed.is_compressed() and absf(small.r - Color(0.6, 0.5, 0.4).srgb_to_linear().r) < 0.04, "a compressed picture is measured too (it keeps red in 32 steps), got %s" % small)


func _audit_tint() -> void:
	var targets := {"road": SurfaceTone.ROAD, "sidewalk": SurfaceTone.SIDEWALK, "plaza": SurfaceTone.PLAZA, "forecourt": SurfaceTone.FORECOURT}
	var pictures := {"brown": _plain(Color(0.35, 0.28, 0.22)), "grey": _plain(Color(0.5, 0.5, 0.5)), "pale": _plain(Color(0.8, 0.8, 0.8))}
	for tn: String in targets:
		var target: Color = targets[tn]
		for pn: String in pictures:
			var tex: ImageTexture = pictures[pn]
			var t := SurfaceTone.tint_for(tex, target, Color.BLACK)
			var got := (SurfaceTone.average(tex) * t.srgb_to_linear()).get_luminance()
			_check(absf(got - _light(target)) < 0.02 or maxf(t.r, maxf(t.g, t.b)) >= 1.99, "%s on the %s picture gives back %.3f, wanted %.3f" % [tn, pn, got, _light(target)])
			_check(maxf(t.r, maxf(t.g, t.b)) <= 2.0001 and minf(t.r, minf(t.g, t.b)) > 0.0, "%s on the %s picture: tint %s stays between 0 and 2" % [tn, pn, t])
		_check(SurfaceTone.tint_for(null, target, Color.RED) == Color.RED, "%s without a picture keeps today's colour" % tn)
	_check(_light(SurfaceTone.ROAD) > 0.06 and _light(SurfaceTone.ROAD) < 0.075, "a road gives back 6 to 7.5 percent of the light, like worn asphalt")
	_check(_light(SurfaceTone.SIDEWALK) > _light(SurfaceTone.ROAD) * 3.5, "pavement is clearly paler than the road, so a street keeps its shape at noon")


func _audit_rain() -> void:
	for pair: Array in [["pavement", Build.footpath_mat()], ["forecourt", Build.district_road_mat()], ["plaza", Build.plaza_mat()], ["kerb", Build.kerb_mat()], ["bin pad", Build.bin_pad_mat()]]:
		var m := pair[1] as Material
		Build.set_world_wetness(0.0)
		var dry := _light(SurfaceBox.tint(m))
		var dry_rough := SurfaceBox.shine(m)
		Build.set_world_wetness(0.88)
		var share := _light(SurfaceBox.tint(m)) / maxf(dry, 0.0001)
		_check(share > 0.45 and share < 0.72, "%s in heavy rain drops to %.0f%% of its dry light (45 to 72 wanted)" % [pair[0], share * 100.0])
		_check(SurfaceBox.shine(m) < dry_rough - 0.2, "%s gets shinier in the rain (%.2f to %.2f)" % [pair[0], dry_rough, SurfaceBox.shine(m)])
		Build.set_world_wetness(0.0)
		_check(absf(_light(SurfaceBox.tint(m)) - dry) < 0.0001, "%s dries to exactly what it was" % pair[0])
	var targets := {"pavement": SurfaceTone.SIDEWALK, "forecourt": SurfaceTone.FORECOURT, "plaza": SurfaceTone.PLAZA, "bin pad": SurfaceTone.BIN_PAD}
	var mats := {"pavement": Build.footpath_mat(), "forecourt": Build.district_road_mat(), "plaza": Build.plaza_mat(), "bin pad": Build.bin_pad_mat()}
	_check(_light(SurfaceTone.BIN_PAD) > _light(SurfaceTone.PLAZA) * 0.5 and _light(SurfaceTone.BIN_PAD) < _light(SurfaceTone.PLAZA) * 0.85, "the pads under the bins are a shade darker than the plaza, not black")
	_check(_ground_users("core/world/district_street_builder.gd", "Build.kerb_mat()") == 1 and _ground_users("core/world/district_service_dressing.gd", "Build.bin_pad_mat()") == 1, "the kerbs and the bin pads in the streets use them")
	for k: String in targets:
		var sm := mats[k] as Material
		if SurfaceBox.photo(sm) == null:
			_check(_light(SurfaceBox.tint(sm)) > 0.0, "%s has a colour without its picture" % k)
			continue
		var back := (SurfaceTone.average(SurfaceBox.photo(sm)) * SurfaceBox.tint(sm).srgb_to_linear()).get_luminance()
		_check(absf(back - _light(targets[k])) < 0.01, "%s with its real picture gives back %.3f, wanted %.3f" % [k, back, _light(targets[k])])


func _audit_road() -> void:
	var rm := Build.road_mat() as ShaderMaterial
	_check(rm != null, "the road uses its shader")
	var names: Array = []
	for u: Dictionary in rm.shader.get_shader_uniform_list():
		names.append(u["name"])
	_check(names.has("road_tone"), "the road shader takes its tone from outside")
	var tex := _plain(Color(0.44, 0.40, 0.36))
	# Without art on disk the road gets this made-up photo, the same way it gets the real one.
	if rm.get_shader_parameter("albedo_tex") == null:
		rm = rm.duplicate() as ShaderMaterial
		Build.give_road_photo(rm, tex)
	var sent: Variant = rm.get_shader_parameter("road_tone")
	var photo: Texture2D = rm.get_shader_parameter("albedo_tex") as Texture2D
	_check(sent is Vector3 and photo != null and (sent as Vector3).is_equal_approx(SurfaceTone.road_tone(photo, Vector3.ZERO)), "the road is sent the tone of its own photo (%s)" % sent)
	_check(_ground_users("scripts/build.gd", "give_road_photo(sm, alb)") == 1, "road_mat gives its photo that way")
	var tone := SurfaceTone.road_tone(tex, Vector3.ZERO)
	var a := SurfaceTone.average(tex)
	var luma := a.get_luminance()
	# The same greying as in road_nfs.gdshader: 68% luma, 32% colour.
	var back := Color(lerpf(luma, a.r, 0.32) * tone.x, lerpf(luma, a.g, 0.32) * tone.y, lerpf(luma, a.b, 0.32) * tone.z)
	_check(absf(back.get_luminance() - _light(SurfaceTone.ROAD)) < 0.004, "the road gives back %.3f, wanted %.3f" % [back.get_luminance(), _light(SurfaceTone.ROAD)])
	_check(maxf(back.r, maxf(back.g, back.b)) / minf(back.r, minf(back.g, back.b)) < 1.12, "a brown road picture comes out grey (%s)" % back)
	_check(SurfaceTone.road_tone(null, Vector3(1, 2, 3)) == Vector3(1, 2, 3), "no road picture: the shader's own colour stays")


func _audit_lamps() -> void:
	# world_night by the clock: 5:30 PM 0.36, 6 PM 0.67, 6:30 PM 0.98.
	_check(WorldBiomeDecorator.lamp_share(0.36) == 0.0, "street lamps are off at 5:30 PM, with the sun still up")
	var six := WorldBiomeDecorator.lamp_share(0.667)
	_check(six > 0.3 and six < 0.8, "street lamps are coming on at 6 PM (%.2f)" % six)
	_check(WorldBiomeDecorator.lamp_share(0.98) == 1.0, "street lamps are fully on by 6:30 PM")
	_check(is_equal_approx(WorldBiomeDecorator.service_lamp_share(0.36), smoothstep(0.18, 0.55, 0.36)), "the Service Bay wall lamps keep their approved hours")
	# Glass and light go on together, each lamp by its own hours.
	var street := WorldPropAssets.get_lamp_lens_mat(Color(1.0, 0.8, 0.48)) as ShaderMaterial
	_check(street.shader.code.contains("smoothstep(lit_from, lit_full, world_night)"), "a lamp's glass goes by hours it is given")
	_check(_hours(street) == Vector2(WorldBiomeDecorator.LAMP_ON, WorldBiomeDecorator.LAMP_FULL), "a street lamp's glass lights up with its light (%s)" % _hours(street))
	var bay := DistrictServiceDressing.lens_mat() as ShaderMaterial
	_check(_hours(bay) == Vector2(WorldBiomeDecorator.SERVICE_LAMP_ON, WorldBiomeDecorator.SERVICE_LAMP_FULL) and _hours(bay) == Vector2(0.18, 0.55), "a Service Bay lamp's glass lights up with its light (%s)" % _hours(bay))
	_check(_hours(street) == Vector2(WorldBiomeDecorator.LAMP_ON, WorldBiomeDecorator.LAMP_FULL), "and leaves the street lamps alone")
	await _audit_live_lamps()


func _hours(m: ShaderMaterial) -> Vector2:
	var from: Variant = m.get_shader_parameter("lit_from")
	var full: Variant = m.get_shader_parameter("lit_full")
	return Vector2(-1, -1) if from == null or full == null else Vector2(from, full)


func _ground_users(path: String, call: String) -> int:
	return FileAccess.get_file_as_string("res://" + path).count(call)


class FakeSky extends Node:
	var night := 0.0
	func get_world_night() -> float:
		return night


class LampRig extends WorldBiomeDecorator:
	func _ready() -> void: # the lamps only, not the plants
		set_process(false)
		_setup_night_light_pool()


## The real lamp pool over one real lamp post: off at 5:30 PM, bright enough for people at 6:30 PM.
func _audit_live_lamps() -> void:
	var sky := FakeSky.new()
	add_child(sky)
	sky.add_to_group(&"world_atmosphere")
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 2, 6)
	cam.make_current()
	var chunk := Node3D.new()
	add_child(chunk)
	StreetLampRegistry.register(chunk, Vector3(0, 7.5, 0), Color(1.0, 0.8, 0.5))
	var rig := LampRig.new()
	add_child(rig)
	await get_tree().process_frame
	var got: Array[float] = []
	for night: float in [0.36, 0.98]:
		sky.night = night
		rig._last_lamp_focus = Vector3(1e9, 0, 0)
		rig._process(1.0)
		var most := 0.0
		for sp: SpotLight3D in rig._spot_pool:
			most = maxf(most, sp.light_energy if sp.visible else 0.0)
		got.append(most)
	_check(got[0] == 0.0, "at 5:30 PM no street lamp gives light (%.1f)" % got[0])
	_check(absf(got[1] - 30.0) < 0.1, "at 6:30 PM a street lamp gives 30, so people under it can be seen (%.1f)" % got[1])
	_check(CarVehicle.HEADLIGHT_ENERGY == 18.0, "headlights light up people as well as road (%.0f)" % CarVehicle.HEADLIGHT_ENERGY)
	# Before: energy 44 on a road that gave back 0.0415 at night (its photo 0.138 x tint 0.172 x 1.75).
	var road_now := got[1] * _light(SurfaceTone.ROAD)
	_check(road_now < 44.0 * 0.0415 * 1.25, "under a lamp the road is no more than a quarter brighter than before (%.2f, was %.2f)" % [road_now, 44.0 * 0.0415])
	StreetLampRegistry.clear(chunk)
	for n: Node in [rig, chunk, cam, sky]:
		n.queue_free()
	await get_tree().process_frame


func _audit_shade() -> void:
	var atmo := WorldAtmosphere.new()
	add_child(atmo)
	await get_tree().process_frame
	var env: Environment = atmo.get_world_environment().environment
	atmo.apply_state(13.0, "clear")
	_check(is_equal_approx(env.ambient_light_sky_contribution, 1.0), "midday shade comes from the sky alone, as before (%.2f)" % env.ambient_light_sky_contribution)
	atmo.apply_state(17.5, "clear")
	_check(env.ambient_light_sky_contribution < 0.75 and env.ambient_light_energy > 2.0, "at 5:30 PM the shade gets its own light (share %.2f, energy %.2f)" % [env.ambient_light_sky_contribution, env.ambient_light_energy])
	_check(env.ambient_light_color.b > env.ambient_light_color.r * 1.2 and env.ambient_light_color.s < 0.35, "the evening shade is cool against the warm sun, not grey and not blue paint (%s)" % env.ambient_light_color)
	atmo.apply_state(23.0, "clear")
	_check(is_equal_approx(env.ambient_light_sky_contribution, WorldAtmosphere.NIGHT_SKY_SHARE)
			and is_equal_approx(env.ambient_light_energy, WorldAtmosphere.NIGHT_AMBIENT_ENERGY)
			and env.ambient_light_color.is_equal_approx(WorldAtmosphere.NIGHT_AMBIENT_COLOR), "the night keeps the light it had")
	var worst := 0.0
	var last := -1.0
	for i in 241:
		atmo.apply_state(12.0 + i * 0.05, "clear")
		var lift := (1.0 - env.ambient_light_sky_contribution) * env.ambient_light_energy
		if last >= 0.0:
			worst = maxf(worst, absf(lift - last))
		last = lift
	_check(worst < 0.12, "the shade light never jumps between two moments of the evening (%.3f)" % worst)
	atmo.queue_free()
	await get_tree().process_frame


func _audit_banding() -> void:
	var vp := SubViewport.new()
	add_child(vp)
	for q: String in ["low", "medium", "high", "ultra_high"]:
		vp.use_debanding = false
		GraphicsPresetRules.apply_to_viewport(vp, q)
		_check(vp.use_debanding, "%s smooths the steps in dusk and night skies" % q)
	vp.queue_free()
