extends Node
## Headless audit: downtown street furniture placement (PROJECT_PLAN "Model integration
## plan" section 1). Loads the island, rebuilds the Downtown DistrictChunk3D once at
## Medium/High quality and once at Low quality with a recording batch helper swapped in,
## and records every chunk._push_world_prop() call (asset, chunk-local transform, cull)
## plus the streamed KnockableProp3D street props. Nothing in the builder is changed:
## DistrictChunk3D._batch is a plain DistrictBatchHelper var, and the recorder subclass
## forwards every call to the real helper, so the committed _StaticBatches are identical.
##
## Checks (each violation lists asset and world position):
##  1 ROAD      every upright prop's ground footprint stays >= 0.3 m outside every road
##              edge (chunk._road_segments via _dist_to_road_edge). Drains, storm drains
##              and manholes may sit in the gutter or road.
##  2 LANE      along each chunk.footpaths run (raised sidewalk, 3.6 m wide) at least
##              1.5 m of the sidewalk stays free beside any upright prop.
##  3 SPACING   no two upright props closer than their combined half-footprints + 0.3 m
##              (plan silhouette, so lamp arms and shelter roofs count).
##  4 CROSSING  painted crosswalk bands (road_half_w + 1.8 from the junction, landing to
##              the back of the sidewalk), road-graph crosswalks and junction corners
##              (curb half width + 4.1 m) stay free of upright props.
##  5 HEIGHT    every furniture base sits on the surface below it (sidewalk slab top,
##              curb, road or terrain/plaza) within 3 cm.
##  5b WALL     wall-mounted panels (cash machines) have a solid wall right behind them.
##  6 BUDGET    totals per asset and per quality pass, instance triangles, and the
##              draw submissions added by new props against NEW_PROP_DRAW_BUDGET (triangles are info).
##
## Violations whose props are all pre-existing (anything outside WorldPropAssets.KIT_PARTS,
## plus city_hydrant and the knockables) print as KNOWN and do not fail the run, so the
## current code gives the "before" baseline. Any violation involving a new kit part fails.
## Run: .\tools\check.cmd -Scene res://tests/street_furniture_audit.tscn -TimeoutSec 240
## Self-test (proves each check fires): run the console exe directly with
##   --headless --path . res://tests/street_furniture_audit.tscn -- --selftest
## It injects one deliberately bad new-kit prop per check into the non-Low pass and
## passes only if ROAD, LANE, SPACING, CROSSING, HEIGHT and WALL each report a VIOLATION.

const NeedArt := preload("res://tests/need_art.gd")
const KERB_CLEAR_M := 0.3
const LANE_MIN_FREE_M := 1.5
const WALK_W := 3.6            # DistrictStreetBuilder downtown walk_w
const ROAD_HALF_W := 7.5       # DistrictStreetBuilder downtown road_half_w
const CROSSWALK_OFF := ROAD_HALF_W + 1.8
const CROSSWALK_HALF_DEPTH := 1.2 + 0.3  # stripes are 2.4 m deep, plus a margin
const CROSSWALK_REACH := ROAD_HALF_W + WALK_W  # stripes span +-6 m; keep landings clear too
const GRAPH_CROSSWALK_HALF := 1.5
const CORNER_EXTRA_M := WALK_W + 0.5
const SPACING_PAD_M := 0.3
const HEIGHT_TOL_M := 0.03
const HEADROOM_M := 2.1        # geometry below this height blocks walking and kerbs
const PLANTER_HALF := 1.0      # every downtown tree stands in a 2 x 2 m planter
## Draw cost, not geometry size, is the budget (Will, 2026-12-21): every new-prop MultiMesh
## batch is one draw per surface in the colour pass, plus one per shadow cascade when it casts.
## Medium uses 2 cascades. The windowed probe (furniture draw cost, GPU ms per view) is the
## authority; this headless count is the tripwire calibrated against it.
const SHADOW_CASCADES := 2
## Calibration (2026-12-21, Envy iGPU, Medium, 1080p): the pilot block's 125 draws (43 colour +
## 82 shadow) measured +38..79 draws and +0.35 ms GPU on average (0.9 ms worst) per view. The
## GPU ceiling is 1.0 ms worst view per block (6% of a 60 fps frame), so the count may grow only
## ~10% before the probe has to be rerun. Low gets its own, much smaller, figure.
const NEW_PROP_DRAW_BUDGET := 140
## 2026-12-24: 18, was 16: Will's own crates, boxes and trash bags. Low held 116 FPS or more at all four spots.
const NEW_PROP_DRAW_BUDGET_LOW := 18

const FLAT_ASSETS := {"city_drain": true, "city_storm_drain": true, "city_manhole": true}
## Panels hung on a wall: checked against the wall behind them instead of the ground.
const WALL_ASSETS := {"city_atm": true}
const WALL_GAP_M := 0.15
const DECOR_ASSETS := {"coastal_bush": true, "beach_grass_tuft": true}
const TREE_ASSETS := {"palm_tree_curved": true, "palm_tree_tall": true, "urban_tree_broadleaf": true, "alpine_pine_tree": true}
## Older props already breaking a rule before this work. More than this is a regression.
## 2026-12-22: the 8 are the four corner lamps at (+-11, +-11), each counted in two crosswalk
## zones. Not a fault: the pole starts 0.25 m behind the paint (which ends 10.5 m out), at the back
## corner of the landing, and only touches the zone's 0.3 m margin. There is no slab further out.
## 2026-12-24: 13. The other 5 are Will's own crates and boxes, stacked and close together on purpose
## (52, -48 and -50, 38).
const KNOWN_BASELINE := 13
const LEGACY_KIT := {"city_hydrant": true, "street_bench": true}


