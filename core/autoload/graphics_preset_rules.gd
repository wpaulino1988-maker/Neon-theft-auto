class_name GraphicsPresetRules
extends RefCounted
## Single source of truth for Low / Medium (Option D) / High / Ultra High graphics presets
## shared by SettingsManager (Viewport + shadow atlases) and WorldAtmosphere
## (DirectionalLight3D shadows, sky radiance, glow, volumetric fog, SSR/SSAO/SSIL).
## Protects the ~60 FPS Radeon Low 1600x900 floor before Realism L1 changes.

const MEDIUM_3D_SCALE := 0.75
const MEDIUM_FSR_SHARPNESS := 0.2 # 0 = sharpest, 2 = softest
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
	return (
		adapter_name.containsn("Intel")
		or adapter_name.containsn("UHD")
		or adapter_name.containsn("Iris")
		or (adapter_name.containsn("Radeon") and not adapter_name.containsn("RX ") and not adapter_name.containsn("PRO "))
	)


static func resolve_quality(requested: String, adapter_name: String) -> String:
	if requested == "auto":
		return "low" if is_integrated_gpu(adapter_name) else "medium"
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


static func viewport_spec(quality: String) -> Dictionary:
	# 1.5x per axis = 2.25x the native pixels before 2x MSAA. Manual opt-in only.
	if quality == "ultra_high":
		var spec := viewport_spec("high")
		spec["scaling_3d_scale"] = 1.5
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
			}
		"high":
			return {
				"directional_shadow_atlas_size": 4096,
				"positional_shadow_atlas_size": 4096,
				"msaa_3d": Viewport.MSAA_2X,
				"screen_space_aa": Viewport.SCREEN_SPACE_AA_DISABLED,
				"scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR,
				"scaling_3d_scale": 1.0,
				"fsr_sharpness": -1.0,
				"mesh_lod_threshold": 1.0,
				"use_occlusion_culling": true,
			}
		_:
			# Option D (2026-12-20): FXAA + 75% FSR 1 keeps ~57-60 FPS at 1080p while HUD stays native.
			return {
				"directional_shadow_atlas_size": 2048,
				"positional_shadow_atlas_size": 2048,
				"msaa_3d": Viewport.MSAA_DISABLED,
				"screen_space_aa": Viewport.SCREEN_SPACE_AA_FXAA,
				"scaling_3d_mode": Viewport.SCALING_3D_MODE_FSR,
				"scaling_3d_scale": MEDIUM_3D_SCALE,
				"fsr_sharpness": MEDIUM_FSR_SHARPNESS,
				"mesh_lod_threshold": 1.0,
				"use_occlusion_culling": true,
			}


static func atmosphere_spec(quality: String) -> Dictionary:
	if quality == "ultra_high":
		var spec := atmosphere_spec("high")
		spec["shadow_max_distance"] = 460.0
		spec["shadow_blur"] = 1.05
		spec["radiance_size"] = Sky.RADIANCE_SIZE_512
		spec["ssr_max_steps"] = 128
		spec["ssr_depth_tolerance"] = 0.18
		spec["ssao_detail"] = 0.70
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
				"shadow_blend_splits": false,
				"radiance_size": Sky.RADIANCE_SIZE_128,
				"glow_enabled": false,
				"glow_intensity": 0.45,
				"glow_bloom": 0.12,
				"glow_hdr_threshold": 1.10,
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
				"shadow_blend_splits": true,
				"radiance_size": Sky.RADIANCE_SIZE_256,
				"glow_enabled": true,
				"glow_intensity": 0.58,
				"glow_bloom": 0.11,
				"glow_hdr_threshold": 1.14,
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
				"ssil_enabled": true,
				"ssil_radius": 4.0,
				"ssil_intensity": 0.68,
			}
		_:
			# Option D (Will's pick, 2026-12-20): SSR and SSAO off on Medium for ~60 FPS at 1080p.
			return {
				"shadow_mode": DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
				"shadow_max_distance": 190.0,
				"shadow_bias": 0.04,
				"shadow_normal_bias": 1.35,
				"shadow_blur": 1.35,
				"shadow_blend_splits": true,
				"radiance_size": Sky.RADIANCE_SIZE_256,
				"glow_enabled": true,
				"glow_intensity": 0.52,
				"glow_bloom": 0.10,
				"glow_hdr_threshold": 1.15,
				"volumetric_fog_length": 110.0,
				"sdfgi_enabled": false,
				"ssr_enabled": false,
				"ssao_enabled": false,
				"ssil_enabled": false,
			}


static func apply_to_viewport(vp: Viewport, quality: String) -> void:
	if vp == null:
		return
	var spec: Dictionary = viewport_spec(quality)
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
	vp.use_debanding = true # no visible steps in dusk and night skies
	vp.positional_shadow_atlas_size = int(spec["positional_shadow_atlas_size"])


static func apply_to_atmosphere(sun: DirectionalLight3D, env: Environment, quality: String, want_volfog: bool) -> void:
	if sun == null or env == null:
		return
	var spec: Dictionary = atmosphere_spec(quality)
	sun.directional_shadow_mode = int(spec["shadow_mode"]) as DirectionalLight3D.ShadowMode
	sun.directional_shadow_max_distance = float(spec["shadow_max_distance"])
	sun.shadow_bias = float(spec["shadow_bias"])
	sun.shadow_normal_bias = float(spec["shadow_normal_bias"])
	sun.shadow_blur = float(spec["shadow_blur"])
	sun.directional_shadow_blend_splits = spec["shadow_blend_splits"] == true

	if env.sky != null:
		env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		env.sky.radiance_size = int(spec["radiance_size"]) as Sky.RadianceSize

	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_enabled = spec["glow_enabled"] == true
	if env.glow_enabled:
		env.glow_intensity = float(spec["glow_intensity"])
		env.glow_bloom = float(spec["glow_bloom"])
		env.glow_hdr_threshold = float(spec["glow_hdr_threshold"])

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

	env.ssil_enabled = spec["ssil_enabled"] == true
	if env.ssil_enabled:
		env.ssil_radius = float(spec["ssil_radius"])
		env.ssil_intensity = float(spec["ssil_intensity"])
