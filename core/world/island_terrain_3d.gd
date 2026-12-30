@tool
class_name IslandTerrain3D
extends Node3D

## The roads are cut in and the ground is final, a moment after everything else was built.
signal ground_settled
## Deterministic 2.4 km x 2.4 km island terrain built from an 8x8 grid of 300m
## indexed ArrayMesh chunks + matching Jolt HeightMapShape3D colliders on Layer 1.
## Features dramatic RDR2/GTA 6-inspired inland relief (rolling foothills, ridged peaks,
## terraced canyon/bluff shelves), steep rocky sea cliffs contrasted with smooth sandy
## beaches & coves, a north-south navigable river channel, flat urban district pads,
## and spatial-hashed road-corridor carving beneath every RoadSpline3D ribbon.

const Waterfront := preload("res://core/world/downtown_waterfront.gd")
const WORLD_SIZE := 2400.0
const HALF_SIZE := 1200.0
const CHUNKS_PER_AXIS := 8
const CHUNK_WORLD_SIZE := 300.0
const CHUNK_SUBDIV := 40          # 40x40 quads -> 41x41 vertices on steep road-carved chunks (7.5m grid)
const FLAT_ROAD_SUBDIV := 24      # 24x24 quads on flat urban/coastal road chunks (12.5m grid)
const LAND_CHUNK_SUBDIV := 14     # 14x14 quads on non-road land chunks (21.4m grid)
const SEABED_CHUNK_SUBDIV := 6    # 6x6 quads on submerged seabed chunks (max_h < -2.2m)

# Road-corridor carving constants (carves terrain cleanly beneath asphalt ribbons)
const ROAD_GRID_CELL := 48.0
const CARVE_DEPTH := 0.45         # meters below road centerline inside flat trench
const MAX_ROAD_GRADE := 0.24      # RoadSpline3D's limit (its MAX_GRADE), m per m
const CARVE_TRENCH_PAD := 3.0     # extra meters beyond asphalt half-width at full depth
const CARVE_BLEND_WIDTH := 10.0   # smooth outer embankment transition width

@export var terrain_seed := 4219:
	set(v):
		terrain_seed = v
		if is_inside_tree():
			rebuild()

@export var rebuild_now := false:
	set(v):
		rebuild_now = false
		if is_inside_tree():
			rebuild()

# Flat district pads: [x, z, flat_radius, blend_radius, target_height]
const DISTRICT_PADS := [
	[0.0, 0.0, 210.0, 110.0, 1.5],        # 1. Downtown Financial Core
	[0.0, -360.0, 185.0, 100.0, 1.5],     # 2. Midtown Commercial
	[340.0, -180.0, 185.0, 100.0, 1.5],   # 3. Arts & Neon Strip
	[340.0, 200.0, 185.0, 100.0, 2.0],    # 4. Civic & Old Town
	[-50.0, 440.0, 200.0, 90.0, 1.0],     # 5. Harbor & Industrial Docks
	[440.0, 520.0, 175.0, 110.0, 0.9],    # 6. Marina & South Beach
	[640.0, -80.0, 185.0, 115.0, 4.0],    # 7. Eastside Suburbs
	[-560.0, -60.0, 185.0, 130.0, 12.0],  # 8. Westside Hillside Estates
	[-520.0, -540.0, 140.0, 150.0, 42.0], # 9. Emerald Highlands Summit Pad
	[-560.0, 210.0, 125.0, 60.0, 2.15],   # 10b. Motorsport Park infield (level circuit)
	[-560.0, 460.0, 235.0, 95.0, 2.0],    # 10. Horizon Regional Airfield & Motorsport Park
]

# Dramatic coastal sculpt modifiers: [x, z, radius, delta_h]
# Negative values carve sheltered sandy coves/spits; positive values raise sheer sea cliffs/headlands.
const COASTAL_SCULPTS := [
	[130.0, 895.0, 88.0, -2.4],    # S Shipwreck Cove sheltered beach shelf
	[-415.0, 785.0, 82.0, 32.0],   # SSW Thunder-Spout Cliffs
	[-845.0, 410.0, 68.0, 24.0],   # WSW Smuggler Grotto headland
	[-865.0, -155.0, 86.0, 38.0],  # W Basalt Sea Stack Cliffs
	[-645.0, -645.0, 84.0, 42.0],  # NW Highlands Coastal Waterfall Cliff
	[-195.0, -915.0, 92.0, -2.2],  # NNW Black-Sand Spit cove
	[320.0, -885.0, 72.0, 26.0],   # NNE Glowworm Cavern Bluff
	[705.0, -550.0, 76.0, 29.0],   # NE Twin Curtain Falls Ledge
	[885.0, -185.0, 76.0, 31.0],   # ENE Cantilever Skywalk Bluff
]

# Secondary inland ridge & bluff masses: [x, z, radius, height, sharpness]
const INLAND_RIDGES := [
	[-350.0, -700.0, 210.0, 36.0, 1.4],   # North Highlands crag peak
	[-720.0, -400.0, 200.0, 34.0, 1.5],   # West Highlands bluff ridge
	[-775.0, -165.0, 155.0, 24.0, 1.6],   # Westside upper bluff shelf
	[-780.0, 120.0, 145.0, 19.0, 1.5],    # West canyon rim bluff
	[590.0, -470.0, 210.0, 24.0, 1.3],    # NE coastal foothills
	[770.0, -310.0, 170.0, 21.0, 1.4],    # ENE scenic bluff backdrop
	[190.0, -690.0, 185.0, 18.0, 1.3],    # North coast rolling ridge
]