## Phase 1 props: city-kit parts plus the street-pack exports (props_world/street_*.glb)
## (street_bench is the older Blender bench, so it stays legacy).
static func _is_new_prop(asset: String) -> bool:
	return (WorldPropAssets.KIT_PARTS.has(asset) or asset.begins_with("street_")) and not LEGACY_KIT.has(asset)


class RecordingBatch extends DistrictBatchHelper:
	var records: Array[Dictionary] = []

	func push_world_prop(chunk: DistrictChunk3D, asset_name: String, local_tf: Transform3D, cull_dist: float, lamp_color := Color(1.0, 0.80, 0.48)) -> void:
		records.append({"asset": asset_name, "tf": local_tf, "cull": cull_dist})
		super.push_world_prop(chunk, asset_name, local_tf, cull_dist, lamp_color)


var _chunk: DistrictChunk3D = null
var _geo_cache: Dictionary = {}
var _violations: Dictionary = {}  # key -> {check, msg, assets, qualities}
var _errors: PackedStringArray = []
var _counts: Dictionary = {}      # quality -> {asset -> count}
var _junctions: Array[Dictionary] = []
var _graph_crosswalks: Array[Dictionary] = []
var _ray_excludes: Array[RID] = []
var _ray_misses := 0
var _selftest := OS.get_cmdline_user_args().has("--selftest")
## Deliberately bad placements for --selftest (chunk-local, north walk of the east arm).
const SELFTEST_PROPS := [
	["city_parking_meter", Vector3(30.0, 0.24, -7.62)],  # ROAD: kerb face, inside 0.3 m
	["city_post_box", Vector3(40.0, 0.24, -9.3)],        # LANE: middle of the 3.6 m walk
	["city_post_box", Vector3(64.0, 0.24, -10.6)],       # SPACING: pair 0.5 m apart
	["city_post_box", Vector3(64.5, 0.24, -10.6)],
	["city_bin_large", Vector3(9.3, 0.24, -9.6)],        # CROSSING: crosswalk landing
	["city_bin_large", Vector3(44.0, 0.60, -10.6)],      # HEIGHT: 0.36 m above the slab
	["city_atm", Vector3(52.0, 0.75, -10.6)],            # WALL: no wall behind it
]


func _ready() -> void:
	if NeedArt.skip(self, "street_furniture_audit", "res://assets/props_world/streetlamp_modern.glb"):
		return
	var world_scene := load("res://scenes/world/base_island_world.tscn") as PackedScene
	assert(world_scene != null, "Failed to load base_island_world.tscn")
	var world := world_scene.instantiate()
	add_child(world)
	for _i in 12:
		await get_tree().process_frame
	_chunk = world.get_node_or_null("Districts/DistrictDowntown") as DistrictChunk3D
	if _chunk == null:
		_fail_now("Districts/DistrictDowntown chunk not found")
		return
	_collect_graph_features()

	var sm := get_node_or_null("/root/SettingsManager")
	var prev_quality: String = str(sm.get("graphics_quality")) if sm != null else ""
	var prev_pawn: Node3D = GameSession.active_pawn
	var pawn := Node3D.new()
	pawn.name = "StreetFurnitureAuditPawn"
	add_child(pawn)
	pawn.global_position = _chunk.global_position + Vector3(0.0, 1.5, 0.0)
	GameSession.active_pawn = pawn  # so the streamed knockable props are built too

	var totals := {}
	for quality: String in ["high", "low"]:
		if sm != null:
			sm.set("graphics_quality", quality)
		var rec := RecordingBatch.new()
		_chunk._batch = rec
		_chunk.rebuild()
		await get_tree().process_frame
		# Let the physics server pick up the rebuilt colliders before the ground rays run.
		for _f in 3:
			await get_tree().physics_frame
		_collect_ray_excludes()
		var tag := "Low" if _chunk._low_quality else "non-Low"
		if (quality == "low") != _chunk._low_quality:
			_errors.append("quality pass '%s' built with _low_quality=%s" % [quality, str(_chunk._low_quality)])
		totals[tag] = _audit_pass(tag, rec.records)
		(totals[tag] as Dictionary)["draws"] = _count_new_prop_draws()
		_check_lamp_registry(tag, rec.records)
		if tag == "non-Low":
			_check_service_groups(rec.records)
			_check_parked_cars()
			_check_layouts(rec.records)

	if sm != null:
		sm.set("graphics_quality", prev_quality)
	GameSession.active_pawn = prev_pawn
	_report(totals)


# --- one quality pass --------------------------------------------------------------

