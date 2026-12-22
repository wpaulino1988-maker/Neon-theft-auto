extends Node
## Roadside stop lots and driveways (road plan 2026-12-22, Task 2): each driveway meets its road
## at the road's own height, never stands above the asphalt, climbs at most 12% along its centre
## line, and each stop sits on dry ground off the road, within reach of it.

const MEET_BELOW := 0.2   # the mouth may start this far under the asphalt (sunk 0.1 m on purpose)
const MEET_ABOVE := 0.05  # and never sit above it
const ABOVE_TOL := 0.05
const MAX_SLOPE := 0.12
const DRY_Y := 0.70
const REACH_M := 60.0

var _checks := 0
var _failures := 0
var _space: PhysicsDirectSpaceState3D


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("Assertion failed: roadside_drive_audit: " + msg)


## First hit straight down at p (from 4 m above), skipping `skip`; returns [y, collider].
func _hit(p: Vector3, skip: Array[RID] = []) -> Array:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 4.0, p + Vector3.DOWN * 20.0, PhysicsLayers.WORLD_SOLID)
	q.exclude = skip
	var h := _space.intersect_ray(q)
	return [NAN, null] if h.is_empty() else [(h["position"] as Vector3).y, h["collider"]]


func _is_road(c: Object) -> bool:
	var n := c as Node
	return n != null and (str(n.name) == "RoadCollider" or str(n.name).begins_with("RoadJunction"))


## The PC replay of the moved Lookout gas station (2026-12-22): the forecourt overhung the slope
## with a gap under it, a boulder sat on it and the hillside showed inside the shop.
func _check_lot(world: Node3D, stop: Node3D) -> void:
	var terrain := world.get_node("IslandTerrain3D") as IslandTerrain3D
	var top := stop.global_position.y + 0.12
	var hill := -INF
	for ix in 5:
		for iz in 4:
			var q := stop.global_transform * Vector3(lerpf(-11.5, 11.5, ix / 4.0), 0.0, lerpf(-8.5, 8.5, iz / 3.0))
			hill = maxf(hill, terrain.sample_height(q.x, q.z) - top)
	_check(hill <= 0.0, "%s: the ground rises %.2f m through its forecourt" % [stop.name, hill])
	for edge: Vector3 in [Vector3(12.0, 0, 0), Vector3(-12.0, 0, 0), Vector3(0, 0, 9.0), Vector3(0, 0, -9.0)]:
		var from := stop.global_transform * (edge * (1.0 + 1.0 / edge.length()))
		from.y = top - 0.6 # just under the slab
		var below := _hit(from + Vector3.DOWN * 3.4) # the first solid under that spot, from just above it
		if not is_nan(float(below[0])) and float(below[0]) >= from.y - 0.05:
			continue # the ground reaches the slab here
		var to := stop.global_position
		to.y = from.y
		var h := _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD_SOLID))
		# Within 1.3 m something solid closes the space under the slab: its plinth or the ground.
		var closed := not h.is_empty() and (h["position"] as Vector3).distance_to(from) < 1.3
		_check(closed, "%s: open gap under the forecourt edge at %s (ray hit %s)" % [stop.name, str(from.snapped(Vector3.ONE * 0.1)), str(h.get("collider"))])
	var biome := world.get_node_or_null("_WorldBiome")
	var on_lot := 0
	if biome != null:
		for cell: Variant in (biome.get("_solids") as Dictionary).keys():
			for it: Array in biome.get("_solids")[cell]:
				var local := stop.global_transform.affine_inverse() * (it[1] as Transform3D).origin
				if absf(local.x) < 12.0 and absf(local.z) < 9.0:
					on_lot += 1
	_check(on_lot == 0, "%s: %d trees or boulders stand on its forecourt" % [stop.name, on_lot])


