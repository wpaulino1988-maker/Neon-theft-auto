@tool
class_name CoastalLandmarks3D
extends Node3D
## Spawns 10 coastal landmarks around the island perimeter with dramatic RDR2/GTA 6-style
## layered sea cliffs, sheltered sandy coves, natural sea arches, and boat-accessible
## sea caves anchored right at the waterline (y = 0.0) over submerged ocean seabed.
##
## Boat-accessible openings (all clear on PhysicsLayers.STATIC, submerged floor):
##   - Smuggler's Echo Grotto (coast_smuggler_cave): 16m W x 10m H mouth, 38m deep cavern
##   - Bioluminescent Tidal Cave (coast_glowworm_cave): 15m W x 9.5m H mouth, 36m deep cavern
##   - Basalt Organ-Pipe Cliffs (coast_basalt_stacks): 14m W x 9m H mouth, 32m deep sea cave
##   - Thunder-Spout Sea Arch (coast_thunder_arch): 20m W x 12m H navigable open sea arch

# [id, name, kind, x, z, color_hex]
const LANDMARKS := [
	["coast_mystery_pier", "Mystery Stilted Pier", "boardwalk_pier", 930.0, 195.0, 0xFFAA33],
	["coast_shipwreck_cove", "Shipwreck Tide Cove", "beach_wreck", 130.0, 895.0, 0xE6B86A],
	["coast_thunder_arch", "Thunder-Spout Sea Arch", "cliff_arch", -415.0, 785.0, 0x44CCFF],
	["coast_smuggler_cave", "Smuggler's Echo Grotto", "sea_cave", -845.0, 410.0, 0xFF8844],
	["coast_basalt_stacks", "Basalt Organ-Pipe Cliffs", "basalt_cliffs", -865.0, -155.0, 0x8899AA],
	["coast_highlands_falls", "Emerald Coastal Cascade", "waterfall", -645.0, -645.0, 0x33EECC],
	["coast_blacksand_spit", "Black-Sand Ribcage Spit", "beach_blacksand", -195.0, -915.0, 0xDDCCBB],
	["coast_glowworm_cave", "Bioluminescent Tidal Cave", "glow_cave", 320.0, -885.0, 0x66EEFF],
	["coast_twin_falls", "Twin Curtain Gorge Falls", "twin_falls", 705.0, -550.0, 0x33DDFF],
	["coast_cliff_skywalk", "Cantilever Glass Skywalk", "boardwalk_skywalk", 885.0, -185.0, 0xAADDFF],
]

# Shared material cache rebuilt per rebuild() to keep draw calls minimal.
var _mat_cliff: Material
var _mat_cliff_dark: Material
var _mat_cliff_cavern: Material
var _mat_basalt: Material
var _mat_basalt_cavern: Material
var _mat_moss: Material
var _mat_sand: Material
var _mat_black_sand: Material
var _mat_wood: Material
var _mat_rust: Material

# Recorded cave/arch telemetry for runtime queries & verification.
var sea_caves: Array[Dictionary] = []

func _ready() -> void:
	rebuild()

func _init_materials() -> void:
	_mat_cliff = Build.landmark_mat("rock", Color(0.42, 0.39, 0.36), 0.92)
	_mat_cliff_dark = Build.landmark_mat("rock", Color(0.26, 0.25, 0.25), 0.95)
	_mat_cliff_cavern = Build.landmark_mat("rock", Color(0.14, 0.14, 0.16), 0.97)
	_mat_basalt = Build.landmark_mat("basalt", Color(0.22, 0.24, 0.28), 0.88)
	_mat_basalt_cavern = Build.landmark_mat("basalt", Color(0.10, 0.12, 0.16), 0.95)
	_mat_moss = Build.landmark_mat("moss", Color(0.26, 0.36, 0.25), 0.91)
	_mat_sand = Build.matte(Color(0.68, 0.60, 0.44), 0.94)
	_mat_black_sand = Build.matte(Color(0.18, 0.18, 0.20), 0.92)
	_mat_wood = Build.landmark_mat("wood", Color(0.46, 0.32, 0.20), 0.88)
	_mat_rust = Build.landmark_mat("rust", Color(0.42, 0.22, 0.14), 0.92)

func _sample_y(x: float, z: float) -> float:
	var parent_world := get_parent()
	if parent_world != null:
		var terrain := parent_world.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
		if terrain != null:
			return terrain.sample_height(x, z)
	return 1.5

func _snap_to_coastline(lx: float, lz: float, min_h: float) -> Vector3:
	var dir := Vector2(lx, lz)
	var dist := dir.length()
	if dist < 10.0:
		return Vector3(lx, maxf(min_h, _sample_y(lx, lz)), lz)
	dir /= dist
	var cur_d := dist
	var h := _sample_y(lx, lz)
	# March inward toward land if the nominal coordinate sits out in the ocean.
	while h < min_h and cur_d > 790.0:
		cur_d -= 6.0
		h = _sample_y(dir.x * cur_d, dir.y * cur_d)
	return Vector3(dir.x * cur_d, maxf(0.2, h), dir.y * cur_d)

## Finds the radial coastline point right at the submerged shelf (target_depth < 0)
## so boat-accessible sea caves & arches sit at y = 0.0 over deep navigable water.
## Stays strictly outside the coastal_ring_highway (radius > 815m).
func _snap_to_waterline(lx: float, lz: float, target_depth := -2.2) -> Vector3:
	var dir := Vector2(lx, lz)
	var dist := dir.length()
	if dist < 10.0:
		return Vector3(lx, 0.0, lz)
	dir /= dist
	var cur_d := maxf(dist, 825.0)
	var h := _sample_y(dir.x * cur_d, dir.y * cur_d)
	# If too shallow/on land, march outward into ocean until water is deep enough for boats.
	while h > target_depth and cur_d < 1080.0:
		cur_d += 6.0
		h = _sample_y(dir.x * cur_d, dir.y * cur_d)
	# If way too far offshore in deep ocean, march inward until reaching the coastal shelf.
	while h < -5.8 and cur_d > 825.0:
		cur_d -= 6.0
		h = _sample_y(dir.x * cur_d, dir.y * cur_d)
	return Vector3(dir.x * cur_d, 0.0, dir.y * cur_d)

func _record_cave(id: String, title: String, root: Node3D, mouth_local: Vector3, mouth_w: float, mouth_h: float, depth: float, is_arch := false) -> void:
	var world_mouth := root.transform * mouth_local
	sea_caves.append({
		"id": id,
		"name": title,
		"position": root.position,
		"mouth_world": world_mouth,
		"mouth_width": mouth_w,
		"mouth_height": mouth_h,
		"depth": depth,
		"is_arch": is_arch,
	})

