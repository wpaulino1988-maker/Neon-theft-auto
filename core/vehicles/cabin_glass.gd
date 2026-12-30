extends RefCounted
## Apply in imported body space after the lamp and material patches. Elva and
## Rattle Cage are open. Every entry names a mesh node and an exact material.
## Instrument covers, headlamps, mirrors and the bus sign keep their own finish.
const PANES := {
	"audi_r8_v10": {"Body_Opaque::Windows":"split", "Body_Opaque::Clear Glass. Rough":"rear"},
	"bmw_e34": {"body_win_0::material":"smoke"},
	"bmw_e36_m3": {"Object_17::Windows":"smoke"},
	"bmw_m3_e30": {"Body::BMW_E30_M3_WINDOWS":"smoke"},
	"fender_blender": {"Hull and fixed guard::Road glass":"split_front"},
	"ferrari_f40": {"Object_22::F40_Glass":"split", "Object_36::F40_Window":"front"},
	"four_sight": {"four_sight_body::Four Sight | smoked glazing":"thin"},
	"ghs_sports_car": {"Body_Transparent::glass":"smoke", "Body_Transparent::Front glass":"front"},
	"gmc_motorhome": {"Body_Transparent::windows":"smoke"},
	"lamborghini_countach": {"Body_Transparent::Material.004":"split"},
	"lime_and_punishment": {"body::Smoke":"thin"},
	"mclaren_f1_1993": {"Object_57::windo_F.002":"front", "Object_58::windo_R.002":"rear", "Object_59::windo_S.002":"smoke"},
	"mercedes_maybach_2022": {"Body::Glass":"split"},
	"oldsmobile_cutlass_71": {"Body_Transparent::M_Glass":"smoke"},
	"passenger_compact": {"Compact Body_Glass_0::Glass":"split"},
	"passenger_coupe": {"Coupe Body_Glass_0::Glass_0":"smoke"},
	"passenger_hatchback": {"Hatchback Body_Glass_0::Glass_1":"smoke"},
	"passenger_minivan": {"minivan body_Glass_0::Glass_2":"smoke"},
	"passenger_offroad": {"Offroad Body_Glass_0::Glass_3":"smoke"},
	"passenger_pickup": {"Pickup Body_Glass_0::Glass_4":"smoke"},
	"passenger_sedan": {"Sedan Body_Glass_0::Glass_5":"smoke"},
	"passenger_sport": {"Sport body_Glass_0::Glass_6":"split"},
	"passenger_suv": {"SUV Body_Glass_0::Glass_7":"smoke"},
	"passenger_wagon": {"Wagon Body_Glass_0::Glass_8":"smoke"},
	"pocket_mustard": {"PocketMustard::Pocket Mustard | smoked glass":"thin"},
	"police_crown_vic": {"Body_Transparent::glass":"smoke"},
	"porsche_911_930": {"Body_Transparent::glass":"smoke"},
	"porsche_911_carrera_4s": {"Body_Transparent::window":"smoke"},
	"reheat_88": {"reheat_88_body::Glass | pale smoke windshield":"front", "reheat_88_body::Glass | rear hatch":"rear", "reheat_88_body::Glass | smoked side windows":"smoke"},
	"tesla_model_3": {"Body::glass.0":"smoke", "Body::glass.1":"rear"},
	"town_bus": {"Object_16::glass":"thin"},
	"toyota_ae86": {"Body_Transparent::Windows":"split"},
	"toyota_celica": {"Body_Transparent::black_glass":"thin", "Body_Transparent::window":"thin"},
	"toyota_hilux": {"Body::glass.002":"split"}
}

# Closed, bevelled glazing already has an inner face. Give each layer less tint.
const TINT := {
	"thin": Color(0.16, 0.23, 0.28, 0.14),
	"front": Color(0.32, 0.38, 0.41, 0.19),
	"smoke": Color(0.21, 0.29, 0.34, 0.24),
	"rear": Color(0.14, 0.24, 0.29, 0.28),
}
static var _tints := {}
static var _splits := {}

static func apply(body: Node3D, id: String) -> void:
	if body == null or not PANES.has(id):
		return
	var panes: Dictionary = PANES[id]
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.material_override != null:
			continue
		for s in mi.mesh.get_surface_count():
			var source := mi.get_active_material(s) as BaseMaterial3D
			if source == null:
				continue
			var style: String = panes.get(str(mi.name) + "::" + source.resource_name, "")
			if style.is_empty():
				continue
			if style.begins_with("split"):
				var glass := _material("front" if style == "split_front" else "smoke")
				_split(body, mi, id, s, glass)
			else:
				mi.set_surface_override_material(s, _material(style))

