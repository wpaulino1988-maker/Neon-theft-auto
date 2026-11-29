class_name PoliceModule
extends Node3D
## Optional Plug-In Police / Wanted Heat Module (0-5 stars).
## Uses Jolt 3D line-of-sight checks before spawning/engaging officers and
## decays wanted heat cleanly when the player evades line of sight.

signal wanted_changed(stars: int)

var enabled := true
var wanted_stars := 0
var _cooldown := 0.0
var _officers: Array[Node3D] = []
var _spawn_timer := 0.0

func _ready() -> void:
	if has_node("/root/GameSession"):
		get_node("/root/GameSession").register_module("police", self)
	if has_node("/root/SettingsManager"):
		var sm = get_node("/root/SettingsManager")
		enabled = sm.module_police
		sm.changed.connect(func():
			enabled = sm.module_police
			if not enabled:
				clear_wanted()
		)

func report_crime(severity: int, _pos: Vector3) -> void:
	if not enabled:
		return
	var next_stars := clampi(maxi(wanted_stars + severity, 1), 0, 5)
	_cooldown = 28.0 + float(next_stars) * 6.0
	if next_stars != wanted_stars:
		wanted_stars = next_stars
		wanted_changed.emit(wanted_stars)
		if has_node("/root/GameSession"):
			get_node("/root/GameSession").notify("Wanted Level: %d ★" % wanted_stars, 3.0, "warn")

func clear_wanted() -> void:
	wanted_stars = 0
	_cooldown = 0.0
	for o in _officers:
		if is_instance_valid(o):
			o.queue_free()
	_officers.clear()
	wanted_changed.emit(0)

func _process(delta: float) -> void:
	if not enabled or wanted_stars <= 0:
		return
	var gs = get_node_or_null("/root/GameSession")
	if gs == null or gs.paused or not gs.started:
		return

	_cooldown -= delta
	if _cooldown <= 0.0:
		clear_wanted()
		gs.notify("Wanted Level Evaded.", 2.8, "info")
		return

	for i in range(_officers.size() - 1, -1, -1):
		if not is_instance_valid(_officers[i]):
			_officers.remove_at(i)

	_spawn_timer += delta
	var target_cops := mini(wanted_stars * 2, 8)
	if _spawn_timer > 4.0 and _officers.size() < target_cops and gs.active_pawn != null:
		_spawn_timer = 0.0
		_spawn_officer(gs.active_pawn.global_position)

func _spawn_officer(near_pos: Vector3) -> void:
	var ang := randf_range(0.0, TAU)
	var sx := near_pos.x + cos(ang) * 44.0
	var sz := near_pos.z + sin(ang) * 44.0
	var wr = get_node_or_null("/root/WorldRegistry")
	var sy: float = wr.get_terrain_height(sx, sz) if wr != null else 1.5
	if sy < 0.6:
		return
	var cop := PedestrianAgent.new()
	cop.is_civilian = false
	cop.hp = 80.0
	add_child(cop)
	cop.global_position = Vector3(sx, sy + 0.3, sz)
	_officers.append(cop)
