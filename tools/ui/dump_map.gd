extends Node
## Writes what the island map picture is drawn from: ground heights, building footprints, roads,
## districts and places, straight out of the running world. Run headless, then bake_map.py.
##   godot --headless --path . res://tools/ui/dump_map.tscn     (MAP_OUT = folder, default user://)

const N := 960
const SPAN := 2400.0


func _ready() -> void:
	var out := OS.get_environment("MAP_OUT") if OS.has_environment("MAP_OUT") else OS.get_user_data_dir()
	var w := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(w)
	for i in 90:
		await get_tree().physics_frame
	var h := PackedFloat32Array()
	h.resize(N * N)
	for j in N:
		for i in N:
			h[j * N + i] = WorldRegistry.get_terrain_height((i + 0.5) / N * SPAN - SPAN * 0.5, (j + 0.5) / N * SPAN - SPAN * 0.5)
	var f := FileAccess.open(out.path_join("map_heights.bin"), FileAccess.WRITE)
	f.store_buffer(h.to_byte_array())
	f.close()
	var boxes: Array = []
	for n: Node in w.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		var b := cs.shape as BoxShape3D
		if b == null or not cs.get_parent() is StaticBody3D or b.size.y < 3.0 or minf(b.size.x, b.size.z) < 3.0 or maxf(b.size.x, b.size.z) > 160.0:
			continue
		var t := cs.global_transform
		boxes.append([t.origin.x, t.origin.y, t.origin.z, b.size.x * t.basis.x.length(), b.size.y, b.size.z * t.basis.z.length(), t.basis.get_euler().y, str(cs.get_parent().name)])
	var roads: Array = []
	for lane: Dictionary in WorldRegistry.road_lanes:
		var pts: Array = []
		for p: Vector3 in lane.get("points", PackedVector3Array()):
			pts.append([snappedf(p.x, 0.1), snappedf(p.z, 0.1)])
		roads.append({"id": str(lane.get("id", "")), "points": pts})
	var ds: Array = []
	for d: Dictionary in WorldRegistry.districts:
		var c: Vector3 = d.get("center", Vector3.ZERO)
		ds.append({"name": d.get("name", ""), "x": c.x, "z": c.z, "r": d.get("radius", 0.0), "color": (d.get("color", Color.WHITE) as Color).to_html(false)})
	var ps: Array = []
	for p: Dictionary in WorldRegistry.pois:
		var c: Vector3 = p.get("pos", Vector3.ZERO)
		ps.append({"id": p.get("id", ""), "name": p.get("name", ""), "x": c.x, "z": c.z, "kind": str(p.get("kind", p.get("type", ""))), "color": (p.get("color", Color.WHITE) as Color).to_html(false)})
	var j := FileAccess.open(out.path_join("map_world.json"), FileAccess.WRITE)
	j.store_string(JSON.stringify({"boxes": boxes, "roads": roads, "districts": ds, "pois": ps}))
	j.close()
	print("MAP_DUMP OK ", out, " boxes=", boxes.size(), " roads=", roads.size(), " places=", ps.size())
	get_tree().quit()
