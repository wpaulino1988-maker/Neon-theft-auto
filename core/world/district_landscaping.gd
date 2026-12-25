class_name DistrictLandscaping
extends RefCounted
## Urban greenery, Marina landscaping, Airfield features, and Highlands features
## extracted from DistrictChunk3D. All RNG draws remain verbatim for seed determinism.


static func build_urban_greenery(chunk: DistrictChunk3D, rng: RandomNumberGenerator, exclusions: Array[Vector3], placed_buildings: Array[Vector3]) -> void:
	# Organic urban trees & shrubs scattered strictly clear of RoadSpline3D corridors,
	# district_descs lanes, Hero POIs, buildings, beaches, and water.
	var target_trees := 22 if chunk.architectural_style in ["suburbs", "estates"] else 16
	var placed_trees := 0
	var is_palm_mix := chunk.architectural_style in ["neon", "civic"]
	for _i in target_trees * 8:
		if placed_trees >= target_trees:
			break
		var ang := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(24.0, chunk.district_radius * 0.78)
		var tx := cos(ang) * r
		var tz := sin(ang) * r
		var tp := Vector3(tx, 0.0, tz)
		if not chunk._is_clear_of_district_lanes(tp, 3.0):
			continue
		if not chunk._is_prop_spot_valid(tp, 3.2, 1.0, exclusions, 26.0):
			continue
		var near_bldg := false
		for pb: Vector3 in placed_buildings:
			if Vector2(tx - pb.x, tz - pb.z).length() < 15.0:
				near_bldg = true
				break
		if near_bldg:
			continue
		var ty := chunk._sample_local_terrain_y(tx, tz)
		var asset := "urban_tree_broadleaf"
		if is_palm_mix and rng.randf() < 0.45:
			asset = "palm_tree_curved" if rng.randf() < 0.5 else "palm_tree_tall"
		elif chunk.architectural_style == "estates" and rng.randf() < 0.35:
			asset = "palm_tree_tall"
		chunk._push_world_prop(asset, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(tx, ty - 0.12, tz)).scaled_local(Vector3.ONE * rng.randf_range(0.88, 1.24)), 280.0)
		if rng.randf() < 0.55:
			var bx := tx + rng.randf_range(-2.8, 2.8)
			var bz := tz + rng.randf_range(-2.8, 2.8)
			var bp := Vector3(bx, 0.0, bz)
			if chunk._is_clear_of_district_lanes(bp, 2.5) and chunk._is_prop_spot_valid(bp, 2.5, 1.0, exclusions, 22.0):
				var by := chunk._sample_local_terrain_y(bx, bz)
				chunk._push_world_prop("coastal_bush", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(bx, by - 0.06, bz)).scaled_local(Vector3.ONE * rng.randf_range(0.75, 1.15)), 130.0)
		placed_trees += 1


