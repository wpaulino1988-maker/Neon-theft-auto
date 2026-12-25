extends Node3D
## Animals stand or lie on the ground in a sane pose, also when Low pauses them the moment they
## are placed far away (demo play 2026-12-22: a fox upright on its tail, a floating bear), and
## night has its own background light. The models are only on Will's PC: without them the animal
## checks are skipped.

const GROUND_TOLERANCE_M := 0.10
## Species -> the tallest a sane pose gets (m).
const SPECIES := {
	"wildlife_fox": 0.7, "wildlife_bear_animated": 1.2, "wildlife_elk_animated": 1.8, "wildlife_deer": 1.4,
	"wildlife_cat_stylized": 0.8, "wildlife_chicken_rigged": 0.6, "wildlife_duck_animated": 0.6, "crab": 0.4, "frog": 0.4,
	"cow": 1.8, "sheep": 1.2, "pug": 0.65,
}

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var atmo := WorldAtmosphere.new()
	add_child(atmo)
	atmo.set_process(false)
	atmo.apply_state(12.0, "clear")
	var env := atmo.get_world_environment().environment
	_check(is_equal_approx(env.ambient_light_sky_contribution, 1.0), "by day the background light is the sky's alone, as before")
	atmo.apply_state(22.5, "clear")
	# With the sky giving all of it, Godot ignores ambient_light_energy and a night sky is black.
	_check(env.ambient_light_sky_contribution < 0.9 and env.ambient_light_energy > 0.5, "night has a background light of its own (%.2f, %.2f)" % [env.ambient_light_sky_contribution, env.ambient_light_energy])

	var wm := WildlifeManager.new()
	add_child(wm)
	wm.set_process(false)
	var skipped := 0
	for species: String in SPECIES:
		if not FileAccess.file_exists(WildlifeManager._scene_path(species)): # its .import file alone is no model
			skipped += 1
			continue
		var a := wm._create_animal(species) as Node3D
		add_child(a)
		wm._on_animal_acquire(a)
		wm._set_animal_anim_paused(a, true)
		await _check_pose(a, species, "paused at once")
		wm._set_animal_anim_paused(a, false)
		var ap := a.get_meta("_cached_ap") as AnimationPlayer
		var clip := str(a.get_meta("_default_anim", ""))
		for i in 8:
			ap.play(clip)
			ap.seek(ap.get_animation(clip).length * float(i) / 8.0, true)
			await _check_pose(a, species, "at %d/8 of its clip" % i)
		a.queue_free()
	_check(skipped == 0 or skipped == SPECIES.size(), "%d of %d animal models are missing" % [skipped, SPECIES.size()])
	print("%s wildlife_pose_audit: %d checks, %d failed, %d species skipped (no model)" % ["PASS" if _failures == 0 else "FAIL", _checks, _failures, skipped])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _check_pose(a: Node3D, species: String, when: String) -> void:
	await get_tree().process_frame
	var y := _height_range(a)
	_check(absf(y.x) <= GROUND_TOLERANCE_M and y.y <= float(SPECIES[species]), "%s %s: from %.2f to %.2f m above the ground" % [species, when, y.x, y.y])


## Lowest and highest skinned vertex as posed now (every third vertex).
func _height_range(a: Node3D) -> Vector2:
	var low := INF
	var high := -INF
	for n: Node in a.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		var binds: Array[Transform3D] = []
		if mi.skin != null and skel != null:
			for i in mi.skin.get_bind_count():
				var bone_name := mi.skin.get_bind_name(i)
				var bone := skel.find_bone(bone_name) if bone_name != &"" else mi.skin.get_bind_bone(i)
				binds.append(skel.global_transform * skel.get_bone_global_pose(bone) * mi.skin.get_bind_pose(i))
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones := PackedInt32Array()
			var weights := PackedFloat32Array()
			if not binds.is_empty() and arrays[Mesh.ARRAY_BONES] != null:
				bones = arrays[Mesh.ARRAY_BONES]
				weights = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / verts.size() if verts.size() > 0 else 0
			for v in range(0, verts.size(), 3):
				var p := mi.global_transform * verts[v] if per == 0 else Vector3.ZERO
				for k in per:
					var w := weights[v * per + k]
					if w > 0.0:
						p += (binds[bones[v * per + k]] * verts[v]) * w
				low = minf(low, p.y - a.global_position.y)
				high = maxf(high, p.y - a.global_position.y)
	return Vector2(low, high)
