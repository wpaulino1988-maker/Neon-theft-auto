@tool
class_name IslandTerrain3D
extends Node3D
## Deterministic 2.4 km x 2.4 km island terrain built from an 8x8 grid of 300m
## indexed ArrayMesh chunks + matching Jolt HeightMapShape3D colliders on Layer 1.
## Includes smooth coastal beaches, a north-south navigable river channel,
## flat urban district pads, elevated Westside Estates, and Emerald Highlands hills.

const WORLD_SIZE := 2400.0
const HALF_SIZE := 1200.0
const CHUNKS_PER_AXIS := 8
const CHUNK_WORLD_SIZE := 300.0
const CHUNK_SUBDIV := 24          # 24x24 quads -> 25x25 vertices per 300m chunk (12.5m grid)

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
	[-560.0, 460.0, 235.0, 95.0, 2.0],    # 10. Horizon Regional Airfield & Motorsport Park
]

var _noise: FastNoiseLite

func _ready() -> void:
	_init_noise()
	if not Engine.is_editor_hint() and has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").terrain_node = self
	if get_child_count() == 0:
		rebuild()

func _init_noise() -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = terrain_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.0022
	_noise.fractal_octaves = 4

## Deterministic world height query at any (x, z) in meters.
func sample_height(x: float, z: float) -> float:
	if _noise == null:
		_init_noise()
	var n1 := _noise.get_noise_2d(x, z)
	var n2 := _noise.get_noise_2d(x * 2.4 + 310.0, z * 2.4 - 180.0)

	# 1) Island radial silhouette (~960m radius, gently organic coastline)
	var angle := atan2(z, x)
	var coast_r := 945.0 + sin(angle * 3.0 + 0.4) * 55.0 + cos(angle * 5.0 - 0.8) * 32.0
	var r := Vector2(x, z).length()
	var island_mask := clampf((coast_r - r) / 145.0, 0.0, 1.0)
	island_mask = smoothstep(0.0, 1.0, island_mask)

	# Base height: seabed (-9m) transitioning to coastal shelf and gentle island terrain
	var h := lerpf(-9.5, 2.5 + n1 * 5.5 + n2 * 1.8, island_mask)

	# 2) Emerald Highlands mountain range in the NW quadrant (-520, -540)
	var hill_d := Vector2(x + 520.0, z + 540.0).length()
	var hill_w := clampf(1.0 - hill_d / 360.0, 0.0, 1.0)
	hill_w = smoothstep(0.0, 1.0, hill_w)
	h += hill_w * (54.0 + n1 * 16.0 + n2 * 6.0) * island_mask

	# 3) Flatten urban & airfield district pads smoothly
	for pad in DISTRICT_PADS:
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

	# 4) Carve navigable north-south river channel around x = -290 + gentle meander
	var river_x := -290.0 + sin(z * 0.0042) * 32.0
	var river_dist := absf(x - river_x)
	if river_dist < 56.0:
		var rw := 1.0 - clampf((river_dist - 24.0) / 32.0, 0.0, 1.0)
		rw = smoothstep(0.0, 1.0, rw)
		h = lerpf(h, -5.8, rw)

	return h

func _vertex_color(x: float, y: float, z: float) -> Color:
	if y < -0.6:
		return Color(0.56, 0.50, 0.36)       # submerged sand
	if y < 0.85:
		return Color(0.84, 0.77, 0.58)       # coastal beach sand
	# Urban core ground tint
	if Vector2(x, z).length() < 460.0 and y < 3.5:
		return Color(0.32, 0.36, 0.31)
	if y > 34.0:
		return Color(0.40, 0.44, 0.38)       # highland rock/grass
	if y > 16.0:
		return Color(0.24, 0.44, 0.22)       # lush emerald slopes
	return Color(0.28, 0.48, 0.24)           # lowland grass

func rebuild() -> void:
	_init_noise()
	for ch in get_children():
		ch.queue_free()

	var terrain_mat := StandardMaterial3D.new()
	terrain_mat.vertex_color_use_as_albedo = true
	terrain_mat.roughness = 0.92
	terrain_mat.metallic = 0.0

	var step := CHUNK_WORLD_SIZE / float(CHUNK_SUBDIV)
	var verts_per_side := CHUNK_SUBDIV + 1

	for cz in CHUNKS_PER_AXIS:
		for cx in CHUNKS_PER_AXIS:
			var x0 := -HALF_SIZE + float(cx) * CHUNK_WORLD_SIZE
			var z0 := -HALF_SIZE + float(cz) * CHUNK_WORLD_SIZE
			_build_chunk(cx, cz, x0, z0, step, verts_per_side, terrain_mat)

func _build_chunk(cx: int, cz: int, x0: float, z0: float, step: float,
		verts_per_side: int, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var heights := PackedFloat32Array()
	heights.resize(verts_per_side * verts_per_side)

	# Build vertices
	for iz in verts_per_side:
		for ix in verts_per_side:
			var wx := x0 + float(ix) * step
			var wz := z0 + float(iz) * step
			var wy := sample_height(wx, wz)
			heights[iz * verts_per_side + ix] = wy
			st.set_color(_vertex_color(wx, wy, wz))
			st.set_uv(Vector2(float(ix) / float(CHUNK_SUBDIV), float(iz) / float(CHUNK_SUBDIV)))
			st.add_vertex(Vector3(float(ix) * step, wy, float(iz) * step))

	# Indexed triangles
	for iz in CHUNK_SUBDIV:
		for ix in CHUNK_SUBDIV:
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

	st.generate_normals()
	var mesh := st.commit()

	var chunk_root := Node3D.new()
	chunk_root.name = "TerrainChunk_%d_%d" % [cx, cz]
	chunk_root.position = Vector3(x0, 0.0, z0)
	add_child(chunk_root)

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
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