func _audit_pass(tag: String, records: Array[Dictionary]) -> Dictionary:
	if _chunk.footpaths.is_empty():
		_errors.append("[%s] downtown registered no footpaths" % tag)
	if _chunk._road_segments.is_empty():
		_errors.append("[%s] downtown has no road segments (arterials not applied)" % tag)
	if _selftest and tag == "non-Low":
		for sp: Array in SELFTEST_PROPS:
			records.append({"asset": str(sp[0]), "tf": Transform3D(Basis.IDENTITY, sp[1] as Vector3), "cull": 100.0})
	var props: Array[Dictionary] = []
	var counts := {}
	for r: Dictionary in records:
		var asset := str(r["asset"])
		counts[asset] = int(counts.get(asset, 0)) + 1
		if DECOR_ASSETS.has(asset):
			continue
		var p := _make_world_prop(asset, r["tf"] as Transform3D)
		if not p.is_empty():
			props.append(p)
	for k: Dictionary in _collect_knockables():
		counts[str(k["asset"])] = int(counts.get(str(k["asset"]), 0)) + 1
		props.append(k)
	_counts[tag] = counts

	var upright: Array[Dictionary] = []
	for p in props:
		if not bool(p["flat"]):
			upright.append(p)
	_check_road(tag, upright)
	_check_lane(tag, upright)
	_check_spacing(tag, upright)
	_check_crossings(tag, upright)
	_check_height(tag, props)

	var tris := {"all": 0, "kit": 0, "new_kit": 0}
	for asset: String in counts.keys():
		var t: int = int(_asset_geo(asset)["tris"]) * int(counts[asset]) if not asset.begins_with("knockable:") else 0
		tris["all"] += t
		if WorldPropAssets.KIT_PARTS.has(asset):
			tris["kit"] += t
		if _is_new_prop(asset):
			tris["new_kit"] += t
	tris["records"] = records.size()
	return tris


# --- prop geometry -----------------------------------------------------------------

## Per-asset plan rectangles in prop space: "plan" is the whole silhouette, "ground" is
## the geometry below HEADROOM_M (what people and cars bump into).
func _asset_geo(asset: String) -> Dictionary:
	if _geo_cache.has(asset):
		return _geo_cache[asset]
	var g := {"ok": false, "tris": 0, "min_y": 0.0, "plan": Rect2(), "ground": Rect2()}
	var pts := PackedVector3Array()
	for sm: Dictionary in WorldPropAssets.get_submeshes(asset):
		var mesh := sm["mesh"] as Mesh
		if mesh == null:
			continue
		var tf := sm["local_tf"] as Transform3D
		var faces := mesh.get_faces()
		g["tris"] = int(g["tris"]) + faces.size() / 3
		for v in faces:
			pts.append(tf * v)
	if not pts.is_empty():
		var min_y := INF
		for v in pts:
			min_y = minf(min_y, v.y)
		var plan := _rect_of(pts, -INF)
		var ground := _rect_of(pts, min_y + HEADROOM_M)
		g = {"ok": true, "tris": g["tris"], "min_y": min_y, "plan": plan, "ground": ground if ground.size != Vector2.ZERO else plan}
	_geo_cache[asset] = g
	return g


func _rect_of(pts: PackedVector3Array, max_y: float) -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for v in pts:
		if max_y > -INF and v.y > max_y:
			continue
		lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.z))
		hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.z))
	if lo.x == INF:
		return Rect2()
	return Rect2(lo, hi - lo)


## World-space oriented footprint {c, ax, az, hx, hz} of a prop-space rectangle.
func _fp(gtf: Transform3D, r: Rect2) -> Dictionary:
	var ctr := r.get_center()
	var c3 := gtf * Vector3(ctr.x, 0.0, ctr.y)
	var bx := Vector2(gtf.basis.x.x, gtf.basis.x.z)
	var bz := Vector2(gtf.basis.z.x, gtf.basis.z.z)
	var sx := maxf(bx.length(), 0.0001)
	var sz := maxf(bz.length(), 0.0001)
	return {"c": Vector2(c3.x, c3.z), "ax": bx / sx, "az": bz / sz,
		"hx": maxf(r.size.x * 0.5 * sx, 0.1), "hz": maxf(r.size.y * 0.5 * sz, 0.1)}


func _box_fp(world_c: Vector3, half: float) -> Dictionary:
	return {"c": Vector2(world_c.x, world_c.z), "ax": Vector2.RIGHT, "az": Vector2.DOWN * -1.0, "hx": half, "hz": half}


func _make_world_prop(asset: String, local_tf: Transform3D) -> Dictionary:
	var gtf := _chunk.global_transform * local_tf
	var p := {"asset": asset, "local": local_tf, "world": gtf.origin, "flat": FLAT_ASSETS.has(asset), "furniture": true}
	if TREE_ASSETS.has(asset):
		var planter := _box_fp(gtf.origin, PLANTER_HALF)
		p["ground"] = planter
		p["plan"] = planter
		p["furniture"] = false
		return p
	var g := _asset_geo(asset)
	if not bool(g["ok"]):
		_errors.append("asset '%s' has no geometry (WorldPropAssets.get_submeshes returned nothing)" % asset)
		return {}
	p["ground"] = _fp(gtf, g["ground"] as Rect2)
	p["plan"] = _fp(gtf, g["plan"] as Rect2)
	p["bottom_local_y"] = (local_tf * Vector3(0.0, float(g["min_y"]), 0.0)).y
	return p