func rebuild() -> void:
	for ch in get_children():
		ch.queue_free()
	sea_caves.clear()
	_init_materials()

	for spec: Array in LANDMARKS:
		var id: String = str(spec[0])
		var title: String = str(spec[1])
		var kind: String = str(spec[2])
		var lx: float = float(spec[3])
		var lz: float = float(spec[4])
		var col := Color.hex(int(spec[5]) * 256 + 255)
		var root := Node3D.new()
		root.name = "Landmark_" + id

		var is_waterline := kind in ["sea_cave", "glow_cave", "cliff_arch", "basalt_cliffs"]
		var snapped: Vector3
		if is_waterline:
			snapped = _snap_to_waterline(lx, lz, -2.0)
		else:
			var min_land_h := 0.75 if kind in ["boardwalk_pier", "beach_wreck", "beach_blacksand"] else 1.8
			snapped = _snap_to_coastline(lx, lz, min_land_h)
		var base_y := snapped.y
		root.position = snapped
		# Local +Z faces outward toward open ocean; -Z points inland into the headland.
		root.rotation.y = atan2(snapped.x, snapped.z)
		add_child(root)

		var poi := PoiMarker3D.new()
		poi.name = "PoiMarker"
		poi.poi_id = id
		poi.display_name = title
		poi.category = "landmark"
		poi.marker_color = col
		poi.position = Vector3(0.0, 14.0 if is_waterline else 5.0, 12.0 if is_waterline else 0.0)
		root.add_child(poi)

		match kind:
			"boardwalk_pier":
				_build_mystery_pier(root)
			"beach_wreck":
				_build_shipwreck_cove(root)
			"cliff_arch":
				_build_thunder_arch(root)
				_record_cave(id, title, root, Vector3(0.0, 0.0, 26.0), 20.0, 12.0, 18.0, true)
			"sea_cave":
				_build_smuggler_cave(root)
				_record_cave(id, title, root, Vector3(0.0, 0.0, 32.0), 16.0, 10.0, 38.0, false)
			"basalt_cliffs":
				_build_basalt_stacks(root)
				_record_cave(id, title, root, Vector3(0.0, 0.0, 28.0), 14.0, 9.0, 32.0, false)
			"waterfall":
				_build_highlands_falls(root, base_y)
			"beach_blacksand":
				_build_blacksand_spit(root)
			"glow_cave":
				_build_glowworm_cave(root)
				_record_cave(id, title, root, Vector3(0.0, 0.0, 30.0), 15.0, 9.5, 36.0, false)
			"twin_falls":
				_build_twin_falls(root, base_y)
			"boardwalk_skywalk":
				_build_cliff_skywalk(root)

# --- Procedural noise & sculpted rock geometry helpers ---

static func _hash_f(x: float, y: float, z: float, seed_v: float) -> float:
	var n := sin(x * 12.9898 + y * 78.233 + z * 37.719 + seed_v * 19.31) * 43758.5453
	return (n - floorf(n)) * 2.0 - 1.0

static func _strata_disp(p: Vector3, seed_v: float, amp: float, strata_freq: float) -> float:
	var wave := sin(p.x * 0.14 + seed_v) * cos(p.z * 0.11 - seed_v * 0.7)
	var ridge := absf(sin(p.z * 0.21 + p.x * 0.09 + seed_v * 1.4)) * 0.65
	var strata := sin(p.y * strata_freq + p.x * 0.06 + p.z * 0.05) * 0.55
	var fine := _hash_f(floorf(p.x * 0.35), floorf(p.y * 0.45), floorf(p.z * 0.35), seed_v) * 0.28
	return (wave * 0.65 + ridge * 0.55 + strata + fine) * amp

