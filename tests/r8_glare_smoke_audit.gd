extends Node3D
## Headless audit for GFX-007:
## 1. Verifies VehicleWheelVFX smoke/burnout/dust/spray puff quad materials,
##    DamageSmokeRig puff material, and AmbientVFXRig urban steam vent material
##    have soft depth/proximity fade enabled and radial 0-edge alpha.
## 2. Verifies audi_r8_v10 rear glass, bulkhead glass, taillight chrome/red chrome,
##    carbon fiber, body paint (stock + repainted), DRL emission, and badge/plate
##    materials stay readable without white-slab or HDR mirror glare, while other
##    vehicles remain untouched.
##
## Strictly separate from GFX-006 historical null-material renderer errors.

const NeedArt := preload("res://tests/need_art.gd")
const MIN_PROXIMITY_FADE_M := 0.4
const MAX_PROXIMITY_FADE_M := 2.0

var _checks := 0
var _failures := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _verify_puff_material(mat: Material, label: String, require_distance_fade: bool) -> void:
	_check(mat is StandardMaterial3D, "%s uses StandardMaterial3D" % label)
	if not (mat is StandardMaterial3D):
		return
	var sm := mat as StandardMaterial3D
	_check(sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "%s uses TRANSPARENCY_ALPHA" % label)
	_check(sm.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_DISABLED, "%s disables depth draw" % label)
	_check(sm.billboard_mode == BaseMaterial3D.BILLBOARD_PARTICLES, "%s uses BILLBOARD_PARTICLES" % label)
	_check(sm.proximity_fade_enabled, "%s enables proximity_fade_enabled for soft ground/body cutoffs" % label)
	_check(
		sm.proximity_fade_distance >= MIN_PROXIMITY_FADE_M and sm.proximity_fade_distance <= MAX_PROXIMITY_FADE_M,
		"%s proximity_fade_distance=%.2f in [%.2f, %.2f]" % [label, sm.proximity_fade_distance, MIN_PROXIMITY_FADE_M, MAX_PROXIMITY_FADE_M]
	)
	if require_distance_fade:
		_check(sm.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA, "%s uses DISTANCE_FADE_PIXEL_ALPHA" % label)
		_check(sm.billboard_keep_scale, "%s enables billboard_keep_scale" % label)


func _verify_soft_radial_texture(tex: Texture2D, label: String) -> void:
	_check(tex is GradientTexture2D, "%s albedo_texture is GradientTexture2D" % label)
	if not (tex is GradientTexture2D):
		return
	var gt := tex as GradientTexture2D
	_check(gt.fill == GradientTexture2D.FILL_RADIAL, "%s texture uses FILL_RADIAL" % label)
	_check(gt.fill_from.is_equal_approx(Vector2(0.5, 0.5)), "%s radial fill_from is centered at (0.5, 0.5)" % label)
	var radius := gt.fill_from.distance_to(gt.fill_to)
	_check(radius <= 0.501, "%s radial radius=%.3f fits inside quad edges (<= 0.5)" % [label, radius])
	_check(gt.gradient != null, "%s texture has a Gradient" % label)
	if gt.gradient != null:
		var center_a := gt.gradient.sample(0.0).a
		var edge_a := gt.gradient.sample(1.0).a
		_check(center_a > 0.5, "%s radial center alpha=%.2f > 0.5" % [label, center_a])
		_check(edge_a <= 0.01, "%s radial edge alpha=%.3f <= 0.01 (soft zero boundary)" % [label, edge_a])
	var img := gt.get_image()
	if img != null and img.get_width() > 0 and img.get_height() > 0:
		var w := img.get_width()
		var h := img.get_height()
		var max_border_a := maxf(
			maxf(img.get_pixel(0, 0).a, img.get_pixel(w - 1, h - 1).a),
			maxf(img.get_pixel(w / 2, 0).a, img.get_pixel(0, h / 2).a)
		)
		_check(max_border_a <= 0.02, "%s rasterized quad edge/corner max alpha=%.3f <= 0.02" % [label, max_border_a])


