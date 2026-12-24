class_name GraphicsPresetRules
extends RefCounted
## The one place for what Low, Medium, High and Ultra High mean, for SettingsManager (picture size,
## edges, shadow atlases) and WorldAtmosphere (sun shadows, sky, glow, fog, reflections, contact shading).
## Will's law of 2026-12-23, all at 60 FPS: Low is his laptop (built-in Radeon, 1600x900) and stays as
## it is; Medium is an RTX 3050 at 1080p; High an RTX 3060, 4060 or 5060 at 1080p; Ultra 4K on top cards.

const FULL_HD := Vector2i(1920, 1080)
## How strong each step of the glow is, from a tight rim to a wide halo.
const GLOW_REACH: Array[float] = [0.0, 0.45, 0.60, 0.55, 0.40, 0.20, 0.0]
const VALID_QUALITIES: Array[String] = ["auto", "low", "medium", "high", "ultra_high"]
const VOLFOG_ON_THRESHOLD := 0.05
const VOLFOG_OFF_THRESHOLD := 0.03


static func read_bool(dict: Dictionary, key: String, fallback: bool) -> bool:
	if not dict.has(key):
		return fallback
	var v: Variant = dict[key]
	if v is bool:
		return v as bool
	if v is int:
		return int(v) != 0
	if v is float:
		return not is_zero_approx(float(v))
	return fallback


static func sanitize_quality(raw: String, fallback: String = "auto") -> String:
	return raw if raw in VALID_QUALITIES else fallback


static func is_integrated_gpu(adapter_name: String) -> bool:
	if adapter_name.containsn("Intel"):
		return _card_number(adapter_name, "Arc(?:\\(TM\\))? [AB](\\d{3})") == 0 # "Arc A750" is a card, "Arc Graphics" is built in
	return (
		adapter_name.containsn("UHD")
		or adapter_name.containsn("Iris")
		or (adapter_name.containsn("Radeon") and not adapter_name.containsn("RX ") and not adapter_name.containsn("PRO "))
	)


## As fast as an RTX 3060 or faster, from the model number in the card's name. Older cards that
## match it (RTX 2070 and up, Radeon RX 6700 and up) count too; what isn't surely that fast doesn't.
static func is_fast_card(adapter_name: String) -> bool:
	var rtx := _card_number(adapter_name, "GeForce RTX (\\d{4})")
	if rtx >= 3000:
		return rtx % 100 >= 60 # 3060, 4070, 5090: the last two digits are the class
	if rtx > 0:
		return rtx >= 2070
	var rx := _card_number(adapter_name, "Radeon RX (\\d{4})")
	return rx >= 9060 or (rx >= 7600 and rx < 8000) or (rx >= 6700 and rx < 7000)


static func _card_number(adapter_name: String, pattern: String) -> int:
	var found := RegEx.create_from_string("(?i)" + pattern).search(adapter_name)
	return int(found.get_string(1)) if found != null else 0


static func resolve_quality(requested: String, adapter_name: String) -> String:
	if requested == "auto":
		if is_integrated_gpu(adapter_name):
			return "low"
		return "high" if is_fast_card(adapter_name) else "medium"
	if requested in ["low", "medium", "high", "ultra_high"]:
		return requested
	return "medium"


static func should_enable_volumetric_fog(quality: String, storm_intensity: float,
		prev_enabled: bool, in_editor: bool = false) -> bool:
	if in_editor or quality == "low":
		return false
	if quality in ["high", "ultra_high"]:
		return true
	# Medium: storms-only volumetric fog (on above 0.05, off below 0.03 to prevent edge flicker).
	return storm_intensity > (VOLFOG_OFF_THRESHOLD if prev_enabled else VOLFOG_ON_THRESHOLD)