static func build_marina_landscaping(chunk: DistrictChunk3D, rng: RandomNumberGenerator, exclusions: Array[Vector3], placed_buildings: Array[Vector3]) -> void:
	var grove_offsets: Array[Vector2] = [
		Vector2(21.0, 21.0),
		Vector2(32.0, 19.0),
		Vector2(19.0, 34.0),
		Vector2(42.0, 32.0),
	]
	for qx: float in [-1.0, 1.0]:
		for qz: float in [-1.0, 1.0]:
			for off: Vector2 in grove_offsets:
				var lx := qx * off.x + rng.randf_range(-2.2, 2.2)
				var lz := qz * off.y + rng.randf_range(-2.2, 2.2)
				if absf(lx) < 15.5 or absf(lz) < 15.5:
					continue
				var lp := Vector3(lx, 0.0, lz)
				if not chunk._is_clear_of_district_lanes(lp, 3.0) or not chunk._is_prop_spot_valid(lp, 3.2, 0.65, exclusions):
					continue
				var near_bldg := false
				for pb: Vector3 in placed_buildings:
					if Vector2(lx - pb.x, lz - pb.z).length() < 15.0:
						near_bldg = true
						break
				if near_bldg:
					continue
				var ly := chunk._sample_local_terrain_y(lx, lz)
				var p_asset := "palm_tree_curved" if rng.randf() < 0.6 else "palm_tree_tall"
				var p_sc := rng.randf_range(0.90, 1.30)
				chunk._push_world_prop(p_asset, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(lx, ly - 0.14, lz)).scaled_local(Vector3.ONE * p_sc), 300.0)
				var bush_n := 1 if rng.randf() < 0.45 else 2
				for _bi in bush_n:
					var bx := lx + rng.randf_range(-3.2, 3.2)
					var bz := lz + rng.randf_range(-3.2, 3.2)
					var bp := Vector3(bx, 0.0, bz)
					if absf(bx) >= 14.8 and absf(bz) >= 14.8 and chunk._is_prop_spot_valid(bp, 2.5, 0.65, exclusions):
						var by := chunk._sample_local_terrain_y(bx, bz)
						chunk._push_world_prop("coastal_bush", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(bx, by - 0.08, bz)).scaled_local(Vector3.ONE * rng.randf_range(0.75, 1.25)), 140.0)
				var tuft_n := 2 + (rng.randi() % 2)
				for _gi in tuft_n:
					var gx := lx + rng.randf_range(-4.5, 4.5)
					var gz := lz + rng.randf_range(-4.5, 4.5)
					var gp := Vector3(gx, 0.0, gz)
					if absf(gx) >= 14.2 and absf(gz) >= 14.2 and chunk._is_prop_spot_valid(gp, 2.5, 0.55, exclusions):
						var gy := chunk._sample_local_terrain_y(gx, gz)
						chunk._push_world_prop("beach_grass_tuft", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(gx, gy - 0.05, gz)).scaled_local(Vector3.ONE * rng.randf_range(1.0, 1.55)), 110.0)
			# Corner boardwalk apron bollard lamps and bench (strictly clear of roads)
			var apron_pos := Vector3(qx * 16.5, 0.0, qz * 16.5)
			if chunk._is_prop_spot_valid(apron_pos, 2.6, 0.65, exclusions):
				var ay := chunk._sample_local_terrain_y(apron_pos.x, apron_pos.z)
				var lamp_a := Vector3(qx * 15.2, ay, qz * 17.8)
				var lamp_b := Vector3(qx * 17.8, ay, qz * 15.2)
				if chunk._is_clear_of_roads(lamp_a, 2.5):
					chunk._push_world_prop("pier_bollard_lamp", Transform3D(Basis.IDENTITY, lamp_a), 150.0)
				if chunk._is_clear_of_roads(lamp_b, 2.5):
					chunk._push_world_prop("pier_bollard_lamp", Transform3D(Basis.IDENTITY, lamp_b), 150.0)
				var bench_yaw := atan2(-qx, -qz)
				chunk._push_world_prop("street_bench", Transform3D(Basis(Vector3.UP, bench_yaw), Vector3(apron_pos.x, ay + 0.04, apron_pos.z)), 140.0)

	# Extra coastal grass tufts, bushes, and boulder accents across Marina corner lots
	var placed_grass := 0
	for _i in 60:
		if placed_grass >= 18:
			break
		var ang := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(22.0, 72.0)
		var gx := cos(ang) * r
		var gz := sin(ang) * r
		var gp := Vector3(gx, 0.0, gz)
		if absf(gx) <= 15.0 or absf(gz) <= 15.0 or not chunk._is_prop_spot_valid(gp, 2.5, 0.55, exclusions):
			continue
		var bad := false
		for pb: Vector3 in placed_buildings:
			if Vector2(gx - pb.x, gz - pb.z).length() <= 14.0:
				bad = true
				break
		if bad:
			continue
		var gy := chunk._sample_local_terrain_y(gx, gz)
		chunk._push_world_prop("beach_grass_tuft", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(gx, gy - 0.05, gz)).scaled_local(Vector3.ONE * rng.randf_range(1.05, 1.65)), 110.0)
		placed_grass += 1

	var placed_bush := 0
	for _i in 40:
		if placed_bush >= 10:
			break
		var ang := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(22.0, 72.0)
		var bx := cos(ang) * r
		var bz := sin(ang) * r
		var bp := Vector3(bx, 0.0, bz)
		if absf(bx) <= 15.0 or absf(bz) <= 15.0 or not chunk._is_prop_spot_valid(bp, 2.5, 0.65, exclusions):
			continue
		var bad := false
		for pb: Vector3 in placed_buildings:
			if Vector2(bx - pb.x, bz - pb.z).length() <= 14.0:
				bad = true
				break
		if bad:
			continue
		var by := chunk._sample_local_terrain_y(bx, bz)
		chunk._push_world_prop("coastal_bush", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(bx, by - 0.08, bz)).scaled_local(Vector3.ONE * rng.randf_range(0.85, 1.35)), 140.0)
		placed_bush += 1

	var placed_rocks := 0
	for _i in 30:
		if placed_rocks >= 6:
			break
		var ang := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(22.0, 72.0)
		var rx := cos(ang) * r
		var rz := sin(ang) * r
		var rp := Vector3(rx, 0.0, rz)
		if absf(rx) <= 15.0 or absf(rz) <= 15.0 or not chunk._is_prop_spot_valid(rp, 3.0, 0.55, exclusions):
			continue
		var bad := false
		for pb: Vector3 in placed_buildings:
			if Vector2(rx - pb.x, rz - pb.z).length() <= 14.0:
				bad = true
				break
		if bad:
			continue
		var ry := chunk._sample_local_terrain_y(rx, rz)
		var rock_asset := "coastal_boulder_a" if placed_rocks % 2 == 0 else "coastal_boulder_b"
		chunk._push_world_prop(rock_asset, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(rx, ry - 0.25, rz)).scaled_local(Vector3.ONE * rng.randf_range(0.55, 0.95)), 200.0)
		placed_rocks += 1


