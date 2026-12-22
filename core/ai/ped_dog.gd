class_name PedDog
extends Node3D
## A pug on a lead for dog walkers (Will's pick 6: Suburbs, Estates and the parks by day).
## Follows the walker's side at heel distance and plays the model's walk or idle clip.
## Needs the pug model from Will's PC (res://assets/immersion/pug.glb); without it no dog
## walker is made.

const MODEL := "res://assets/immersion/pug.glb"
const HEEL := Vector3(-0.7, 0.0, -0.9)   # walker's left, a little behind
const FOLLOW_RATE := 6.0
const LEAD_HAND_Y := 0.95
const COLLAR_Y := 0.32

var _model: Node3D = null
var _ap: AnimationPlayer = null
var _walk_clip := ""
var _idle_clip := ""
var _lead: MeshInstance3D = null
var _playing := ""


static func available() -> bool:
	return ResourceLoader.exists(MODEL)


func _ready() -> void:
	top_level = true
	_model = VehicleVisuals.instantiate_glb(MODEL)
	if _model != null:
		add_child(_model)
		var stack: Array[Node] = [_model]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is AnimationPlayer and _ap == null:
				_ap = n as AnimationPlayer
			if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
				WildlifeManager._show_plain_colours((n as MeshInstance3D).mesh)
				(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for c in n.get_children():
				stack.append(c)
		if _ap != null:
			for clip in _ap.get_animation_list():
				var low := clip.to_lower()
				if _walk_clip == "" and ("walk" in low or "run" in low):
					_walk_clip = clip
				if _idle_clip == "" and "idle" in low:
					_idle_clip = clip
				var anim := _ap.get_animation(clip)
				if anim != null and anim.loop_mode == Animation.LOOP_NONE:
					anim.loop_mode = Animation.LOOP_LINEAR
	_lead = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.008
	cyl.bottom_radius = 0.008
	cyl.height = 1.0
	cyl.radial_segments = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.12, 0.14)
	cyl.material = mat
	_lead.mesh = cyl
	_lead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lead)
	_lead.top_level = true


## Follow the walker; called from the walker's tick (dt is that tick's time).
func follow(walker: Node3D, moving: bool, dt: float) -> void:
	var want := walker.global_transform * HEEL
	want.y = walker.global_position.y
	global_position = global_position.lerp(want, minf(1.0, FOLLOW_RATE * dt))
	var to := want - global_position + walker.global_basis.z * 0.5
	if Vector2(to.x, to.z).length_squared() > 0.0004:
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), minf(1.0, 8.0 * dt))
	var clip := _walk_clip if moving else _idle_clip
	if _ap != null and clip != "" and clip != _playing:
		_ap.play(clip)
		_playing = clip
	var hand := walker.global_transform * Vector3(-0.28, LEAD_HAND_Y, 0.1)
	var collar := global_position + Vector3.UP * COLLAR_Y + global_basis.z * 0.15
	var mid := (hand + collar) * 0.5
	var span := hand.distance_to(collar)
	if span > 0.05:
		var up := (hand - collar) / span
		var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		_lead.global_transform = Transform3D(Basis(side, up * span, side.cross(up)), mid)


func snap_to(walker: Node3D) -> void:
	global_position = walker.global_transform * HEEL
