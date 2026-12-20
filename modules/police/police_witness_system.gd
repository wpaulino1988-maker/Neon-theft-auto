class_name PoliceWitnessSystem
extends RefCounted
## Crime witness reporting, delayed alarm/bystander report queue, line-of-sight rays,
## and civilian/hearing witness detection extracted from PoliceModule.


## Sprint 08 witness reports: police who see a crime (or are already chasing) report it
## at once, alarms and bystanders call it in after a delay, and unseen crimes go unreported.
static func on_crime_committed(mod: PoliceModule, crime_type: StringName, world_pos: Vector3, severity: int) -> void:
	if not mod.enabled:
		return
	if mod.wanted_stars > 0 or police_can_see(mod, world_pos):
		mod.report_crime(severity, world_pos)
	elif crime_type in PoliceModule.ALARM_CRIMES:
		queue_report(mod, severity, world_pos, PoliceModule.ALARM_DELAY_SEC)
	elif civilian_witness(mod, world_pos, crime_type in PoliceModule.HEARD_CRIMES):
		queue_report(mod, severity, world_pos, randf_range(PoliceModule.WITNESS_DELAY_MIN, PoliceModule.WITNESS_DELAY_MAX))


static func queue_report(mod: PoliceModule, severity: int, pos: Vector3, delay: float) -> void:
	for r: Dictionary in mod._pending_reports:
		if (r["pos"] as Vector3).distance_squared_to(pos) <= PoliceModule.REPORT_MERGE_RADIUS * PoliceModule.REPORT_MERGE_RADIUS:
			r["severity"] = maxi(int(r["severity"]), severity)
			r["t"] = minf(float(r["t"]), delay)
			return
	mod._pending_reports.append({"t": delay, "severity": severity, "pos": pos})


static func step_pending_reports(mod: PoliceModule, delta: float) -> void:
	for i in range(mod._pending_reports.size() - 1, -1, -1):
		var r: Dictionary = mod._pending_reports[i]
		r["t"] = float(r["t"]) - delta
		if float(r["t"]) <= 0.0:
			mod._pending_reports.remove_at(i)
			var was := mod.wanted_stars
			mod.report_crime(int(r["severity"]), r["pos"] as Vector3)
			if was == 0 and mod.wanted_stars > 0:
				GameSession.notify("A witness called the police.", 2.6, "warn")


static func has_clear_view(mod: PoliceModule, from: Vector3, to: Vector3) -> bool:
	var w3d := mod.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0.0, 1.5, 0.0), to + Vector3(0.0, 1.0, 0.0), PhysicsLayers.WORLD_SOLID)
	return w3d.direct_space_state.intersect_ray(q).is_empty()


static func police_can_see(mod: PoliceModule, pos: Vector3) -> bool:
	var units: Array[Node3D] = []
	for o in mod._officers:
		if is_instance_valid(o):
			units.append(o)
	for c in mod._cruisers:
		if is_instance_valid(c):
			units.append(c)
	for c_var: Variant in mod._roadblock.get("cruisers", []) as Array:
		if is_instance_valid(c_var):
			units.append(c_var as Node3D)
	# Officers standing outside the precinct (StaffManager) watch the street too.
	for s in mod.get_tree().get_nodes_in_group(&"police_staff"):
		if s is Node3D:
			units.append(s as Node3D)
	for u in units:
		if u.global_position.distance_squared_to(pos) <= PoliceModule.POLICE_WITNESS_RANGE * PoliceModule.POLICE_WITNESS_RANGE and has_clear_view(mod, u.global_position, pos):
			return true
	return false


## True when a civilian (not the victim, not someone knocked down) saw the crime from
## within CIVILIAN_WITNESS_RANGE, or for a loud crime heard it from within HEARD_RANGE.
static func civilian_witness(mod: PoliceModule, pos: Vector3, heard: bool) -> bool:
	if mod._ped_mgr == null or not is_instance_valid(mod._ped_mgr):
		mod._ped_mgr = mod.get_tree().root.find_child("PedestrianManager", true, false) as PedestrianManager
	var watchers: Array[Node3D] = []
	if mod._ped_mgr != null:
		for p in mod._ped_mgr._peds:
			if not is_instance_valid(p) or not p.is_civilian or p.hp <= 0.0:
				continue
			if p._state == PedestrianAgent.PedState.KNOCKDOWN_RECOVER or p._state == PedestrianAgent.PedState.LETHAL_TUMBLE:
				continue
			watchers.append(p)
	# Shop staff (clerks, mechanics, cargo contacts) behind their counters see the street too.
	for s in mod.get_tree().get_nodes_in_group(&"staff_witness"):
		if s is Node3D:
			watchers.append(s as Node3D)
	var victim_sq := PoliceModule.VICTIM_RADIUS * PoliceModule.VICTIM_RADIUS
	var heard_sq := PoliceModule.HEARD_RANGE * PoliceModule.HEARD_RANGE
	var sight_sq := PoliceModule.CIVILIAN_WITNESS_RANGE * PoliceModule.CIVILIAN_WITNESS_RANGE
	var sight_candidates: Array[Dictionary] = []
	for w: Node3D in watchers:
		var d2 := w.global_position.distance_squared_to(pos)
		if d2 <= victim_sq:
			continue
		if heard and d2 <= heard_sq:
			return true
		if d2 <= sight_sq:
			sight_candidates.append({"d2": d2, "pos": w.global_position})
	if sight_candidates.size() > 1:
		sight_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["d2"]) < float(b["d2"])
		)
	var ray_limit := mini(4, sight_candidates.size())
	for i: int in ray_limit:
		if has_clear_view(mod, sight_candidates[i]["pos"] as Vector3, pos):
			return true
	return false
