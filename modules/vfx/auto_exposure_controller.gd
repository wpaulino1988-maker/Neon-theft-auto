class_name AutoExposureController
extends Node
## Clamped CameraAttributesPractical eye adaptation for caves, tunnels, storms,
## and night driving, with lightning-flash exposure freeze so strikes pop.

@export var atmosphere_path: NodePath = NodePath()
@export var weather_director_path: NodePath = NodePath()
@export var base_exposure_scale: float = 0.4
@export var normal_exposure_speed: float = 1.6
@export var lightning_exposure_speed: float = 0.05
@export var lightning_freeze_duration: float = 0.35
@export var day_min_sensitivity: float = 25.0
@export var day_max_sensitivity: float = 450.0
@export var night_min_sensitivity: float = 65.0
@export var night_max_sensitivity: float = 260.0

var _atmosphere: Node = null
var _weather_director: Node = null
var _cam_attr: CameraAttributesPractical = null
var _connected_cell: StormCell3D = null
var _lightning_hold_timer: float = 0.0

func _ready() -> void:
	_resolve_refs()
	_configure_attributes()

func _resolve_refs() -> void:
	var tree := get_tree()
	if not atmosphere_path.is_empty():
		_atmosphere = get_node_or_null(atmosphere_path)
	elif tree != null:
		_atmosphere = tree.get_first_node_in_group(&"world_atmosphere")

	if not weather_director_path.is_empty():
		_weather_director = get_node_or_null(weather_director_path)
	elif tree != null:
		_weather_director = tree.get_first_node_in_group(&"weather_director")

	_ensure_storm_cell_hook()

func _ensure_storm_cell_hook() -> void:
	if _weather_director == null:
		return
	var cell: Variant = _weather_director.get("storm_cell")
	if cell is StormCell3D and cell != _connected_cell:
		_connected_cell = cell as StormCell3D
		if not _connected_cell.lightning_flashed.is_connected(_on_lightning_flashed):
			_connected_cell.lightning_flashed.connect(_on_lightning_flashed)

func _configure_attributes() -> void:
	if _atmosphere == null:
		return
	if _atmosphere.has_method("get_camera_attributes"):
		_cam_attr = _atmosphere.call("get_camera_attributes") as CameraAttributesPractical
	if _cam_attr == null and _atmosphere.has_method("get_world_environment"):
		var env_node := _atmosphere.call("get_world_environment") as WorldEnvironment
		if env_node != null:
			if env_node.camera_attributes is CameraAttributesPractical:
				_cam_attr = env_node.camera_attributes as CameraAttributesPractical
			else:
				_cam_attr = CameraAttributesPractical.new()
				env_node.camera_attributes = _cam_attr

	if _cam_attr != null:
		_cam_attr.auto_exposure_enabled = true
		_cam_attr.auto_exposure_scale = base_exposure_scale
		_cam_attr.auto_exposure_speed = normal_exposure_speed
		_cam_attr.auto_exposure_min_sensitivity = day_min_sensitivity
		_cam_attr.auto_exposure_max_sensitivity = day_max_sensitivity

func _on_lightning_flashed(flash_strength: float, _strike_pos: Vector3) -> void:
	if flash_strength > 0.15:
		_lightning_hold_timer = lightning_freeze_duration

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if _atmosphere == null or _cam_attr == null:
		_resolve_refs()
		_configure_attributes()
		if _cam_attr == null:
			return
	if _connected_cell == null:
		_ensure_storm_cell_hook()

	var night := 0.0
	if _atmosphere.has_method("get_world_night"):
		night = clampf(float(_atmosphere.call("get_world_night")), 0.0, 1.0)
	var flash_val: Variant = _atmosphere.get("lightning_flash")
	if flash_val is float and float(flash_val) > 0.15:
		_lightning_hold_timer = maxf(_lightning_hold_timer, lightning_freeze_duration)

	_cam_attr.auto_exposure_min_sensitivity = lerpf(day_min_sensitivity, night_min_sensitivity, night)
	_cam_attr.auto_exposure_max_sensitivity = lerpf(day_max_sensitivity, night_max_sensitivity, night)

	if _lightning_hold_timer > 0.0:
		_lightning_hold_timer = maxf(0.0, _lightning_hold_timer - dt)
		_cam_attr.auto_exposure_speed = lightning_exposure_speed
	else:
		_cam_attr.auto_exposure_speed = normal_exposure_speed
