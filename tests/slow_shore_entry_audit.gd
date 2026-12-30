extends Node3D
## Exercise the production Crossing sampler independently of wheel spray.
## Ring reach and opacity are material/mesh measurements, not rendered glare.
const DT := 1.0 / 60.0
var checks := 0
var failures := 0

func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("WATER005 " + msg)

func _ready() -> void:
	var paused := GameSession.paused
	GameSession.paused = false
	_run_entry(1.5, true)
	_run_entry(30.0, false)
	GameSession.paused = paused
	_check(checks == 20, "ten checks per entry")
	if failures == 0:
		print("PASS slow_shore_entry_audit: %d checks" % checks)
	else:
		print("FAIL slow_shore_entry_audit: %d of %d" % [failures, checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if failures else 0)

func _effects(root: Node3D) -> Array[VehicleSplash]:
	var hits: Array[VehicleSplash] = []
	for child in root.get_children():
		if child is VehicleSplash:
			hits.append(child)
	return hits

func _run_entry(speed: float, slow: bool) -> void:
	var root := Node3D.new()
	add_child(root)
	var body := Node3D.new()
	root.add_child(body)
	var cross := VehicleSplash.Crossing.new()
	var velocity := Vector3.FORWARD * speed
	var label := "walk " if slow else "fast "
	for tick in 20:
		body.position += velocity * DT
		cross.sample(body, -0.3, velocity, DT)
	_check(_effects(root).is_empty(), label + "dry approach")
	cross.sample(body, 0.02, velocity, DT)
	var hits := _effects(root)
	_check(hits.size() == 1, label + "one impact")
	if hits.size() != 1:
		root.queue_free()
		return
	var fx := hits[0]
	for tick in 90:
		body.position += velocity * DT
		cross.sample(body, -0.15 if tick % 10 < 3 else 0.04, velocity, DT)
	_check(_effects(root).size() == 1, label + "shallow oscillations do not retrigger")
	_check(is_equal_approx(fx.power, 0.1 if slow else 0.7), label + "scaled power")
	var sprays := 0
	for child in fx.get_children():
		if child is GPUParticles3D and child.one_shot:
			sprays += 1
	_check(sprays == (1 if slow else 2), label + "spray bursts")
	var mat := fx._ring.material_override as StandardMaterial3D
	var plane := fx._ring.mesh as PlaneMesh
	var foam := mat.albedo_texture as GradientTexture2D
	var peak_tex := 0.0
	for color in foam.gradient.colors:
		peak_tex = maxf(peak_tex, color.a * color.get_luminance())
	var reach := 0.0
	var peak := 0.0
	var alpha_start := mat.albedo_color.a
	for i in 101:
		fx._expand(float(i) / 100.0)
		var tint := mat.albedo_color
		peak = maxf(peak, tint.get_luminance() * tint.a * peak_tex)
		reach = maxf(reach, fx._ring.scale.x * plane.size.x * 0.5)
	print("WATER005 ", label, " power=", fx.power, " radius=", reach, " alpha=", alpha_start, " weighted foam=", peak, " sprays=", sprays)
	_check(peak > 0.01 and (peak <= 0.30 if slow else absf(peak - 0.695) < 0.01), label + "weighted foam brightness")
	_check(reach > 0.5 and (reach <= 2.25 if slow else is_equal_approx(reach, 5.95)), label + "ring radius")
	_check(alpha_start > 0.0 and (alpha_start <= 0.32 if slow else is_equal_approx(alpha_start, 0.75)), label + "initial alpha")
	_check(is_zero_approx(mat.albedo_color.a), label + "foam fades fully")
	fx._process(1.66)
	_check(fx.is_queued_for_deletion(), label + "expired")
	root.queue_free()