func _collect_knockables() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var root := _chunk._props_root
	if root == null or not is_instance_valid(root):
		return out
	for n in root.find_children("*", "KnockableProp3D", true, false):
		var kp := n as KnockableProp3D
		var box: BoxShape3D = null
		var cs_tf := kp.global_transform
		for c in kp.find_children("*", "CollisionShape3D", true, false):
			var cs := c as CollisionShape3D
			if cs.shape is BoxShape3D:
				box = cs.shape as BoxShape3D
				cs_tf = cs.global_transform
				break
		var size := box.size if box != null else Vector3(0.4, 1.0, 0.4)
		var fp := _fp(cs_tf, Rect2(-size.x * 0.5, -size.z * 0.5, size.x, size.z))
		out.append({"asset": "knockable:" + kp.prop_type, "world": kp.global_position, "flat": false,
			"furniture": false, "ground": fp, "plan": fp})
	return out


# --- footprint maths ---------------------------------------------------------------

func _corners(fp: Dictionary) -> Array[Vector2]:
	var c: Vector2 = fp["c"]
	var ax: Vector2 = fp["ax"] * float(fp["hx"])
	var az: Vector2 = fp["az"] * float(fp["hz"])
	return [c + ax + az, c + ax - az, c - ax + az, c - ax - az, c + ax, c - ax, c + az, c - az, c]


func _support(fp: Dictionary, u: Vector2) -> float:
	return absf(u.dot(fp["ax"])) * float(fp["hx"]) + absf(u.dot(fp["az"])) * float(fp["hz"])


func _overlap(a: Dictionary, b: Dictionary) -> bool:
	var d: Vector2 = (b["c"] as Vector2) - (a["c"] as Vector2)
	for u: Vector2 in [a["ax"], a["az"], b["ax"], b["az"]]:
		if absf(d.dot(u)) > _support(a, u) + _support(b, u):
			return false
	return true


func _dist_point_fp(p: Vector2, fp: Dictionary) -> float:
	var d := p - (fp["c"] as Vector2)
	var lx := clampf(d.dot(fp["ax"]), -float(fp["hx"]), float(fp["hx"]))
	var lz := clampf(d.dot(fp["az"]), -float(fp["hz"]), float(fp["hz"]))
	var q := (fp["c"] as Vector2) + (fp["ax"] as Vector2) * lx + (fp["az"] as Vector2) * lz
	return p.distance_to(q)


func _local_of(p: Vector2) -> Vector3:
	return _chunk.to_local(Vector3(p.x, _chunk.global_position.y, p.y))


# --- checks ------------------------------------------------------------------------

func _check_road(tag: String, upright: Array[Dictionary]) -> void:
	for p in upright:
		var worst := INF
		for c in _corners(p["ground"]):
			worst = minf(worst, _chunk._dist_to_road_edge(_local_of(c)))
		if worst < KERB_CLEAR_M:
			_add("ROAD", "%s at %s ground footprint is %.2f m from a road edge (needs >= %.1f m on the sidewalk side)" % [
				p["asset"], _pos(p), worst, KERB_CLEAR_M], [p["asset"]], tag)


func _check_lane(tag: String, upright: Array[Dictionary]) -> void:
	var half_w := WALK_W * 0.5
	for fi in _chunk.footpaths.size():
		var path := _chunk.footpaths[fi]
		for si in path.size() - 1:
			var a := Vector2(path[si].x, path[si].z)
			var b := Vector2(path[si + 1].x, path[si + 1].z)
			var length := a.distance_to(b)
			if length < 0.5:
				continue
			var u := (b - a) / length
			var n := Vector2(-u.y, u.x)
			var cands: Array[Dictionary] = []
			for p in upright:
				var fp: Dictionary = p["ground"]
				var d: Vector2 = (fp["c"] as Vector2) - a
				var s_c := d.dot(u)
				var t_c := d.dot(n)
				var s_h := _support(fp, u)
				var t_h := _support(fp, n)
				if t_c + t_h <= -half_w or t_c - t_h >= half_w or s_c + s_h <= 0.0 or s_c - s_h >= length:
					continue
				cands.append({"p": p, "s0": s_c - s_h, "s1": s_c + s_h, "t0": maxf(t_c - t_h, -half_w), "t1": minf(t_c + t_h, half_w)})
			for c in cands:
				var worst := INF
				var s := maxf(float(c["s0"]), 0.0)
				var s_end := minf(float(c["s1"]), length)
				while s <= s_end + 0.001:
					worst = minf(worst, _free_width_at(s, cands, half_w))
					s += 0.2
				if worst < LANE_MIN_FREE_M:
					var p: Dictionary = c["p"]
					var assets: Array = [p["asset"]]
					for o in cands:
						if o != c and float(o["s0"]) <= float(c["s1"]) and float(o["s1"]) >= float(c["s0"]):
							assets.append((o["p"] as Dictionary)["asset"])
					_add("LANE", "%s at %s leaves %.2f m of the %.1f m sidewalk free on footpath #%d (needs %.1f m; props here: %s)" % [
						p["asset"], _pos(p), worst, WALK_W, fi, LANE_MIN_FREE_M, ", ".join(PackedStringArray(assets))], assets, tag)


