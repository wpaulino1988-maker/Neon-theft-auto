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
	else:
		var watchers := civilian_witness_list(mod, world_pos, crime_type in PoliceModule.HEARD_CRIMES)
		if not watchers.is_empty():
			queue_report(mod, severity, world_pos, randf_range(PoliceModule.WITNESS_DELAY_MIN, PoliceModule.WITNESS_DELAY_MAX), watchers)


static var _next_report_id := 1


## Queues a delayed report (reports near each other merge). Witnesses who saw it become its
## callers, at most PedReactions.MAX_CALLERS on the phone where the player can see them.
## A report with callers ends if every caller is frightened off or knocked down first
## (Will's pick 4); a caller recycled out of range still gets through. Returns the report id.
static func queue_report(mod: PoliceModule, severity: int, pos: Vector3, delay: float, watchers: Array[Node3D] = []) -> int:
	var report: Dictionary = {}
	for r: Dictionary in mod._pending_reports:
		if (r["pos"] as Vector3).distance_squared_to(pos) <= PoliceModule.REPORT_MERGE_RADIUS * PoliceModule.REPORT_MERGE_RADIUS:
			r["severity"] = maxi(int(r["severity"]), severity)
			r["t"] = minf(float(r["t"]), delay)
			report = r
			break
	if report.is_empty():
		report = {"t": delay, "severity": severity, "pos": pos, "id": _next_report_id, "callers": [], "has_callers": false}
		_next_report_id += 1
		mod._pending_reports.append(report)
	if not report.has("callers"):
		report["callers"] = []
		report["has_callers"] = false
		report["id"] = _next_report_id
		_next_report_id += 1
	var callers: Array = report["callers"]
	for w: Node3D in watchers:
		if callers.size() >= PedReactions.MAX_CALLERS:
			break
		if w is PedestrianAgent:
			var ped := w as PedestrianAgent
			if ped.memory.role == &"call" or ped.memory.role == &"hands_up" or ped.memory.role == &"cower":
				continue
			PedReactions.become_caller(ped, int(report["id"]), pos)
		elif w is StaffNPC:
			(w as StaffNPC).face_world_position(pos)
			(w as StaffNPC).play_motion(StaffMotions.TALK)
		else:
			continue
		callers.append(w.get_instance_id())
		report["has_callers"] = true
	return int(report["id"])


static func _find_report(report_id: int) -> Dictionary:
	if report_id < 0:
		return {}
	var mod := GameSession.modules.get("police", null) as PoliceModule
	if mod == null:
		return {}
	for r: Dictionary in mod._pending_reports:
		if int(r.get("id", -1)) == report_id:
			return r
	return {}


## A caller was frightened off or knocked down before the call ended: the report ends when
## no caller is left on the phone. Talking to them never ends it.
static func caller_stopped(caller: Node3D, report_id: int) -> void:
	var r := _find_report(report_id)
	if r.is_empty():
		return
	var callers: Array = r["callers"]
	callers.erase(caller.get_instance_id())
	for id: Variant in callers:
		var o := instance_from_id(int(id))
		if o != null and is_instance_valid(o):
			return # someone else is still calling
	var mod := GameSession.modules.get("police", null) as PoliceModule
	if mod != null:
		mod._pending_reports.erase(r)
		mod.reports_stopped += 1


## A caller recycled far from the player: the call still goes through.
static func caller_recycled(caller: Node3D, report_id: int) -> void:
	var r := _find_report(report_id)
	if r.is_empty():
		return
	(r["callers"] as Array).erase(caller.get_instance_id())


static func step_pending_reports(mod: PoliceModule, delta: float) -> void:
	for i in range(mod._pending_reports.size() - 1, -1, -1):
		var r: Dictionary = mod._pending_reports[i]
		r["t"] = float(r["t"]) - delta
		if float(r["t"]) <= 0.0:
			mod._pending_reports.remove_at(i)
			_finish_callers(r)
			var was := mod.wanted_stars
			mod.report_crime(int(r["severity"]), r["pos"] as Vector3)
			if was == 0 and mod.wanted_stars > 0:
				GameSession.notify("A witness called the police.", 2.6, "warn")


static func _finish_callers(r: Dictionary) -> void:
	for id: Variant in r.get("callers", []):
		var o := instance_from_id(int(id))
		if o is PedestrianAgent and is_instance_valid(o):
			var ped := o as PedestrianAgent
			if ped.memory.role == &"call":
				ped.memory.role_left = minf(ped.memory.role_left, 1.5)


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
	return not civilian_witness_list(mod, pos, heard).is_empty()


## The civilians and staff who saw or heard it, nearest first (empty when nobody did).
static func civilian_witness_list(mod: PoliceModule, pos: Vector3, heard: bool) -> Array[Node3D]:
	var found: Array[Node3D] = []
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
			found.append(w)
			continue
		if d2 <= sight_sq:
			sight_candidates.append({"d2": d2, "pos": w.global_position, "node": w})
	if sight_candidates.size() > 1:
		sight_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["d2"]) < float(b["d2"])
		)
	var ray_limit := mini(4, sight_candidates.size())
	for i: int in ray_limit:
		if has_clear_view(mod, sight_candidates[i]["pos"] as Vector3, pos):
			found.append(sight_candidates[i]["node"] as Node3D)
	found.sort_custom(func(x: Node3D, y: Node3D) -> bool:
		return x.global_position.distance_squared_to(pos) < y.global_position.distance_squared_to(pos))
	return found