func _audit_wheel_and_world_smoke_vfx() -> void:
	var vfx := VehicleWheelVFX.new()
	vfx.name = "AuditVehicleWheelVFX"
	add_child(vfx)

	var expected_emitters: Array[String] = [
		"WetSprayLeft",
		"WetSprayRight",
		"OffroadDustLeft",
		"OffroadDustRight",
		"DriftSmokeLeft",
		"DriftSmokeRight",
		"BurnoutFrontLeft",
		"BurnoutFrontRight",
		"BurnoutRearLeft",
		"BurnoutRearRight",
	]
	for emitter_name: String in expected_emitters:
		var gp := vfx.get_node_or_null(emitter_name) as GPUParticles3D
		_check(gp != null, "VehicleWheelVFX creates %s" % emitter_name)
		if gp == null:
			continue
		var quad := gp.draw_pass_1 as QuadMesh
		_check(quad != null, "%s draw_pass_1 is QuadMesh" % emitter_name)
		if quad == null:
			continue
		_verify_puff_material(quad.material, "VehicleWheelVFX/%s" % emitter_name, true)

	_verify_soft_radial_texture(VehicleWheelVFX._get_soft_puff_tex(), "VehicleWheelVFX._get_soft_puff_tex")
	vfx.queue_free()

	var dmg_quad := DamageSmokeRig.make_puff_mesh()
	_check(dmg_quad != null, "DamageSmokeRig.make_puff_mesh returns QuadMesh")
	if dmg_quad != null:
		_verify_puff_material(dmg_quad.material, "DamageSmokeRig.make_puff_mesh", true)

	var ambient := AmbientVFXRig.new()
	ambient.spawn_default_urban_vents = false
	add_child(ambient)
	var vent := ambient.spawn_steam_vent(Vector3.ZERO)
	_check(vent != null and vent.draw_pass_1 is QuadMesh, "AmbientVFXRig steam vent uses QuadMesh")
	if vent != null and vent.draw_pass_1 is QuadMesh:
		var steam_quad := vent.draw_pass_1 as QuadMesh
		_verify_puff_material(steam_quad.material, "AmbientVFXRig/UrbanSteamVent", false)
		if steam_quad.material is StandardMaterial3D:
			_verify_soft_radial_texture((steam_quad.material as StandardMaterial3D).albedo_texture, "AmbientVFXRig._get_steam_tex")
	ambient.queue_free()


func _collect_materials(root: Node) -> Dictionary:
	var found: Dictionary = {}
	if not is_instance_valid(root):
		return found
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var surf_count := mi.mesh.get_surface_count() if mi.mesh != null else 0
		for s in surf_count:
			var mat := mi.get_active_material(s)
			if mat == null:
				continue
			var key := mat.resource_name if mat.resource_name != "" else "%s:s%d" % [mi.name, s]
			found[key] = mat
	return found


## Regression guard: other vehicles are not in MATERIAL_FIXES
func _audit_others() -> void:
	_check(not VehicleVisuals.MATERIAL_FIXES.has("res://assets/vehicles/cars/mclaren_f1_1993/body.glb"), "mclaren_f1_1993 unaffected by MATERIAL_FIXES")
	_check(not VehicleVisuals.MATERIAL_FIXES.has("res://assets/vehicles/cars/bmw_m3_e30/body.glb"), "bmw_m3_e30 unaffected by MATERIAL_FIXES")