# Flat dead-space roadside stop pads: [x, z, flat_radius, blend_radius]
const ROADSIDE_PADS := [
	[24.0, -585.0, 18.0, 22.0],
	[-215.0, -485.0, 18.0, 22.0],
	[-645.0, -265.0, 18.0, 22.0],
	[-765.0, -95.0, 18.0, 22.0],
	[-635.0, 130.0, 18.0, 22.0],
	[-355.0, 295.0, 18.0, 22.0],
	[-195.0, -145.0, 18.0, 22.0],
	[-175.0, 175.0, 18.0, 22.0],
	[155.0, 340.0, 18.0, 22.0],
	[-175.0, 655.0, 18.0, 22.0],
	[185.0, 585.0, 18.0, 22.0],
	[655.0, 410.0, 18.0, 22.0],
	[695.0, 195.0, 18.0, 22.0],
	[845.0, -80.0, 18.0, 22.0],
	[535.0, -310.0, 18.0, 22.0],
	[225.0, -430.0, 18.0, 22.0],
]

var _drawn := {} # corners of the squares asked for so far, see drawn_height
var _noise: FastNoiseLite
var _ridge_noise: FastNoiseLite
var _detail_noise: FastNoiseLite
var _road_grid: Dictionary = {}       # Vector2i -> Array[Dictionary] of {ax, az, ay, bx, bz, by, hw}
var _road_carving_active := false
var _extra_carve_pads: Array = []
var _tunnel_hill_active := false
var _tunnel_hill_pos := Vector3.ZERO
var _tunnel_hill_yaw := 0.0
var _chunk_subdivs: PackedInt32Array = PackedInt32Array()

func _ready() -> void:
	_init_noise()
	if not Engine.is_editor_hint() and has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").terrain_node = self
	if get_child_count() == 0:
		rebuild()
	call_deferred("_carve_from_sibling_roads")

func _init_noise() -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = terrain_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.0022
	_noise.fractal_octaves = 4

	_ridge_noise = FastNoiseLite.new()
	_ridge_noise.seed = terrain_seed + 137
	_ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ridge_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge_noise.frequency = 0.0031
	_ridge_noise.fractal_octaves = 4
	_ridge_noise.fractal_gain = 0.48

	_detail_noise = FastNoiseLite.new()
	_detail_noise.seed = terrain_seed + 709
	_detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail_noise.frequency = 0.0085
	_detail_noise.fractal_octaves = 3

## Soft geological terrace shaping for bluff shelves & canyon walls (RDR2 feel).
func _terrace_soft(h: float, step_h: float, strength: float) -> float:
	if step_h <= 0.01 or strength <= 0.001:
		return h
	var scaled := h / step_h
	var base := floorf(scaled)
	var frac := scaled - base
	var smooth_frac := lerpf(frac, smoothstep(0.18, 0.82, frac), strength)
	return (base + smooth_frac) * step_h

