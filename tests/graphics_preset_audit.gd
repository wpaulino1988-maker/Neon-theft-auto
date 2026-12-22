extends Node3D
## Headless pre-Realism-L1 checks for GraphicsPresetRules, SettingsManager, and
## WorldAtmosphere quality presets:
## (a) Auto GPU detection routes integrated Radeon/Intel GPUs to Low and discrete GPUs to Medium;
## (b) Low 60 FPS Radeon floor forbids MSAA, glow, SSR, SSAO, SSIL, SDFGI, and volumetric fog,
##     and caps shadows at SHADOW_ORTHOGONAL 95 m + 1024/512 atlas + 0.65 scale + 3.0 LOD;
## (c) Medium (Option D) uses FXAA + 75% FSR 1 (0.2 sharpness), 2-split 190 m shadows,
##     SSR/SSAO/SSIL off, and volumetric fog storm hysteresis (0.05 on / 0.03 off);
## (d) High enables MSAA 2X, 4-split 320 m shadows, SSR/SSAO/SSIL, and 180 m volumetric fog;
## (e) SettingsManager.apply_dict handles null/corrupt JSON fields safely without bool(null) crashes.
## Failures print "Assertion failed: ...".

const SettingsScript := preload("res://core/autoload/settings_manager.gd")
const EXPECTED_CHECKS := 25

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

	SettingsManager.graphics_quality = prev_q
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	if _failures == 0:
		print("PASS graphics_preset_audit: %d checks" % _checks)
	else:
		print("FAIL graphics_preset_audit: %d of %d checks failed" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _audit_gpu_detection() -> void:
	_check(GraphicsPresetRules.resolve_quality("auto", "AMD Radeon(TM) Graphics") == "low",
			"Integrated AMD Radeon Graphics must resolve to low")
	_check(GraphicsPresetRules.resolve_quality("auto", "Intel(R) Iris(R) Xe Graphics") == "low"
			and GraphicsPresetRules.resolve_quality("auto", "Intel UHD Graphics 770") == "low",
			"Integrated Intel Iris/UHD must resolve to low")
	_check(GraphicsPresetRules.resolve_quality("auto", "AMD Radeon RX 7800 XT") == "medium"
			and GraphicsPresetRules.resolve_quality("auto", "AMD Radeon PRO W7600") == "medium"
			and GraphicsPresetRules.resolve_quality("auto", "NVIDIA GeForce RTX 5060 Ti") == "medium",
			"Discrete Radeon RX/PRO and NVIDIA GPUs must resolve to medium")
	_check(GraphicsPresetRules.resolve_quality("high", "AMD Radeon(TM) Graphics") == "high"
			and GraphicsPresetRules.resolve_quality("bogus", "NVIDIA GeForce RTX 5060 Ti") == "medium",
			"Explicit quality overrides auto detection and invalid values fall back to medium")


func _audit_viewport_specs() -> void:
	var low: Dictionary = GraphicsPresetRules.viewport_spec("low")
	_check(int(low["directional_shadow_atlas_size"]) == 1024 and int(low["positional_shadow_atlas_size"]) == 512
			and int(low["msaa_3d"]) == Viewport.MSAA_DISABLED and int(low["screen_space_aa"]) == Viewport.SCREEN_SPACE_AA_FXAA
			and is_equal_approx(float(low["scaling_3d_scale"]), 0.65) and is_equal_approx(float(low["mesh_lod_threshold"]), 3.0)
			and low["use_occlusion_culling"] == true,
			"Low viewport preset locks in 1024/512 shadow atlas, FXAA, 0.65 scale, and 3.0 LOD")

	var med: Dictionary = GraphicsPresetRules.viewport_spec("medium")
	_check(int(med["directional_shadow_atlas_size"]) == 2048 and int(med["positional_shadow_atlas_size"]) == 2048
			and int(med["msaa_3d"]) == Viewport.MSAA_DISABLED and int(med["screen_space_aa"]) == Viewport.SCREEN_SPACE_AA_FXAA
			and int(med["scaling_3d_mode"]) == Viewport.SCALING_3D_MODE_FSR
			and is_equal_approx(float(med["scaling_3d_scale"]), 0.75) and is_equal_approx(float(med["fsr_sharpness"]), 0.2),
			"Medium Option D viewport preset locks in FXAA + 75% FSR 1 (0.2 sharpness)")

	var high: Dictionary = GraphicsPresetRules.viewport_spec("high")
	_check(int(high["directional_shadow_atlas_size"]) == 4096 and int(high["positional_shadow_atlas_size"]) == 4096
			and int(high["msaa_3d"]) == Viewport.MSAA_2X and int(high["screen_space_aa"]) == Viewport.SCREEN_SPACE_AA_DISABLED
			and is_equal_approx(float(high["scaling_3d_scale"]), 1.0),
			"High viewport preset locks in 4096 shadow atlases, MSAA 2X, and native 1.0 scale")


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
			and env.glow_enabled and not env.volumetric_fog_enabled and not env.ssr_enabled and not env.ssao_enabled and not env.ssil_enabled,
			"Live WorldAtmosphere Medium Option D enables 2-split 190 m shadows & glow while keeping SSR/SSAO/SSIL/clear-volfog off")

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
	_check(picker != null and picker.item_count == 5 and picker.text == "Quality: Ultra High",
			"Pause menu restores Ultra High and offers all presets directly")
	menu.queue_free()
	var ultra := GraphicsPresetRules.viewport_spec("ultra_high")
	_check(SettingsManager.get_effective_quality() == "ultra_high" and ultra.scaling_3d_scale == 1.5
			and ultra.msaa_3d == Viewport.MSAA_2X and ultra.directional_shadow_atlas_size == 8192
			and ultra.mesh_lod_threshold == 0.5, "Ultra High enables supersampling and finer shadows and geometry")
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
	sm.call("apply_dict", {"graphics_quality": "ultra_high"})
	_check(sm.call("to_dict")["graphics_quality"] == "ultra_high", "Ultra High survives a settings round trip")
	sm.free()