func _add_static_box(body: StaticBody3D, size: Vector3, pos: Vector3, rot_deg := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	cs.rotation_degrees = rot_deg
	body.add_child(cs)

func _create_static_body(parent: Node3D, node_name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	parent.add_child(body)
	return body

## Builds a dramatic sculpted coastal cliff mass with horizontal strata shelves and overhangs.
func _add_sculpted_cliff(parent: Node3D, size: Vector3, pos: Vector3, material: Material, seed_v: float,
		with_collider := true, rot_y := 0.0, overhang := 0.14) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var seg_u := 10
	var seg_v := 6
	var rx := size.x * 0.5
	var ry := size.y * 0.5
	var rz := size.z * 0.5

	var ring_pts: Array = []
	for iv in range(seg_v + 1):
		var v := float(iv) / float(seg_v) # 0 = base, 1 = summit
		var y := -ry + v * size.y
		# Taper slightly at summit; bulge slightly near upper-mid for coastal overhang silhouette.
		var base_flare := lerpf(1.18, 1.0, smoothstep(0.0, 0.25, v))
		var oh_bulge := sin(smoothstep(0.35, 0.92, v) * PI) * overhang
		var top_pinch := lerpf(1.0, 0.72, smoothstep(0.76, 1.0, v))
		var scale_xz := base_flare * (1.0 + oh_bulge) * top_pinch
		var ring: Array[Vector3] = []
		for iu in range(seg_u):
			var a := float(iu) / float(seg_u) * TAU
			var ca := cos(a)
			var sa := sin(a)
			# Rounded squarish profile so cliffs interlock like natural headlands
			var sx := signf(ca) * pow(absf(ca), 0.72)
			var sz := signf(sa) * pow(absf(sa), 0.72)
			var p := Vector3(sx * rx * scale_xz, y, sz * rz * scale_xz)
			var d := _strata_disp(p, seed_v, minf(rx, rz) * 0.18 + 0.6, 0.85)
			p.x += sx * d
			p.z += sz * d
			if iv == seg_v:
				p.y += sin(a * 3.0 + seed_v) * (size.y * 0.04)
			ring.append(p)
		ring_pts.append(ring)

	# Clockwise when viewed from outside the cliff.
	for iv in range(seg_v):
		var r0: Array = ring_pts[iv]
		var r1: Array = ring_pts[iv + 1]
		for iu in range(seg_u):
			var i_next := (iu + 1) % seg_u
			var p00: Vector3 = r0[iu]
			var p10: Vector3 = r0[i_next]
			var p01: Vector3 = r1[iu]
			var p11: Vector3 = r1[i_next]
			st.add_vertex(p00)
			st.add_vertex(p10)
			st.add_vertex(p11)
			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p01)

	# Top cap
	var top_ring: Array = ring_pts[seg_v]
	var top_center := Vector3(0.0, ry + 0.4, 0.0)
	for iu in range(seg_u):
		var i_next := (iu + 1) % seg_u
		var a0: Vector3 = top_ring[iu]
		var a1: Vector3 = top_ring[i_next]
		st.add_vertex(top_center)
		st.add_vertex(a0)
		st.add_vertex(a1)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material
	mi.position = pos
	mi.rotation.y = rot_y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 900.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	parent.add_child(mi)

	if with_collider:
		var body := _create_static_body(parent, "CliffCollider")
		body.position = pos
		body.rotation.y = rot_y
		_add_static_box(body, Vector3(size.x * 0.90, size.y * 0.95, size.z * 0.90), Vector3.ZERO)
	return mi

## Builds a curved sandy/rocky cove apron slab along shoreline coves.
func _add_cove_beach(parent: Node3D, width: float, depth: float, pos: Vector3, mat: Material, seed_v: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 8
	var nz := 4
	for iz in range(nz):
		var tz0 := float(iz) / float(nz)
		var tz1 := float(iz + 1) / float(nz)
		for ix in range(nx):
			var tx0 := float(ix) / float(nx)
			var tx1 := float(ix + 1) / float(nx)
			var p00 := _cove_pt(tx0, tz0, width, depth, seed_v)
			var p10 := _cove_pt(tx1, tz0, width, depth, seed_v)
			var p01 := _cove_pt(tx0, tz1, width, depth, seed_v)
			var p11 := _cove_pt(tx1, tz1, width, depth, seed_v)
			st.add_vertex(p00)
			st.add_vertex(p10)
			st.add_vertex(p11)
			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p01)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 520.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	parent.add_child(mi)

func _cove_pt(tx: float, tz: float, width: float, depth: float, seed_v: float) -> Vector3:
	var x := (tx - 0.5) * width
	var arc := cos((tx - 0.5) * PI) * depth * 0.25
	var z := (tz - 0.5) * depth + arc
	var y := lerpf(0.6, -1.6, tz) + sin(tx * 9.0 + seed_v) * 0.14
	return Vector3(x, y, z)

## Builds a **true hollow, boat-accessible sea cave** opening toward +Z at y = 0.0.
## The entire water channel from mouth_z back to back_z sits over submerged seabed so boats
## never ground, while hollow StaticBody3D walls/ceiling frame the cavern with zero mouth blockage.
func _build_boat_cave_shell(parent: Node3D, mouth_w: float, mouth_h: float, depth: float, mouth_z: float,
		outer_mat: Material, inner_mat: Material, seed_v: float, wall_thick := 7.5, crest_extra := 12.0) -> void:
	var st_inner := SurfaceTool.new()
	var st_outer := SurfaceTool.new()
	st_inner.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_outer.begin(Mesh.PRIMITIVE_TRIANGLES)

	var slices := 8
	var arch_segs := 10
	var floor_y := -5.2
	var back_z := mouth_z - depth

	var inner_rings: Array = []
	var outer_rings: Array = []
	for iz in range(slices + 1):
		var t := float(iz) / float(slices) # 0 = back, 1 = mouth (+Z)
		var z := lerpf(back_z, mouth_z, t)
		# Gentle organic widening near middle chamber & grand flared mouth
		var chamber_swell := 1.0 + sin(t * PI) * 0.18
		var mouth_flare := 1.0 + smoothstep(0.75, 1.0, t) * 0.12
		var hw := mouth_w * 0.5 * chamber_swell * mouth_flare
		var ch := mouth_h * lerpf(0.88, 1.0, smoothstep(0.0, 0.35, t)) * mouth_flare
		var curve_x := sin(t * PI) * (1.8 if seed_v > 10.0 else -1.4)

		var i_ring: Array[Vector3] = []
		var o_ring: Array[Vector3] = []
		for ia in range(arch_segs + 1):
			var u := float(ia) / float(arch_segs) # 0 = left underwater floor, 0.5 = crown, 1 = right underwater floor
			var ang := lerpf(PI, 0.0, u)
			var ca := cos(ang)
			var sa := sin(ang)
			# Inner cavern arch profile
			var ix := curve_x + ca * hw
			var iy := floor_y + (sa * (ch - floor_y)) if sa >= 0.0 else floor_y
			if ia == 0 or ia == arch_segs:
				iy = floor_y
			var disp_in := _strata_disp(Vector3(ix, iy, z), seed_v + 3.7, 0.75, 1.1)
			# Only push inward safely at margins so navigable width stays >= mouth_w - 1.2m
			var safe_disp := clampf(disp_in, -0.45, 1.1)
			var p_in := Vector3(ix + ca * safe_disp, iy + maxf(0.0, sa) * safe_disp * 0.65, z)
			i_ring.append(p_in)

			# Outer cliff headland profile (dramatic tall layered rock rising high over the cave)
			var oh := ch + crest_extra + sin(u * PI) * 4.5 + sin(t * 2.6 + seed_v) * 2.8
			var ox := curve_x + ca * (hw + wall_thick + (1.0 - t) * 4.0)
			var oy := floor_y + (sa * (oh - floor_y))
			if ia == 0 or ia == arch_segs:
				oy = floor_y - 1.5
			var disp_out := _strata_disp(Vector3(ox, oy, z), seed_v, 1.6, 0.72)
			var p_out := Vector3(ox + ca * disp_out, oy + sa * disp_out * 0.55, z)
			o_ring.append(p_out)

		inner_rings.append(i_ring)
		outer_rings.append(o_ring)

	# Inner cavern tube triangles (normals facing INWARD toward the water channel)
	for iz in range(slices):
		var r0: Array = inner_rings[iz]
		var r1: Array = inner_rings[iz + 1]
		for ia in range(arch_segs):
			var p00: Vector3 = r0[ia]
			var p10: Vector3 = r0[ia + 1]
			var p01: Vector3 = r1[ia]
			var p11: Vector3 = r1[ia + 1]
			st_inner.add_vertex(p00)
			st_inner.add_vertex(p11)
			st_inner.add_vertex(p10)
			st_inner.add_vertex(p00)
			st_inner.add_vertex(p01)
			st_inner.add_vertex(p11)

	# Outer headland shell triangles (normals facing OUTWARD)
	for iz in range(slices):
		var r0: Array = outer_rings[iz]
		var r1: Array = outer_rings[iz + 1]
		for ia in range(arch_segs):
			var p00: Vector3 = r0[ia]
			var p10: Vector3 = r0[ia + 1]
			var p01: Vector3 = r1[ia]
			var p11: Vector3 = r1[ia + 1]
			st_outer.add_vertex(p00)
			st_outer.add_vertex(p10)
			st_outer.add_vertex(p11)
			st_outer.add_vertex(p00)
			st_outer.add_vertex(p11)
			st_outer.add_vertex(p01)

	# Mouth arch face ring (connects inner mouth rim to outer headland rim — leaves the cave mouth WIDE OPEN!)
	var in_mouth: Array = inner_rings[slices]
	var out_mouth: Array = outer_rings[slices]
	for ia in range(arch_segs):
		var i0: Vector3 = in_mouth[ia]
		var i1: Vector3 = in_mouth[ia + 1]
		var o0: Vector3 = out_mouth[ia]
		var o1: Vector3 = out_mouth[ia + 1]
		st_outer.add_vertex(i0)
		st_outer.add_vertex(o1)
		st_outer.add_vertex(i1)
		st_outer.add_vertex(i0)
		st_outer.add_vertex(o0)
		st_outer.add_vertex(o1)

	# Rear cavern closure wall (at back_z, connecting inner back arch to bottom center)
	var in_back: Array = inner_rings[0]
	var back_center := Vector3(0.0, floor_y + mouth_h * 0.35, back_z - 0.8)
	for ia in range(arch_segs):
		var b0: Vector3 = in_back[ia]
		var b1: Vector3 = in_back[ia + 1]
		st_inner.add_vertex(back_center)
		st_inner.add_vertex(b0)
		st_inner.add_vertex(b1)

	# Outer rear skirt so headland looks solid from inland/above
	var out_back: Array = outer_rings[0]
	var out_back_c := Vector3(0.0, floor_y, back_z - 6.0)
	for ia in range(arch_segs):
		var ob0: Vector3 = out_back[ia]
		var ob1: Vector3 = out_back[ia + 1]
		st_outer.add_vertex(out_back_c)
		st_outer.add_vertex(ob1)
		st_outer.add_vertex(ob0)

	# High ceiling stalactites (tucked well above boat clearance >= mouth_h - 1.4m)
	for k in range(8):
		var tz := lerpf(back_z + 4.0, mouth_z - 3.5, float(k) / 7.0)
		var sx := (float((k * 5) % 7) - 3.0) * (mouth_w * 0.11)
		var st_len := 1.1 + float(k % 3) * 0.45
		var top_y := mouth_h + 0.6
		_append_cone(st_inner, Vector3(sx, top_y, tz), 0.45 + float(k % 2) * 0.25, st_len, 6)

	st_inner.generate_normals()
	st_outer.generate_normals()

	var mi_in := MeshInstance3D.new()
	mi_in.mesh = st_inner.commit()
	mi_in.material_override = inner_mat
	mi_in.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi_in.visibility_range_end = 420.0
	mi_in.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	parent.add_child(mi_in)

	var mi_out := MeshInstance3D.new()
	mi_out.mesh = st_outer.commit()
	mi_out.material_override = outer_mat
	mi_out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi_out.visibility_range_end = 900.0
	mi_out.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	parent.add_child(mi_out)

	# Hollow, non-blocking StaticBody3D collider framing left wall, right wall, ceiling arch, and back wall.
	var col_body := _create_static_body(parent, "CaveHollowCollider")
	var mid_z := (back_z + mouth_z) * 0.5
	var hw_col := mouth_w * 0.5 + wall_thick * 0.5 + 0.4
	var wall_h := mouth_h + crest_extra + 2.0
	_add_static_box(col_body, Vector3(wall_thick, wall_h, depth + 2.0), Vector3(-hw_col, wall_h * 0.5 - 5.0, mid_z))
	_add_static_box(col_body, Vector3(wall_thick, wall_h, depth + 2.0), Vector3(hw_col, wall_h * 0.5 - 5.0, mid_z))
	# Ceiling slab placed cleanly above boat mast clearance (bottom of slab >= mouth_h)
	var roof_thick := crest_extra + 3.0
	_add_static_box(col_body, Vector3(mouth_w + wall_thick * 2.0, roof_thick, depth + 2.0),
		Vector3(0.0, mouth_h + roof_thick * 0.5, mid_z))
	# Back wall collider at z = back_z
	_add_static_box(col_body, Vector3(mouth_w + wall_thick * 2.0, wall_h, 4.0),
		Vector3(0.0, wall_h * 0.5 - 5.0, back_z - 2.0))

func _append_cone(st: SurfaceTool, apex_base_center: Vector3, radius: float, height: float, sides: int) -> void:
	var tip := apex_base_center + Vector3(0.0, -height, 0.0)
	for i in range(sides):
		var a0 := float(i) / float(sides) * TAU
		var a1 := float(i + 1) / float(sides) * TAU
		var p0 := apex_base_center + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1 := apex_base_center + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		st.add_vertex(tip)
		st.add_vertex(p1)
		st.add_vertex(p0)

## Builds a sweeping natural stone sea arch spanning navigable open water.
func _build_sculpted_sea_arch(parent: Node3D, span_w: float, arch_h: float, depth: float, center_z: float,
		material: Material, seed_v: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var arch_segs := 12
	var ring_segs := 8
	var hw := span_w * 0.5
	var floor_y := -5.5
	var base_rad := 5.8

	var rings: Array = []
	for ia in range(arch_segs + 1):
		var u := float(ia) / float(arch_segs)
		var ang := lerpf(PI, 0.0, u)
		var cx := cos(ang) * (hw + base_rad * 0.65)
		var cy := floor_y + sin(ang) * (arch_h + 2.8 - floor_y)
		if ia == 0 or ia == arch_segs:
			cy = floor_y
		var rad_x := lerpf(base_rad, 3.8, sin(u * PI))
		var rad_z := depth * 0.5 * lerpf(1.22, 0.85, sin(u * PI))
		var normal_dir := Vector3(cos(ang), sin(ang), 0.0).normalized()

		var ring: Array[Vector3] = []
		for ir in range(ring_segs):
			var b := float(ir) / float(ring_segs) * TAU
			var d_rad := cos(b) * rad_x
			var d_z := sin(b) * rad_z
			var p := Vector3(cx, cy, center_z) + normal_dir * d_rad + Vector3(0.0, 0.0, d_z)
			var disp := _strata_disp(p, seed_v, 0.85, 0.9)
			p += normal_dir * (disp * 0.5)
			p.z += signf(sin(b)) * disp * 0.35
			ring.append(p)
		rings.append(ring)

	for ia in range(arch_segs):
		var r0: Array = rings[ia]
		var r1: Array = rings[ia + 1]
		for ir in range(ring_segs):
			var i_next := (ir + 1) % ring_segs
			var p00: Vector3 = r0[ir]
			var p10: Vector3 = r0[i_next]
			var p01: Vector3 = r1[ir]
			var p11: Vector3 = r1[i_next]
			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p10)
			st.add_vertex(p00)
			st.add_vertex(p01)
			st.add_vertex(p11)

	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.visibility_range_end = 950.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	parent.add_child(mi)

	# Hollow arch collider: left pillar, right pillar, upper span only (water channel completely open!)
	var col_body := _create_static_body(parent, "SeaArchCollider")
	var pillar_x := hw + base_rad * 0.72
	_add_static_box(col_body, Vector3(base_rad * 1.4, arch_h + 10.0, depth * 1.1), Vector3(-pillar_x, arch_h * 0.5 - 2.0, center_z))
	_add_static_box(col_body, Vector3(base_rad * 1.4, arch_h + 10.0, depth * 1.1), Vector3(pillar_x, arch_h * 0.5 - 2.0, center_z))
	_add_static_box(col_body, Vector3(span_w + base_rad * 2.2, 6.2, depth * 0.9), Vector3(0.0, arch_h + 3.4, center_z))

const NO_SHADOW_PROPS := {
	"beach_grass_tuft": true,
	"coastal_bush": true,
	"pier_bollard_lamp": true,
	"coastal_boulder_a": true,
	"coastal_boulder_b": true,
}

static func _prop_cull_dist(asset_name: String) -> float:
	match asset_name:
		"beach_grass_tuft":
			return 120.0
		"coastal_bush":
			return 150.0
		"pier_bollard_lamp":
			return 160.0
		"coastal_boulder_a", "coastal_boulder_b":
			return 240.0
		_:
			return 320.0

static func _set_node_cull(node: Node, max_dist: float, cast_shadow := -1) -> void:
	if node is GeometryInstance3D:
		var gi := node as GeometryInstance3D
		gi.visibility_range_end = max_dist
		gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if cast_shadow >= 0:
			gi.cast_shadow = cast_shadow as GeometryInstance3D.ShadowCastingSetting
	for ch in node.get_children():
		_set_node_cull(ch, max_dist, cast_shadow)

## Batches identical primitive meshes into a single MultiMeshInstance3D.
func _add_mesh_batch(root: Node3D, mesh: Mesh, material: Material, transforms: Array[Transform3D],
		max_dist: float, cast_shadow: bool) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.visibility_range_end = max_dist
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)

