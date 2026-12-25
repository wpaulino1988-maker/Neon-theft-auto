extends Node3D
## A repair puts back the look a vehicle had before it was wrecked. Vehicles built in code keep
## their only colour in material_override, the same slot the black wreck scorch uses.

const REPAINT := 0x22cc44
const EXPECTED_CHECKS := 74
const CHECKS_PER_VEHICLE := 6 # what _audit counts
const CHECKS_PER_REPAINT := 3 # what _audit_repaint counts

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _meshes(v: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n in v.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			out.append(mi)
	return out


func _describe(mat: Material) -> String:
	if mat == null:
		return "no material (white)"
	var sm := mat as BaseMaterial3D
	if sm == null:
		return str(mat.get_instance_id())
	return "%s rough %.2f metal %.2f alpha %d glow %s tex %s" % [
		sm.albedo_color.to_html(), sm.roughness, sm.metallic, sm.transparency,
		sm.emission.to_html() if sm.emission_enabled else "off",
		str(sm.albedo_texture.get_instance_id()) if sm.albedo_texture != null else "none"]


## What each surface is really drawn with. A repair repaints with fresh copies, so this compares
## how the materials look, not which objects they are.
func _look(v: Node3D) -> PackedStringArray:
	var out := PackedStringArray()
	for mi in _meshes(v):
		for s in mi.mesh.get_surface_count():
			out.append("%s: %s" % [mi.name, _describe(mi.get_active_material(s))])
	return out


func _same(v: Node3D, before: PackedStringArray, what: String) -> void:
	var now := _look(v)
	var changed := 0
	var first := ""
	for i in mini(now.size(), before.size()):
		if now[i] != before[i]:
			changed += 1
			if first == "":
				first = "was %s, now %s" % [before[i].get_slice(": ", 1), now[i].get_slice(": ", 1)]
	_check(now.size() == before.size() and changed == 0, "%s: %d of %d surfaces changed (%s)" % [what, changed, before.size(), first])


## How many meshes wear the wreck's black.
func _scorched(v: Node3D) -> int:
	var n := 0
	for mi in _meshes(v):
		if mi.material_override != null and mi.material_override == VehicleSpawner._scorched_mat:
			n += 1
	return n


func _wreck(v: Node3D) -> void:
	v.call("take_damage", 100000.0)


## Six checks: repaired undamaged, scratched, wrecked and wrecked again, and the wreck really is black.
func _audit(v: Node3D, what: String) -> void:
	var before := _look(v)
	_check(not before.is_empty(), what + " has something to look at")
	v.call("repair_full")
	_same(v, before, what + " repaired while undamaged")
	v.call("take_damage", float(v.get("max_hp")) * 0.5)
	v.call("repair_full")
	_same(v, before, what + " repaired while scratched")
	_wreck(v)
	_check(bool(v.get("wrecked")) and _scorched(v) > 0, what + " goes black when wrecked")
	v.call("repair_full")
	_same(v, before, what + " repaired after a wreck")
	_wreck(v)
	_wreck(v) # hits on a wreck change nothing
	v.call("repair_full")
	v.call("repair_full")
	_same(v, before, what + " repaired after a second wreck")


func _add(v: Node3D) -> Node3D:
	add_child(v)
	return v


func _no_art() -> bool:
	return not FileAccess.file_exists(str(VehicleVisuals.load_vehicle_entry("bmw_e34").get("body_glb", "")))


func _ready() -> void:
	var prev_quality: String = SettingsManager.graphics_quality
	SettingsManager.graphics_quality = "medium"
	# Built in code: the colour is only in material_override.
	for id: String in ["speedboat", "jetski", "submarine"]:
		_one(VehicleSpawner.spawn(self, id, Vector3.ZERO), id)
	var plain_car := CarVehicle.new()
	plain_car.model_id = ""
	_one(_add(plain_car), "code-built car")
	var plain_bike := BikeVehicle.new()
	plain_bike.model_id = ""
	_one(_add(plain_bike), "code-built bike")
	# Imported models: the colour is in the mesh, or in a surface override once repainted.
	var with_art: Array[String] = ["sedan", "bike"]
	if _no_art(): # a copy without art: these two would be invisible, and nothing could be compared
		with_art.clear()
		_checks += 2 * CHECKS_PER_VEHICLE + 2 * CHECKS_PER_REPAINT
	for id: String in ["helicopter", "airliner_787", "prop_plane", "boat_old_rowboat"] + with_art:
		_one(VehicleSpawner.spawn(self, id, Vector3.ZERO), id)

	for id: String in with_art:
		_audit_repaint(id)
	_audit_lamps()

	SettingsManager.graphics_quality = prev_quality
	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran" % [_checks + 1, EXPECTED_CHECKS])
	if _failures == 0:
		print("PASS repair_colour_audit: %d checks" % _checks)
	else:
		print("FAIL repair_colour_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _one(v: Node3D, what: String) -> void:
	_audit(v, what)
	v.free()


## New paint survives a wreck, and paint bought while wrecked shows once repaired.
func _audit_repaint(id: String) -> void:
	var paint := {"paint_hex": REPAINT, "apply_paint": true}
	var v := VehicleSpawner.spawn(self, id, Vector3.ZERO)
	v.call("apply_mod_state", paint)
	var painted := _look(v)
	_wreck(v)
	v.call("repair_full")
	_same(v, painted, "repainted %s repaired after a wreck" % id)
	v.free()
	var w := VehicleSpawner.spawn(self, id, Vector3.ZERO)
	_wreck(w)
	w.call("apply_mod_state", paint)
	_check(_scorched(w) > 0, "a wrecked %s stays black when painted" % id)
	w.call("repair_full")
	_same(w, painted, "%s painted while wrecked, then repaired" % id)
	w.free()


## The code-built car's lamps must keep the car's own materials: it dims and lights them by hand.
func _audit_lamps() -> void:
	var car := CarVehicle.new()
	car.model_id = ""
	add_child(car)
	_wreck(car)
	car.repair_full()
	var brake := 0
	var head := 0
	for mi in _meshes(car):
		brake += int(mi.material_override == car._brake_light_mat)
		head += int(mi.material_override == car._headlight_mat)
	_check(brake == 2 and head == 2, "the code-built car keeps its lamps (%d brake, %d head)" % [brake, head])
	car.free()