func _free_width_at(s: float, cands: Array[Dictionary], half_w: float) -> float:
	var iv: Array = []
	for c in cands:
		if float(c["s0"]) <= s and float(c["s1"]) >= s:
			iv.append(Vector2(float(c["t0"]), float(c["t1"])))
	iv.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)
	var best := 0.0
	var edge := -half_w
	for v: Vector2 in iv:
		best = maxf(best, v.x - edge)
		edge = maxf(edge, v.y)
	return maxf(best, half_w - edge)


func _check_spacing(tag: String, upright: Array[Dictionary]) -> void:
	for i in upright.size():
		var a: Dictionary = upright[i]
		for j in range(i + 1, upright.size()):
			var b: Dictionary = upright[j]
			var d: Vector2 = (b["plan"]["c"] as Vector2) - (a["plan"]["c"] as Vector2)
			var dist := d.length()
			if dist > 12.0:
				continue
			var need := SPACING_PAD_M
			if dist > 0.001:
				var u := d / dist
				need += _support(a["plan"], u) + _support(b["plan"], u)
			if dist < need:
				var base := (a["world"] as Vector3).distance_to(b["world"] as Vector3)
				_add("SPACING", "%s at %s and %s at %s: footprints %.2f m apart centre to centre (pivots %.2f m), need %.2f m" % [
					a["asset"], _pos(a), b["asset"], _pos(b), dist, base, need], [a["asset"], b["asset"]], tag)


func _check_crossings(tag: String, upright: Array[Dictionary]) -> void:
	var zones: Array[Dictionary] = []
	var gb := _chunk.global_transform.basis
	var gx := Vector2(gb.x.x, gb.x.z).normalized()
	var gz := Vector2(gb.z.x, gb.z.z).normalized()
	for dir_s: float in [-1.0, 1.0]:
		for is_ew: bool in [true, false]:
			var lc := Vector3(dir_s * CROSSWALK_OFF, 0.0, 0.0) if is_ew else Vector3(0.0, 0.0, dir_s * CROSSWALK_OFF)
			var wc := _chunk.to_global(lc)
			zones.append({"name": "painted crosswalk at %s" % _v2(Vector2(wc.x, wc.z)), "fp": {"c": Vector2(wc.x, wc.z), "ax": gx, "az": gz,
				"hx": CROSSWALK_HALF_DEPTH if is_ew else CROSSWALK_REACH, "hz": CROSSWALK_REACH if is_ew else CROSSWALK_HALF_DEPTH}})
	for cw in _graph_crosswalks:
		zones.append(cw)
	for p in upright:
		for z in zones:
			if _overlap(p["ground"], z["fp"]):
				_add("CROSSING", "%s at %s stands in the %s" % [p["asset"], _pos(p), z["name"]], [p["asset"]], tag)
		for j in _junctions:
			var d := _dist_point_fp(j["c"], p["ground"])
			if d < float(j["r"]):
				_add("CROSSING", "%s at %s is %.2f m from junction %s (corner keep-clear radius %.1f m)" % [
					p["asset"], _pos(p), d, _v2(j["c"]), j["r"]], [p["asset"]], tag)


func _check_height(tag: String, props: Array[Dictionary]) -> void:
	for p in props:
		if not bool(p.get("furniture", false)) or not p.has("bottom_local_y"):
			continue
		if WALL_ASSETS.has(p["asset"]):
			_check_wall(tag, p)
			continue
		var lp := _chunk.to_local(p["world"] as Vector3)
		var exp := _surface_at(lp)
		var dy := float(p["bottom_local_y"]) - float(exp["y"])
		if absf(dy) > HEIGHT_TOL_M:
			_add("HEIGHT", "%s at %s base is %+.3f m from the %s top (tolerance %.2f m)" % [
				p["asset"], _pos(p), dy, exp["name"], HEIGHT_TOL_M], [p["asset"]], tag)


## A ray from in front of the panel (local +Z) into the wall it hangs on.
func _check_wall(tag: String, p: Dictionary) -> void:
	var gtf := _chunk.global_transform * (p["local"] as Transform3D)
	var out := gtf.basis.z.normalized()
	var mid := gtf.origin + Vector3.UP * 0.45
	var q := PhysicsRayQueryParameters3D.create(mid + out * 1.0, mid - out * 1.0, PhysicsLayers.STATIC, _ray_excludes)
	var hit := _chunk.get_world_3d().direct_space_state.intersect_ray(q)
	var gap := (mid - (hit["position"] as Vector3)).dot(out) if not hit.is_empty() else INF
	if absf(gap) > WALL_GAP_M:
		_add("WALL", "%s at %s is %.2f m from the wall behind it (tolerance %.2f m)" % [
			p["asset"], _pos(p), gap, WALL_GAP_M], [p["asset"]], tag)