## Batches identical WorldPropAssets into a single MultiMeshInstance3D per asset name to stay draw-call optimal.
func _add_prop_batch(root: Node3D, asset_name: String, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	if SolidScenery.is_solid(asset_name):
		var solids: Array = []
		for tf in transforms:
			solids.append([asset_name, tf])
		SolidScenery.add(root, solids)
	var cull_dist := _prop_cull_dist(asset_name)
	var force_no_shadow := NO_SHADOW_PROPS.has(asset_name)
	var submeshes := WorldPropAssets.get_submeshes(asset_name)
	for sm: Dictionary in submeshes:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = sm["mesh"] as Mesh
		mm.instance_count = transforms.size()
		var ltf := sm["local_tf"] as Transform3D
		for i in range(transforms.size()):
			mm.set_instance_transform(i, transforms[i] * ltf)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = sm["material"] as Material
		mmi.visibility_range_end = cull_dist
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		var allow_shadow := (not force_no_shadow) and bool(sm["cast_shadow"])
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if allow_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)

func _prop_tf(pos: Vector3, yaw := 0.0, sc := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), pos).scaled_local(Vector3.ONE * sc)

func _add_waterfall_mist(root: Node3D, pos: Vector3, width: float) -> void:
	var gp := GPUParticles3D.new()
	gp.position = pos
	gp.amount = 20
	gp.lifetime = 1.6
	gp.visibility_range_end = 260.0
	gp.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(width * 0.5, 0.4, 1.0)
	pm.direction = Vector3(0.0, 1.0, 0.35)
	pm.spread = 32.0
	pm.initial_velocity_min = 1.6
	pm.initial_velocity_max = 3.8
	pm.gravity = Vector3(0.0, -1.2, 0.0)
	pm.scale_min = 1.8
	pm.scale_max = 3.6
	pm.color = Color(0.85, 0.94, 1.0, 0.45)
	gp.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(2.4, 2.4)
	qm.material = Build.mist_particle_mat()
	gp.draw_pass_1 = qm
	root.add_child(gp)

