extends Node
## Roadside stop looks from the PC look review (2026-12-22):
## - Crossroads Service Bay (a pit stop) showed a near-black wall: its corrugated walls were 55%
##   metal, which at dusk reflects a dim sky instead of showing their paint.
## - Salt-Spray Auto Wash read as a blank white box from the south, and its sign was hard to
##   read: the one sign faced one side only.

var _failures := 0
var _checks := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("Assertion failed: roadside_look_audit: " + msg)


func _stop(kind: int, p_name: String) -> HeroRoadsideStop:
	var s := HeroRoadsideStop.new()
	s.configure("audit_%d" % kind, p_name, kind, Color(0.2, 0.9, 1.0))
	add_child(s)
	return s


func _ready() -> void:
	var pit := _stop(HeroRoadsideStop.StopKind.PIT_STOP, "Crossroads Service Bay")
	var wash := _stop(HeroRoadsideStop.StopKind.CAR_WASH, "Salt-Spray Auto Wash")
	for i in 5:
		await get_tree().process_frame
	var worst_metal := 0.0
	var walls := 0
	for n in pit.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var bb := mi.get_aabb()
		if mi.mesh == null or bb.size.y < 4.0:
			continue
		walls += 1
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as BaseMaterial3D
			if m != null:
				worst_metal = maxf(worst_metal, m.metallic)
	_check(walls >= 3, "the pit stop has its walls (%d)" % walls)
	_check(worst_metal <= 0.2, "pit stop walls are painted, not bare metal (metallic %.2f)" % worst_metal)
	# The metal photo is dark green on average, so a paint colour on top of it stayed near black.
	var photo := 0
	var darkest := 1.0
	for n in pit.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.get_aabb().size.y < 4.0:
			continue
		var m := mi.get_active_material(0) as BaseMaterial3D
		if m != null:
			if m.albedo_texture != null and m.albedo_texture.resource_path.contains("metal_corrugated"):
				photo += 1
			darkest = minf(darkest, m.albedo_color.get_luminance())
	_check(photo == 0, "pit stop walls don't carry the dark green metal photo (%d do)" % photo)
	_check(darkest > 0.5, "pit stop walls are a light paint colour (luminance %.2f)" % darkest)

	var front := 0
	var back := 0
	var named := false
	for n in wash.find_children("*", "Label3D", true, false):
		var l := n as Label3D
		var facing := Basis(Vector3.UP, l.rotation.y) * Vector3.BACK # a Label3D reads from +Z
		if l.position.z > 3.0 and facing.z > 0.9:
			front += 1
		if l.position.z < -3.0 and facing.z < -0.9:
			back += 1
		named = named or l.text.contains("SALT-SPRAY")
	_check(front >= 1 and back >= 1, "the car wash has a sign on both long sides (front %d, back %d)" % [front, back])
	_check(named, "the car wash's own name is on a sign")
	var stripes := 0
	for n in wash.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var m := mi.get_active_material(0) as BaseMaterial3D
		var bb := mi.get_aabb()
		if m != null and m.emission_enabled and bb.size.x > 10.0 and bb.size.y < 1.0 and absf(mi.position.y - 2.5) < 1.5:
			stripes += 1
	_check(stripes >= 2, "the car wash's long walls carry a coloured band, not bare white (%d)" % stripes)
	print("%s roadside_look_audit: %s" % ["PASS" if _failures == 0 else "FAIL",
			"%d checks" % _checks if _failures == 0 else "%d of %d checks failed" % [_failures, _checks]])
	get_tree().quit(1 if _failures > 0 else 0)
