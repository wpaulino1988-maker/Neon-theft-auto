extends RefCounted
## Prebaked options live beside the original fleet. Resolve the same resource
## for threaded prefetch, player vehicles, showroom and parked assemblies.
const ROOT := "res://assets/vehicles/"
const CARS := ROOT + "cars/"
const STOCK := ROOT + "wheels/stock/"
const Glass := preload("res://core/vehicles/cabin_glass.gd")
const Cabin := preload("res://core/vehicles/vehicle_cabin.gd")


# Allows isolated comparison scenes to show the source art under equal lighting.
static var enabled := true


static func scene_path(source: String) -> String:
	if not enabled:
		return source
	if source.ends_with(".glb") and (source.begins_with(CARS) or source.begins_with(STOCK)):
		var reduced := ROOT + "budget/" + source.trim_prefix(ROOT).get_basename() + ".res"
		if ResourceLoader.exists(reduced, "PackedScene"):
			return reduced
	return source


static func dress(body: Node3D, source: String) -> void:
	if not enabled or not source.begins_with(CARS) or not source.ends_with("/body.glb"):
		return
	var id := source.trim_prefix(CARS).get_slice("/", 0)
	body.set_meta(&"clear_cabin", true)
	Glass.apply(body, id)
	Cabin.apply(body, id)