## Computes the un-carved natural terrain height at (x, z).
func sample_base_height(x: float, z: float) -> float:
	if _noise == null or _ridge_noise == null or _detail_noise == null:
		_init_noise()
	var n1 := _noise.get_noise_2d(x, z)
	var n2 := _noise.get_noise_2d(x * 2.4 + 310.0, z * 2.4 - 180.0)
	var nr := clampf(_ridge_noise.get_noise_2d(x, z), 0.0, 1.0)
	var nd := _detail_noise.get_noise_2d(x, z)

	# 1) Island radial silhouette (~950m radius, organic headlands & sheltered coves)
	var angle := atan2(z, x)
	var coast_r := 945.0 + sin(angle * 3.0 + 0.4) * 55.0 + cos(angle * 5.0 - 0.8) * 32.0 + sin(angle * 7.0 + 1.9) * 14.0
	var r := Vector2(x, z).length()
	var raw_coast := clampf((coast_r - r) / 145.0, 0.0, 1.0)
	var island_mask := smoothstep(0.0, 1.0, raw_coast)

	# Sharper bluff edge factor on cliff-heavy quadrants (NW, W, SSW, NE/ENE)
	var is_beach_sector := (
		smoothstep(0.42, 0.65, angle) * (1.0 - smoothstep(1.28, 1.55, angle))
	)
	var cliff_edge := smoothstep(0.0, 0.42, raw_coast) * (1.0 - is_beach_sector * 0.82)

	# Base height: deep seabed (-10m) transitioning to rolling coastal foothills & inland swells
	var rolling := 2.8 + n1 * 7.2 + n2 * 2.8 + (nr - 0.35) * 4.5 + nd * 1.1
	var h := lerpf(-10.0, rolling, lerpf(island_mask, cliff_edge, 0.32))

	# 2) Emerald Highlands mountain massif in the NW quadrant (-520, -540)
	var hill_d := Vector2(x + 520.0, z + 540.0).length()
	var hill_w := clampf(1.0 - hill_d / 410.0, 0.0, 1.0)
	hill_w = smoothstep(0.0, 1.0, hill_w)
	var peak_body := 64.0 + nr * 28.0 + n1 * 18.0 + n2 * 7.0 + nd * 2.5
	var terraced_peak := _terrace_soft(peak_body, 11.5, 0.42)
	h += hill_w * terraced_peak * island_mask

	# 2a) Secondary sculpted inland ridges & bluff shelves
	for ridge: Array in INLAND_RIDGES:
		var rx: float = float(ridge[0])
		var rz: float = float(ridge[1])
		var rr: float = float(ridge[2])
		var rh: float = float(ridge[3])
		var rsharp: float = float(ridge[4])
		var rd := Vector2(x - rx, z - rz).length()
		if rd < rr:
			var rw := pow(clampf(1.0 - rd / rr, 0.0, 1.0), rsharp)
			rw = smoothstep(0.0, 1.0, rw)
			var ridge_gain := rh * (0.62 + nr * 0.52 + nd * 0.14)
			h += rw * _terrace_soft(ridge_gain, 9.0, 0.35) * island_mask

	# 2b) Coastal landmark sculpts (steep sea cliffs, rocky headlands, sheltered sandy coves)
	for cs: Array in COASTAL_SCULPTS:
		var cd := Vector2(x - float(cs[0]), z - float(cs[1])).length()
		var cr: float = float(cs[2])
		if cd < cr:
			var t := clampf(1.0 - cd / cr, 0.0, 1.0)
			var cw := smoothstep(0.0, 1.0, t)
			var dh: float = float(cs[3])
			if dh < 0.0:
				# Sheltered sandy cove/spit: smooth flat shelf just above water
				h = lerpf(h, 0.38, cw * 0.90)
			else:
				# Sheer cliff face with subtle stratified shelf profile & craggy rim
				var bluff_prof := pow(cw, 0.72)
				var cliff_h := bluff_prof * dh * (0.88 + nr * 0.24 + nd * 0.08)
				h += _terrace_soft(cliff_h, 8.5, 0.32)

	# 3) Flatten urban & airfield district pads smoothly (keeps all 10 districts exact)
	for pad: Array in DISTRICT_PADS:
		var px: float = pad[0]
		var pz: float = pad[1]
		var r_flat: float = pad[2]
		var r_blend: float = pad[3]
		var target_h: float = pad[4]
		var d := Vector2(x - px, z - pz).length()
		if d < r_flat + r_blend:
			var w := 1.0 - clampf((d - r_flat) / r_blend, 0.0, 1.0)
			w = smoothstep(0.0, 1.0, w)
			h = lerpf(h, target_h, w)

	# The Civic/Eastside blends overlap the edges of Arts' fixed-height cross avenues.
	var arts_edge := Vector2(maxf(absf(x - 340.0) - 138.0, 0.0), z + 180.0).length()
	if arts_edge < 40.0:
		h = lerpf(1.5, h, smoothstep(18.0, 40.0, arts_edge))
	var arts_ns_edge := Vector2(x - 340.0, maxf(absf(z + 180.0) - 130.0, 0.0)).length()
	if arts_ns_edge < 36.0:
		h = lerpf(1.5, h, smoothstep(16.0, 36.0, arts_ns_edge))

	# 3b) Local flat pads for dead-space roadside stops
	for rpad: Array in ROADSIDE_PADS:
		var rx: float = float(rpad[0])
		var rz: float = float(rpad[1])
		var rf: float = float(rpad[2])
		var rb: float = float(rpad[3])
		var rd := Vector2(x - rx, z - rz).length()
		if rd < rf + rb:
			var rw_pad := smoothstep(0.0, 1.0, 1.0 - clampf((rd - rf) / rb, 0.0, 1.0))
			var center_h := maxf(1.5, lerpf(-10.0, 2.8 + _noise.get_noise_2d(rx, rz) * 7.2, clampf((945.0 - Vector2(rx, rz).length()) / 145.0, 0.0, 1.0)))
			h = lerpf(h, center_h, rw_pad)

	# 4) Carve navigable north-south river channel around x = -290 + gentle meander
	var river_x := -290.0 + sin(z * 0.0042) * 32.0
	var river_dist := absf(x - river_x)
	if river_dist < 58.0:
		var rw := 1.0 - clampf((river_dist - 24.0) / 34.0, 0.0, 1.0)
		rw = smoothstep(0.0, 1.0, rw)
		h = lerpf(h, -6.2, rw)

	if Waterfront.active:
		h = Waterfront.grade_bank(x, z, river_x, h)

	# 5) Carve dry rocky gully/wash perpendicularly under HighlandsWoodenBridge (-620, -570)
	h = _apply_highlands_gully(x, z, h)

	return h

const GULLY_CENTER := Vector2(-620.0, -570.0)
const GULLY_YAW := 0.42
const GULLY_DEPTH := 3.95

static func _apply_highlands_gully(x: float, z: float, h: float) -> float:
	var dx := x - GULLY_CENTER.x
	var dz := z - GULLY_CENTER.y
	if dx * dx + dz * dz > 2025.0: # fast reject > 45 m away
		return h
	var c := cos(GULLY_YAW)
	var s := sin(GULLY_YAW)
	# Bridge forward is (s, c); gully runs perpendicularly along (c, -s)
	var along := dx * c - dz * s
	var across := dx * s + dz * c - sin(along * 0.11) * 2.2
	var len_w := 1.0 - smoothstep(16.0, 31.0, absf(along))
	var lat_w := 1.0 - smoothstep(5.6, 13.5, absf(across))
	if len_w <= 0.0 or lat_w <= 0.0:
		return h
	# Protect barn (-635, -585) and shed (-645, -600) pads
	var barn_w := smoothstep(9.0, 15.0, Vector2(x + 635.0, z + 585.0).length())
	var shed_w := smoothstep(6.0, 11.0, Vector2(x + 645.0, z + 600.0).length())
	return h - GULLY_DEPTH * len_w * lat_w * barn_w * shed_w

## Deterministic world height query at any (x, z) in meters (includes road-corridor carving).
func sample_height(x: float, z: float) -> float:
	var h := sample_base_height(x, z)
	if _road_carving_active:
		h = _apply_road_carve(x, z, h)
	return h

