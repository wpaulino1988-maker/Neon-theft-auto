extends Node3D
## Headless checks for GraphicsPresetRules, SettingsManager and WorldAtmosphere, by Will's law of
## 2026-12-23 (docs/superpowers/plans/2026-12-23-look-and-sound.md, stage 5):
## (a) Auto: built-in graphics get Low, an RTX 3060, 4060, 5060 (or as fast) gets High, the rest Medium;
## (b) Low is frozen: every single setting of both lists is what his laptop had on 2026-12-23;
## (c) Medium is for an RTX 3050 at 1080p: full picture size, SMAA, contact shading at half size;
## (d) High adds MSAA 2X, 4-split 320 m shadows, screen reflections, bounce light, 180 m fog;
## (e) Ultra is for 4K: 100% at 1440 lines and up, 150% only below, contact shading at full size;
## (f) glow is laid on as light (screen), roads stay sharp to the horizon (16x), storm fog on Medium;
## (g) SettingsManager.apply_dict survives null and broken values.
## Failures print "Assertion failed: ...".

const SettingsScript := preload("res://core/autoload/settings_manager.gd")
const EXPECTED_CHECKS := 51 # 2 more with a window
const FULL_HD := Vector2i(1920, 1080)
const UHD := Vector2i(3840, 2160)

