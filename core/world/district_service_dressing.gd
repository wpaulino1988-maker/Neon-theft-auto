class_name DistrictServiceDressing
extends RefCounted
## Phase 1 back-of-house and roadworks dressing for Downtown: dumpsters, commercial bins, bags
## and cardboard at building service sides, plus two off-carriageway worksites.
##
## Positions are chunk-local and come from the deterministic building layout (district seed
## 1001). Each building-backed group names the wall face it leans on and is skipped unless a
## placed building really has that face, and every group is skipped if any prop would stand
## inside a building rect, so a layout change can never leave a dumpster floating in a plaza or
## buried in a tower. Hero buildings are fixed, so their groups need no wall check. Traffic
## turns back at lasting obstacles, so nothing here touches a lane.
##
## Ground: the plaza tiles are visual only (top PLAZA_Y over the smooth height) while the solid
## ground below is the coarse terrain mesh, and the worksite verge is lowered again by the
## deferred road carve after this build. Neither can be predicted here without the height
## function, so each cluster stands on its own solid pad (a concrete service apron, or an
## asphalt patch at the dig) whose top is the props' base height. The pad is what the player,
## the props and the physics-ray audit all stand on.

const PLAZA_Y := 0.06       # visual plaza tile top (DistrictStreetBuilder plaza tiles)
const APRON_Y := PLAZA_Y + 0.02   # service apron: 2 cm proud of the plaza, no z-fighting
const WALK_Y := DistrictStreetBuilder.PAVED_TOP   # sidewalk slab top
## Worksite 1 patch top. The carved verge there measured -0.08..-0.29 by ray, so a top just
## above the highest point keeps every base on the patch.
const WORK_PAD_Y := -0.06
const PAD_MARGIN := 0.75    # pad reaches this far past the outermost prop pivots
const PAD_BOTTOM := -0.8    # below the deepest road carve (CARVE_DEPTH 0.45 under the road)