## `output` is the size of the window: only Ultra looks at it.
static func viewport_spec(quality: String, output := FULL_HD) -> Dictionary:
	if quality == "ultra_high":
		var spec := viewport_spec("high")
		# 150% each way is 2.25 times the pixels: a clear gain at 1080p, more than any card has left at 4K.
		spec["scaling_3d_scale"] = 1.5 if output.y < 1440 else 1.0
		spec["mesh_lod_threshold"] = 0.5
		spec["directional_shadow_atlas_size"] = 8192
		return spec
	match quality:
		"low":
			return {
				"directional_shadow_atlas_size": 1024,
				"positional_shadow_atlas_size": 512,
				"msaa_3d": Viewport.MSAA_DISABLED,
				"screen_space_aa": Viewport.SCREEN_SPACE_AA_FXAA,
				"scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR,
				"scaling_3d_scale": 0.65,
				"fsr_sharpness": -1.0,
				"mesh_lod_threshold": 3.0,
				"use_occlusion_culling": true,
				"anisotropic_filtering_level": Viewport.ANISOTROPY_4X,
			}
		"high":
			return {
				"directional_shadow_atlas_size": 4096,
				"positional_shadow_atlas_size": 4096,
				"msaa_3d": Viewport.MSAA_2X, # shapes' edges
				"screen_space_aa": Viewport.SCREEN_SPACE_AA_SMAA, # lines inside pictures and shaders
				"scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR,
				"scaling_3d_scale": 1.0,
				"fsr_sharpness": -1.0,
				"mesh_lod_threshold": 1.0,
				"use_occlusion_culling": true,
				"anisotropic_filtering_level": Viewport.ANISOTROPY_16X,
			}
		_:
			# Every pixel drawn (75% until 2026-12-23, when Medium still had to run on the laptop).
			return {
				"directional_shadow_atlas_size": 2048,
				"positional_shadow_atlas_size": 2048,
				"msaa_3d": Viewport.MSAA_DISABLED,
				"screen_space_aa": Viewport.SCREEN_SPACE_AA_SMAA,
				"scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR,
				"scaling_3d_scale": 1.0,
				"fsr_sharpness": -1.0,
				"mesh_lod_threshold": 1.0,
				"use_occlusion_culling": true,
				"anisotropic_filtering_level": Viewport.ANISOTROPY_16X,
			}


