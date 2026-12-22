class_name PlayerStepHelper
extends RefCounted
## Walking onto kerbs and single steps. The body's round foot meets a 0.15 m kerb edge at 54
## degrees, steeper than the 48 it may stand on, so it stopped dead at every square kerb. When
## the way ahead is a low step with a flat top, that edge counts as ground for the moment and
## the body rides over it without a jump in height.

const MAX_STEP_M := 0.26
const MIN_STEP_M := 0.03
const PROBE_M := 0.12        # how far past the body's edge to look
const EDGE_ANGLE_DEG := 80.0 # steepest contact ridden while stepping up
const HOLD_SEC := 0.15       # keep the step's direction this long: contact flickers on an edge

var _normal_angle := -1.0
var _dir := Vector3.ZERO
var _hold := 0.0


## Call before move_and_slide with the flat direction the player wants to go (or zero).
func prepare(player: CharacterBody3D, dir: Vector3, radius: float, dt: float) -> void:
	if _normal_angle < 0.0:
		_normal_angle = player.floor_max_angle
	_hold = maxf(0.0, _hold - dt)
	var stepping := false
	if dir.length_squared() > 0.0001 and (player.is_on_floor() or _hold > 0.0):
		dir = dir.normalized()
		if player.is_on_wall():
			var into := -player.get_wall_normal()
			into.y = 0.0
			if into.length_squared() > 0.01 and into.normalized().dot(dir) > 0.1:
				_dir = into.normalized()
				_hold = HOLD_SEC
		stepping = _step_ahead(player, dir, radius) or (_hold > 0.0 and _step_ahead(player, _dir, radius))
	player.floor_max_angle = deg_to_rad(EDGE_ANGLE_DEG) if stepping else _normal_angle


func _step_ahead(player: CharacterBody3D, dir: Vector3, radius: float) -> bool:
	var at := player.global_position + dir * (radius + PROBE_M)
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * (MAX_STEP_M + 0.05), at + Vector3.UP * MIN_STEP_M, PhysicsLayers.WORLD_SOLID)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.9:
		return false
	return (hit["position"] as Vector3).y <= player.global_position.y + MAX_STEP_M