## The ground as it is drawn and walked on: flat triangles between corners 7 to 21 m apart, which run
## up to 19 cm off sample_height on the beach. For what has to sit on the sand, people and beach things.
func drawn_height(x: float, z: float) -> float:
	var cx := clampi(int(floor((x + HALF_SIZE) / CHUNK_WORLD_SIZE)), 0, CHUNKS_PER_AXIS - 1)
	var cz := clampi(int(floor((z + HALF_SIZE) / CHUNK_WORLD_SIZE)), 0, CHUNKS_PER_AXIS - 1)
	var n := _get_chunk_subdiv(cx, cz)
	var step := CHUNK_WORLD_SIZE / float(n)
	var x0 := -HALF_SIZE + float(cx) * CHUNK_WORLD_SIZE
	var z0 := -HALF_SIZE + float(cz) * CHUNK_WORLD_SIZE
	var ix := clampi(int((x - x0) / step), 0, n - 1)
	var iz := clampi(int((z - z0) / step), 0, n - 1)
	var key := Vector4i(cx, cz, ix, iz)
	var at: Variant = _drawn.get(key)
	if at == null:
		var ax := x0 + ix * step
		var az := z0 + iz * step
		at = Vector4(sample_height(ax, az), sample_height(ax + step, az), sample_height(ax, az + step), sample_height(ax + step, az + step))
		_drawn[key] = at
	var c: Vector4 = at
	var u := clampf((x - x0) / step - ix, 0.0, 1.0)
	var v := clampf((z - z0) / step - iz, 0.0, 1.0)
	if u + v <= 1.0:
		return c.x + u * (c.y - c.x) + v * (c.z - c.x)
	return c.w + (1.0 - u) * (c.z - c.w) + (1.0 - v) * (c.y - c.w)

## Exact rendered mesh height at (x, z), matching _build_chunk's triangle split.
func sample_mesh_height(x: float, z: float) -> float:
	return drawn_height(x, z)


func _apply_road_carve(x: float, z: float, base_h: float) -> float:
	if _tunnel_hill_active:
		var tdx := x - _tunnel_hill_pos.x
		var tdz := z - _tunnel_hill_pos.z
		if tdx * tdx + tdz * tdz < 3600.0: # within 60 m of tunnel
			var tc := cos(_tunnel_hill_yaw)
			var ts := sin(_tunnel_hill_yaw)
			var tlx := tdx * tc - tdz * ts
			var tlz := tdx * ts + tdz * tc # +Z open front, -Z into hill
			var zw := smoothstep(4.0, -8.5, tlz) * (1.0 - smoothstep(-28.0, -54.0, tlz))
			var xw := 1.0 - smoothstep(11.0, 44.0, absf(tlx))
			var hill_w := zw * xw
			if hill_w > 0.001:
				var ridge_y := _tunnel_hill_pos.y + 9.4
				base_h = maxf(base_h, lerpf(base_h, ridge_y, hill_w))
	var cx := int(floor(x / ROAD_GRID_CELL))
	var cz := int(floor(z / ROAD_GRID_CELL))
	var carved := base_h
	var lot_carved := base_h # a forecourt carve never cuts under a road's own trench
	var road_gap := INF # metres beyond the nearest road trench's flat edge
	# Segments are registered in every cell within their carve reach, so one cell is enough.
	var segs: Array = _road_grid.get(Vector2i(cx, cz), [])
	for seg: Dictionary in segs:
		var is_lot: bool = seg.get("lot", false)
		var ax: float = seg["ax"]
		var az: float = seg["az"]
		var ay: float = seg["ay"]
		var bx: float = seg["bx"]
		var bz: float = seg["bz"]
		var by: float = seg["by"]
		var hw: float = seg["hw"]
		var abx := bx - ax
		var abz := bz - az
		var ab_len2 := abx * abx + abz * abz
		var t := 0.0
		var past := 0.0 # metres along the road beyond this segment's end
		if ab_len2 > 0.0001:
			var t_raw := ((x - ax) * abx + (z - az) * abz) / ab_len2
			t = clampf(t_raw, 0.0, 1.0)
			past = absf(t_raw - t) * sqrt(ab_len2)
		var px := ax + abx * t
		var pz := az + abz * t
		var py := lerpf(ay, by, t)
		var dist := sqrt((x - px) * (x - px) + (z - pz) * (z - pz))
		var flat_w := hw + CARVE_TRENCH_PAD
		var outer_w := flat_w + CARVE_BLEND_WIDTH
		if not is_lot:
			road_gap = minf(road_gap, dist - flat_w)
		if dist >= outer_w:
			continue
		var target_y := py - CARVE_DEPTH
		if past > 0.0:
			# Beyond its end the next segment carries on, up to MAX_ROAD_GRADE higher per metre.
			# Without this, the lowest segment within 11 m sank the ground up to 2.6 m under a road
			# on a hill. A deep cutting keeps the lower trench: its coarse triangles, running up a
			# tall bank, would otherwise show grass through the asphalt.
			target_y += past * MAX_ROAD_GRADE * (1.0 - smoothstep(8.0, 11.0, base_h - py))
		if base_h > 0.45:
			# Keep dry coastal land above ocean surface (0.0m) + wave/foam crest (~0.13m) + swim trigger (0.35m)
			target_y = maxf(target_y, 0.70)
		var cut := target_y if dist <= flat_w else lerpf(base_h, target_y, 1.0 - smoothstep(flat_w, outer_w, dist))
		if is_lot:
			lot_carved = minf(lot_carved, cut)
		else:
			carved = minf(carved, cut)
	# The forecourt cut fades in over LOT_ROAD_CLEAR_M beyond a road's trench, so it never
	# undercuts the road's shoulder and leaves no step where it starts.
	return lerpf(carved, minf(carved, lot_carved), smoothstep(0.0, LOT_ROAD_CLEAR_M, road_gap))