static func atmosphere_spec(quality: String) -> Dictionary:
	if quality == "ultra_high":
		var spec := atmosphere_spec("high")
		spec["shadow_max_distance"] = 460.0
		spec["shadow_blur"] = 1.05
		spec["shadow_filter"] = RenderingServer.SHADOW_QUALITY_SOFT_ULTRA
		spec["radiance_size"] = Sky.RADIANCE_SIZE_512
		spec["ssr_max_steps"] = 128
		spec["ssr_depth_tolerance"] = 0.18
		spec["ssao_detail"] = 0.70
		spec["ssao_half_size"] = false
		spec["ssil_half_size"] = false
		spec["volumetric_fog_length"] = 260.0
		return spec
	match quality:
		"low":
			return {
				"shadow_mode": DirectionalLight3D.SHADOW_ORTHOGONAL,
				"shadow_max_distance": 95.0,
				"shadow_bias": 0.08,
				"shadow_normal_bias": 2.0,
				"shadow_blur": 0.5,
				"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
				"shadow_blend_splits": false,
				"radiance_size": Sky.RADIANCE_SIZE_128,
				"glow_enabled": false,
				"volumetric_fog_length": 110.0,
				"sdfgi_enabled": false,
				"ssr_enabled": false,
				"ssao_enabled": false,
				"ssil_enabled": false,
			}
		"high":
			return {
				"shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
				"shadow_max_distance": 320.0,
				"shadow_bias": 0.04,
				"shadow_normal_bias": 1.35,
				"shadow_blur": 1.35,
				"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
				"shadow_blend_splits": true,
				"radiance_size": Sky.RADIANCE_SIZE_256,
				"glow_enabled": true,
				"glow_blend_mode": Environment.GLOW_BLEND_MODE_SCREEN, # light on top; almost no bloom, so the rest stays crisp
				"glow_intensity": 0.80,
				"glow_bloom": 0.03,
				"glow_hdr_threshold": 1.15,
				"volumetric_fog_length": 180.0,
				"sdfgi_enabled": false,
				"ssr_enabled": true,
				"ssr_max_steps": 48,
				"ssr_fade_in": 0.12,
				"ssr_fade_out": 2.2,
				"ssr_depth_tolerance": 0.22,
				"ssao_enabled": true,
				"ssao_radius": 1.20,
				"ssao_intensity": 1.50,
				"ssao_power": 1.50,
				"ssao_detail": 0.60,
				"ssao_horizon": 0.06,
				"ssao_half_size": true,
				"ssil_enabled": true,
				"ssil_radius": 4.0,
				"ssil_intensity": 0.68,
				"ssil_half_size": true,
			}
		_:
			return {
				"shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
				"shadow_max_distance": 190.0,
				"shadow_bias": 0.04,
				"shadow_normal_bias": 1.35,
				"shadow_blur": 1.35,
				"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, # more samples: no dots along soft edges and on walls the sun grazes
				"shadow_blend_splits": true,
				"radiance_size": Sky.RADIANCE_SIZE_256,
				"glow_enabled": true,
				"glow_blend_mode": Environment.GLOW_BLEND_MODE_SCREEN,
				"glow_intensity": 0.72,
				"glow_bloom": 0.02,
				"glow_hdr_threshold": 1.20,
				"volumetric_fog_length": 110.0,
				"sdfgi_enabled": false,
				"ssr_enabled": false,
				"ssao_enabled": true, # the same soft shade in corners and under things as High
				"ssao_radius": 1.20,
				"ssao_intensity": 1.50,
				"ssao_power": 1.50,
				"ssao_detail": 0.60,
				"ssao_horizon": 0.06,
				"ssao_half_size": true,
				"ssil_enabled": false,
			}


## What only better cards draw (Tasks 5.5 to 5.7). `probe_hours`: how much game time passes before the street in
## the reflections is taken again; 0 is none at all. `sun_size` in degrees: shadows sharp at the foot, soft further off.
static func card_spec(quality: String) -> Dictionary:
	match quality:
		"low":
			return {"car_coat": false, "car_flake": false, "probe_hours": 0.0, "probe_rest_s": 0.0, "sun_size": 0.0, "ssr_half_size": true}
		"high":
			return {"car_coat": true, "car_flake": true, "probe_hours": 0.25, "probe_rest_s": 10.0, "sun_size": 0.5, "ssr_half_size": true}
		"ultra_high":
			return {"car_coat": true, "car_flake": true, "probe_hours": 0.25, "probe_rest_s": 10.0, "sun_size": 0.5, "ssr_half_size": false}
	return {"car_coat": true, "car_flake": false, "probe_hours": 0.5, "probe_rest_s": 25.0, "sun_size": 0.0, "ssr_half_size": true}


static func apply_to_viewport(vp: Viewport, quality: String, output := FULL_HD) -> void:
	if vp == null:
		return
	var spec: Dictionary = viewport_spec(quality, output)
	RenderingServer.directional_shadow_atlas_set_size(int(spec["directional_shadow_atlas_size"]), false)
	vp.msaa_3d = int(spec["msaa_3d"]) as Viewport.MSAA
	vp.screen_space_aa = int(spec["screen_space_aa"]) as Viewport.ScreenSpaceAA
	vp.scaling_3d_mode = int(spec["scaling_3d_mode"]) as Viewport.Scaling3DMode
	vp.scaling_3d_scale = float(spec["scaling_3d_scale"])
	var fsr_sharp: float = float(spec["fsr_sharpness"])
	if fsr_sharp >= 0.0:
		vp.fsr_sharpness = fsr_sharp
	vp.mesh_lod_threshold = float(spec["mesh_lod_threshold"])
	vp.use_occlusion_culling = spec["use_occlusion_culling"] == true
	vp.anisotropic_filtering_level = int(spec["anisotropic_filtering_level"]) as Viewport.AnisotropicFiltering
	vp.use_debanding = true # no visible steps in dusk and night skies
	vp.positional_shadow_atlas_size = int(spec["positional_shadow_atlas_size"])


