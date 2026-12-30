class_name DowntownBlockDresser
extends RefCounted
## Builds the per-block Downtown dressing from DowntownLayoutNorth / DowntownLayoutSouth:
## street furniture, painted bays with meters, loading bays, parked cars and service aprons.
## The layouts are data only; every block has its own arrangement. The pilot block stays in
## DistrictStreetBuilder.build_pilot_block.
##
## Frontage coordinates are metres from the Downtown junction: t along the arm, lateral out
## from the centreline (see the cross sections in DistrictStreetBuilder).
##
## Each block is batched under its own tag. Batches are distance-culled from the centre of
## their instances, so sharing one 240 m cell between blocks would pull that centre away and
## make small props vanish at the player's feet.

const BAY_OUT := 5.3
const BAY_IN := 7.46
const PAINT_ABOVE_ROAD := 0.012
const CAR_LATERAL := 6.3     # clear of the kerb face, and of traffic on the 3.6 m lane
const HERO_CLEAR := 14.0
const ON_ROAD := {"city_drain": true, "city_storm_drain": true, "city_manhole": true}
## Extra yaw that turns a model's front to the road where it is not local +Z.
const FRONT_YAW := {"city_bench": PI * 0.5, "city_bench_concrete": PI * 0.5, "city_parking_meter": PI}
## Upright props that block walkers: collider size in the prop's own axes.
const COLLIDERS := {
	"street_litter_bin": Vector3(0.6, 1.0, 0.6),
	"city_bench": Vector3(0.75, 0.8, 1.7),  # long axis Z
	"city_bench_concrete": Vector3(0.75, 0.8, 1.7),
	"city_bin_commercial": Vector3(0.6, 1.0, 0.6),
	"city_bin_large": Vector3(0.8, 1.1, 0.8),
	"city_post_box": Vector3(0.6, 1.0, 0.6),
	"city_utility_box": Vector3(1.5, 1.4, 0.85),
	"city_atm": Vector3(0.76, 1.6, 0.7),
	"street_bollard_steel": Vector3(0.2, 1.0, 0.2),
	"street_crowd_barrier": Vector3(2.16, 1.17, 0.12),
	"street_traffic_drum": Vector3(0.7, 1.0, 0.7),
}
const CULL := {"city_utility_box": 160.0, "city_drain": 90.0, "city_manhole": 90.0, "city_parking_meter": 110.0}
const CULL_DEFAULT := 130.0


static func layouts() -> Array:
	return DowntownLayoutNorth.LAYOUTS + DowntownLayoutSouth.LAYOUTS


static func build(chunk: DistrictChunk3D) -> void:
	if chunk.district_id != "downtown" or chunk._low_quality or Engine.is_editor_hint():
		return
	for block: Dictionary in layouts():
		chunk._batch.block_tag = str(block["id"])
		for f: Dictionary in block.get("frontages", []):
			for bay: Dictionary in f.get("bays", []):
				_build_bays(chunk, f, bay)
			for prop: Array in f.get("props", []):
				_build_prop(chunk, f, prop)
		for group: Dictionary in block.get("groups", []):
			DistrictServiceDressing.build_group(chunk, group)
	chunk._batch.block_tag = ""


## World-space [preset, position, yaw] for every car parked in the layouts' bays, in the same
## form as DistrictStreetBuilder.pilot_parked_cars. Empty on Low, where no bays are painted.
static func parked_cars(chunk: DistrictChunk3D) -> Array[Array]:
	var out: Array[Array] = []
	if chunk == null or chunk._low_quality:
		return out
	for block: Dictionary in layouts():
		for f: Dictionary in block.get("frontages", []):
			for bay: Dictionary in f.get("bays", []):
				for car: Array in bay.get("cars", []):
					out.append([str(car[0])] + _bay_place(chunk, f, bay, int(car[1])))
	return out


## World-space [position, yaw] for each metered bay: the pilot block's three, then the layouts' in order.
static func metered_bays(chunk: DistrictChunk3D) -> Array[Array]:
	var out: Array[Array] = []
	for i in DistrictStreetBuilder.PILOT_BAYS:
		var t := DistrictStreetBuilder.BAY_START + (float(i) + 0.5) * DistrictStreetBuilder.BAY_LEN
		out.append([chunk.global_transform * Vector3(t, 0.25, -CAR_LATERAL), -PI * 0.5 + chunk.global_rotation.y])
	for block: Dictionary in layouts():
		for f: Dictionary in block.get("frontages", []):
			for bay: Dictionary in f.get("bays", []):
				if str(bay.get("kind", "meter")) != "meter":
					continue
				for i in int(bay["count"]):
					out.append(_bay_place(chunk, f, bay, i))
	return out


## Where a car stands in this bay and which way it faces: traffic keeps right, so the +Z side runs +X
## and the +X side runs -Z.
static func _bay_place(chunk: DistrictChunk3D, f: Dictionary, bay: Dictionary, index: int) -> Array:
	var t := float(bay["start"]) + (float(index) + 0.5) * float(bay["len"])
	var p := _at(f, t, CAR_LATERAL)
	p.y = _road_top(chunk, p) + 0.105
	var side := float(f["side"])
	var yaw := side * PI * 0.5 if str(f["axis"]) == "x" else (PI if side > 0.0 else 0.0)
	return [chunk.global_transform * p, yaw + chunk.global_rotation.y]