## Real ground under a prop: a downward ray against terrain and static geometry (slabs, pads,
## roads, plinths), skipping the props' own batch colliders. This sees the road-side carve,
## and the coarse terrain mesh, which the smooth height function does not (see GroundProbe).
## The city paving's solid floor lies among those batch colliders, so _paving_at looks for it.
func _surface_at(lp: Vector3) -> Dictionary:
	var w := _chunk.to_global(lp)
	var space := _chunk.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(w + Vector3.UP * 3.0, w + Vector3.DOWN * 3.0, PhysicsLayers.TERRAIN | PhysicsLayers.STATIC, _ray_excludes)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var col := hit["collider"] as Node
		var nm := "ground"
		if col != null:
			if col.has_meta(&"sidewalk"):
				nm = "sidewalk slab"
			elif col is CollisionObject3D and (col as CollisionObject3D).collision_layer & PhysicsLayers.TERRAIN:
				nm = "terrain"
			else:
				nm = str(col.name)
		var y := _chunk.to_local(hit["position"] as Vector3).y
		var paved := _paving_at(w)
		return {"y": y, "name": nm + " (ray)"} if y >= paved else {"y": paved, "name": "paving (ray)"}
	# Nothing solid below: the prop is hanging over a hole or off the map. Report it, never guess.
	_ray_misses += 1
	return {"y": lp.y - 99.0, "name": "nothing solid (no ground below)"}


## Top of the solid paving at a world spot (chunk-local), or -INF. The ray goes on down through
## whatever else stands there: a paving floor is told by its thickness (DistrictPaving.FLOOR).
func _paving_at(w: Vector3) -> float:
	var space := _chunk.get_world_3d().direct_space_state
	var from := w + Vector3.UP * 3.0
	for i in 12:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, w + Vector3.DOWN * 3.0, PhysicsLayers.STATIC))
		if hit.is_empty():
			break
		var col := hit["collider"] as CollisionObject3D
		var at := hit["position"] as Vector3
		if String(col.name).begins_with("BatchCol_"):
			var cs := col.shape_owner_get_owner(col.shape_find_owner(int(hit["shape"]))) as CollisionShape3D
			var box := cs.shape as BoxShape3D
			if box != null and is_equal_approx(box.size.y, DistrictPaving.FLOOR):
				return _chunk.to_local(at).y
		from = at + Vector3.DOWN * 0.002
	return -INF


func _collect_ray_excludes() -> void:
	_ray_excludes.clear()
	for body in _chunk.find_children("BatchCol_*", "StaticBody3D", true, false):
		_ray_excludes.append((body as StaticBody3D).get_rid())


## Draw submissions the Phase 1 props add to this chunk: one per surface per MultiMesh batch,
## plus SHADOW_CASCADES more for each batch that casts shadows.
func _count_new_prop_draws() -> Dictionary:
	var new_meshes := {}
	var assets: Array = WorldPropAssets.KIT_PARTS.keys()
	for f: String in DirAccess.get_files_at("res://assets/props_world"):
		if f.begins_with("street_") and f.ends_with(".glb"):
			assets.append(f.get_basename())
	for a: String in assets:
		if not _is_new_prop(a):
			continue
		for sm: Dictionary in WorldPropAssets.get_submeshes(a, Color(1.0, 0.80, 0.48)):
			new_meshes[(sm["mesh"] as Mesh).get_instance_id()] = true
	# "blocks" holds the per-block totals ("" = the pilot and the original service groups).
	var out := {"batches": 0, "colour": 0, "shadow": 0, "total": 0, "blocks": {}}
	for n in _chunk.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		if mmi.multimesh == null or mmi.multimesh.mesh == null or not new_meshes.has(mmi.multimesh.mesh.get_instance_id()):
			continue
		var surf := mmi.multimesh.mesh.get_surface_count()
		out["batches"] += 1
		out["colour"] += surf
		var cost := surf
		if mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			out["shadow"] += surf * SHADOW_CASCADES
			cost += surf * SHADOW_CASCADES
		var block := str(mmi.get_meta(&"block", ""))
		var blocks: Dictionary = out["blocks"]
		blocks[block] = int(blocks.get(block, 0)) + cost
	out["total"] = int(out["colour"]) + int(out["shadow"])
	return out


## Every real pole must be in StreetLampRegistry, or the 6-light night pool falls back to the
## synthetic points and the sidewalks go dark again (a commit-time reset once emptied it).
func _check_lamp_registry(tag: String, records: Array[Dictionary]) -> void:
	var poles := 0
	for r in records:
		if str(r["asset"]) == "streetlamp_modern":
			poles += 1
	var e: Dictionary = StreetLampRegistry._by_chunk.get(_chunk.get_instance_id(), {})
	var registered := (e.get("pos", PackedVector3Array()) as PackedVector3Array).size()
	print("LAMPS [%s] %d streetlamp poles placed, %d registered for night lighting" % [tag, poles, registered])
	if registered != poles:
		_errors.append("[%s] %d poles placed but %d registered in StreetLampRegistry" % [tag, poles, registered])


## The dumpster groups lean on walls predicted from the building layout; say which appeared.
func _check_service_groups(records: Array[Dictionary]) -> void:
	var seen := {}
	for r in records:
		var o := (r["tf"] as Transform3D).origin
		seen["%s|%.2f|%.2f" % [r["asset"], o.x, o.z]] = true
	var placed := PackedStringArray()
	var skipped := PackedStringArray()
	for i in DistrictServiceDressing.GROUPS.size():
		var g: Dictionary = DistrictServiceDressing.GROUPS[i]
		var first: Array = (g["props"] as Array)[0]
		var label := "%d:%s@(%.0f,%.0f)" % [i, str(first[0]), float(first[1]), float(first[3])]
		var all_there := true
		for p: Array in g["props"]:
			all_there = all_there and seen.has("%s|%.2f|%.2f" % [p[0], float(p[1]), float(p[3])])
		if all_there:
			placed.append(label)
		else:
			skipped.append(label)
	print("SERVICE %d/%d groups placed; skipped (wall not found or inside a building): %s" % [placed.size(), DistrictServiceDressing.GROUPS.size(), ", ".join(skipped) if not skipped.is_empty() else "none"])
	if not skipped.is_empty():
		_errors.append("service groups not placed: " + ", ".join(skipped))


