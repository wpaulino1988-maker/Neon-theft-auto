extends RefCounted
## The light shell keeps its existing shader, paint and lamp parameters. Install
## one index patch per model at library load. The insert shares the near range
## and the exact near culling centre so the parts switch at the same distance.
const DIRECTORY := "res://assets/vehicles/budget/traffic/"
const INSERT := &"near_glazing"
const DATA := &"traffic_shell_v1"

static func prepare(id: String, mesh: Mesh) -> Mesh:
	if not mesh is ArrayMesh or mesh.get_surface_count() != 1:
		return mesh
	var path := DIRECTORY + id + ".res"
	if not ResourceLoader.exists(path):
		return mesh
	return restore(mesh as ArrayMesh, load(path) as ArrayMesh)

# These are fingerprints of Godot's imported data, including vertex attributes
# and all LOD indices. A reimport with different geometry keeps the stock model.
static func fingerprint(surface: Dictionary) -> Array:
	return [surface.format, surface.vertex_count, surface.index_count,
		hash(surface.vertex_data), hash(surface.get("attribute_data", PackedByteArray())),
		hash(surface.index_data), hash(surface.get("lods", []))]

static func restore(mesh: ArrayMesh, patch: ArrayMesh) -> ArrayMesh:
	if patch == null or patch.get_surface_count() != 2 or not patch.has_meta(DATA):
		return mesh
	var data: Dictionary = patch.get_meta(DATA)
	var raw: Array = mesh.get("_surfaces")
	if raw.size() != 1 or not raw[0].has("index_data") or data.get("source") != fingerprint(raw[0]):
		return mesh
	var s: Dictionary = raw[0]
	s.index_count = data.index_count
	s.index_data = data.index_data
	s.lods = data.lods
	var shell := ArrayMesh.new()
	shell.set("_surfaces", raw)
	shell.set_meta(INSERT, patch)
	return shell

static func attach(body: Node3D) -> void:
	if body.get_child_count() != 2:
		return
	var near := body.get_child(0) as MeshInstance3D
	if near == null or near.mesh == null or not near.mesh.has_meta(INSERT) or near.has_node("NearTrim"):
		return
	var part := MeshInstance3D.new()
	part.name = "NearTrim"
	part.mesh = near.mesh.get_meta(INSERT) as ArrayMesh
	part.custom_aabb = near.mesh.get_aabb()
	part.visibility_range_begin = near.visibility_range_begin
	part.visibility_range_end = near.visibility_range_end
	part.visibility_range_fade_mode = near.visibility_range_fade_mode
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near.add_child(part)