func register_tunnel_mound(pos: Vector3, yaw: float, pad: Array) -> void:
	_tunnel_hill_active = true
	_tunnel_hill_pos = pos
	_tunnel_hill_yaw = yaw
	_extra_carve_pads.clear()
	if not pad.is_empty():
		_extra_carve_pads.append(pad)

func _carve_from_sibling_roads() -> void:
	var parent := get_parent()
	if parent == null:
		return
	var roads_root := parent.get_node_or_null("_ArterialRoads")
	if roads_root == null:
		return
	var splines: Array = []
	for ch in roads_root.get_children():
		if ch is RoadSpline3D:
			splines.append(ch)
	if not splines.is_empty():
		var pads := _roadside_lot_pads(parent)
		for ep: Array in _extra_carve_pads:
			pads.append(ep)
		carve_road_corridors(splines, pads)
	ground_settled.emit()

## Each roadside stop's forecourt as a flat carve [a, b, half_width]: a segment along the
## apron's long axis whose trench covers its 24 x 18 m, set so the ground sits just under the
## slab. Keeps a stop on a hillside from having the hill inside its shop.
const LOT_CARVE_HW := 9.0
const LOT_CARVE_HALF_LEN := 12.0 # the whole apron length, so no part of it counts as past the end
const LOT_CARVE_UNDER_M := 0.15 # ground this far under the apron's top surface level
const LOT_ROAD_CLEAR_M := 2.0 # and fades in over this beyond a road's trench, where its shoulder stands
func _roadside_lot_pads(world: Node) -> Array:
	var pads: Array = []
	var stops := world.get_node_or_null("_RoadsideStops")
	if stops == null:
		return pads
	for st in stops.get_children():
		if not (st is HeroRoadsideStop):
			continue
		var n := st as Node3D
		var ax := n.global_transform.basis.x
		ax.y = 0.0
		ax = ax.normalized() * LOT_CARVE_HALF_LEN
		var c := n.global_position + Vector3.UP * (CARVE_DEPTH - LOT_CARVE_UNDER_M)
		pads.append([c - ax, c + ax, LOT_CARVE_HW])
	return pads

## Builds a spatial hash of all road segments and re-bakes affected terrain chunks
## so zero terrain triangles poke through asphalt ribbons. `pads` adds flat carves
## [a, b, half_width] (roadside stop forecourts).
func carve_road_corridors(splines: Array, pads: Array = []) -> void:
	_road_grid.clear()
	var dirty_chunks: Dictionary = {}
	var step_m := 4.5
	for rs_var: Variant in splines:
		var rs := rs_var as RoadSpline3D
		if rs == null or rs.curve == null:
			continue
		var total_len := rs.curve.get_baked_length()
		if total_len < 1.0:
			continue
		var hw := rs.road_width * 0.5
		if rs.baked_surface_pts.size() >= 2:
			var bpts: PackedVector3Array = rs.baked_surface_pts
			for i in range(1, bpts.size()):
				_register_road_segment(bpts[i - 1], bpts[i], hw, dirty_chunks)
			if rs.closed_loop and bpts[bpts.size() - 1].distance_to(bpts[0]) > 0.25:
				_register_road_segment(bpts[bpts.size() - 1], bpts[0], hw, dirty_chunks)
		else:
			var n_steps := maxi(2, int(ceil(total_len / step_m)))
			var prev := rs.to_global(rs.curve.sample_baked(0.0, false))
			var first_pt := prev
			for i in range(1, n_steps + 1):
				var d := (float(i) / float(n_steps)) * total_len
				var curr := rs.to_global(rs.curve.sample_baked(d, false))
				_register_road_segment(prev, curr, hw, dirty_chunks)
				prev = curr
			if rs.closed_loop and prev.distance_to(first_pt) > 0.25:
				_register_road_segment(prev, first_pt, hw, dirty_chunks)

	for pad: Array in pads:
		_register_road_segment(pad[0] as Vector3, pad[1] as Vector3, float(pad[2]), dirty_chunks, true)

	if _tunnel_hill_active:
		var t_rad := 60.0
		var tcx0 := int(floor((_tunnel_hill_pos.x - t_rad + HALF_SIZE) / CHUNK_WORLD_SIZE))
		var tcx1 := int(floor((_tunnel_hill_pos.x + t_rad + HALF_SIZE) / CHUNK_WORLD_SIZE))
		var tcz0 := int(floor((_tunnel_hill_pos.z - t_rad + HALF_SIZE) / CHUNK_WORLD_SIZE))
		var tcz1 := int(floor((_tunnel_hill_pos.z + t_rad + HALF_SIZE) / CHUNK_WORLD_SIZE))
		for tcz in range(tcz0, tcz1 + 1):
			for tcx in range(tcx0, tcx1 + 1):
				dirty_chunks[Vector2i(tcx, tcz)] = true

	_road_carving_active = not _road_grid.is_empty()
	_drawn.clear()
	if not _road_carving_active or dirty_chunks.is_empty():
		return

	_ensure_chunk_subdivs()
	for ckey: Vector2i in dirty_chunks.keys():
		if ckey.x >= 0 and ckey.x < CHUNKS_PER_AXIS and ckey.y >= 0 and ckey.y < CHUNKS_PER_AXIS:
			_chunk_subdivs[ckey.y * CHUNKS_PER_AXIS + ckey.x] = _classify_chunk_subdiv(ckey.x, ckey.y, true)

	var terrain_mat := Build.terrain_mat()
	for ckey: Vector2i in dirty_chunks.keys():
		var cx := ckey.x
		var cz := ckey.y
		if cx < 0 or cx >= CHUNKS_PER_AXIS or cz < 0 or cz >= CHUNKS_PER_AXIS:
			continue
		var old_chunk := get_node_or_null("TerrainChunk_%d_%d" % [cx, cz])
		if old_chunk != null:
			old_chunk.name = "_OldChunk_%d_%d" % [cx, cz]
			old_chunk.queue_free()
		var x0 := -HALF_SIZE + float(cx) * CHUNK_WORLD_SIZE
		var z0 := -HALF_SIZE + float(cz) * CHUNK_WORLD_SIZE
		var subdiv := _get_chunk_subdiv(cx, cz)
		_build_chunk(cx, cz, x0, z0, subdiv, terrain_mat)