var _failures: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_q: String = SettingsManager.graphics_quality

	_audit_gpu_detection()
	_audit_viewport_specs()
	_audit_volfog_hysteresis()
	await _audit_live_world_atmosphere()
	_audit_settings_null_safety()
	if DisplayServer.get_name() != "headless":
		await _audit_window_size()

	SettingsManager.graphics_quality = prev_q
	var expected := EXPECTED_CHECKS + (0 if DisplayServer.get_name() == "headless" else 2)
	_check(_checks == expected, "only %d of %d checks ran (a script error stopped one part)" % [_checks, expected])
	if _failures == 0:
		print("PASS graphics_preset_audit: %d checks" % _checks)
	else:
		print("FAIL graphics_preset_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _audit_gpu_detection() -> void:
	for card: String in ["AMD Radeon(TM) Graphics", "AMD Radeon 780M Graphics", "Intel(R) Iris(R) Xe Graphics", "Intel UHD Graphics 770", "Intel(R) Arc(TM) Graphics"]:
		_check(GraphicsPresetRules.resolve_quality("auto", card) == "low", "built-in graphics get Low: " + card)
	var wrong := ""
	for card: String in ["NVIDIA GeForce RTX 3060", "NVIDIA GeForce RTX 4060 Laptop GPU", "NVIDIA GeForce RTX 4060 Ti", "NVIDIA GeForce RTX 5060 Ti",
			"NVIDIA GeForce RTX 3070", "NVIDIA GeForce RTX 5090", "NVIDIA GeForce RTX 2080 SUPER", "AMD Radeon RX 6700 XT", "AMD Radeon RX 7600", "AMD Radeon RX 7800 XT", "AMD Radeon RX 9070"]:
		if GraphicsPresetRules.resolve_quality("auto", card) != "high":
			wrong += card + "; "
	_check(wrong.is_empty(), "the most used cards and faster ones get High, not: " + wrong)
	wrong = ""
	for card: String in ["NVIDIA GeForce RTX 3050", "NVIDIA GeForce RTX 3050 Laptop GPU", "NVIDIA GeForce RTX 4050 Laptop GPU", "NVIDIA GeForce RTX 5050", "NVIDIA GeForce RTX 2060",
			"NVIDIA GeForce GTX 1660 SUPER", "NVIDIA GeForce GTX 1080", "NVIDIA RTX A2000", "AMD Radeon RX 580 Series", "AMD Radeon RX 6500 XT", "AMD Radeon PRO W7600", "Intel(R) Arc(TM) A750 Graphics", "Some New Card 9000"]:
		if GraphicsPresetRules.resolve_quality("auto", card) != "medium":
			wrong += card + "; "
	_check(wrong.is_empty(), "a 3050 and every card it doesn't know get Medium, not: " + wrong)
	_check(GraphicsPresetRules.resolve_quality("high", "AMD Radeon(TM) Graphics") == "high"
			and GraphicsPresetRules.resolve_quality("low", "NVIDIA GeForce RTX 5090") == "low"
			and GraphicsPresetRules.resolve_quality("bogus", "NVIDIA GeForce RTX 5060 Ti") == "medium",
			"what the player picked wins over the card, and a broken value falls back to Medium")


func _audit_viewport_specs() -> void:
	# Low on his laptop is the only level that can fail, so nothing in it moves by accident.
	var low_view := {"directional_shadow_atlas_size": 1024, "positional_shadow_atlas_size": 512, "msaa_3d": Viewport.MSAA_DISABLED,
		"screen_space_aa": Viewport.SCREEN_SPACE_AA_FXAA, "scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR, "scaling_3d_scale": 0.65,
		"fsr_sharpness": -1.0, "mesh_lod_threshold": 3.0, "use_occlusion_culling": true, "anisotropic_filtering_level": Viewport.ANISOTROPY_4X}
	var low_air := {"shadow_mode": DirectionalLight3D.SHADOW_ORTHOGONAL, "shadow_max_distance": 95.0, "shadow_bias": 0.08, "shadow_normal_bias": 2.0,
		"shadow_blur": 0.5, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "shadow_blend_splits": false, "radiance_size": Sky.RADIANCE_SIZE_128, "glow_enabled": false, "volumetric_fog_length": 110.0,
		"sdfgi_enabled": false, "ssr_enabled": false, "ssao_enabled": false, "ssil_enabled": false}
	for output: Vector2i in [FULL_HD, UHD]:
		_check(_same(GraphicsPresetRules.viewport_spec("low", output), low_view), "Low's picture settings are frozen at %s" % output)
	_check(_same(GraphicsPresetRules.atmosphere_spec("low"), low_air), "Low's light and air settings are frozen")

	var med: Dictionary = GraphicsPresetRules.viewport_spec("medium")
	_check(med["scaling_3d_scale"] == 1.0 and int(med["scaling_3d_mode"]) == Viewport.SCALING_3D_MODE_BILINEAR
			and int(med["screen_space_aa"]) == Viewport.SCREEN_SPACE_AA_SMAA and int(med["msaa_3d"]) == Viewport.MSAA_DISABLED
			and int(med["directional_shadow_atlas_size"]) == 2048 and int(med["positional_shadow_atlas_size"]) == 2048,
			"Medium draws every pixel and smooths edges with SMAA")

	var high: Dictionary = GraphicsPresetRules.viewport_spec("high")
	_check(high["scaling_3d_scale"] == 1.0 and int(high["msaa_3d"]) == Viewport.MSAA_2X and int(high["screen_space_aa"]) == Viewport.SCREEN_SPACE_AA_SMAA
			and int(high["directional_shadow_atlas_size"]) == 4096 and int(high["positional_shadow_atlas_size"]) == 4096,
			"High: MSAA 2X and SMAA, 4096 shadow atlases, every pixel")

	_check(GraphicsPresetRules.viewport_spec("ultra_high", UHD)["scaling_3d_scale"] == 1.0
			and GraphicsPresetRules.viewport_spec("ultra_high", Vector2i(2560, 1440))["scaling_3d_scale"] == 1.0
			and GraphicsPresetRules.viewport_spec("ultra_high", FULL_HD)["scaling_3d_scale"] == 1.5
			and GraphicsPresetRules.viewport_spec("ultra_high")["scaling_3d_scale"] == 1.5,
			"Ultra draws 4K and 1440p as they are, and at 150% only below that")
	var filters: Array[int] = []
	for q: String in ["low", "medium", "high", "ultra_high"]:
		filters.append(int(GraphicsPresetRules.atmosphere_spec(q).get("shadow_filter", -1)))
	_check(filters[0] < filters[1] and filters[1] < filters[2] and filters[2] < filters[3], "sun shadows get smoother with every level, no dots in their edges (%s)" % [filters])
	for q: String in ["medium", "high", "ultra_high"]:
		_check(int(GraphicsPresetRules.viewport_spec(q)["anisotropic_filtering_level"]) == Viewport.ANISOTROPY_16X, q + " keeps lane lines sharp far away (16x)")
		var air := GraphicsPresetRules.atmosphere_spec(q)
		_check(air["glow_enabled"] == true and int(air["glow_blend_mode"]) == Environment.GLOW_BLEND_MODE_SCREEN and float(air["glow_bloom"]) <= 0.03,
				q + ": glow is a halo on lights, not a veil over the picture")

	var bare := GraphicsPresetRules.card_spec("low")
	_check(not bare["car_coat"] and not bare["car_flake"] and bare["probe_hours"] == 0.0 and bare["sun_size"] == 0.0, "Low draws none of what only better cards can")
	# A car's paint: bare on Low, coated on Medium, with flake on High, and all of it gone again on Low.
	var paint := StandardMaterial3D.new()
	paint.roughness = 0.7
	var seen: Array = []
	for q: String in ["low", "medium", "high", "low"]:
		SettingsManager.graphics_quality = q
		CarPaint.coat(paint)
		CarPaint.refresh()
		seen.append([paint.clearcoat_enabled, paint.detail_enabled, paint.normal_enabled, is_equal_approx(paint.roughness, 0.7), CarPaint.shader().resource_path.get_file().get_basename()])
	_check(seen[0] == [false, false, false, true, "traffic_car"] and seen[3] == seen[0], "Low's car paint isn't as the model has it: %s %s" % [seen[0], seen[3]])
	_check(seen[1] == [true, true, false, false, "traffic_car_coat"] and seen[2] == [true, true, true, false, "traffic_car_flake"], "Medium's coat or High's flake is wrong: %s %s" % [seen[1], seen[2]])

	# The live viewport takes all of it, and Low takes it back.
	var vp := SubViewport.new()
	add_child(vp)
	GraphicsPresetRules.apply_to_viewport(vp, "ultra_high", UHD)
	_check(vp.scaling_3d_scale == 1.0 and vp.anisotropic_filtering_level == Viewport.ANISOTROPY_16X and vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_SMAA,
			"a 4K window on Ultra is drawn at its own size")
	GraphicsPresetRules.apply_to_viewport(vp, "low", UHD)
	_check(is_equal_approx(vp.scaling_3d_scale, 0.65) and vp.anisotropic_filtering_level == Viewport.ANISOTROPY_4X
			and vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA and vp.msaa_3d == Viewport.MSAA_DISABLED, "back to Low, everything of Ultra is gone")
	vp.queue_free()


## Every setting of the level is as frozen here; an extra one is only allowed if it does nothing on Low.
func _same(spec: Dictionary, frozen: Dictionary) -> bool:
	for key: String in frozen:
		if not spec.has(key) or (spec[key] != frozen[key] and not (spec[key] is float and is_equal_approx(float(spec[key]), float(frozen[key])))):
			print("  Low moved: ", key, " is ", spec.get(key, "gone"), ", was ", frozen[key])
			return false
	for key: String in spec:
		if not frozen.has(key) and not (key.begins_with("glow_") or key.begins_with("ssao_") or key.begins_with("ssil_")):
			print("  Low has something new: ", key)
			return false
	return true


func _audit_volfog_hysteresis() -> void:
	_check(not GraphicsPresetRules.should_enable_volumetric_fog("low", 1.0, true, false),
			"Low never enables volumetric fog even at storm_intensity 1.0")
	_check(GraphicsPresetRules.should_enable_volumetric_fog("high", 0.0, false, false),
			"High keeps volumetric fog enabled in clear weather")
	_check(not GraphicsPresetRules.should_enable_volumetric_fog("medium", 0.04, false, false)
			and GraphicsPresetRules.should_enable_volumetric_fog("medium", 0.06, false, false)
			and GraphicsPresetRules.should_enable_volumetric_fog("medium", 0.04, true, false)
			and not GraphicsPresetRules.should_enable_volumetric_fog("medium", 0.02, true, false),
			"Medium volumetric fog obeys 0.05 on / 0.03 off storm hysteresis")
	_check(not GraphicsPresetRules.should_enable_volumetric_fog("high", 1.0, true, true),
			"Editor mode disables volumetric fog regardless of preset")


func _audit_live_world_atmosphere() -> void:
	var atmo := WorldAtmosphere.new()
	add_child(atmo)
	await get_tree().process_frame
	var sun: DirectionalLight3D = atmo.get_node("SunLight") as DirectionalLight3D
	var env: Environment = atmo.get_world_environment().environment

	SettingsManager.graphics_quality = "low"
	atmo.set_storm_intensity(0.8)
	atmo._on_settings_changed()
	_check(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL and is_equal_approx(sun.directional_shadow_max_distance, 95.0)
			and not sun.directional_shadow_blend_splits and env.sky.radiance_size == Sky.RADIANCE_SIZE_128,
			"Live WorldAtmosphere Low preset enforces SHADOW_ORTHOGONAL 95 m and 128 sky radiance")
	_check(not env.glow_enabled and not env.volumetric_fog_enabled and not env.ssr_enabled and not env.ssao_enabled and not env.ssil_enabled and not env.sdfgi_enabled,
			"Live WorldAtmosphere Low preset disables glow, volfog, SSR, SSAO, SSIL, and SDFGI")

	SettingsManager.graphics_quality = "medium"
	atmo.set_storm_intensity(0.0)
	atmo._on_settings_changed()
	_check(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS and is_equal_approx(sun.directional_shadow_max_distance, 190.0)
			and env.glow_enabled and not env.volumetric_fog_enabled and not env.ssr_enabled and not env.ssil_enabled,
			"Live WorldAtmosphere Medium: 2-split 190 m shadows and glow, no screen reflections, bounce light or fog in clear weather")
	_check(env.ssao_enabled and env.ssao_radius > 0.5 and env.ssao_intensity >= 1.0 and GraphicsPresetRules.atmosphere_spec("medium")["ssao_half_size"] == true,
			"Medium shades corners and what stands on the ground, at half size")
	_check(env.glow_blend_mode == Environment.GLOW_BLEND_MODE_SCREEN, "the live glow is laid on as light")
	atmo.apply_state(13.0, "clear")
	var by_day := Vector2(env.glow_intensity, env.glow_hdr_threshold)
	atmo.apply_state(22.0, "clear")
	_check(env.glow_intensity > by_day.x * 1.5 and env.glow_hdr_threshold < by_day.y and by_day.y >= 1.15, "at night lamps and neon glow wider, by day white walls don't (%s, then %.2f, %.2f)" % [by_day, env.glow_intensity, env.glow_hdr_threshold])
	var hours := GameSession.time_hours
	GameSession.time_hours = 22.0
	atmo._on_settings_changed()
	_check(env.glow_intensity > by_day.x * 1.5, "and it stays so when a setting changes at night")
	GameSession.time_hours = hours
	atmo.apply_state(hours, "clear")
	_check(env.get_glow_level(3) > 0.3 and env.get_glow_level(4) > 0.2 and env.get_glow_level(0) == 0.0, "and it reaches out from a lamp instead of blurring its edge (%.2f, %.2f)" % [env.get_glow_level(3), env.get_glow_level(4)])

	SettingsManager.graphics_quality = "high"
	atmo.set_storm_intensity(0.0)
	atmo._on_settings_changed()
	_check(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS and is_equal_approx(sun.directional_shadow_max_distance, 320.0)
			and env.glow_enabled and env.volumetric_fog_enabled and is_equal_approx(env.volumetric_fog_length, 180.0),
			"Live WorldAtmosphere High enables 4-split 320 m shadows, glow, and 180 m volumetric fog")
	_check(env.ssr_enabled and env.ssao_enabled and env.ssil_enabled and not env.sdfgi_enabled,
			"Live WorldAtmosphere High enables SSR/SSAO/SSIL while keeping SDFGI off until L1")

	SettingsManager.graphics_quality = "ultra_high"
	atmo._on_settings_changed()
	var menu := PauseSettingsMenu.new()
	add_child(menu)
	var picker := menu.find_child("GraphicsQuality", true, false) as OptionButton
	_check(picker != null and picker.item_count == 5 and picker.text == "Ultra High",
			"Pause menu restores Ultra High and offers all presets directly")
	menu.queue_free()
	var ultra := GraphicsPresetRules.viewport_spec("ultra_high")
	_check(SettingsManager.get_effective_quality() == "ultra_high" and ultra.msaa_3d == Viewport.MSAA_2X
			and ultra.directional_shadow_atlas_size == 8192 and ultra.mesh_lod_threshold == 0.5, "Ultra High has the finest shadows and shapes")
	var ultra_air := GraphicsPresetRules.atmosphere_spec("ultra_high")
	_check(ultra_air["ssao_half_size"] == false and ultra_air["ssil_half_size"] == false and GraphicsPresetRules.atmosphere_spec("high")["ssao_half_size"] == true,
			"contact shading at full size is Ultra's alone")
	_check(env.ssr_enabled and env.ssr_max_steps == 128 and env.volumetric_fog_enabled
			and env.ssao_enabled and env.ssil_enabled and sun.directional_shadow_max_distance == 460.0,
			"Ultra High keeps High effects and extends shadows and reflections")
	SettingsManager.graphics_quality = "high"
	atmo._on_settings_changed()
	_check(env.ssr_max_steps == 48 and sun.directional_shadow_max_distance == 320.0,
			"Returning to High restores its original rendering budget")

	SettingsManager.graphics_quality = "low"
	atmo._on_settings_changed()
	_check(not env.glow_enabled and not env.ssr_enabled and not env.ssao_enabled and not env.ssil_enabled and not env.volumetric_fog_enabled,
			"Switching High -> Low clears all High-tier post-FX cleanly")

	atmo.queue_free()
	await get_tree().process_frame


## With a window: a bigger or smaller one changes how much Ultra draws, without a visit to the menu.
func _audit_window_size() -> void:
	SettingsManager.graphics_quality = "ultra_high"
	for step: Array in [[Vector2i(1280, 720), 1.5], [Vector2i(2560, 1440), 1.0]]:
		get_window().size = step[0]
		for i in 5:
			await get_tree().process_frame
		_check(is_equal_approx(get_viewport().scaling_3d_scale, float(step[1])), "Ultra in a window of %s draws at %d%%, not %d%%" % [get_window().size, float(step[1]) * 100.0, get_viewport().scaling_3d_scale * 100.0])


func _audit_settings_null_safety() -> void:
	var sm: Node = SettingsScript.new()
	sm.call("apply_dict", {
		"window_mode": null,
		"vsync_enabled": null,
		"graphics_quality": "ultra_invalid",
		"base_fov": 250.0,
		"master_volume": -5.0,
		"traffic_density": 9.0,
		"module_voice_npc": null,
		"haptics_enabled": false,
	})
	_check(str(sm.get("window_mode")) == "windowed" and sm.get("vsync_enabled") == true
			and str(sm.get("graphics_quality")) == "auto" and sm.get("haptics_enabled") == false,
			"SettingsManager.apply_dict safely handles null booleans/strings and invalid quality")
	_check(is_equal_approx(float(sm.get("base_fov")), 110.0) and is_equal_approx(float(sm.get("master_volume")), 0.0)
			and is_equal_approx(float(sm.get("traffic_density")), 1.0) and sm.get("module_voice_npc") == false,
			"SettingsManager.apply_dict clamps FOV/volumes/density and keeps voice chat opt-in off")
	var d: Dictionary = sm.call("to_dict") as Dictionary
	_check(d.has("graphics_quality") and d.has("radio_volume") and d.has("module_voice_npc"),
			"SettingsManager.to_dict exports required keys cleanly")
	_check(sm.has_method("window_size_changed"), "a new window size reaches the picture settings")
	sm.call("apply_dict", {"graphics_quality": "ultra_high"})
	_check(sm.call("to_dict")["graphics_quality"] == "ultra_high", "Ultra High survives a settings round trip")
	sm.free()
