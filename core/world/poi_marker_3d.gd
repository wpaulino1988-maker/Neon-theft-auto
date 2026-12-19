@tool
class_name PoiMarker3D
extends Marker3D
## Drop-in Point of Interest marker. Automatically registers with WorldRegistry
## so the Rotating Radar, Full-Screen World Map, and Sandbox Teleport Menu
## discover every landmark dynamically without hardcoded coordinates.

const CAT_LANDMARK: StringName = &"landmark"
const CAT_INTERIOR: StringName = &"interior"
const CAT_GARAGE: StringName = &"garage"
const CAT_SAFEHOUSE: StringName = &"safehouse"
const CAT_AIRFIELD: StringName = &"airfield"
const CAT_MARINA: StringName = &"marina"
const CAT_POLICE: StringName = &"police"
const CAT_RACE: StringName = &"race"
const CAT_SHOP: StringName = &"shop"

@export var poi_id := ""
@export var display_name := "Landmark"
@export_enum("landmark", "interior", "garage", "safehouse", "airfield", "marina", "police", "race", "shop") var category := "landmark"
@export var marker_color := Color(0.22, 0.85, 0.95)
@export var allow_fast_travel := true

func get_category_id() -> StringName:
	return StringName(category)

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var id := poi_id if not poi_id.is_empty() else "%s_%d" % [name, get_instance_id()]
	var wr: Node = get_node_or_null("/root/WorldRegistry")
	if wr != null:
		wr.call("register_poi", {
			"id": id,
			"name": display_name,
			"category": category,
			"pos": global_position,
			"color": marker_color,
			"fast_travel": allow_fast_travel,
			"node": self,
		})

func _exit_tree() -> void:
	if Engine.is_editor_hint():
		return
	var id := poi_id if not poi_id.is_empty() else "%s_%d" % [name, get_instance_id()]
	var wr: Node = get_node_or_null("/root/WorldRegistry")
	if wr != null:
		wr.call("unregister_poi", id)
