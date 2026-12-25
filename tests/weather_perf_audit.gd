extends Node3D
## Headless checks for Will's weather performance patch: High keeps its look (lit rain
## streaks, 2400 drops, 512 roof heightfield, 2-octave storm fog, volumetric fog always on);
## Medium uses unshaded streaks, 1200 drops, a 256 heightfield, 1-octave storm fog and
## volumetric fog only in storms (with no flicker at the edge); Low 650 drops, no roof
## collision, no volumetric fog. The roof heightfield is hidden while dry and stays off when
## the F11 bottleneck toggle switched it off. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 20

var _failures := 0
var _checks := 0


class FakeStorm extends StormCell3D:
	var level: float = 0.0

	func get_storm_intensity_at(_p: Vector3) -> float:
		return level


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_q: String = SettingsManager.graphics_quality
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	var storm := FakeStorm.new()
	add_child(storm)
	var rig := RainRig3D.new()
	rig.storm_cell = storm
	add_child(rig)
	await get_tree().process_frame

	_set_quality("high")
	var mat: StandardMaterial3D = rig.get("_rain_mat") as StandardMaterial3D
	var parts: GPUParticles3D = rig.get_node("RainParticles") as GPUParticles3D
	var hf: GPUParticlesCollisionHeightField3D = rig.get_node("RainRoofHeightField") as GPUParticlesCollisionHeightField3D
	_check(mat.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and mat.emission_enabled, "High keeps lit rain streaks")
	_check(parts.amount == 2400, "High keeps 2400 drops (got %d)" % parts.amount)
	_check(hf.resolution == GPUParticlesCollisionHeightField3D.RESOLUTION_512, "High keeps the 512 roof heightfield")

	_set_quality("medium")
	_check(mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED, "Medium uses unshaded streaks")
	_check(parts.amount == 1200, "Medium uses 1200 drops (got %d)" % parts.amount)
	_check(hf.resolution == GPUParticlesCollisionHeightField3D.RESOLUTION_256, "Medium uses the 256 heightfield")

	storm.level = 0.0
	rig.call("_process", 0.016)
	_check(not hf.visible and not parts.emitting, "dry: no rain and the roof heightfield is hidden")
	storm.level = 0.6
	rig.call("_process", 0.3)
	_check(hf.visible and parts.emitting, "raining on Medium: rain falls and roofs block it")
	hf.cull_mask = 0
	hf.visible = false
	rig.call("_process", 0.3)
	_check(not hf.visible, "the F11 toggle keeps the heightfield off")
	hf.cull_mask = 1

	_set_quality("low")
	var pm: ParticleProcessMaterial = parts.process_material as ParticleProcessMaterial
	rig.call("_process", 0.3)
	_check(parts.amount == 650, "Low uses 650 drops (got %d)" % parts.amount)
	_check(pm.collision_mode == ParticleProcessMaterial.COLLISION_DISABLED and not hf.visible, "Low has no roof collision")

	# Storm fog octaves
	storm.call("_ensure_fog_volume")
	var fog_mat: ShaderMaterial = storm.get("_fog_mat") as ShaderMaterial
	_set_quality("high")
	storm.call("_apply_quality_to_fog")
	_check(fog_mat != null and fog_mat.get_shader_parameter("single_octave") == false, "High keeps 2-octave storm fog")
	_set_quality("medium")
	storm.call("_apply_quality_to_fog")
	_check(fog_mat.get_shader_parameter("single_octave") == true, "Medium uses 1-octave storm fog")

	# Volumetric fog
	var atmo := WorldAtmosphere.new()
	add_child(atmo)
	await get_tree().process_frame
	_set_quality("medium")
	atmo.call("set_storm_intensity", 0.0)
	_check(not bool(atmo.call("_should_enable_volumetric_fog")), "Medium clear: no volumetric fog")
	atmo.call("set_storm_intensity", 0.06)
	_check(bool(atmo.call("_should_enable_volumetric_fog")), "Medium storm: volumetric fog on")
	atmo.call("set_storm_intensity", 0.04)
	_check(bool(atmo.call("_should_enable_volumetric_fog")), "Medium fading storm at 0.04 keeps fog on (no flicker)")
	atmo.call("set_storm_intensity", 0.02)
	_check(not bool(atmo.call("_should_enable_volumetric_fog")), "Medium storm gone: fog off")
	var env: Environment = (atmo.call("get_world_environment") as WorldEnvironment).environment
	_check(not env.volumetric_fog_enabled, "the environment follows (fog off)")
	_set_quality("high")
	atmo.call("set_storm_intensity", 0.0)
	_check(bool(atmo.call("_should_enable_volumetric_fog")), "High: volumetric fog always on")
	_set_quality("low")
	atmo.call("set_storm_intensity", 0.8)
	_check(not bool(atmo.call("_should_enable_volumetric_fog")), "Low: never volumetric fog")

	SettingsManager.graphics_quality = prev_q
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS weather_perf_audit: %d checks" % _checks if _failures == 0 else "FAIL weather_perf_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _set_quality(q: String) -> void:
	SettingsManager.graphics_quality = q
	SettingsManager.changed.emit()
