class_name VegetationCatalog
extends RefCounted
## Catalog of Step 2 shared vegetation & rock assets, quality-preset band distances,
## triangle targets, and collider definitions (docs/superpowers/plans/2026-12-22-vegetation.md).

const ASSETS: Dictionary = {
	"veg_tree_a": {
		"near": "res://assets/props_world/veg_tree_a_near.glb",
		"mid": "res://assets/props_world/veg_tree_a_mid.glb",
		"far": "res://assets/props_world/veg_tree_a_far.glb",
		"kind": "tree",
		"collider": "trunk",
		"trunk_r": 0.28,
		"target_near": 800,
		"target_mid": 400,
		"target_far": 8,
	},
	"veg_tree_b": {
		"near": "res://assets/props_world/veg_tree_b_near.glb",
		"mid": "res://assets/props_world/veg_tree_b_mid.glb",
		"far": "res://assets/props_world/veg_tree_b_far.glb",
		"kind": "tree",
		"collider": "trunk",
		"trunk_r": 0.20,
		"target_near": 600,
		"target_mid": 300,
		"target_far": 8,
	},
	"alpine_pine_tree": {
		"near": "res://assets/props_world/veg_pine_near.glb",
		"mid": "res://assets/props_world/veg_pine_mid.glb",
		"far": "res://assets/props_world/alpine_pine_tree_far.glb",
		"kind": "tree",
		"collider": "trunk",
		"trunk_r": 0.31,
		"target_near": 584,
		"target_mid": 240,
		"target_far": 8,
	},
	"veg_hedge_2m": {
		"near": "res://assets/props_world/veg_hedge_2m_near.glb",
		"mid": "res://assets/props_world/veg_hedge_2m_mid.glb",
		"far": "",
		"kind": "hedge",
		"collider": "box",
		"box_size": Vector3(2.0, 1.1, 0.7),
		"target_near": 160,
		"target_mid": 24,
		"target_far": 0,
	},
	"veg_ivy_panel": {
		"near": "res://assets/props_world/veg_ivy_panel.glb",
		"mid": "",
		"far": "",
		"kind": "plant",
		"collider": "none",
		"target_near": 16,
		"target_mid": 0,
		"target_far": 0,
	},
	"veg_weed_a": {
		"near": "res://assets/props_world/veg_weed_a.glb",
		"mid": "",
		"far": "",
		"kind": "plant",
		"collider": "none",
		"target_near": 12,
		"target_mid": 0,
		"target_far": 0,
	},
	"veg_weed_b": {
		"near": "res://assets/props_world/veg_weed_b.glb",
		"mid": "",
		"far": "",
		"kind": "plant",
		"collider": "none",
		"target_near": 12,
		"target_mid": 0,
		"target_far": 0,
	},
	"veg_undergrowth_a": {
		"near": "res://assets/props_world/veg_undergrowth_a.glb",
		"mid": "",
		"far": "",
		"kind": "plant",
		"collider": "none",
		"target_near": 80,
		"target_mid": 0,
		"target_far": 0,
	},
	"veg_undergrowth_b": {
		"near": "res://assets/props_world/veg_undergrowth_b.glb",
		"mid": "",
		"far": "",
		"kind": "plant",
		"collider": "none",
		"target_near": 50,
		"target_mid": 0,
		"target_far": 0,
	},
	"veg_grass_clump": {
		"near": "res://assets/props_world/veg_grass_clump.glb",
		"mid": "",
		"far": "",
		"kind": "plant",
		"collider": "none",
		"target_near": 37,
		"target_mid": 0,
		"target_far": 0,
	},
	"veg_rock_a": {
		"near": "res://assets/props_world/veg_rock_a_near.glb",
		"mid": "res://assets/props_world/veg_rock_a_mid.glb",
		"far": "",
		"kind": "rock",
		"collider": "hull",
		"target_near": 700,
		"target_mid": 200,
		"target_far": 0,
	},
	"veg_rock_b": {
		"near": "res://assets/props_world/veg_rock_b_near.glb",
		"mid": "res://assets/props_world/veg_rock_b_mid.glb",
		"far": "",
		"kind": "rock",
		"collider": "hull",
		"target_near": 700,
		"target_mid": 200,
		"target_far": 0,
	},
	"veg_rock_c": {
		"near": "res://assets/props_world/veg_rock_c_near.glb",
		"mid": "res://assets/props_world/veg_rock_c_mid.glb",
		"far": "",
		"kind": "rock",
		"collider": "hull",
		"target_near": 700,
		"target_mid": 200,
		"target_far": 0,
	},
}

static var _mesh_cache: Dictionary = {} # path -> Mesh


static func preset(quality: String) -> Dictionary:
	var q := quality.to_lower().strip_edges().replace(" ", "_")
	match q:
		"low":
			return {
				"density": 0.25,
				"near": 0.0,
				"mid": 110.0,
				"far": 260.0,
				"plants": 60.0,
				"hedge": 110.0,
				"rock": 140.0,
				"tree_shadows": false,
				"rock_shadows": "none",
			}
		"medium":
			return {
				"density": 0.70,
				"near": 50.0,
				"mid": 130.0,
				"far": 360.0,
				"plants": 70.0,
				"hedge": 150.0,
				"rock": 200.0,
				"tree_shadows": true,
				"rock_shadows": "near",
			}
		"ultra_high", "ultra":
			return {
				"density": 1.0,
				"near": 80.0,
				"mid": 200.0,
				"far": 500.0,
				"plants": 100.0,
				"hedge": 200.0,
				"rock": 280.0,
				"tree_shadows": true,
				"rock_shadows": "all",
			}
		_:
			return {
				"density": 1.0,
				"near": 60.0,
				"mid": 160.0,
				"far": 420.0,
				"plants": 85.0,
				"hedge": 180.0,
				"rock": 240.0,
				"tree_shadows": true,
				"rock_shadows": "all",
			}


static func load_mesh(path: String) -> Mesh:
	if path.is_empty():
		return null
	if _mesh_cache.has(path):
		return _mesh_cache[path] as Mesh
	if not ResourceLoader.exists(path):
		return null
	var packed := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate()
	var found: Mesh = null
	if inst is MeshInstance3D:
		found = (inst as MeshInstance3D).mesh
	else:
		var stack: Array[Node] = [inst]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
				found = (cur as MeshInstance3D).mesh
				break
			for ch in cur.get_children():
				stack.append(ch)
	if inst != null:
		inst.free()
	if found != null:
		_mesh_cache[path] = found
	return found


static func meshes_for(asset: String) -> Array[Mesh]:
	var out: Array[Mesh] = []
	if not ASSETS.has(asset):
		return out
	var d: Dictionary = ASSETS[asset]
	for k: String in ["near", "mid", "far"]:
		var m := load_mesh(str(d.get(k, "")))
		if m != null:
			out.append(m)
	return out


static func material_for(asset: String) -> Material:
	var d: Dictionary = ASSETS.get(asset, {})
	if str(d.get("kind", "")) == "rock":
		return WorldPropAssets.get_boulder_mat()
	return WorldPropAssets.get_vegetation_mat()


static func mesh_tri_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var total := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null and (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
			total += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		elif arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] != null:
			total += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total