# Wall checks: [face, wall coordinate, span min, span max]. Face is the building rect edge the
# props lean on: "x+" its max-x edge, "x-" min-x, "z+" max-z, "z-" min-z.
# Pads: "apron" (concrete, top APRON_Y), "patch" (asphalt, top WORK_PAD_Y) or none.
# Entries: [asset, x, y, z, yaw, collider size in world axes (Vector3.ZERO for none)].
const GROUPS := [
	{
		# Alley between two towers behind the pilot block, against the west tower's east wall.
		# Bins, a bag and the dumpster in one file along the wall; a second bag and the open
		# box sit out from its ends, never under it.
		"wall": ["x+", 29.96, -52.0, -46.0],
		"pad": "apron",
		"props": [
			["city_bin_commercial", 30.40, APRON_Y, -46.20, 0.05, Vector3(0.6, 1.0, 0.6)],
			["city_bin_commercial", 30.40, APRON_Y, -47.25, -0.12, Vector3(0.6, 1.0, 0.6)],
			["trashbag", 30.55, APRON_Y, -48.40, 1.4, Vector3.ZERO],
			["street_trashbag_b", 31.85, APRON_Y, -47.70, 2.1, Vector3.ZERO],
			["city_dumpster", 30.93, APRON_Y, -50.40, PI, Vector3(1.44, 1.47, 2.13)],
			["street_cardboard_closed", 30.50, APRON_Y, -52.45, 0.1, Vector3.ZERO],
			["street_cardboard_open", 31.95, APRON_Y, -52.75, -0.35, Vector3.ZERO],
		],
	},
	{
		# Retail recycling at the east tower's rear face; no dumpster here.
		"wall": ["z-", -47.50, 53.0, 57.9],
		"pad": "apron",
		"props": [
			["city_bin_commercial", 55.55, APRON_Y, -48.00, PI, Vector3(0.6, 1.0, 0.6)],
			["city_bin_commercial", 56.60, APRON_Y, -48.05, PI - 0.1, Vector3(0.6, 1.0, 0.6)],
			["boxes", 52.75, APRON_Y, -47.95, PI + 0.25, Vector3(0.45, 0.8, 0.45)],
			["crate", 52.20, APRON_Y, -47.95, -0.15, Vector3(0.4, 0.55, 0.4)],
			["crate", 52.22, APRON_Y + 0.265, -47.94, 0.12, Vector3.ZERO],
			["street_trashbag_b", 57.75, APRON_Y, -48.35, 1.3, Vector3.ZERO],
		],
	},
	{
		# Courtyard off the x=85 avenue: dumpster on the south tower's north face, bags at its
		# east end.
		"wall": ["z+", -55.67, 114.0, 118.0],
		"pad": "apron",
		"props": [
			["city_dumpster", 115.50, APRON_Y, -54.70, PI * 0.5, Vector3(2.13, 1.47, 1.44)],
			["trashbag", 117.55, APRON_Y, -55.05, 0.2, Vector3.ZERO],
			["street_trashbag_b", 117.85, APRON_Y, -53.95, 2.6, Vector3.ZERO],
		],
	},
	{
		# The same courtyard's opposite wall: bins awaiting collection.
		"wall": ["z-", -36.32, 119.0, 123.0],
		"pad": "apron",
		"props": [
			["city_bin_commercial", 121.00, APRON_Y, -36.95, PI + 0.04, Vector3(0.6, 1.0, 0.6)],
			["city_bin_commercial", 122.05, APRON_Y, -36.90, PI - 0.1, Vector3(0.6, 1.0, 0.6)],
			["street_cardboard_closed", 119.85, APRON_Y, -37.05, 0.1, Vector3.ZERO],
		],
	},
	{
		# Speed shop rear: parts packaging. Dumpster on the solid corner, clear of the glass.
		"hero": true,
		"lamp_wall": ["z+", 36.00],
		"pad": "apron",
		"props": [
			["city_dumpster", -47.60, APRON_Y, 37.20, PI * 0.5, Vector3(2.13, 1.47, 1.44)],
			["street_cardboard_closed", -49.75, APRON_Y, 37.00, 0.4, Vector3.ZERO],
			["crate", -49.85, APRON_Y, 38.10, -0.3, Vector3(0.4, 0.28, 0.4)],
			["crate", -50.32, APRON_Y, 38.18, 0.2, Vector3(0.4, 0.28, 0.4)],
		],
	},
	{
		# Speed shop rear, far end: one bin and a bag.
		"hero": true,
		"lamp_wall": ["z+", 36.22],
		"pad": "apron",
		"props": [
			["city_bin_commercial", -28.60, APRON_Y, 36.85, 0.0, Vector3(0.6, 1.0, 0.6)],
			["trashbag", -29.80, APRON_Y, 37.00, -0.2, Vector3.ZERO],
		],
	},
	{
		# Bank rear: kept tidy, two bins only.
		"hero": true,
		"lamp_wall": ["z-", -38.25],
		"pad": "apron",
		"props": [
			["city_bin_commercial", -23.05, APRON_Y, -38.90, PI, Vector3(0.6, 1.0, 0.6)],
			["city_bin_commercial", -24.10, APRON_Y, -38.95, PI + 0.08, Vector3(0.6, 1.0, 0.6)],
		],
	},
	{
		# Worksite 1: utility dig beside the parking garage, on an asphalt patch, fenced in red
		# water barriers with a crew gap on the garage side.
		"hero": true,
		"pad": "patch",
		"props": [
			["street_barrier_red", 18.15, WORK_PAD_Y, 16.70, 0.0, Vector3(1.31, 1.06, 0.65)],
			["street_barrier_red", 19.85, WORK_PAD_Y, 16.70, 0.03, Vector3(1.31, 1.06, 0.65)],
			["street_barrier_red", 16.70, WORK_PAD_Y, 18.25, PI * 0.5, Vector3(0.65, 1.06, 1.31)],
			["street_barrier_red", 16.75, WORK_PAD_Y, 19.95, PI * 0.5 + 0.02, Vector3(0.65, 1.06, 1.31)],
			["street_crowd_barrier", 18.60, WORK_PAD_Y, 21.40, 0.08, Vector3(2.16, 1.17, 0.12)],
			["street_traffic_drum", 16.40, WORK_PAD_Y, 16.30, 0.0, Vector3(0.7, 1.0, 0.7)],
			["street_cone", 21.30, WORK_PAD_Y, 17.20, 0.0, Vector3.ZERO],
			["street_cone", 21.40, WORK_PAD_Y, 20.60, 0.6, Vector3.ZERO],
		],
	},
	{
		# Worksite 2: trench behind the walk on the south arm's east side. Barriers stand on the
		# back strip (lateral 10.6) so the walking lane stays open; cones mark the verge. The
		# verge heights are per-spot ray readings (they pass the audit); the carve's blend there
		# is too coarse in the terrain mesh to derive them from CARVE_DEPTH.
		"hero": true,
		# Dug earth heaped along the trench line, so the barriers guard something: [x, z,
		# length along Z, width, height above the verge, yaw]. The verge sits about -0.24.
		"spoil": [
			[12.55, -30.5, 2.8, 1.5, 0.80, 0.05],
			[12.65, -33.3, 2.4, 1.35, 0.66, -0.08],
			[12.5, -35.8, 2.0, 1.2, 0.52, 0.12],
		],
		# Steel road plates over the open trench between the barriers and the spoil:
		# [x, z, yaw]. 1.0 x 2.4 m, 25 mm thick.
		"plates": [[11.25, -31.0, 0.02], [11.25, -33.5, -0.03]],
		"props": [
			["street_crowd_barrier", 10.60, WALK_Y, -29.25, PI * 0.5 + 0.03, Vector3(0.12, 1.17, 2.16)],
			["street_crowd_barrier", 10.60, WALK_Y, -31.75, PI * 0.5 - 0.02, Vector3(0.12, 1.17, 2.16)],
			["street_crowd_barrier", 10.60, WALK_Y, -34.25, PI * 0.5 + 0.01, Vector3(0.12, 1.17, 2.16)],
			["street_crowd_barrier", 10.60, WALK_Y, -36.75, PI * 0.5 - 0.03, Vector3(0.12, 1.17, 2.16)],
			["street_traffic_drum", 10.60, WALK_Y, -27.10, 0.0, Vector3(0.7, 1.0, 0.7)],
			["street_traffic_drum", 10.65, WALK_Y, -38.90, 0.4, Vector3(0.7, 1.0, 0.7)],
			["street_cone", 13.0, -0.24, -28.4, 0.0, Vector3.ZERO],
			["street_cone", 14.4, -0.22, -29.5, 0.9, Vector3.ZERO],
			["street_cone", 14.5, -0.22, -35.8, 2.1, Vector3.ZERO],
			["street_cone", 13.0, -0.27, -37.3, 0.4, Vector3.ZERO],
			["street_cardboard_open", 13.90, -0.23, -34.6, 0.5, Vector3.ZERO],
		],
	},
]