## Parked cars must leave passing traffic room: lane centre to car centre >= 2.45 m
## (traffic half-width 1.0 + parked half-width 0.95 + 0.5 m), on every registered lane.
func _check_parked_cars() -> void:
	for car: Array in DistrictStreetBuilder.pilot_parked_cars(_chunk) + DowntownBlockDresser.parked_cars(_chunk):
		var c := car[1] as Vector3
		var best := INF
		for lane: Dictionary in WorldRegistry.road_lanes:
			var pts := lane.get("points", PackedVector3Array()) as PackedVector3Array
			for i in range(pts.size() - 1):
				if absf(pts[i].y - c.y) > 4.0:
					continue
				var q := Geometry2D.get_closest_point_to_segment(Vector2(c.x, c.z), Vector2(pts[i].x, pts[i].z), Vector2(pts[i + 1].x, pts[i + 1].z))
				best = minf(best, Vector2(c.x, c.z).distance_to(q))
		print("PARKED %s at (%.1f, %.1f): nearest traffic lane %.2f m" % [car[0], c.x, c.z, best])
		if best < 2.45:
			_errors.append("parked %s at (%.1f, %.1f) is %.2f m from a traffic lane (needs 2.45)" % [car[0], c.x, c.z, best])


## Every prop written in a block layout must really be placed: the builder silently skips spots
## that are too close to a road or hero, or groups whose wall is gone. A new prop on the batch
## colliders' ground is covered by the HEIGHT rays.
func _check_layouts(records: Array[Dictionary]) -> void:
	var placed := {}
	for r in records:
		var o := (r["tf"] as Transform3D).origin
		placed["%s|%.2f|%.2f" % [r["asset"], o.x, o.z]] = true
	for block: Dictionary in DowntownBlockDresser.layouts():
		var missing := PackedStringArray()
		var total := 0
		for f: Dictionary in block.get("frontages", []):
			var expected: Array = (f.get("props", []) as Array).duplicate()
			for bay: Dictionary in f.get("bays", []):
				if str(bay["kind"]) == "meter":
					for i: int in int(bay["count"]):
						expected.append(["city_parking_meter", float(bay["start"]) + float(i + 1) * float(bay["len"]) - 0.4, 8.0])
			for p: Array in expected:
				total += 1
				var at := DowntownBlockDresser._at(f, float(p[1]), float(p[2]))
				if not placed.has("%s|%.2f|%.2f" % [p[0], at.x, at.z]):
					missing.append("%s@(%.1f,%.1f)" % [p[0], at.x, at.z])
		for g: Dictionary in block.get("groups", []):
			for p: Array in g["props"]:
				total += 1
				if not placed.has("%s|%.2f|%.2f" % [p[0], float(p[1]), float(p[3])]):
					missing.append("%s@(%.1f,%.1f)" % [p[0], float(p[1]), float(p[3])])
		print("LAYOUT %s: %d of %d props placed" % [block["id"], total - missing.size(), total])
		if not missing.is_empty():
			_errors.append("layout %s skipped %s" % [block["id"], ", ".join(missing)])


# --- scene data --------------------------------------------------------------------

func _collect_graph_features() -> void:
	var graph := WorldRegistry.road_graph as RoadGraph
	if graph == null:
		_errors.append("WorldRegistry.road_graph missing")
		return
	var c := Vector2(_chunk.global_position.x, _chunk.global_position.z)
	var reach := _chunk.district_radius * 0.74 + 10.0
	for n_var: Variant in graph.nodes.values():
		var rn := n_var as RoadGraph.RoadNode
		var p := Vector2(rn.position.x, rn.position.z)
		if p.distance_to(c) > reach:
			continue
		for cw: Dictionary in rn.crosswalk_segments:
			var a3: Vector3 = cw["a"]
			var b3: Vector3 = cw["b"]
			var a := Vector2(a3.x, a3.z)
			var b := Vector2(b3.x, b3.z)
			if a.distance_to(b) < 0.5:
				continue
			var u := (b - a).normalized()
			_graph_crosswalks.append({"name": "road-graph crosswalk at %s" % _v2((a + b) * 0.5),
				"fp": {"c": (a + b) * 0.5, "ax": u, "az": Vector2(-u.y, u.x), "hx": a.distance_to(b) * 0.5, "hz": GRAPH_CROSSWALK_HALF}})
		if rn.connected_edge_ids.size() < 3:
			continue
		var half := 0.0
		for eid in rn.connected_edge_ids:
			var e := graph.edges.get(StringName(eid)) as RoadGraph.RoadEdge
			if e != null:
				half = maxf(half, e.total_width * 0.5)
		_junctions.append({"c": p, "r": half + CORNER_EXTRA_M})