# --- 10 Coastal Landmarks ---

func _build_mystery_pier(root: Node3D) -> void:
	var shack := Build.facade(Color(0.76, 0.32, 0.28), "stucco")
	var neon := Build.glow(Color(1.0, 0.65, 0.18), 1.7)
	_set_node_cull(Build.add_solid_box(root, Vector3(6.5, 0.4, 42.0), Vector3(0.0, 2.4, 18.0), _mat_wood), 520.0)
	_set_node_cull(Build.add_solid_box(root, Vector3(0.18, 0.95, 42.0), Vector3(-3.15, 3.05, 18.0), _mat_wood), 340.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_set_node_cull(Build.add_solid_box(root, Vector3(0.18, 0.95, 42.0), Vector3(3.15, 3.05, 18.0), _mat_wood), 340.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var lamps: Array[Transform3D] = []
	var pilings: Array[Transform3D] = []
	for i in range(6):
		var pz := 2.0 + float(i) * 7.2
		pilings.append(Transform3D(Basis.IDENTITY, Vector3(-2.6, -0.2, pz)))
		pilings.append(Transform3D(Basis.IDENTITY, Vector3(2.6, -0.2, pz)))
		if i % 2 == 0:
			lamps.append(_prop_tf(Vector3(-2.8, 2.6, pz)))
			lamps.append(_prop_tf(Vector3(2.8, 2.6, pz)))
	var pile_mesh := CylinderMesh.new()
	pile_mesh.top_radius = 0.35
	pile_mesh.bottom_radius = 0.35
	pile_mesh.height = 5.5
	pile_mesh.radial_segments = 8
	pile_mesh.rings = 1
	_add_mesh_batch(root, pile_mesh, _mat_wood, pilings, 460.0, false)
	_add_prop_batch(root, "pier_bollard_lamp", lamps)
	_add_prop_batch(root, "palm_tree_curved", [_prop_tf(Vector3(-5.8, -0.1, -2.5), 0.4, 1.0), _prop_tf(Vector3(-12.0, -0.2, -5.0), 1.2, 0.9)])
	_add_prop_batch(root, "palm_tree_tall", [_prop_tf(Vector3(5.8, -0.1, -2.0), -0.3, 1.08)])
	_add_prop_batch(root, "coastal_boulder_b", [_prop_tf(Vector3(-14.5, -0.4, 2.5), 0.7, 1.7), _prop_tf(Vector3(15.0, -0.3, 1.5), 2.1, 1.6)])
	if RoadsideLook.bait_shop(root, Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 2.6, 32.0))):
		root.add_child(Build.static_box_body(Vector3(5.0, 3.6, 5.5), Vector3(0.0, 4.4, 32.0), PhysicsLayers.STATIC))
	else:
		_set_node_cull(Build.add_solid_box(root, Vector3(5.0, 3.6, 5.5), Vector3(0.0, 4.4, 32.0), shack), 520.0)
		_set_node_cull(Build.put_box(root, Vector3(5.4, 0.35, 5.9), Vector3(0.0, 6.2, 32.0), neon), 420.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var inter := Interactable3D.new()
	inter.position = Vector3(0.0, 3.4, 28.0)
	inter.prompt_text = "Mystery Pier Snack Stand (Heal)"
	inter.action_id = "heal"
	inter.trigger_radius = 2.6
	root.add_child(inter)

func _build_shipwreck_cove(root: Node3D) -> void:
	# Sheltered sandy cove with low flanking layered cliffs. The cove road runs through at local
	# x 14-21 (up the beach), so nothing solid stands there.
	_add_cove_beach(root, 64.0, 26.0, Vector3(0.0, 0.1, 2.0), _mat_sand, 2.3)
	_add_sculpted_cliff(root, Vector3(22.0, 14.0, 18.0), Vector3(-28.0, 4.0, -4.0), _mat_cliff, 4.1, true, 0.35)
	_add_sculpted_cliff(root, Vector3(24.0, 16.0, 20.0), Vector3(41.0, 5.0, -2.0), _mat_cliff_dark, 6.7, true, -0.28)
	var hull_pivot := Node3D.new()
	hull_pivot.position = Vector3(0.0, 1.2, 8.0)
	hull_pivot.rotation = Vector3(0.14, 0.35, 0.32)
	root.add_child(hull_pivot)
	_set_node_cull(Build.add_solid_box(hull_pivot, Vector3(9.0, 5.2, 34.0), Vector3.ZERO, _mat_rust), 700.0, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_set_node_cull(Build.add_solid_box(hull_pivot, Vector3(6.2, 4.5, 7.5), Vector3(0.0, 4.4, -8.0), _mat_rust), 700.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_add_prop_batch(root, "coastal_boulder_b", [
		_prop_tf(Vector3(-18.0, -0.4, 4.0), 0.5, 1.8),
		_prop_tf(Vector3(31.0, -0.4, 7.0), 1.9, 1.9),
		_prop_tf(Vector3(-12.0, -0.2, -9.0), 2.7, 1.35),
	])
	_add_prop_batch(root, "coastal_boulder_a", [
		_prop_tf(Vector3(9.0, -0.3, -10.0), 1.1, 1.4),
		_prop_tf(Vector3(-22.0, -0.5, 14.0), 0.2, 1.6),
	])
	_add_prop_batch(root, "palm_tree_curved", [_prop_tf(Vector3(-11.5, 0.0, -9.0), 0.6, 1.05), _prop_tf(Vector3(6.0, 0.0, -13.0), -0.8, 0.95)])
	_add_prop_batch(root, "beach_grass_tuft", [_prop_tf(Vector3(-8.5, 0.0, -7.5), 0.2, 1.4), _prop_tf(Vector3(8.0, 0.0, -8.0), 1.4, 1.5)])

func _build_thunder_arch(root: Node3D) -> void:
	# Giant natural navigable sea arch (20m wide x 12m high) right over deep ocean water!
	_build_sculpted_sea_arch(root, 20.0, 12.0, 14.0, 18.0, _mat_cliff, 9.2)
	# Dramatic layered flanking sea cliff buttresses framing the approach
	_add_sculpted_cliff(root, Vector3(26.0, 26.0, 24.0), Vector3(-24.0, 8.5, 6.0), _mat_cliff, 11.4, true, 0.25, 0.18)
	_add_sculpted_cliff(root, Vector3(26.0, 28.0, 22.0), Vector3(24.0, 9.5, 4.0), _mat_cliff_dark, 14.8, true, -0.22, 0.16)
	_add_prop_batch(root, "coastal_boulder_b", [
		_prop_tf(Vector3(-17.5, -0.5, 22.0), 0.3, 2.2),
		_prop_tf(Vector3(17.5, -0.5, 22.0), 2.4, 2.1),
		_prop_tf(Vector3(-14.0, -0.2, 8.0), 1.2, 1.7),
		_prop_tf(Vector3(14.5, -0.2, 8.5), -1.1, 1.75),
	])
	_add_prop_batch(root, "beach_grass_tuft", [_prop_tf(Vector3(-16.0, 16.2, 7.0), 0.4, 1.6), _prop_tf(Vector3(16.0, 17.5, 5.0), 1.8, 1.5)])
	_add_waterfall_mist(root, Vector3(0.0, 0.8, 22.0), 12.0)

func _build_smuggler_cave(root: Node3D) -> void:
	# Boat-accessible sea cave #1: 16m W x 10m H mouth at y = 0.0, 38m deep dark vaulted cavern
	_build_boat_cave_shell(root, 16.0, 10.0, 38.0, 32.0, _mat_cliff, _mat_cliff_cavern, 17.3, 8.5, 14.0)
	# Layered headland cliff wings framing a sheltered smuggler's cove
	_add_sculpted_cliff(root, Vector3(28.0, 26.0, 28.0), Vector3(-25.0, 9.0, 14.0), _mat_cliff, 19.1, true, 0.30, 0.18)
	_add_sculpted_cliff(root, Vector3(30.0, 28.0, 26.0), Vector3(26.0, 10.0, 12.0), _mat_cliff_dark, 21.6, true, -0.25, 0.20)
	_add_sculpted_cliff(root, Vector3(36.0, 22.0, 24.0), Vector3(0.0, 8.5, -14.0), _mat_cliff, 24.2, true, 0.08, 0.12)
	# Subtle timber smuggler landing platform along back wall (high enough & out of main channel entry)
	_set_node_cull(Build.add_solid_box(root, Vector3(8.5, 0.45, 6.0), Vector3(-3.0, 1.1, -1.5), _mat_wood), 300.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_set_node_cull(Build.put_cyl(root, 0.25, 3.8, Vector3(-6.2, -0.6, 0.8), _mat_wood, 6), 300.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_set_node_cull(Build.put_cyl(root, 0.25, 3.8, Vector3(0.2, -0.6, 0.8), _mat_wood, 6), 300.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_add_prop_batch(root, "pier_bollard_lamp", [
		_prop_tf(Vector3(-6.0, 1.35, 0.8)),
		_prop_tf(Vector3(0.4, 1.35, 0.8)),
	])
	# Warm lantern bounce inside the cavern mouth for inviting GTA/RDR2 readability
	var mouth_glow := Build.glow(Color(1.0, 0.62, 0.22), 2.4)
	_set_node_cull(Build.put_sphere(root, 0.42, Vector3(-7.6, 3.4, 24.0), mouth_glow), 260.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_set_node_cull(Build.put_sphere(root, 0.42, Vector3(7.6, 3.4, 24.0), mouth_glow), 260.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	# Coastal mouth boulders (strictly outside the 16m navigable channel!)
	_add_prop_batch(root, "coastal_boulder_b", [
		_prop_tf(Vector3(-12.5, -0.6, 33.5), 0.4, 2.3),
		_prop_tf(Vector3(12.5, -0.6, 33.5), 2.1, 2.2),
		_prop_tf(Vector3(-17.0, -0.8, 39.0), 1.3, 2.5),
		_prop_tf(Vector3(17.5, -0.8, 38.0), 2.9, 2.4),
	])
	var inter := Interactable3D.new()
	inter.position = Vector3(-3.0, 2.1, -1.5)
	inter.prompt_text = "Loot Smuggler Stash"
	inter.action_id = "rob_register"
	inter.trigger_radius = 2.8
	root.add_child(inter)

func _build_basalt_stacks(root: Node3D) -> void:
	# Boat-accessible basalt sea cave #3: 14m W x 9m H mouth, 32m deep carved through organ-pipe cliffs
	_build_boat_cave_shell(root, 14.0, 9.0, 32.0, 28.0, _mat_basalt, _mat_basalt_cavern, 31.4, 7.5, 16.0)
	_add_sculpted_cliff(root, Vector3(26.0, 28.0, 24.0), Vector3(-23.0, 10.0, 12.0), _mat_basalt, 33.0, true, 0.22, 0.14)
	_add_sculpted_cliff(root, Vector3(26.0, 30.0, 24.0), Vector3(24.0, 11.0, 10.0), _mat_basalt, 35.8, true, -0.18, 0.14)
	# Iconic hexagonal basalt organ-pipe sea stacks flanking outside the boat channel (batched MultiMesh)
	var stack_mesh := CylinderMesh.new()
	stack_mesh.top_radius = 2.1
	stack_mesh.bottom_radius = 2.1
	stack_mesh.height = 1.0
	stack_mesh.radial_segments = 6
	stack_mesh.rings = 1
	var stack_tfs: Array[Transform3D] = []
	for i in range(14):
		var side := -1.0 if i % 2 == 0 else 1.0
		var ox := side * (11.5 + float((i / 2) % 4) * 4.4)
		var oz := 14.0 + float((i / 2)) * 3.8
		var h := 10.0 + float((i * 7) % 18)
		stack_tfs.append(Transform3D(Basis.IDENTITY, Vector3(ox, h * 0.42 - 4.0, oz)).scaled_local(Vector3(1.0, h, 1.0)))
	_add_mesh_batch(root, stack_mesh, _mat_basalt, stack_tfs, 750.0, false)
	# Overlook wooden ramp on the upper headland flank
	var ramp := Node3D.new()
	ramp.position = Vector3(-18.0, 18.0, -4.0)
	ramp.rotation.x = -0.28
	root.add_child(ramp)
	_set_node_cull(Build.add_solid_box(ramp, Vector3(6.0, 0.4, 14.0), Vector3.ZERO, _mat_wood), 520.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

func _build_highlands_falls(root: Node3D, base_y: float) -> void:
	var wmat := Build.waterfall_mat()
	var foam := Build.glow(Color(0.82, 0.96, 1.0), 0.85)
	var drop := maxf(20.0, base_y)
	# Sculpted layered coastal cliff amphitheater behind and flanking the waterfall
	_add_sculpted_cliff(root, Vector3(34.0, drop + 8.0, 18.0), Vector3(0.0, -drop * 0.5 + 1.0, -10.0), _mat_cliff, 41.2, true, 0.0, 0.12)
	_add_sculpted_cliff(root, Vector3(22.0, drop + 12.0, 22.0), Vector3(-22.0, -drop * 0.5 + 3.0, -2.0), _mat_moss, 43.7, true, 0.35, 0.16)
	_add_sculpted_cliff(root, Vector3(22.0, drop + 10.0, 20.0), Vector3(22.0, -drop * 0.5 + 2.0, -2.0), _mat_cliff_dark, 46.1, true, -0.32, 0.16)
	_set_node_cull(Build.put_box(root, Vector3(8.5, drop, 0.65), Vector3(0.0, -drop * 0.5, -0.5), wmat), 780.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_set_node_cull(Build.put_cyl(root, 6.2, 1.2, Vector3(0.0, -drop + 0.6, 2.5), foam, 8), 420.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_add_waterfall_mist(root, Vector3(0.0, -drop + 1.2, 2.8), 8.5)
	_add_prop_batch(root, "coastal_boulder_b", [
		_prop_tf(Vector3(-11.0, -drop + 0.2, 5.0), 0.5, 2.0),
		_prop_tf(Vector3(11.5, -drop + 0.2, 5.5), 2.3, 1.9),
	])
	var pool := WaterVolume3D.new()
	pool.volume_size = Vector3(28.0, 6.0, 28.0)
	pool.surface_y = 0.4
	pool.position = Vector3(0.0, -drop + 0.4, 8.0)
	root.add_child(pool)

func _build_blacksand_spit(root: Node3D) -> void:
	_add_cove_beach(root, 56.0, 24.0, Vector3(0.0, 0.15, 2.0), _mat_black_sand, 51.3)
	_add_sculpted_cliff(root, Vector3(20.0, 12.0, 16.0), Vector3(-24.0, 3.0, -4.0), _mat_basalt, 53.1, true, 0.4)
	_add_sculpted_cliff(root, Vector3(20.0, 14.0, 16.0), Vector3(25.0, 3.5, -4.0), _mat_basalt, 55.6, true, -0.35)
	var bone := Build.matte(Color(0.84, 0.80, 0.72), 0.85)
	var fire := Build.glow(Color(1.0, 0.48, 0.12), 2.2)
	var rib_mesh := BoxMesh.new()
	rib_mesh.size = Vector3(0.7, 7.2, 0.7)
	var rib_tfs: Array[Transform3D] = []
	# The spur ends at local X +7.7. Keep the ribcage and its fire together
	# on the opposite side of the sand, clear of the shoulder and end barrier.
	const RIB_CENTER_X := -5.5
	for i in range(6):
		var z := -10.0 + float(i) * 4.5
		# Follow the seaward slope of the cove (2.2 m over 24 m).
		var rib_y := 3.2 - maxf(z - 2.0, 0.0) * (2.2 / 24.0)
		for side: float in [-1.0, 1.0]:
			var rib_basis := Basis(Vector3.BACK, side * 0.42)
			rib_tfs.append(Transform3D(rib_basis, Vector3(RIB_CENTER_X + side * 4.2, rib_y, z)))
	_add_mesh_batch(root, rib_mesh, bone, rib_tfs, 520.0, false)
	_set_node_cull(Build.put_sphere(root, 1.1, Vector3(RIB_CENTER_X, 0.7, 2.0), fire), 280.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

func _build_glowworm_cave(root: Node3D) -> void:
	# Boat-accessible sea cave #2: 15m W x 9.5m H mouth at y = 0.0, 36m deep bioluminescent cavern
	_build_boat_cave_shell(root, 15.0, 9.5, 36.0, 30.0, _mat_basalt, _mat_basalt_cavern, 61.8, 8.0, 13.0)
	_add_sculpted_cliff(root, Vector3(26.0, 24.0, 26.0), Vector3(-23.0, 8.0, 12.0), _mat_basalt, 64.2, true, 0.28, 0.16)
	_add_sculpted_cliff(root, Vector3(26.0, 26.0, 24.0), Vector3(24.0, 9.0, 11.0), _mat_basalt, 66.9, true, -0.24, 0.18)
	var glow_a := Build.glow(Color(0.25, 0.95, 1.0), 2.6)
	var glow_b := Build.glow(Color(0.68, 0.42, 1.0), 2.3)
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.36
	orb_mesh.height = 0.72
	orb_mesh.radial_segments = 6
	orb_mesh.rings = 4
	var tfs_a: Array[Transform3D] = []
	var tfs_b: Array[Transform3D] = []
	for i in range(18):
		var gx := (float(i % 6) - 2.5) * 2.1
		var gz := -2.0 + float(i / 6) * 11.0
		var gy := 7.8 + cos(gx * 0.28) * 1.4
		var tf := Transform3D(Basis.IDENTITY, Vector3(gx, gy, gz))
		if i % 2 == 0:
			tfs_a.append(tf)
		else:
			tfs_b.append(tf)
	_add_mesh_batch(root, orb_mesh, glow_a, tfs_a, 240.0, false)
	_add_mesh_batch(root, orb_mesh, glow_b, tfs_b, 240.0, false)
	_add_prop_batch(root, "coastal_boulder_b", [
		_prop_tf(Vector3(-12.0, -0.6, 31.5), 0.9, 2.2),
		_prop_tf(Vector3(12.2, -0.6, 31.5), 2.5, 2.1),
	])

func _build_twin_falls(root: Node3D, base_y: float) -> void:
	var wmat := Build.waterfall_mat()
	var drop := maxf(18.0, base_y)
	_add_sculpted_cliff(root, Vector3(36.0, drop + 8.0, 16.0), Vector3(0.0, -drop * 0.5 + 1.5, -10.0), _mat_moss, 71.4, true, 0.0, 0.14)
	_add_sculpted_cliff(root, Vector3(20.0, drop + 10.0, 20.0), Vector3(-22.0, -drop * 0.5 + 2.5, 0.0), _mat_cliff, 73.9, true, 0.32, 0.16)
	_add_sculpted_cliff(root, Vector3(20.0, drop + 10.0, 20.0), Vector3(22.0, -drop * 0.5 + 2.5, 0.0), _mat_cliff_dark, 76.2, true, -0.32, 0.16)
	_set_node_cull(Build.add_solid_box(root, Vector3(24.0, 3.0, 12.0), Vector3(0.0, 0.5, -2.0), _mat_moss), 780.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	for sx: float in [-5.5, 5.5]:
		_set_node_cull(Build.put_box(root, Vector3(4.2, drop, 0.55), Vector3(sx, -drop * 0.5, 4.2), wmat), 780.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_add_waterfall_mist(root, Vector3(0.0, -drop + 1.2, 4.5), 14.5)
	# Walkable dry secret ledge behind the twin water curtains
	_set_node_cull(Build.add_solid_box(root, Vector3(16.0, 0.6, 5.0), Vector3(0.0, -drop + 2.2, 0.2), _mat_moss), 420.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

func _build_cliff_skywalk(root: Node3D) -> void:
	var steel := Build.metal(Color(0.32, 0.36, 0.42), 0.7, 0.35)
	var glass := Build.glass(Color(0.75, 0.92, 1.0), 0.38)
	# East Bluffs Link ends behind the left cliff (local -20, -13), so that one stands seaward.
	# Dramatic sheer layered sea cliff headland under the cantilevered skywalk
	_add_sculpted_cliff(root, Vector3(32.0, 26.0, 22.0), Vector3(0.0, -11.5, -6.0), _mat_cliff, 81.5, true, 0.05, 0.18)
	_add_sculpted_cliff(root, Vector3(22.0, 22.0, 18.0), Vector3(-22.0, -10.5, 9.0), _mat_cliff_dark, 84.1, true, 0.32, 0.14)
	_add_sculpted_cliff(root, Vector3(22.0, 22.0, 18.0), Vector3(22.0, -10.5, -4.0), _mat_cliff, 86.7, true, -0.32, 0.14)
	# Cantilevered glass-and-steel deck jutting out over the coastal drop
	_set_node_cull(Build.add_solid_box(root, Vector3(10.0, 0.35, 16.0), Vector3(0.0, 1.2, 8.0), glass), 520.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_set_node_cull(Build.add_solid_box(root, Vector3(0.35, 1.2, 16.0), Vector3(-5.0, 1.8, 8.0), steel), 420.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_set_node_cull(Build.add_solid_box(root, Vector3(0.35, 1.2, 16.0), Vector3(5.0, 1.8, 8.0), steel), 420.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_set_node_cull(Build.add_solid_box(root, Vector3(10.0, 1.2, 0.35), Vector3(0.0, 1.8, 16.0), steel), 420.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	for sx: float in [-4.5, 4.5]:
		var strut := Node3D.new()
		strut.position = Vector3(sx, -2.5, 6.0)
		strut.rotation.x = 0.65
		root.add_child(strut)
		_set_node_cull(Build.put_box(strut, Vector3(0.45, 0.45, 12.0), Vector3.ZERO, steel), 420.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