static func _at(f: Dictionary, t: float, lateral: float) -> Vector3:
	var along := float(f["dir"]) * t
	var across := float(f["side"]) * lateral
	return Vector3(along, 0.0, across) if str(f["axis"]) == "x" else Vector3(across, 0.0, along)


## Yaw that points local +Z at the road.
static func _road_yaw(f: Dictionary) -> float:
	var side := float(f["side"])
	if str(f["axis"]) == "x":
		return 0.0 if side < 0.0 else PI
	return -side * PI * 0.5


## Chunk-local asphalt height, from the nearest road segment. The arms rise a little away from
## the junction, so a fixed height would bury the paint.
static func _road_top(chunk: DistrictChunk3D, p: Vector3) -> float:
	return DistrictStreetBuilder._street_top(chunk, Vector3.ZERO, p)


static func _build_prop(chunk: DistrictChunk3D, f: Dictionary, prop: Array) -> void:
	var asset := str(prop[0])
	var t: float = float(prop[4]) if prop.size() > 4 and WorldRegistry.Waterfront.active else float(prop[1])
	var p := _at(f, t, float(prop[2]))
	var on_road := ON_ROAD.has(asset)
	p.y = _road_top(chunk, p) + 0.005 if on_road else DistrictStreetBuilder.walk_top(chunk, p)
	if not chunk._is_prop_spot_valid(p, -9.0 if on_road else 0.3, 1.0, chunk._exclusions, HERO_CLEAR):
		return
	var yaw := _road_yaw(f) + float(FRONT_YAW.get(asset, 0.0)) + float(prop[3])
	var basis := Basis(Vector3.UP, yaw)
	chunk._push_world_prop(asset, Transform3D(basis, p), float(CULL.get(asset, CULL_DEFAULT)))
	if COLLIDERS.has(asset):
		var size := COLLIDERS[asset] as Vector3
		chunk._push_batch_box_collider(Transform3D(basis, p + Vector3.UP * size.y * 0.5), size)
	if asset == "city_utility_box":
		_build_plinth(chunk, f, t, float(prop[2]))


## Buried concrete plinth behind the slab, its top flush with the walk (same as the pilot's).
static func _build_plinth(chunk: DistrictChunk3D, f: Dictionary, t: float, lateral: float) -> void:
	var depth := lateral + 0.6 - 11.1
	var pos := _at(f, t, 11.1 + depth * 0.5)
	pos.y = DistrictStreetBuilder.walk_top(chunk, pos) - 0.4
	var size := Vector3(1.9, 0.8, depth) if str(f["axis"]) == "x" else Vector3(depth, 0.8, 1.9)
	var body := Build.add_solid_box(chunk._sidewalks_root, size, pos, Build.facade(Color(0.46, 0.48, 0.52), "concrete"))
	for ch: Node in body.get_children():
		if ch is GeometryInstance3D:
			(ch as GeometryInstance3D).visibility_range_end = 160.0
			(ch as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Metered bays get white T ticks and a meter each, like the pilot. Loading bays get a solid
## yellow outline and no meters.
static func _build_bays(chunk: DistrictChunk3D, f: Dictionary, bay: Dictionary) -> void:
	var loading := str(bay.get("kind", "meter")) == "loading"
	var paint := Build.matte(Color(0.72, 0.52, 0.10), 0.86) if loading else Build.matte(Color(0.70, 0.70, 0.68), 0.86)
	var start := float(bay["start"])
	var length := float(bay["len"])
	var count := int(bay["count"])
	for i: int in count + 1:
		var t := start + float(i) * length
		_paint(chunk, f, t, (BAY_OUT + BAY_IN) * 0.5, 0.12, BAY_IN - BAY_OUT, paint)
		if loading:
			if i < count:
				_paint(chunk, f, t + length * 0.5, BAY_OUT + 0.06, length - 0.12, 0.12, paint)
			continue
		_paint(chunk, f, t, BAY_OUT + 0.06, 0.9, 0.12, paint)
		if i > 0:
			_build_prop(chunk, f, ["city_parking_meter", t - 0.4, 8.0, 0.0])


static func _paint(chunk: DistrictChunk3D, f: Dictionary, t: float, lateral: float, along: float, across: float, mat: Material) -> void:
	var p := _at(f, t, lateral)
	p.y = _road_top(chunk, p) + PAINT_ABOVE_ROAD
	var size := Vector3(along, 0.018, across) if str(f["axis"]) == "x" else Vector3(across, 0.018, along)
	var none: Array[Material] = []
	var prev_tag := chunk._batch.block_tag
	chunk._batch.block_tag = ""
	chunk._batch.push_batch_mesh(chunk, DistrictBatchHelper.get_unit_box_mesh(), Transform3D(Basis.IDENTITY, p).scaled_local(size), none, mat, 140.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 80.0)
	chunk._batch.block_tag = prev_tag