static func build(chunk: DistrictChunk3D) -> void:
	if chunk.district_id != "downtown" or chunk._low_quality or Engine.is_editor_hint():
		return
	for group: Dictionary in GROUPS:
		build_group(chunk, group)


## One cluster with its pad and lamp. DowntownBlockDresser uses it for the other blocks, whose
## groups may give "pad_y" where the ground is not near zero.
static func build_group(chunk: DistrictChunk3D, group: Dictionary) -> void:
	if not group.get("hero", false) and not _has_wall(chunk, group["wall"] as Array):
		return
	if _hits_building(chunk, group["props"] as Array):
		return
	_build_pad(chunk, group)
	_build_spoil(chunk, group)
	_build_plates(chunk, group)
	_build_wall_lamp(chunk, group)
	for prop: Array in group["props"]:
		var pos := Vector3(float(prop[1]), _on_paving(chunk, float(prop[1]), float(prop[2]), float(prop[3])), float(prop[3]))
		var tf := Transform3D(Basis(Vector3.UP, float(prop[4])), pos)
		var asset := str(prop[0])
		var cull := 180.0 if asset.contains("dumpster") else 110.0
		chunk._push_world_prop(asset, tf, cull)
		var col := prop[5] as Vector3
		if col != Vector3.ZERO:
			# Collider sizes are written in world axes for the placed yaw.
			chunk._push_batch_box_collider(Transform3D(Basis.IDENTITY, pos + Vector3.UP * col.y * 0.5), col)


## What was set down on the low verge beside a street stands on the paving where that covers it now.
static func _on_paving(chunk: DistrictChunk3D, x: float, y: float, z: float) -> float:
	return maxf(y, DistrictPaving.top_over(chunk, Vector2(x, z))) if y < 0.0 else y


