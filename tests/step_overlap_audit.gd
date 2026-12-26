extends Node3D
## Audits Step 3/4 rural & harbor dressing colliders against district building footprints,
## between separate Step child groups, and against VegetationBiomes Highlands clearings.

const STEP_NAMES: Array[String] = ["Step3_Highlands", "Step3_AirfieldRural", "Step4_HarborIndustrial", "Step5_NpcActivities", "Step10_HiddenLocations"]
const MAX_PEN := 0.3

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var world := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 25:
		await get_tree().physics_frame

	# 1. Collect solid StaticBody3D BoxShape3D colliders under Step3/4/5 roots.
	var solids: Array[Dictionary] = []
	var groups_seen: Dictionary = {}
	for step_name: String in STEP_NAMES:
		var roots := world.find_children(step_name, "Node3D", true, false)
		_check(not roots.is_empty(), step_name + " is not in the world")
		for r_node: Node in roots:
			var root := r_node as Node3D
			if root != null:
				_collect_colliders(root, root, solids, groups_seen)
	_check(solids.size() > 0, "no Step 3/4 StaticBody3D box colliders found")
	for req_grp: String in ["Step4_HarborIndustrial/FuelStorageYard", "Step4_HarborIndustrial/WarehouseStep4"]:
		_check(groups_seen.has(req_grp), req_grp + " collider group missing")
	if ResourceLoader.exists("res://assets/props_world/step4/cargo_tarp_stack_2.glb"):
		_check(groups_seen.has("Step4_HarborIndustrial/ContainerYardStep4"), "Step4_HarborIndustrial/ContainerYardStep4 collider group missing")
	for s10_grp: String in [
		"Step10_HiddenLocations/AbandonedTunnel",
		"Step10_HiddenLocations/ShipwreckHideout",
		"Step10_HiddenLocations/LakesideExterior",
		"Step10_HiddenLocations/RestoredBarn",
	]:
		_check(groups_seen.has(s10_grp), s10_grp + " collider group missing")
	_check(world.find_child("Step6_RoadDressing", true, false) != null, "Step6_RoadDressing is not in the world")

	# Check 1: no Step 3/4 collider overlaps any chunk.building_rects footprint by > 0.3 m.
	var rects: Array[Dictionary] = []
	for c: Node in world.find_children("*", "DistrictChunk3D", true, false):
		var chunk := c as DistrictChunk3D
		var origin_xz := Vector2(chunk.global_position.x, chunk.global_position.z)
		for r: Rect2 in chunk.building_rects:
			rects.append({"rect": Rect2(r.position + origin_xz, r.size), "what": chunk.name})
	_check(rects.size() > 0, "no DistrictChunk3D.building_rects found")

	var bldg_hits := ""
	for s: Dictionary in solids:
		var cs := s["cs"] as CollisionShape3D
		var aabb := s["aabb"] as AABB
		var xz := Rect2(aabb.position.x, aabb.position.z, aabb.size.x, aabb.size.z)
		for r: Dictionary in rects:
			var rr := r["rect"] as Rect2
			var inter := rr.intersection(xz)
			if inter.has_area() and minf(inter.size.x, inter.size.y) > MAX_PEN and _box_overlaps_rect_xz(cs, rr, MAX_PEN):
				bldg_hits += "%s inside %s (%.1fx%.1fm); " % [s["label"], r["what"], inter.size.x, inter.size.y]
	_check(bldg_hits.is_empty(), "step colliders overlap building_rects: " + bldg_hits)

	# Check 2: collider groups from different Step child groups do not intersect.
	var grp_hits := ""
	for i in solids.size():
		var si := solids[i]
		var ai := si["aabb"] as AABB
		var ci := si["cs"] as CollisionShape3D
		for j in range(i + 1, solids.size()):
			var sj := solids[j]
			if si["group"] == sj["group"]:
				continue
			var ov := ai.intersection(sj["aabb"] as AABB)
			if ov.size.x > MAX_PEN and ov.size.y > MAX_PEN and ov.size.z > MAX_PEN:
				if _obb_intersects_obb(ci, sj["cs"] as CollisionShape3D, MAX_PEN):
					grp_hits += "%s vs %s (%s); " % [si["label"], sj["label"], ov.size.snapped(Vector3.ONE * 0.1)]
	_check(grp_hits.is_empty(), "different Step collider groups intersect: " + grp_hits)

	# Check 3: VegetationBiomes Highlands structure clearings.
	_check(not VegetationBiomes._is_clear_of_highlands_structures(-635.0, -585.0, 0.0), "barn center (-635, -585) should be cleared")
	_check(not VegetationBiomes._is_clear_of_highlands_structures(-645.0, -600.0, 0.0), "shed center (-645, -600) should be cleared")
	_check(not VegetationBiomes._is_clear_of_highlands_structures(-620.0, -570.0, 0.0), "bridge center (-620, -570) should be cleared")
	_check(not VegetationBiomes._is_clear_of_highlands_structures(-432.0, -622.0, 0.0), "cabin center (-432, -622) should be cleared")
	_check(not VegetationBiomes._is_clear_of_highlands_structures(-448.0, -444.0, 0.0), "house center (-448, -444) should be cleared")
	_check(VegetationBiomes._is_clear_of_highlands_structures(-615.0, -615.0, 0.0), "old barn spot (-615, -615) should no longer be cleared")
	_check(VegetationBiomes._is_clear_of_highlands_structures(-700.0, -700.0, 0.0), "open highlands (-700, -700) should be clear")
	for cl: Dictionary in Step10HiddenLocations.CLEARINGS:
		var c := cl["pos"] as Vector2
		_check(not VegetationBiomes.is_clear_of_step10(c.x, c.y, 0.0), "Step 10 clearing center %s should be cleared" % str(cl["name"]))
	_check(VegetationBiomes.is_clear_of_step10(0.0, 0.0, 0.0), "downtown origin should not be inside Step 10 clearing")

	print("PASS step_overlap_audit: %d checks" % _checks if _failures == 0 else "FAIL step_overlap_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _collect_colliders(node: Node, step_root: Node3D, out: Array[Dictionary], groups_seen: Dictionary) -> void:
	for ch: Node in node.get_children():
		if ch is CollisionShape3D:
			var cs := ch as CollisionShape3D
			var sb := cs.get_parent() as StaticBody3D
			if sb != null and cs.shape is BoxShape3D and not cs.disabled:
				var grp: Node = sb
				while grp.get_parent() != step_root and grp.get_parent() != null:
					grp = grp.get_parent()
				var group_id := ""
				if grp != step_root and not (grp is StaticBody3D):
					group_id = "%s/%s" % [step_root.name, grp.name]
				else:
					var best_sib := _nearest_visual_group(step_root, sb.position)
					group_id = "%s/%s" % [step_root.name, best_sib] if not best_sib.is_empty() else "%s/@%d" % [step_root.name, sb.get_instance_id()]
				groups_seen[group_id] = true
				out.append({"group": group_id, "label": "%s/%s" % [group_id, sb.name], "cs": cs, "aabb": _shape_aabb(cs)})
		_collect_colliders(ch, step_root, out, groups_seen)


func _nearest_visual_group(step_root: Node3D, local_pos: Vector3) -> String:
	var best_name := ""
	var best_d2 := 8.5 * 8.5
	for sib: Node in step_root.get_children():
		if sib is Node3D and not (sib is StaticBody3D):
			var sn := sib as Node3D
			var d2 := Vector2(sn.position.x - local_pos.x, sn.position.z - local_pos.z).length_squared()
			if d2 < best_d2:
				best_d2 = d2
				best_name = sn.name
	return best_name


func _shape_aabb(cs: CollisionShape3D) -> AABB:
	var box := cs.shape as BoxShape3D
	var out := AABB()
	for i in 8:
		var corner := Vector3(box.size.x * (0.5 if i & 1 else -0.5), box.size.y * (0.5 if i & 2 else -0.5), box.size.z * (0.5 if i & 4 else -0.5))
		var p := cs.global_transform * corner
		out = AABB(p, Vector3.ZERO) if i == 0 else out.expand(p)
	return out


func _box_overlaps_rect_xz(cs: CollisionShape3D, rr: Rect2, min_pen: float) -> bool:
	var box := cs.shape as BoxShape3D
	var b := cs.global_transform.basis
	var axes: Array[Vector2] = [Vector2.RIGHT, Vector2.DOWN]
	for v: Vector3 in [b.x, b.z]:
		var xz := Vector2(v.x, v.z)
		if xz.length_squared() > 1e-4:
			axes.append(xz.normalized())
	var r_corners: Array[Vector2] = [rr.position, Vector2(rr.end.x, rr.position.y), rr.end, Vector2(rr.position.x, rr.end.y)]
	for ax: Vector2 in axes:
		var min_a := INF
		var max_a := -INF
		for i in 8:
			var corner := Vector3(box.size.x * (0.5 if i & 1 else -0.5), box.size.y * (0.5 if i & 2 else -0.5), box.size.z * (0.5 if i & 4 else -0.5))
			var p := cs.global_transform * corner
			var proj := Vector2(p.x, p.z).dot(ax)
			min_a = minf(min_a, proj)
			max_a = maxf(max_a, proj)
		var min_b := INF
		var max_b := -INF
		for rc: Vector2 in r_corners:
			var proj := rc.dot(ax)
			min_b = minf(min_b, proj)
			max_b = maxf(max_b, proj)
		if minf(max_a, max_b) - maxf(min_a, min_b) <= min_pen:
			return false
	return true


func _obb_intersects_obb(ca_node: CollisionShape3D, cb_node: CollisionShape3D, min_pen: float) -> bool:
	var ba := ca_node.global_transform.basis
	var bb := cb_node.global_transform.basis
	var sa := (ca_node.shape as BoxShape3D).size * 0.5
	var sb := (cb_node.shape as BoxShape3D).size * 0.5
	var ua: Array[Vector3] = [ba.x.normalized(), ba.y.normalized(), ba.z.normalized()]
	var ub: Array[Vector3] = [bb.x.normalized(), bb.y.normalized(), bb.z.normalized()]
	var ea := Vector3(sa.x * ba.x.length(), sa.y * ba.y.length(), sa.z * ba.z.length())
	var eb := Vector3(sb.x * bb.x.length(), sb.y * bb.y.length(), sb.z * bb.z.length())
	var d := cb_node.global_transform.origin - ca_node.global_transform.origin
	var axes: Array[Vector3] = [ua[0], ua[1], ua[2], ub[0], ub[1], ub[2]]
	for u0: Vector3 in ua:
		for u1: Vector3 in ub:
			var cr := u0.cross(u1)
			if cr.length_squared() > 1e-6:
				axes.append(cr.normalized())
	for n: Vector3 in axes:
		var ra := ea.x * absf(ua[0].dot(n)) + ea.y * absf(ua[1].dot(n)) + ea.z * absf(ua[2].dot(n))
		var rb := eb.x * absf(ub[0].dot(n)) + eb.y * absf(ub[1].dot(n)) + eb.z * absf(ub[2].dot(n))
		if ra + rb - absf(d.dot(n)) <= min_pen:
			return false
	return true