func _register_road_segment(a: Vector3, b: Vector3, hw: float, dirty_chunks: Dictionary, lot := false) -> void:
	var pad := hw + CARVE_TRENCH_PAD + CARVE_BLEND_WIDTH
	var min_x := minf(a.x, b.x) - pad
	var max_x := maxf(a.x, b.x) + pad
	var min_z := minf(a.z, b.z) - pad
	var max_z := maxf(a.z, b.z) + pad
	var seg := {
		"ax": a.x, "az": a.z, "ay": a.y,
		"bx": b.x, "bz": b.z, "by": b.y,
		"hw": hw, "lot": lot,
	}
	var gx0 := int(floor(min_x / ROAD_GRID_CELL))
	var gx1 := int(floor(max_x / ROAD_GRID_CELL))
	var gz0 := int(floor(min_z / ROAD_GRID_CELL))
	var gz1 := int(floor(max_z / ROAD_GRID_CELL))
	for gz in range(gz0, gz1 + 1):
		for gx in range(gx0, gx1 + 1):
			var key := Vector2i(gx, gz)
			if not _road_grid.has(key):
				_road_grid[key] = []
			(_road_grid[key] as Array).append(seg)

	var cx0 := int(floor((min_x + HALF_SIZE) / CHUNK_WORLD_SIZE))
	var cx1 := int(floor((max_x + HALF_SIZE) / CHUNK_WORLD_SIZE))
	var cz0 := int(floor((min_z + HALF_SIZE) / CHUNK_WORLD_SIZE))
	var cz1 := int(floor((max_z + HALF_SIZE) / CHUNK_WORLD_SIZE))
	for cz in range(cz0, cz1 + 1):
		for cx in range(cx0, cx1 + 1):
			dirty_chunks[Vector2i(cx, cz)] = true

func _vertex_color(x: float, y: float, z: float) -> Color:
	var bs_dist := Vector2(x + 195.0, z + 915.0).length()
	var w_bs := (1.0 - smoothstep(70.0, 112.0, bs_dist)) * (1.0 - smoothstep(1.2, 2.8, y))
	var r := Vector2(x, z).length()
	var coast_mask := smoothstep(665.0, 800.0, r)
	var south_beach_d := Vector2(x - 460.0, z - 660.0).length()
	var south_beach_boost := (1.0 - smoothstep(95.0, 235.0, south_beach_d)) * (1.0 - smoothstep(0.95, 2.9, y))
	var cove_d := Vector2(x - 130.0, z - 895.0).length()
	var cove_boost := (1.0 - smoothstep(45.0, 95.0, cove_d)) * (1.0 - smoothstep(0.9, 2.5, y))
	var shore_sand := (1.0 - smoothstep(0.2, 0.95, y))
	var beach_sand := (1.0 - smoothstep(0.7, 3.0, y)) * coast_mask
	var w_sand := maxf(maxf(maxf(shore_sand, beach_sand), south_beach_boost), cove_boost) * (1.0 - w_bs)
	var w_urban := (1.0 - smoothstep(380.0, 480.0, r)) * (1.0 - smoothstep(2.2, 4.2, y)) * 0.32
	var ridge_n := clampf(_ridge_noise.get_noise_2d(x, z), 0.0, 1.0) if _ridge_noise != null else 0.0
	var det_n := (_detail_noise.get_noise_2d(x, z) * 0.5 + 0.5) if _detail_noise != null else 0.5
	var w_high := smoothstep(26.0, 56.0, y + ridge_n * 12.0) * 0.88
	var w_meadow_dirt := smoothstep(0.60, 0.86, det_n * 0.65 + ridge_n * 0.35) * 0.38
	var w_gully_dirt := 0.0
	var gdx := x - GULLY_CENTER.x
	var gdz := z - GULLY_CENTER.y
	if gdx * gdx + gdz * gdz < 1444.0:
		var gc := cos(GULLY_YAW)
		var gs := sin(GULLY_YAW)
		var galong := gdx * gc - gdz * gs
		var gacross := gdx * gs + gdz * gc - sin(galong * 0.11) * 2.2
		var glw := 1.0 - smoothstep(16.0, 29.0, absf(galong))
		var gaw := 1.0 - smoothstep(3.5, 9.5, absf(gacross))
		w_gully_dirt = glw * gaw * 0.92
	var w_dirt := clampf(maxf(maxf(maxf(w_urban, w_high), w_meadow_dirt), w_gully_dirt), 0.0, 1.0) * clampf(1.0 - w_sand - w_bs, 0.0, 1.0)
	var w_grass := maxf(0.0, 1.0 - w_sand - w_bs - w_dirt)
	# Keep the carved AbandonedTunnel hillside lush green instead of high-altitude scree dirt
	if _tunnel_hill_active:
		var tdx2 := x - _tunnel_hill_pos.x
		var tdz2 := z - _tunnel_hill_pos.z
		if tdx2 * tdx2 + tdz2 * tdz2 < 3600.0:
			var tgw := 1.0 - smoothstep(24.0, 56.0, sqrt(tdx2 * tdx2 + tdz2 * tdz2))
			w_dirt *= (1.0 - tgw * 0.85)
			w_grass = maxf(0.0, 1.0 - w_sand - w_bs - w_dirt)
	var total := w_grass + w_sand + w_dirt + w_bs
	if total <= 0.0001:
		return Color(1.0, 0.0, 0.0, 0.0)
	return Color(w_grass / total, w_sand / total, w_dirt / total, w_bs / total)