static func build_airfield_features(chunk: DistrictChunk3D, arch: BuildingArchitect, _rng: RandomNumberGenerator, _exclusions: Array[Vector3] = []) -> void:
	# Air Traffic Control Tower
	var atc_pos := Vector3(-85.0, 0.0, -58.0)
	if chunk._is_clear_of_roads(atc_pos, 14.0) and chunk._is_clear_of_airfield(atc_pos, 12.0):
		arch.add_building(atc_pos, 10.0, 10.0, 24.0, "concrete", Color(0.88, 0.90, 0.92), 0.0, false, false)
		arch.add_building(atc_pos + Vector3(0.0, 24.0, 0.0), 13.0, 13.0, 5.0, "glass", Color(0.65, 0.88, 0.96))
	# Secondary cargo hangars (skip or shift clear of south_haul_west road & taxiway)
	var hangar_a := Vector3(75.0, 0.0, -68.0)
	var hangar_a_r := sqrt(14.0 * 14.0 + 11.0 * 11.0)
	if chunk._is_clear_of_roads(hangar_a, hangar_a_r + 4.5) and chunk._is_clear_of_airfield(hangar_a, hangar_a_r + 6.0):
		arch.add_building(hangar_a, 28.0, 22.0, 11.0, "industrial", Color(0.76, 0.80, 0.84))
	var hangar_b := Vector3(115.0, 0.0, -68.0)
	var hangar_b_r := sqrt(12.0 * 12.0 + 10.0 * 10.0)
	if chunk._is_clear_of_roads(hangar_b, hangar_b_r + 4.5) and chunk._is_clear_of_airfield(hangar_b, hangar_b_r + 6.0):
		arch.add_building(hangar_b, 24.0, 20.0, 10.0, "industrial", Color(0.72, 0.76, 0.80))


static func add_pine_cluster(chunk: DistrictChunk3D, center: Vector3, offsets: PackedVector2Array, sample_terrain: bool) -> void:
	for i in offsets.size():
		var off := offsets[i]
		var tx := center.x + off.x
		var tz := center.z + off.y
		var tp := Vector3(tx, 0.0, tz)
		if not chunk._is_clear_of_roads(tp, 3.0) or not chunk._is_clear_of_airfield(tp, 10.0):
			continue
		if not chunk._is_on_dry_land(tp, 0.85):
			continue
		var ty := chunk._sample_local_terrain_y(tx, tz) if sample_terrain else center.y
		var sc := 0.92 + float((i * 17) % 10) * 0.045
		if not VegetationBiomes.covers(chunk.global_position.x + tx, chunk.global_position.z + tz):
			chunk._push_world_prop("alpine_pine_tree", Transform3D(Basis(Vector3.UP, float(i) * 1.9), Vector3(tx, ty, tz)).scaled_local(Vector3.ONE * sc), 310.0)


