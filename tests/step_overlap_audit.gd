extends Node3D
## Audits Step 3/4 rural & harbor dressing colliders against district building footprints,
## between separate Step child groups, and against VegetationBiomes Highlands clearings.

const STEP_NAMES: Array[String] = ["Step3_Highlands", "Step3_AirfieldRural", "Step4_HarborIndustrial", "Step5_NpcActivities", "Step10_HiddenLocations"]
const NeedArt := preload("res://tests/need_art.gd")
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
	if not NeedArt.skip_part("step_overlap_audit", "1 check of the container yard's cargo", "res://assets/props_world/step4/cargo_tarp_stack_2.glb"):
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
	var sites := world.find_child("Step10_HiddenLocations", true, false)
	var scatter := world.find_child("_Vegetation", true, false) as VegetationScatter
	var discs := scatter.clearings
	_check(discs.size() == Step10HiddenLocations.CLEARINGS.size(), "all site clearings resolved")
	var trunks := PackedVector2Array()
	for body: Node in get_tree().get_nodes_in_group(&"tree_trunks"):
		if world.is_ancestor_of(body):
			for shape: Node in body.get_children():
				if shape is CollisionShape3D:
					var point := (shape as CollisionShape3D).global_position
					trunks.append(Vector2(point.x, point.z))
	_check(not trunks.is_empty() and not scatter.records.is_empty(), "placed vegetation present")
	for cl: Dictionary in discs:
		var site := sites.get_node(str(cl["name"])) as Node3D
		var actual := Vector2(site.global_position.x, site.global_position.z)
		var radius_sq := pow(float(cl["r"]), 2)
		var hits := 0
		for trunk: Vector2 in trunks:
			if actual.distance_squared_to(trunk) < radius_sq:
				print("TRUNK ", trunk)
				hits += 1
		for record: Dictionary in scatter.records:
			var p := (record["tf"] as Transform3D).origin
			if actual.distance_squared_to(Vector2(p.x, p.z)) < radius_sq:
				hits += 1
		print("SITE %s actual=%s conflicts=%d" % [cl["name"], actual, hits])
		_check(actual.is_equal_approx(cl["pos"]) and hits == 0, "%s has a clear final site" % cl["name"])
	_check(VegetationBiomes.is_clear_of_step10(0.0, 0.0, 0.0), "downtown origin should not be inside Step 10 clearing")

	# Check 4: HighlandsWoodenBridge continuous walkable/drivable crossing profile (no hole, no step > 0.26 m).
	var bridge := world.find_child("HighlandsWoodenBridge", true, false) as Node3D
	_check(bridge != null, "HighlandsWoodenBridge not found")
	if bridge != null:
		var space := get_world_3d().direct_space_state
		var max_step := 0.0
		var worst_step_z := 0.0
		var holes := ""
		var misses := 0
		for lx: float in [-1.0, 0.0, 1.0]:
			var prev_y := NAN
			for i in range(-64, 65): # z from -16.0 to +16.0 in 0.25 m steps
				var lz := float(i) * 0.25
				var wp := bridge.global_transform * Vector3(lx, 0.0, lz)
				var q := PhysicsRayQueryParameters3D.create(
					Vector3(wp.x, bridge.global_position.y + 4.0, wp.z),
					Vector3(wp.x, bridge.global_position.y - 6.0, wp.z),
					PhysicsLayers.TERRAIN | PhysicsLayers.STATIC
				)
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					misses += 1
					continue
				var hy: float = (hit["position"] as Vector3).y
				if absf(lz) <= 10.0 and hy < bridge.global_position.y - 0.90:
					holes += "(x=%.1f,z=%.2f,dy=%.2f) " % [lx, lz, hy - bridge.global_position.y]
				if not is_nan(prev_y):
					var step := absf(hy - prev_y)
					if step > max_step:
						max_step = step
						worst_step_z = lz
				prev_y = hy
		_check(misses == 0, "HighlandsWoodenBridge crossing had %d ray misses" % misses)
		_check(holes.is_empty(), "HighlandsWoodenBridge has holes in deck/abutments/ramps: " + holes)
		_check(max_step <= 0.26, "HighlandsWoodenBridge max step %.3f m > 0.26 m at z=%.2f" % [max_step, worst_step_z])

		# Under-bridge bike corridor check along the dry creek bed (local X in -8..+8, Z in -1.4..+1.4):
		# creek floor >= 2.9 m below bridge stringers (y + 0.16) and 0 solid hits in [floor+0.35 .. floor+2.55].
		var min_headroom := INF
		var bike_blocked := 0
		for xi in range(-16, 17, 2):
			var lx := float(xi) * 0.5
			var wob := sin(lx * 0.11) * 2.2
			for lz_off: float in [-1.1, 0.0, 1.1]:
				var lz := clampf(wob * 0.35 + lz_off, -1.8, 1.8)
				var wp_low := bridge.global_transform * Vector3(lx, -0.35, lz)
				var q_floor := PhysicsRayQueryParameters3D.create(
					Vector3(wp_low.x, bridge.global_position.y - 0.35, wp_low.z),
					Vector3(wp_low.x, bridge.global_position.y - 8.0, wp_low.z),
					PhysicsLayers.TERRAIN | PhysicsLayers.STATIC
				)
				var fh := space.intersect_ray(q_floor)
				if fh.is_empty():
					continue
				var fy: float = (fh["position"] as Vector3).y
				if absf(lx) <= 1.8:
					min_headroom = minf(min_headroom, (bridge.global_position.y + 0.16) - fy)
				var q_up := PhysicsRayQueryParameters3D.create(
					Vector3(wp_low.x, fy + 0.35, wp_low.z),
					Vector3(wp_low.x, fy + 2.55, wp_low.z),
					PhysicsLayers.TERRAIN | PhysicsLayers.STATIC
				)
				if not space.intersect_ray(q_up).is_empty():
					bike_blocked += 1
		_check(min_headroom >= 2.85, "HighlandsWoodenBridge under-bridge bike headroom %.2f m < 2.85 m" % min_headroom)
		_check(bike_blocked == 0, "HighlandsWoodenBridge bike creek corridor blocked at %d samples" % bike_blocked)

	# Check 5: AbandonedTunnel interior is carved clear of terrain and walkable to z = -28 m,
	# AND covered overhead by a solid walkable green terrain hill cap.
	var tunnel := world.find_child("AbandonedTunnel", true, false) as Node3D
	_check(tunnel != null, "AbandonedTunnel not found")
	if tunnel != null:
		var space := get_world_3d().direct_space_state
		var terr := world.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
		var max_terr_over := -INF
		var worst_t_z := 0.0
		var max_t_step := 0.0
		var prev_ty := NAN
		var t_misses := 0
		for i in range(-112, 65): # z from -28.0 to +16.0 in 0.25 m steps along open right lane (x=+1.8)
			var lz := float(i) * 0.25
			var wp := tunnel.global_transform * Vector3(1.8, 0.0, lz)
			if terr != null and lz <= -1.0 and lz >= -28.0:
				var over := terr.drawn_height(wp.x, wp.z) - tunnel.global_position.y
				if over > max_terr_over:
					max_terr_over = over
					worst_t_z = lz
			var q := PhysicsRayQueryParameters3D.create(
				Vector3(wp.x, tunnel.global_position.y + 3.5, wp.z),
				Vector3(wp.x, tunnel.global_position.y - 4.0, wp.z),
				PhysicsLayers.TERRAIN | PhysicsLayers.STATIC
			)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				t_misses += 1
				continue
			var hy: float = (hit["position"] as Vector3).y
			if not is_nan(prev_ty):
				max_t_step = maxf(max_t_step, absf(hy - prev_ty))
			prev_ty = hy
		_check(t_misses == 0, "AbandonedTunnel walk path had %d ray misses" % t_misses)
		_check(max_terr_over <= 0.15, "AbandonedTunnel hill pokes %.2f m over floor at z=%.2f" % [max_terr_over, worst_t_z])
		_check(max_t_step <= 0.26, "AbandonedTunnel floor max step %.3f m > 0.26 m" % max_t_step)
		var cap_hits := 0
		for cz_m: float in [-10.0, -16.0, -24.0]:
			var cwp := tunnel.global_transform * Vector3(0.0, 0.0, cz_m)
			var cq := PhysicsRayQueryParameters3D.create(
				Vector3(cwp.x, tunnel.global_position.y + 16.0, cwp.z),
				Vector3(cwp.x, tunnel.global_position.y + 4.5, cwp.z),
				PhysicsLayers.TERRAIN | PhysicsLayers.STATIC
			)
			if not space.intersect_ray(cq).is_empty():
				cap_hits += 1
		_check(cap_hits == 3, "AbandonedTunnel green hill cap missing solid top collider (%d/3)" % cap_hits)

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
