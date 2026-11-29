class_name PedestrianManager
extends Node3D
## Spawns and recycles ambient pedestrians around the player's current district.
## Scaled smoothly from 0 to MAX_PEDS by SettingsManager.pedestrian_density.

const MAX_PEDS := 32

var _peds: Array[PedestrianAgent] = []
var _timer := 0.0

func _process(delta: float) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and (gs.paused or not gs.started):
		return
	_timer += delta
	if _timer < 1.5:
		return
	_timer = 0.0
	_sync_population()

func _sync_population() -> void:
	var gs = get_node_or_null("/root/GameSession")
	var focus: Vector3 = gs.active_pawn.global_position if (gs != null and gs.active_pawn != null) else Vector3.ZERO

	# Prune freed or far-away pedestrians (>160m)
	for i in range(_peds.size() - 1, -1, -1):
		var p := _peds[i]
		if not is_instance_valid(p):
			_peds.remove_at(i)
		elif p.global_position.distance_to(focus) > 165.0:
			p.queue_free()
			_peds.remove_at(i)

	var density := 0.65
	if has_node("/root/SettingsManager"):
		density = get_node("/root/SettingsManager").pedestrian_density
	var target_count := int(round(float(MAX_PEDS) * clampf(density, 0.0, 1.0)))

	while _peds.size() > target_count:
		var p: PedestrianAgent = _peds.pop_back()
		if is_instance_valid(p):
			p.queue_free()

	if _peds.size() >= target_count:
		return

	var wr = get_node_or_null("/root/WorldRegistry")
	var spawned := 0
	for _attempt in 8:
		if _peds.size() >= target_count or spawned >= 3:
			break
		var ang := randf_range(0.0, TAU)
		var dist := randf_range(24.0, 95.0)
		var sx := focus.x + cos(ang) * dist
		var sz := focus.z + sin(ang) * dist
		var sy: float = wr.get_terrain_height(sx, sz) if wr != null else 1.5
		if sy < 0.7:
			continue # Don't spawn pedestrians underwater
		var ped := PedestrianAgent.new()
		add_child(ped)
		ped.global_position = Vector3(sx, sy + 0.25, sz)
		ped._home = ped.global_position
		_peds.append(ped)
		spawned += 1