static func build_highlands_features(chunk: DistrictChunk3D, arch: BuildingArchitect, rng: RandomNumberGenerator, exclusions: Array[Vector3] = []) -> void:
	# Authentic RDR2 alpine pine forest, boulder outcrops, and mountain meadow grass (strictly clear of roads!)
	var wr_h: Node = chunk.get_node_or_null("/root/WorldRegistry") if not Engine.is_editor_hint() else null
	for i in 52:
		var ang := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(26.0, chunk.district_radius * 0.80)
		var tx := cos(ang) * dist
		var tz := sin(ang) * dist
		var tp := Vector3(tx, 0.0, tz)
		if not chunk._is_clear_of_roads(tp, 6.0) or not chunk._is_clear_of_airfield(tp, 10.0):
			continue
		var ty := chunk._sample_local_terrain_y(tx, tz)
		var wpt := chunk.global_position + Vector3(tx, ty, tz)
		if wr_h != null and bool(wr_h.call("is_point_on_road", wpt, 13.5)):
			continue
		var sc := rng.randf_range(0.88, 1.48)
		var pine_yaw := rng.randf_range(0.0, TAU)
		if not VegetationBiomes.covers(chunk.global_position.x + tx, chunk.global_position.z + tz):
			chunk._push_world_prop("alpine_pine_tree", Transform3D(Basis(Vector3.UP, pine_yaw), Vector3(tx, ty - 0.15, tz)).scaled_local(Vector3.ONE * sc), 330.0)
		if i % 3 == 0:
			var bx := tx + rng.randf_range(-6.0, 6.0)
			var bz := tz + rng.randf_range(-6.0, 6.0)
			var bp := Vector3(bx, 0.0, bz)
			if chunk._is_clear_of_roads(bp, 4.0):
				var by := chunk._sample_local_terrain_y(bx, bz)
				if wr_h == null or not bool(wr_h.call("is_point_on_road", chunk.global_position + Vector3(bx, by, bz), 11.0)):
					var boulder := "coastal_boulder_a" if i % 6 == 0 else "coastal_boulder_b"
					var boulder_yaw := rng.randf_range(0.0, TAU)
					var boulder_sc := rng.randf_range(0.7, 1.3)
					if not VegetationBiomes.covers(chunk.global_position.x + bx, chunk.global_position.z + bz):
						chunk._push_world_prop(boulder, Transform3D(Basis(Vector3.UP, boulder_yaw), Vector3(bx, by - 0.25, bz)).scaled_local(Vector3.ONE * boulder_sc), 210.0)
		var gx := tx + rng.randf_range(-5.0, 5.0)
		var gz := tz + rng.randf_range(-5.0, 5.0)
		var gp := Vector3(gx, 0.0, gz)
		if chunk._is_clear_of_roads(gp, 2.5):
			var gy := chunk._sample_local_terrain_y(gx, gz)
			if wr_h == null or not bool(wr_h.call("is_point_on_road", chunk.global_position + Vector3(gx, gy, gz), 8.5)):
				var grass_yaw := rng.randf_range(0.0, TAU)
				var grass_sc := rng.randf_range(1.0, 1.5)
				if not VegetationBiomes.covers(chunk.global_position.x + gx, chunk.global_position.z + gz):
					chunk._push_world_prop("beach_grass_tuft", Transform3D(Basis(Vector3.UP, grass_yaw), Vector3(gx, gy - 0.05, gz)).scaled_local(Vector3.ONE * grass_sc), 110.0)
	if not Engine.is_editor_hint():
		var barn_pos := Vector3(-95.0, chunk._sample_local_terrain_y(-95.0, -75.0), -75.0)
		if not chunk._is_excluded(barn_pos, exclusions) and chunk._is_clear_of_roads(barn_pos, 13.8):
			arch.add_building(barn_pos, 14.0, 12.0, 5.0, "brick", Color(0.68, 0.26, 0.22), 0.3)
		var cabin_pos := Vector3(88.0, chunk._sample_local_terrain_y(88.0, -82.0), -82.0)
		if not chunk._is_excluded(cabin_pos, exclusions) and chunk._is_clear_of_roads(cabin_pos, 10.2):
			arch.add_building(cabin_pos, 9.0, 7.0, 4.5, "stucco", Color(0.72, 0.56, 0.40), -0.6)
		var grove_pos := Vector3(-110.0, 0.0, 95.0)
		var grove_y := chunk._sample_local_terrain_y(grove_pos.x, grove_pos.z)
		if not chunk._is_excluded(grove_pos, exclusions) and chunk._is_clear_of_roads(grove_pos, 8.0) and (wr_h == null or not bool(wr_h.call("is_point_on_road", chunk.global_position + Vector3(grove_pos.x, grove_y, grove_pos.z), 16.0))):
			add_pine_cluster(chunk, grove_pos, PackedVector2Array([Vector2(0.0, 0.0), Vector2(4.2, -2.5), Vector2(-3.8, 3.1), Vector2(2.6, 4.4)]), true)
