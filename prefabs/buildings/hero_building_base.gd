@tool
class_name HeroBuildingBase
extends Node3D
## Base class for all 10 distinct walk-in Hero Building Prefabs.
## Every prefab builds real Jolt 3D walls, floors, open walk-in/drive-in doorways,
## roofs, interior furniture, warm interior OmniLight3D, a PoiMarker3D, and
## at least one Interactable3D hook so Driving, Shooter/Heist, and Life-Sim
## games can use them right out of the box.

@export var building_name := "Hero Building"
@export var poi_id := "hero_building"
@export var poi_category := "interior"
@export var poi_color := Color(0.95, 0.75, 0.25)

var _built_root: Node3D

func is_hero_building() -> bool:
	return true

func _ready() -> void:
	rebuild()

func rebuild() -> void:
	if _built_root != null and is_instance_valid(_built_root):
		_built_root.queue_free()
	_built_root = Node3D.new()
	_built_root.name = "_HeroGeometry"
	add_child(_built_root)
	_build_structure(_built_root)
	_ensure_poi()

func _build_structure(_root: Node3D) -> void:
	pass

func _ensure_poi() -> void:
	if get_node_or_null("PoiMarker") == null:
		var poi := PoiMarker3D.new()
		poi.name = "PoiMarker"
		poi.poi_id = poi_id
		poi.display_name = building_name
		poi.category = poi_category
		poi.marker_color = poi_color
		poi.position = Vector3(0.0, 2.0, 0.0)
		add_child(poi)

func _add_wall_with_door(root: Node3D, width: float, height: float, thick: float,
		door_w: float, door_h: float, center: Vector3, rot_y: float, mat: Material) -> void:
	var side_w := (width - door_w) * 0.5
	var pivot := Node3D.new()
	pivot.position = center
	pivot.rotation.y = rot_y
	root.add_child(pivot)
	if side_w > 0.15:
		Build.add_solid_box(pivot, Vector3(side_w, height, thick), Vector3(-(door_w + side_w) * 0.5, height * 0.5, 0.0), mat)
		Build.add_solid_box(pivot, Vector3(side_w, height, thick), Vector3((door_w + side_w) * 0.5, height * 0.5, 0.0), mat)
	var header_h := height - door_h
	if header_h > 0.15:
		Build.add_solid_box(pivot, Vector3(door_w, header_h, thick), Vector3(0.0, door_h + header_h * 0.5, 0.0), mat)

func _add_interior_light(root: Node3D, pos: Vector3, color: Color, energy := 1.6, light_range := 18.0) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.shadow_enabled = false
	root.add_child(l)

func _add_interactable(root: Node3D, pos: Vector3, prompt: String, action: String, radius := 2.6) -> void:
	var inter := Interactable3D.new()
	inter.name = "Interact_" + action
	inter.position = pos
	inter.prompt_text = prompt
	inter.action_id = action
	inter.trigger_radius = radius
	root.add_child(inter)
	# Subtle glowing floor ring marker so interactables are readable inside interiors
	Build.put_cyl(root, 0.55, 0.05, Vector3(pos.x, maxf(0.24, pos.y - 0.9), pos.z),
		Build.glow(Color(0.22, 0.88, 0.98), 1.6))

func _add_sign(root: Node3D, text: String, pos: Vector3, rot_y: float, color: Color, pixel_size := 0.025) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.rotation.y = rot_y
	lbl.pixel_size = pixel_size
	lbl.font_size = 42
	lbl.modulate = color
	lbl.outline_size = 6
	lbl.outline_modulate = Color(0.05, 0.06, 0.09)
	root.add_child(lbl)