static func _material(style: String) -> StandardMaterial3D:
	if _tints.has(style):
		return _tints[style]
	var mat := StandardMaterial3D.new()
	mat.resource_name = "Window glass " + style
	mat.albedo_color = TINT[style]
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.metallic = 0.0
	mat.metallic_specular = 0.16
	mat.roughness = 0.42
	_tints[style] = mat
	return mat

# These nine materials cover several disconnected pieces. The clearances
# between measured pieces are in metres in body space, before heading or scale.
static func _is_pane(id: String, p: Vector3) -> bool:
	match id:
		"audi_r8_v10": return p.z < 0.65 or absf(p.x) > 0.56 # leave the engine cover
		"fender_blender": return p.y > 1.10 # front lamps
		"ferrari_f40": return absf(p.x) > 0.48 or p.z > 0.60 # dash dials
		"lamborghini_countach": return p.z > -0.60 and p.y < 1.085 # vents
		"mercedes_maybach_2022": return absf(p.z) < 2.108 # both light clusters
		"passenger_compact": return p.y > 1.0
		"passenger_sport": return p.y > 0.74
		"toyota_ae86": return p.y > 0.86 or (p.y > 0.83 and absf(p.x) > 0.54)
		"toyota_hilux":
			# Mirror indicators lie beyond the sides. Dials sit behind the windshield.
			return absf(p.z) < 1.50 and absf(p.x) < 0.86 and p.y > 1.18 and (
				absf(p.x) > 0.60 or p.y > 1.31 or p.z < -1.10 or p.z > 0.70)
	return false

# Append one surface so all existing surface indices stay valid. The source
# mesh belongs to a shared PackedScene. Retain a weak cache for repeated cars
# with that same source, without pinning any body after the last car is gone.
static func _split(body: Node3D, mi: MeshInstance3D, id: String, s: int, glass: StandardMaterial3D) -> void:
	var src := mi.mesh as ArrayMesh
	if src == null or src.has_meta(&"split_glazing") or src.get_blend_shape_count() > 0:
		return
	var prev: Dictionary = _splits.get(id, {})
	if prev.get("id") == src.get_instance_id():
		var shared := prev.mesh.get_ref() as ArrayMesh
		if shared != null:
			mi.mesh = shared
			return
	var surfaces: Array = src.get("_surfaces")
	var original: Dictionary = surfaces[s]
	if original.primitive != Mesh.PRIMITIVE_TRIANGLES or not original.has("index_data"):
		return
	var width := int(original.index_data.size() / float(original.index_count))
	if width != 2 and width != 4:
		return
	var tx := mi.transform
	var parent := mi.get_parent()
	while parent != body and parent != null:
		if parent is Node3D:
			tx = parent.transform * tx
		parent = parent.get_parent()
	var points: PackedVector3Array = src.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
	var mask := PackedByteArray()
	for point in points:
		mask.append(1 if _is_pane(id, tx * point) else 0)
	var parts := _partition(original.index_data, width, mask)
	if parts[0].is_empty() or parts[1].is_empty():
		return
	var rem := original.duplicate()
	var pane := original.duplicate()
	pane.material = glass
	pane.name = glass.resource_name
	var chain: Array = original.get("lods", [])
	for side in 2:
		var piece := rem if side == 0 else pane
		piece.index_data = parts[side]
		piece.index_count = int(parts[side].size() / float(width))
		piece.lods = []
	for i in range(0, chain.size(), 2):
		var levels := _partition(chain[i + 1], width, mask)
		for side in 2:
			var piece := rem if side == 0 else pane
			var level: PackedByteArray = levels[side]
			var last: PackedByteArray = piece.index_data if piece.lods.is_empty() else piece.lods.back()
			if not level.is_empty() and level.size() < last.size():
				piece.lods.append_array([chain[i], level])
	surfaces[s] = rem
	surfaces.append(pane)
	var result := ArrayMesh.new()
	result.set("_surfaces", surfaces)
	result.set_meta(&"split_glazing", true)
	_splits[id] = {"id":src.get_instance_id(), "mesh":weakref(result)}
	mi.mesh = result

static func _partition(data: PackedByteArray, width: int, mask: PackedByteArray) -> Array[PackedByteArray]:
	var parts: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
	var step := width * 3
	for offset in range(0, data.size(), step):
		var index := data.decode_u16(offset) if width == 2 else data.decode_u32(offset)
		var side := mask[index]
		parts[side].append_array(data.slice(offset, offset + step))
	return parts