## Solid pad under a cluster, top at the props' base, reaching below any carve.
static func _build_pad(chunk: DistrictChunk3D, group: Dictionary) -> void:
	var kind := str(group.get("pad", ""))
	if kind == "":
		return
	var top := float(group.get("pad_y", APRON_Y if kind == "apron" else WORK_PAD_Y))
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for prop: Array in group["props"]:
		var p := Vector2(float(prop[1]), float(prop[3]))
		# Dumpsters are 2.13 m long with lids, so their end must not hang off the apron.
		var m := Vector2.ONE * (1.4 if str(prop[0]).contains("dumpster") else PAD_MARGIN)
		lo = Vector2(minf(lo.x, p.x - m.x), minf(lo.y, p.y - m.y))
		hi = Vector2(maxf(hi.x, p.x + m.x), maxf(hi.y, p.y + m.y))
	var parent: Node3D = chunk._sidewalks_root if is_instance_valid(chunk._sidewalks_root) else chunk._gen_root
	# The plaza paving (same world-triplanar texture), a shade darker where bins stand.
	var mat: Material = Build.bin_pad_mat() if kind == "apron" \
			else Build.matte(Color(0.10, 0.10, 0.11), 0.92)
	var depth := top - PAD_BOTTOM
	var mid := (lo + hi) * 0.5
	var pad := Build.add_solid_box(parent, Vector3(hi.x - lo.x, depth, hi.y - lo.y), Vector3(mid.x, top - depth * 0.5, mid.y), mat)
	for ch: Node in pad.get_children():
		if ch is GeometryInstance3D:
			(ch as GeometryInstance3D).visibility_range_end = 160.0
			(ch as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Earth heaps: flattened ellipsoids sunk so only the crown shows, with a low collider so the
## player steps over rather than through them. No shadow casting (tiny, and cheap to skip).
const VERGE_Y := -0.24
static var _soil_mat: StandardMaterial3D = null


static func _build_spoil(chunk: DistrictChunk3D, group: Dictionary) -> void:
	var heaps: Array = group.get("spoil", [])
	if heaps.is_empty():
		return
	if _soil_mat == null:
		_soil_mat = StandardMaterial3D.new()
		var dir := "res://assets/textures/terrain/gravel_dirt/"
		_soil_mat.albedo_texture = load(dir + "albedo.png") as Texture2D
		_soil_mat.albedo_color = Color(0.50, 0.38, 0.27)  # damp, freshly turned earth
		_soil_mat.normal_enabled = true
		_soil_mat.normal_texture = load(dir + "normal.png") as Texture2D
		_soil_mat.roughness_texture = load(dir + "roughness.png") as Texture2D
		_soil_mat.uv1_triplanar = true
		_soil_mat.uv1_scale = Vector3.ONE * 0.9
		_soil_mat.vertex_color_use_as_albedo = true
	var parent: Node3D = chunk._sidewalks_root if is_instance_valid(chunk._sidewalks_root) else chunk._gen_root
	var i := 0
	for h: Array in heaps:
		var length := float(h[2])
		var width := float(h[3])
		var height := float(h[4])
		var mi := MeshInstance3D.new()
		mi.mesh = _heap_mesh(length, width, height, 7311 + i * 97)
		mi.material_override = _soil_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 140.0
		mi.add_to_group(&"phase1_dressing")
		var foot := _on_paving(chunk, float(h[0]), VERGE_Y, float(h[1]))
		mi.transform = Transform3D(Basis(Vector3.UP, float(h[5])), Vector3(float(h[0]), foot, float(h[1])))
		parent.add_child(mi)
		chunk._push_batch_box_collider(Transform3D(Basis(Vector3.UP, float(h[5])), Vector3(float(h[0]), foot + height * 0.35, float(h[1]))),
				Vector3(width * 0.8, height * 0.7, length * 0.8))
		i += 1


## A spoil heap as dug earth really lies: a long mound at about the angle of repose, a
## slumped, uneven crest, lumps and clods, and a skirt that tucks under the verge so it
## grows out of the ground. Darker and wetter toward the base (vertex colour).
static func _heap_mesh(length: float, width: float, height: float, seed_val: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.frequency = 1.6
	noise.fractal_octaves = 3
	var clods := FastNoiseLite.new()
	clods.seed = seed_val + 1
	clods.noise_type = FastNoiseLite.TYPE_CELLULAR
	clods.frequency = 5.5
	const NX := 26
	const NZ := 34
	var hx := width * 0.5 * 1.35
	var hz := length * 0.5 * 1.25
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: Array[Vector3] = []
	var cols: Array[Color] = []
	for iz in NZ + 1:
		for ix in NX + 1:
			var x := lerpf(-hx, hx, float(ix) / NX)
			var z := lerpf(-hz, hz, float(iz) / NZ)
			# Elliptical distance with a wobbling outline, so the footprint is not an oval.
			var wob := 1.0 + 0.12 * noise.get_noise_2d(x * 0.7 + 11.0, z * 0.7)
			var r := Vector2(x / (width * 0.5), z / (length * 0.5)).length() / wob
			var y := -0.06  # skirt tucked under the verge
			if r < 1.0:
				var prof := pow(1.0 - r * r, 0.85)          # steep sides, rounded top
				var slump := 1.0 - 0.18 * absf(noise.get_noise_2d(z * 0.9, 3.0))  # uneven crest
				y = height * prof * slump - 0.06 * (1.0 - prof)
				y += height * 0.13 * noise.get_noise_2d(x * 2.2, z * 2.2) * prof
				y += 0.06 * maxf(0.0, -clods.get_noise_2d(x, z)) * prof  # clods
			verts.append(Vector3(x, y, z))
			var wet := clampf(1.0 - y / maxf(height * 0.45, 0.01), 0.0, 1.0)
			cols.append(Color(1.0, 1.0, 1.0).lerp(Color(0.62, 0.58, 0.55), wet))
	for iz in NZ:
		for ix in NX:
			var a := iz * (NX + 1) + ix
			var b := a + 1
			var c := a + NX + 1
			var d := c + 1
			for idx: int in [a, b, c, b, d, c]:  # clockwise from above = front face in Godot
				st.set_color(cols[idx])
				st.add_vertex(verts[idx])
	st.generate_normals()
	return st.commit()


static var _plate_mat: StandardMaterial3D = null


## Steel trench plates: dark, worn steel with the verge showing round them.
static func _build_plates(chunk: DistrictChunk3D, group: Dictionary) -> void:
	var plates: Array = group.get("plates", [])
	if plates.is_empty():
		return
	if _plate_mat == null:
		_plate_mat = Build.pbr("Concrete034", Color(0.20, 0.20, 0.21), 0.6, 0.55, 0.65)
	var parent: Node3D = chunk._sidewalks_root if is_instance_valid(chunk._sidewalks_root) else chunk._gen_root
	for pl: Array in plates:
		var body := Build.add_solid_box(parent, Vector3(1.0, 0.05, 2.4), Vector3(float(pl[0]), _on_paving(chunk, float(pl[0]), VERGE_Y, float(pl[1])) + 0.02, float(pl[1])), _plate_mat,
				2, Vector3(0.0, rad_to_deg(float(pl[2])), 0.0))
		for ch: Node in body.get_children():
			if ch is GeometryInstance3D:
				(ch as GeometryInstance3D).visibility_range_end = 120.0
				(ch as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ch.add_to_group(&"phase1_dressing")


## Wall-pack bulkhead over each service door: a small dark housing 3 m up with a warm
## lens, and one dim shadowless spot aimed down and out over the bins. Fades out past
## 45 m so only nearby ones cost anything.
const LAMP_H := 3.0
const LAMP_ENERGY := 6.0

## The wall lamps' glass: dark by day, lit by the same hours as the light in it.
static func lens_mat() -> Material:
	return WorldPropAssets.get_lamp_lens_mat(Color(1.0, 0.76, 0.50),
			WorldBiomeDecorator.SERVICE_LAMP_ON, WorldBiomeDecorator.SERVICE_LAMP_FULL)

static var _lamp_housing_mat: StandardMaterial3D = null
static var _lamp_lens_mat: Material = null


static func _build_wall_lamp(chunk: DistrictChunk3D, group: Dictionary) -> void:
	var wall: Array = group.get("wall", group.get("lamp_wall", []))
	if wall.is_empty():
		return
	var props: Array = group["props"]
	var c := Vector2.ZERO
	for pr: Array in props:
		c += Vector2(float(pr[1]), float(pr[3]))
	c /= float(props.size())
	var face := str(wall[0])
	var coord := float(wall[1])
	var out := Vector3.ZERO
	var at := Vector3.ZERO
	match face:
		"x+": out = Vector3.RIGHT; at = Vector3(coord, 0.0, c.y)
		"x-": out = Vector3.LEFT; at = Vector3(coord, 0.0, c.y)
		"z+": out = Vector3.BACK; at = Vector3(c.x, 0.0, coord)
		"z-": out = Vector3.FORWARD; at = Vector3(c.x, 0.0, coord)
		_: return
	var base_y := float(group.get("pad_y", APRON_Y if str(group.get("pad", "")) == "apron" else WALK_Y))
	at.y = base_y + LAMP_H
	if _lamp_housing_mat == null:
		_lamp_housing_mat = Build.metal(Color(0.16, 0.17, 0.18), 0.55, 0.5)
		_lamp_lens_mat = lens_mat()
	var parent: Node3D = chunk._sidewalks_root if is_instance_valid(chunk._sidewalks_root) else chunk._gen_root
	var root := Node3D.new()
	root.name = "ServiceWallLamp"
	root.add_to_group(&"phase1_dressing")
	# Local frame: +Z points out of the wall.
	root.transform = Transform3D(Basis.looking_at(-out, Vector3.UP), at)
	parent.add_child(root)
	var housing := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.32, 0.22, 0.16)
	housing.mesh = hb
	housing.material_override = _lamp_housing_mat
	housing.position = Vector3(0.0, 0.0, 0.08)
	housing.visibility_range_end = 90.0
	root.add_child(housing)
	var lens := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.24, 0.02, 0.11)
	lens.mesh = lb
	lens.material_override = _lamp_lens_mat
	lens.position = Vector3(0.0, -0.115, 0.09)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.visibility_range_end = 120.0
	root.add_child(lens)
	var spot := SpotLight3D.new()
	spot.light_color = Color(1.0, 0.76, 0.50)  # ~3000 K, warmer than the street LEDs
	spot.light_energy = LAMP_ENERGY  # street poles run 18 from 7.5 m; this is ~half their pool at 3 m
	spot.light_specular = 0.3
	spot.spot_range = 9.0
	spot.spot_angle = 58.0
	spot.spot_attenuation = 1.2
	spot.shadow_enabled = false
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = 45.0
	spot.distance_fade_length = 15.0
	# Aim down and about 30 degrees out from the wall (local +Z), over the bins.
	spot.transform = Transform3D(Basis.looking_at(Vector3(0.0, -1.0, 0.55).normalized(), Vector3.UP), Vector3(0.0, -0.13, 0.12))
	spot.visible = false  # WorldBiomeDecorator lights them at dusk with the street lamps
	spot.add_to_group(&"service_wall_spot")
	root.add_child(spot)


## True when the named face of some building rect lies on the wall line and covers its span.
static func _has_wall(chunk: DistrictChunk3D, wall: Array) -> bool:
	var face := str(wall[0])
	var coord := float(wall[1])
	for r: Rect2 in chunk.building_rects:
		var f: float
		var span_lo: float
		var span_hi: float
		match face:
			"x+": f = r.end.x
			"x-": f = r.position.x
			"z+": f = r.end.y
			"z-": f = r.position.y
			_: return false
		if face.begins_with("x"):
			span_lo = r.position.y
			span_hi = r.end.y
		else:
			span_lo = r.position.x
			span_hi = r.end.x
		if absf(f - coord) < 0.6 and span_lo <= float(wall[2]) and span_hi >= float(wall[3]):
			return true
	return false


## True when any prop pivot of the group stands inside a placed building rect.
static func _hits_building(chunk: DistrictChunk3D, props: Array) -> bool:
	for prop: Array in props:
		var p := Vector2(float(prop[1]), float(prop[3]))
		for r: Rect2 in chunk.building_rects:
			if r.has_point(p):
				return true
	return false