# --- reporting ---------------------------------------------------------------------

func _add(check: String, msg: String, assets: Array, tag: String) -> void:
	var key := check + "|" + msg
	if not _violations.has(key):
		var known := true
		for a: Variant in assets:
			var s := str(a)
			if _is_new_prop(s):
				known = false
		_violations[key] = {"check": check, "msg": msg, "known": known, "q": PackedStringArray()}
	var q: PackedStringArray = _violations[key]["q"]
	if not q.has(tag):
		q.append(tag)
		_violations[key]["q"] = q


func _pos(p: Dictionary) -> String:
	var w: Vector3 = p["world"]
	return "(%.2f, %.2f, %.2f)" % [w.x, w.y, w.z]


func _v2(v: Vector2) -> String:
	return "(%.2f, %.2f)" % [v.x, v.y]


func _report(totals: Dictionary) -> void:
	var keys := _violations.keys()
	keys.sort()
	var by_check := {}
	var known := 0
	var new_bad := 0
	for k: String in keys:
		var v: Dictionary = _violations[k]
		var label := "KNOWN" if bool(v["known"]) else "VIOLATION"
		print("%s [%s] %s {%s}" % [label, v["check"], v["msg"], ", ".join(v["q"])])
		by_check[v["check"]] = int(by_check.get(v["check"], 0)) + 1
		if bool(v["known"]):
			known += 1
		else:
			new_bad += 1
	for tag: String in _counts.keys():
		var c: Dictionary = _counts[tag]
		var names := c.keys()
		names.sort()
		var parts := PackedStringArray()
		for n: String in names:
			var tris: int = int(_asset_geo(n)["tris"]) if not n.begins_with("knockable:") else 0
			parts.append("%s=%d (%d tris each)" % [n, c[n], tris])
		print("COUNT [%s] %s" % [tag, ", ".join(parts)])
		var t: Dictionary = totals.get(tag, {})
		print("TRIS [%s] world props=%d records, %d instance tris (LOD0, info only); city kit %d; new kit parts %d" % [
			tag, int(t.get("records", 0)), int(t.get("all", 0)), int(t.get("kit", 0)), int(t.get("new_kit", 0))])
		var d: Dictionary = t.get("draws", {})
		print("DRAWS [%s] new props: %d batches, %d colour draws + %d shadow draws (%d cascades) = %d (budget %d)" % [
			tag, int(d.get("batches", 0)), int(d.get("colour", 0)), int(d.get("shadow", 0)), SHADOW_CASCADES, int(d.get("total", 0)),
			NEW_PROP_DRAW_BUDGET_LOW if tag == "Low" else NEW_PROP_DRAW_BUDGET])
		var budget := NEW_PROP_DRAW_BUDGET_LOW if tag == "Low" else NEW_PROP_DRAW_BUDGET
		# The budget is per block: a view holds one block up close, and the rest is culled by
		# distance or frustum.
		var blocks: Dictionary = d.get("blocks", {})
		print("DRAWS [%s] per block: %s" % [tag, str(blocks)])
		for block: String in blocks.keys():
			if int(blocks[block]) > budget:
				_errors.append("[%s] block '%s' adds %d draws, over the %d budget" % [tag, block, int(blocks[block]), budget])
	if known > KNOWN_BASELINE:
		_errors.append("%d KNOWN violations, baseline is %d (see KNOWN lines)" % [known, KNOWN_BASELINE])
	for e in _errors:
		push_error("Assertion failed: street_furniture_audit: " + e)
	if _ray_misses > 0:
		print("NOTE %d props had no solid ground below them (reported as HEIGHT)" % _ray_misses)
	var summary := "%d violations (%d KNOWN baseline, %d new) by check %s; %d footpaths, %d junctions, %d graph crosswalks" % [
		keys.size(), known, new_bad, str(by_check), _chunk.footpaths.size(), _junctions.size(), _graph_crosswalks.size()]
	if _selftest:
		var missing := PackedStringArray()
		for chk: String in ["ROAD", "LANE", "SPACING", "CROSSING", "HEIGHT", "WALL"]:
			var hit := false
			for k: String in keys:
				var v: Dictionary = _violations[k]
				hit = hit or (v["check"] == chk and not bool(v["known"]))
			if not hit:
				missing.append(chk)
		if missing.is_empty() and _errors.is_empty():
			print("PASS street_furniture_audit selftest: every check caught its injected prop; " + summary)
			get_tree().quit(0)
		else:
			print("FAIL street_furniture_audit selftest: no VIOLATION from %s; %s" % [str(missing), summary])
			get_tree().quit(1)
		return
	if new_bad == 0 and _errors.is_empty():
		print("PASS street_furniture_audit: " + summary)
		get_tree().quit(0)
	else:
		if new_bad > 0:
			push_error("Assertion failed: street_furniture_audit: %d violations involve new city-kit props (see VIOLATION lines)" % new_bad)
		print("FAIL street_furniture_audit: " + summary)
		get_tree().quit(1)


func _fail_now(msg: String) -> void:
	push_error("Assertion failed: street_furniture_audit: " + msg)
	print("FAIL street_furniture_audit: " + msg)
	get_tree().quit(1)
