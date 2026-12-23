extends Node3D
## Ground brightness, evening shade and lamp hours (plan Stage 1, Task 1.1). Runs without art; with
## the art on disk it also checks what each real ground picture gives back.
## (a) SurfaceTone measures a picture in linear light and works out the tint for a target;
## (b) rain darkens pavement, plaza and forecourt by about the same share as the road;
## (c) the road shader takes its tone from Build, not from a fixed number;
## (d) street lamps wait for sunset, the Service Bay wall lamps keep the hours Will approved;
## (e) the shade light belongs to the low sun only: midday and night stay as they were.
## Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 66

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
	_audit_lamps()
	await _audit_shade()
	_audit_banding()
	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran (a script error stopped one part)" % [_checks + 1, EXPECTED_CHECKS])
	if _failures == 0:
		print("PASS surface_tone_audit: %d checks%s" % [_checks, "" if _has_art() else " (no art on disk: made-up pictures only)"])
	else:
		print("FAIL surface_tone_audit: %d of %d checks failed" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _has_art() -> bool:
	return Build.footpath_mat().albedo_texture != null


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
	var brown := SurfaceTone.average(_plain(Color(0.35, 0.28, 0.22)))
	_check(brown.r > brown.g and brown.g > brown.b, "the average keeps the picture's colour (%s)" % brown)
	var packed := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	packed.fill(Color(0.6, 0.5, 0.4))
	packed.generate_mipmaps()
	packed.compress(Image.COMPRESS_S3TC)
	var small := SurfaceTone.average(ImageTexture.create_from_image(packed))
	_check(packed.is_compressed() and absf(small.r - Color(0.6, 0.5, 0.4).srgb_to_linear().r) < 0.02, "a compressed picture is measured too, got %s" % small)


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
	for pair: Array in [["pavement", Build.footpath_mat()], ["forecourt", Build.district_road_mat()], ["plaza", Build.plaza_mat()]]:
		var m := pair[1] as StandardMaterial3D
		Build.set_world_wetness(0.0)
		var dry := _light(m.albedo_color)
		var dry_rough := m.roughness
		Build.set_world_wetness(0.88)
		var share := _light(m.albedo_color) / maxf(dry, 0.0001)
		_check(share > 0.45 and share < 0.72, "%s in heavy rain drops to %.0f%% of its dry light (45 to 72 wanted)" % [pair[0], share * 100.0])
		_check(m.roughness < dry_rough - 0.2, "%s gets shinier in the rain (%.2f to %.2f)" % [pair[0], dry_rough, m.roughness])
		Build.set_world_wetness(0.0)
		_check(absf(_light(m.albedo_color) - dry) < 0.0001, "%s dries to exactly what it was" % pair[0])
	var targets := {"pavement": SurfaceTone.SIDEWALK, "forecourt": SurfaceTone.FORECOURT, "plaza": SurfaceTone.PLAZA}
	var mats := {"pavement": Build.footpath_mat(), "forecourt": Build.district_road_mat(), "plaza": Build.plaza_mat()}
	for k: String in targets:
		var sm := mats[k] as StandardMaterial3D
		if sm.albedo_texture == null:
			_check(_light(sm.albedo_color) > 0.0, "%s has a colour without its picture" % k)
			continue
		var back := (SurfaceTone.average(sm.albedo_texture) * sm.albedo_color.srgb_to_linear()).get_luminance()
		_check(absf(back - _light(targets[k])) < 0.01, "%s with its real picture gives back %.3f, wanted %.3f" % [k, back, _light(targets[k])])


func _audit_road() -> void:
	var rm := Build.road_mat() as ShaderMaterial
	_check(rm != null, "the road uses its shader")
	var names: Array = []
	for u: Dictionary in rm.shader.get_shader_uniform_list():
		names.append(u["name"])
	_check(names.has("road_tone"), "the road shader takes its tone from outside")
	var tex := _plain(Color(0.44, 0.40, 0.36))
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
	var lens := (WorldPropAssets.get_lamp_lens_mat(Color(1.0, 0.8, 0.48)) as ShaderMaterial).shader.code
	_check(lens.contains("smoothstep(%.2f, %.2f, world_night)" % [WorldBiomeDecorator.LAMP_ON, WorldBiomeDecorator.LAMP_FULL]), "a lamp's glass lights up with its light, not before")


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