func sample_surface_at(x: float, z: float) -> SurfaceRegistry.SurfaceType:
	var y := sample_height(x, z)
	if y < 0.85:
		return SurfaceRegistry.SurfaceType.SAND
	if Vector2(x, z).length() < 460.0 and y < 3.5:
		return SurfaceRegistry.SurfaceType.DIRT
	if y > 34.0:
		return SurfaceRegistry.SurfaceType.DIRT
	return SurfaceRegistry.SurfaceType.GRASS

func _ensure_chunk_subdivs() -> void:
	if _chunk_subdivs.size() != CHUNKS_PER_AXIS * CHUNKS_PER_AXIS:
		_chunk_subdivs.resize(CHUNKS_PER_AXIS * CHUNKS_PER_AXIS)
		_chunk_subdivs.fill(LAND_CHUNK_SUBDIV)

func _get_chunk_subdiv(cx: int, cz: int) -> int:
	if cx < 0 or cx >= CHUNKS_PER_AXIS or cz < 0 or cz >= CHUNKS_PER_AXIS:
		return CHUNK_SUBDIV
	_ensure_chunk_subdivs()
	return _chunk_subdivs[cz * CHUNKS_PER_AXIS + cx]

func _classify_chunk_subdiv(cx: int, cz: int, has_road: bool) -> int:
	var x0 := -HALF_SIZE + float(cx) * CHUNK_WORLD_SIZE
	var z0 := -HALF_SIZE + float(cz) * CHUNK_WORLD_SIZE
	if Waterfront.active and Waterfront.contains_terrace(x0, z0, CHUNK_WORLD_SIZE):
		return CHUNK_SUBDIV
	# Always bake chunks overlapping the Highlands dry creek gully at full 7.5 m resolution
	var gx_clamped := clampf(GULLY_CENTER.x, x0, x0 + CHUNK_WORLD_SIZE)
	var gz_clamped := clampf(GULLY_CENTER.y, z0, z0 + CHUNK_WORLD_SIZE)
	if Vector2(GULLY_CENTER.x - gx_clamped, GULLY_CENTER.y - gz_clamped).length_squared() < 3600.0:
		return CHUNK_SUBDIV
	var min_h := INF
	var max_h := -INF
	var probe_steps := 6
	var pstep := CHUNK_WORLD_SIZE / float(probe_steps)
	for iz in range(probe_steps + 1):
		var wz := z0 + float(iz) * pstep
		for ix in range(probe_steps + 1):
			var wx := x0 + float(ix) * pstep
			var h := sample_base_height(wx, wz)
			if h < min_h:
				min_h = h
			if h > max_h:
				max_h = h
	if max_h < -2.2 and not has_road:
		return SEABED_CHUNK_SUBDIV
	if has_road:
		if (max_h - min_h) >= 4.5 or max_h >= 6.0:
			return CHUNK_SUBDIV
		return FLAT_ROAD_SUBDIV
	return LAND_CHUNK_SUBDIV

func rebuild() -> void:
	_init_noise()
	for ch in get_children():
		ch.queue_free()

	_ensure_chunk_subdivs()
	for cz in CHUNKS_PER_AXIS:
		for cx in CHUNKS_PER_AXIS:
			_chunk_subdivs[cz * CHUNKS_PER_AXIS + cx] = _classify_chunk_subdiv(cx, cz, false)

	var terrain_mat := Build.terrain_mat()

	for cz in CHUNKS_PER_AXIS:
		for cx in CHUNKS_PER_AXIS:
			var x0 := -HALF_SIZE + float(cx) * CHUNK_WORLD_SIZE
			var z0 := -HALF_SIZE + float(cz) * CHUNK_WORLD_SIZE
			var subdiv := _get_chunk_subdiv(cx, cz)
			_build_chunk(cx, cz, x0, z0, subdiv, terrain_mat)

func _is_low_quality() -> bool:
	if Engine.is_editor_hint():
		return false
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("get_effective_quality"):
		return str(sm.call("get_effective_quality")) == "low"
	return false