## By day only what is far brighter than a white wall glows; at night lamps and neon light the air round them.
static func glow_by_night(env: Environment, quality: String, night: float) -> void:
	if not env.glow_enabled:
		return
	var spec: Dictionary = atmosphere_spec(quality)
	env.glow_intensity = float(spec["glow_intensity"]) * lerpf(1.0, 2.0, night)
	env.glow_hdr_threshold = lerpf(float(spec["glow_hdr_threshold"]), 1.0, night)
	env.glow_hdr_scale = lerpf(2.0, 1.0, night)


static func apply_to_atmosphere(sun: DirectionalLight3D, env: Environment, quality: String, want_volfog: bool) -> void:
	if sun == null or env == null:
		return
	var spec: Dictionary = atmosphere_spec(quality)
	sun.directional_shadow_mode = int(spec["shadow_mode"]) as DirectionalLight3D.ShadowMode
	sun.directional_shadow_max_distance = float(spec["shadow_max_distance"])
	sun.shadow_bias = float(spec["shadow_bias"])
	sun.shadow_normal_bias = float(spec["shadow_normal_bias"])
	sun.shadow_blur = float(spec["shadow_blur"])
	var card := card_spec(quality)
	sun.light_angular_distance = float(card["sun_size"])
	RenderingServer.environment_set_ssr_half_size(card["ssr_half_size"] == true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(spec["shadow_filter"]) as RenderingServer.ShadowQuality)
	sun.directional_shadow_blend_splits = spec["shadow_blend_splits"] == true

	if env.sky != null:
		env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		env.sky.radiance_size = int(spec["radiance_size"]) as Sky.RadianceSize

	env.glow_enabled = spec["glow_enabled"] == true
	if env.glow_enabled: # its strength: glow_by_night
		env.glow_blend_mode = int(spec["glow_blend_mode"]) as Environment.GlowBlendMode
		for i: int in GLOW_REACH.size():
			env.set_glow_level(i, GLOW_REACH[i])
		env.glow_bloom = float(spec["glow_bloom"])

	env.volumetric_fog_enabled = want_volfog
	env.volumetric_fog_length = float(spec["volumetric_fog_length"])
	env.sdfgi_enabled = spec["sdfgi_enabled"] == true

	env.ssr_enabled = spec["ssr_enabled"] == true
	if env.ssr_enabled:
		env.ssr_max_steps = int(spec["ssr_max_steps"])
		env.ssr_fade_in = float(spec["ssr_fade_in"])
		env.ssr_fade_out = float(spec["ssr_fade_out"])
		env.ssr_depth_tolerance = float(spec["ssr_depth_tolerance"])

	env.ssao_enabled = spec["ssao_enabled"] == true
	if env.ssao_enabled:
		env.ssao_radius = float(spec["ssao_radius"])
		env.ssao_intensity = float(spec["ssao_intensity"])
		env.ssao_power = float(spec["ssao_power"])
		env.ssao_detail = float(spec["ssao_detail"])
		env.ssao_horizon = float(spec["ssao_horizon"])
		# Everything but the size is the engine's own default (project settings, rendering/environment/ssao).
		RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, spec["ssao_half_size"] == true, 0.5, 2, 50.0, 300.0)

	env.ssil_enabled = spec["ssil_enabled"] == true
	if env.ssil_enabled:
		env.ssil_radius = float(spec["ssil_radius"])
		env.ssil_intensity = float(spec["ssil_intensity"])
		RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, spec["ssil_half_size"] == true, 0.5, 4, 50.0, 300.0)
