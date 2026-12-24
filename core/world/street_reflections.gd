class_name StreetReflections
extends Node3D
## The street in the reflections (Task 5.6), Medium and up: at the plaza, at Crossroads and at the jetty,
## glass, paint, wet road and sea show the buildings and palms around them, not only the sky. Each place is
## taken once when you come near, and again when the hour or the rain has moved on. Cars and people stay out
## of it: they'd stand still in there. Low has none of this.

## Middle on the map, size in metres, eye height over the ground.
const PLACES := {
	"plaza": [Vector2(6.0, 24.0), Vector3(110.0, 60.0, 130.0), 4.0],
	"crossroads": [Vector2(158.0, 338.0), Vector3(130.0, 50.0, 130.0), 4.0],
	"jetty": [Vector2(476.0, 748.0), Vector3(190.0, 40.0, 170.0), 3.5],
}
const NEAR_M := 170.0
const FAR_M := 260.0
const SEES_M := 200.0
const OUT_LAYER := 1 << 9 # cars and people, while a picture is taken
const TAKING_FRAMES := 16
const WET_STEP := 0.3
const MOST_BODIES := 160

var taken := 0 # tests and the debug view read these
var _probes: Dictionary = {}
var _last: Dictionary = {} # place -> [hour, wetness, seconds]
var _tick := 1.0
var _clock := 0.0
var _busy := 0
var _out: Array[VisualInstance3D] = []


func _ready() -> void:
	name = "StreetReflections"


func _process(delta: float) -> void:
	_clock += delta
	if _busy > 0:
		_busy -= 1
		if _busy == 0:
			_back()
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.5
	var spec := GraphicsPresetRules.card_spec(SettingsManager.get_effective_quality())
	var step: float = spec["probe_hours"]
	if step <= 0.0:
		for p: ReflectionProbe in _probes.values():
			p.queue_free()
		_probes.clear()
		_last.clear()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for place: String in PLACES:
		var mid: Vector2 = PLACES[place][0]
		var d := Vector2(cam.global_position.x, cam.global_position.z).distance_to(mid)
		if _probes.has(place):
			(_probes[place] as ReflectionProbe).visible = d < FAR_M
		if d > NEAR_M:
			continue
		var was: Array = _last.get(place, [])
		var wet := Build._world_wetness
		var moved := was.is_empty()
		if not moved:
			var hours := absf(GameSession.time_hours - float(was[0]))
			hours = minf(hours, 24.0 - hours)
			moved = (hours >= step or absf(wet - float(was[1])) >= WET_STEP) and _clock - float(was[2]) >= float(spec["probe_rest_s"])
		if moved:
			_last[place] = [GameSession.time_hours, wet, _clock]
			_take(place)
			return # one at a time


func _take(place: String) -> void:
	var what: Array = PLACES[place]
	var mid: Vector2 = what[0]
	var size: Vector3 = what[1]
	var ground := maxf(WorldRegistry.get_terrain_height(mid.x, mid.y), 0.0)
	var probe: ReflectionProbe = _probes.get(place)
	_send_out(Vector3(mid.x, ground, mid.y))
	if probe == null:
		probe = ReflectionProbe.new()
		probe.name = place.capitalize()
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED # the shade stays as it is
		probe.size = size
		probe.origin_offset = Vector3(0.0, float(what[2]) + 1.0 - size.y * 0.5, 0.0)
		probe.blend_distance = 12.0
		probe.max_distance = SEES_M
		probe.enable_shadows = false
		probe.mesh_lod_threshold = 4.0
		probe.cull_mask = 0xFFFFF & ~OUT_LAYER
		_probes[place] = probe
		add_child(probe)
		probe.global_position = Vector3(mid.x, ground + size.y * 0.5 - 1.0, mid.y)
	else:
		probe.global_position.y += 0.002 if taken % 2 == 0 else -0.002 # a move is what makes it look again
	taken += 1
	_busy = TAKING_FRAMES


## Everything that moves steps onto a layer the picture doesn't see. Every camera sees all layers.
func _send_out(at: Vector3) -> void:
	var ball := SphereShape3D.new()
	ball.radius = SEES_M * 0.6
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = ball
	ask.transform.origin = at
	ask.collision_mask = PhysicsLayers.VEHICLE | PhysicsLayers.PLAYER | PhysicsLayers.NPC
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(ask, MOST_BODIES):
		var body := hit["collider"] as Node
		if body == null or body is StaticBody3D:
			continue
		for n: Node in body.find_children("*", "VisualInstance3D", true, false):
			var v := n as VisualInstance3D
			if v.layers == 1:
				v.layers = OUT_LAYER
				_out.append(v)


func _back() -> void:
	for v in _out:
		if is_instance_valid(v):
			v.layers = 1
	_out.clear()


func _exit_tree() -> void:
	_back()