func _build_chunk(cx: int, cz: int, x0: float, z0: float, subdiv: int, mat: Material) -> void:
	_drawn.clear()
	var step := CHUNK_WORLD_SIZE / float(subdiv)
	var verts_per_side := subdiv + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var heights := PackedFloat32Array()
	heights.resize(verts_per_side * verts_per_side)
	var min_h := INF
	var max_h := -INF

	# Sample padded height grid once per vertex (5x faster than finite-diffing every vertex)
	var p_side := verts_per_side + 2
	var padded := PackedFloat32Array()
	padded.resize(p_side * p_side)
	for iz in p_side:
		var wz := z0 + float(iz - 1) * step
		var row := iz * p_side
		for ix in p_side:
			var wx := x0 + float(ix - 1) * step
			padded[row + ix] = sample_height(wx, wz)

	# Build vertices using cached heights and central-difference normals
	var inv_2step := 2.0 * step
	for iz in verts_per_side:
		var p_row := (iz + 1) * p_side
		var wz := z0 + float(iz) * step
		for ix in verts_per_side:
			var px := ix + 1
			var wy := padded[p_row + px]
			if wy < min_h:
				min_h = wy
			if wy > max_h:
				max_h = wy
			heights[iz * verts_per_side + ix] = wy
			var h_l := padded[p_row + px - 1]
			var h_r := padded[p_row + px + 1]
			var h_d := padded[p_row - p_side + px]
			var h_u := padded[p_row + p_side + px]
			var wx := x0 + float(ix) * step
			st.set_normal(Vector3(h_l - h_r, inv_2step, h_d - h_u).normalized())
			st.set_color(_vertex_color(wx, wy, wz))
			st.set_uv(Vector2(float(ix) / float(subdiv), float(iz) / float(subdiv)))
			st.add_vertex(Vector3(float(ix) * step, wy, float(iz) * step))

	# Indexed triangles
	for iz in subdiv:
		for ix in subdiv:
			var i0 := iz * verts_per_side + ix
			var i1 := i0 + 1
			var i2 := (iz + 1) * verts_per_side + ix
			var i3 := i2 + 1
			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i3)
			st.add_index(i2)

	# Seal T-junction seams with compact downward skirts only on edges facing coarser neighbors.
	if max_h >= -2.2:
		var skirt_drop := 2.0
		var base_idx := verts_per_side * verts_per_side
		var edges := [
			{"ok": cz > 0 and _get_chunk_subdiv(cx, cz - 1) < subdiv, "dir": Vector2i(1, 0), "start": Vector2i(0, 0), "nrm": Vector3(0.0, 0.25, -1.0).normalized()},
			{"ok": cz < CHUNKS_PER_AXIS - 1 and _get_chunk_subdiv(cx, cz + 1) < subdiv, "dir": Vector2i(-1, 0), "start": Vector2i(subdiv, subdiv), "nrm": Vector3(0.0, 0.25, 1.0).normalized()},
			{"ok": cx > 0 and _get_chunk_subdiv(cx - 1, cz) < subdiv, "dir": Vector2i(0, -1), "start": Vector2i(0, subdiv), "nrm": Vector3(-1.0, 0.25, 0.0).normalized()},
			{"ok": cx < CHUNKS_PER_AXIS - 1 and _get_chunk_subdiv(cx + 1, cz) < subdiv, "dir": Vector2i(0, 1), "start": Vector2i(subdiv, 0), "nrm": Vector3(1.0, 0.25, 0.0).normalized()},
		]
		for ed: Dictionary in edges:
			if not bool(ed["ok"]):
				continue
			var s_ij: Vector2i = ed["start"]
			var d_ij: Vector2i = ed["dir"]
			var enrm: Vector3 = ed["nrm"]
			var ring_start := base_idx
			for k in range(verts_per_side):
				var ix := s_ij.x + d_ij.x * k
				var iz := s_ij.y + d_ij.y * k
				var wy := heights[iz * verts_per_side + ix]
				var wx := x0 + float(ix) * step
				var wz := z0 + float(iz) * step
				var col := _vertex_color(wx, wy, wz)
				var uv := Vector2(float(ix) / float(subdiv), float(iz) / float(subdiv))
				st.set_normal(enrm)
				st.set_color(col)
				st.set_uv(uv)
				st.add_vertex(Vector3(float(ix) * step, wy, float(iz) * step))
				st.set_normal(enrm)
				st.set_color(col)
				st.set_uv(uv)
				st.add_vertex(Vector3(float(ix) * step, wy - skirt_drop, float(iz) * step))
				base_idx += 2
			for k in range(subdiv):
				var a := ring_start + k * 2
				var b := a + 1
				var c := a + 2
				var d := a + 3
				st.add_index(a)
				st.add_index(b)
				st.add_index(c)
				st.add_index(b)
				st.add_index(d)
				st.add_index(c)

	st.generate_tangents()
	var mesh := st.commit()

	var chunk_root := Node3D.new()
	chunk_root.name = "TerrainChunk_%d_%d" % [cx, cz]
	chunk_root.position = Vector3(x0, 0.0, z0)
	add_child(chunk_root)

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	var low_q := _is_low_quality()
	if max_h < -2.5:
		mi.visibility_range_end = 750.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif low_q or max_h < 6.0 or (max_h - min_h) < 4.5:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk_root.add_child(mi)

	# Matching Jolt HeightMapShape3D StaticBody3D on Layer 1
	var body := StaticBody3D.new()
	body.name = "Collider"
	body.collision_layer = PhysicsLayers.TERRAIN
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = verts_per_side
	hm.map_depth = verts_per_side
	hm.map_data = heights
	cs.shape = hm
	# HeightMapShape3D is centered at origin with unit cell size 1.0 -> scale by `step` and offset to chunk center
	cs.position = Vector3(CHUNK_WORLD_SIZE * 0.5, 0.0, CHUNK_WORLD_SIZE * 0.5)
	cs.scale = Vector3(step, 1.0, step)
	body.add_child(cs)
	chunk_root.add_child(body)