func _ready() -> void:
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate() as Node3D
	add_child(world)
	for i in 12:
		await get_tree().physics_frame
	_space = world.get_world_3d().direct_space_state
	var drives := world.get_node("_RoadsideDriveways").get_children()
	_check(drives.size() == 16, "expected 16 driveways, found %d" % drives.size())
	for d in drives:
		var body := d as StaticBody3D
		_check(body != null and body.has_meta(&"drive_mouth") and body.has_meta(&"drive_lot"), "%s has no mouth/lot corners" % d.name)
		if body == null or not body.has_meta(&"drive_mouth"):
			continue
		var mouth: PackedVector3Array = body.get_meta(&"drive_mouth")
		var lot: PackedVector3Array = body.get_meta(&"drive_lot")
		var skip: Array[RID] = [body.get_rid()]
		var where := str((mouth[0] + mouth[1]) * 0.5)
		# 1 meets the road: each mouth corner lies on the road, at most MEET_BELOW under it.
		for c in mouth:
			var r := _hit(c, skip)
			var off := float(r[0]) - c.y
			_check(_is_road(r[1]) and off <= MEET_BELOW and off >= -MEET_ABOVE,
					"driveway at %s: mouth corner %s is %.2f m off the road (%s)" % [where, str(c.snapped(Vector3.ONE * 0.01)), float(r[0]) - c.y, str(r[1])])
		# 2 never above the asphalt: where the driveway overlaps the carriageway (its first
		# DRIVE_EDGE_INSET_M), its top is no higher than the road. Past the asphalt edge it rides
		# over the falling shoulder as a ramp, which is meant.
		var worst := 0.0
		var fwd := ((lot[0] + lot[1]) * 0.5 - (mouth[0] + mouth[1]) * 0.5) * Vector3(1, 0, 1)
		fwd = fwd.normalized()
		for i in 9:
			for k: float in [0.02, 0.15, 0.25]:
				var p := mouth[0].lerp(mouth[1], i / 8.0) + fwd * k
				var top := _hit(p)
				if top[1] != body:
					continue
				var under := _hit(p, skip)
				if _is_road(under[1]):
					worst = maxf(worst, float(top[0]) - float(under[0]))
		_check(worst <= ABOVE_TOL, "driveway at %s stands %.2f m above the road" % [where, worst])
		# 3 slope along the centre line.
		var a := (mouth[0] + mouth[1]) * 0.5
		var b := (lot[0] + lot[1]) * 0.5
		var run := Vector2(b.x - a.x, b.z - a.z).length()
		var slope := absf(b.y - a.y) / maxf(run, 0.01)
		_check(slope <= MAX_SLOPE, "driveway at %s climbs %.0f%% (limit %.0f%%)" % [where, slope * 100.0, MAX_SLOPE * 100.0])
		print("[DRIVE] %s: run %.1f m, slope %.0f%%, worst above road %.2f m" % [where, run, slope * 100.0, worst])
	# 4 every stop on dry ground, off the road, within reach of its driveway's mouth.
	var mouths: Array[Vector3] = []
	for d in drives:
		if d.has_meta(&"drive_mouth"):
			var m: PackedVector3Array = d.get_meta(&"drive_mouth")
			mouths.append((m[0] + m[1]) * 0.5)
	for s in world.get_node("_RoadsideStops").get_children():
		if not str(s.name).begins_with("Stop_"):
			continue # mesh batches
		var p := (s as Node3D).global_position
		var g := _hit(p + Vector3.UP * 2.0)
		var near := INF
		for m in mouths:
			near = minf(near, Vector2(m.x - p.x, m.z - p.z).length())
		_check(float(g[0]) >= DRY_Y, "%s stands on wet ground (%.2f)" % [s.name, float(g[0])])
		_check(not WorldRegistry.is_point_on_road(p, 1.0), "%s stands on a road" % s.name)
		_check(near <= REACH_M, "%s is %.0f m from any road" % [s.name, near])
		_check_lot(world, s as Node3D)
	print("%s roadside_drive_audit: %s" % ["PASS" if _failures == 0 else "FAIL",
			"%d checks" % _checks if _failures == 0 else "%d of %d checks failed" % [_failures, _checks]])
	get_tree().quit(1 if _failures > 0 else 0)