func _audit_r8_materials() -> void:
	if NeedArt.skip_part("r8_glare_smoke_audit", "28 checks of the R8's glass, chrome, paint and badges", str(VehicleVisuals.load_vehicle_entry("audi_r8_v10")["body_glb"])):
		return
	var car := VehicleSpawner.spawn(self, "audi_r8_v10", Vector3(0.0, 1.0, 0.0), 0.0) as CarVehicle
	_check(car != null, "audi_r8_v10 spawns")
	if car == null:
		return
	await get_tree().physics_frame

	var mats := _collect_materials(car._visual)
	_check(not mats.is_empty(), "audi_r8_v10 exposes active materials")

	# 1. Rear engine glass & taillight covers (Clear Glass)
	var cg := mats.get("Clear Glass") as BaseMaterial3D
	_check(cg != null, "audi_r8_v10 has Clear Glass material")
	if cg != null:
		_check(cg.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "Clear Glass is TRANSPARENCY_ALPHA (not opaque white)")
		_check(cg.albedo_color.a <= 0.35, "Clear Glass alpha=%.2f <= 0.35" % cg.albedo_color.a)
		_check(cg.albedo_color.get_luminance() <= 0.15, "Clear Glass luminance=%.3f <= 0.15" % cg.albedo_color.get_luminance())
		_check(cg.metallic <= 0.05, "Clear Glass metallic=%.2f <= 0.05" % cg.metallic)

	# 2. Inner rear bulkhead glass (Clear Glass. Rough)
	var cgr := mats.get("Clear Glass. Rough") as BaseMaterial3D
	_check(cgr != null, "audi_r8_v10 has Clear Glass. Rough material")
	if cgr != null:
		_check(cgr.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "Clear Glass. Rough is TRANSPARENCY_ALPHA")
		_check(cgr.albedo_color.a <= 0.50, "Clear Glass. Rough alpha=%.2f <= 0.50" % cgr.albedo_color.a)
		_check(cgr.albedo_color.get_luminance() <= 0.15, "Clear Glass. Rough luminance=%.3f <= 0.15" % cgr.albedo_color.get_luminance())

	# 3. Taillight interior (Red Chrome) & reflector (Taillight Chrome)
	var rc := mats.get("Red Chrome") as BaseMaterial3D
	_check(rc != null, "audi_r8_v10 has Red Chrome material")
	if rc != null:
		_check(rc.albedo_color.r >= 0.35 and rc.albedo_color.g <= 0.08 and rc.albedo_color.b <= 0.08,
			"Red Chrome reads deep red (%s), not white" % str(rc.albedo_color))
	var tc := mats.get("Taillight Chrome") as BaseMaterial3D
	_check(tc != null, "audi_r8_v10 has Taillight Chrome material")
	if tc != null:
		_check(tc.roughness >= 0.20, "Taillight Chrome roughness=%.2f >= 0.20" % tc.roughness)
		_check(tc.albedo_color.get_luminance() <= 0.40, "Taillight Chrome luminance=%.3f <= 0.40" % tc.albedo_color.get_luminance())

	# 4. Side blades & rear wing (Carbon Fiber - Simplified.002)
	var cf := mats.get("Carbon Fiber - Simplified.002") as BaseMaterial3D
	_check(cf != null, "audi_r8_v10 has Carbon Fiber - Simplified.002 material")
	if cf != null:
		_check(cf.albedo_color.get_luminance() <= 0.15, "Carbon Fiber luminance=%.3f <= 0.15 (dark, not white)" % cf.albedo_color.get_luminance())
		_check(cf.metallic <= 0.30, "Carbon Fiber metallic=%.2f <= 0.30" % cf.metallic)
		_check(cf.roughness >= 0.25, "Carbon Fiber roughness=%.2f >= 0.25" % cf.roughness)

	# 5. Body paint (Car Paint) — stock & custom repainted
	var cp := mats.get("Car Paint") as BaseMaterial3D
	_check(cp != null, "audi_r8_v10 has Car Paint material")
	if cp != null:
		_check(cp.metallic <= 0.35, "Car Paint stock metallic=%.2f <= 0.35 (not 1.0 mirror)" % cp.metallic)
		_check(cp.roughness >= 0.28, "Car Paint stock roughness=%.2f >= 0.28" % cp.roughness)
		_check(cp.albedo_color.get_luminance() <= 0.50, "Car Paint stock luminance=%.3f <= 0.50" % cp.albedo_color.get_luminance())

	CarSpecAndModHelper.paint_car(car, 0xd5d7d8)
	var mats_painted := _collect_materials(car._visual)
	var cp_painted := mats_painted.get("Car Paint") as BaseMaterial3D
	_check(cp_painted != null and cp_painted.metallic <= 0.35, "Car Paint keeps metallic <= 0.35 after custom repaint")

	# 6. Front DRL (White Emission) & Badges / Number Plate fallback
	var we := mats.get("White Emission") as BaseMaterial3D
	_check(we != null, "audi_r8_v10 has White Emission material")
	if we != null:
		_check(we.emission_energy_multiplier <= 1.5, "White Emission energy=%.2f <= 1.5" % we.emission_energy_multiplier)
	var has_badges := mats.has("own_badges")
	if not has_badges and is_instance_valid(car._visual):
		for mi: MeshInstance3D in car._visual.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					if mi.mesh.surface_get_name(s) == "own_badges":
						has_badges = true
						break
	_check(has_badges, "audi_r8_v10 retains VehicleBadges own_badges")
	if mats.has("Number Plate"):
		var np := mats.get("Number Plate") as BaseMaterial3D
		_check(np != null and np.albedo_color.get_luminance() <= 0.65 and np.roughness >= 0.60, "Number Plate fallback toned")

	print("[GFX007] audi_r8_v10 mats=%d clear_glass_a=%.2f car_paint_metal=%.2f" % [
		mats.size(),
		cg.albedo_color.a if cg != null else -1.0,
		cp.metallic if cp != null else -1.0,
	])

	car.queue_free()
	await get_tree().physics_frame


func _ready() -> void:
	_audit_wheel_and_world_smoke_vfx()
	await _audit_r8_materials()
	_audit_others()

	_check(_checks > 0, "audit executed at least one assertion")
	print(
		"PASS r8_glare_smoke_audit: %d checks" % _checks
		if _failures == 0
		else "FAIL r8_glare_smoke_audit: %d of %d" % [_failures, _checks]
	)
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)
