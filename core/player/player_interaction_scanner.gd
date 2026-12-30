class_name PlayerInteractionScanner
extends RefCounted
## Proximity vehicle & Interactable3D scanner extracted from PlayerController.
## Uses squared-distance pre-rejection to avoid per-vehicle sqrt/transform work.

const ENTER_PRE_SQ := 25.0 * 25.0
const ROB_M := 1.6
const ROB_SQ := ROB_M * ROB_M


static func scan_vehicle_interactable(player: PlayerController) -> void:
	player._nearby_interactable = null
	var new_prompt := ""
	if is_instance_valid(player.current_vehicle) and player._veh_inter_q != null:
		var space := player.get_world_3d().direct_space_state
		player._veh_inter_q.transform = Transform3D(Basis.IDENTITY, player.current_vehicle.global_position + Vector3(0.0, 1.0, 0.0))
		player._nearby_interactable = nearest_interactable(space.intersect_shape(player._veh_inter_q, 8), player.current_vehicle.global_position, false)
		var action := InputManager.binding_text("interact", InputManager.preferred_device())
		if player._nearby_interactable != null and action != "—":
			new_prompt = "[%s] %s" % [action, player._nearby_interactable.get_prompt(player)]
	if new_prompt != player._active_prompt:
		player._active_prompt = new_prompt
		player.prompt_changed.emit(player._active_prompt)


## Boats and planes also allow boarding from the edge of their collision footprint.
static func nearest_vehicle(from: Vector3, enter_m: float, board_gap_m: float) -> Node3D:
	var best: Node3D = null
	var best_d := enter_m
	for v: Node3D in WorldRegistry.active_vehicles:
		if not is_instance_valid(v):
			continue
		var vpos := v.global_position
		var d_sq := from.distance_squared_to(vpos)
		if d_sq > ENTER_PRE_SQ or v.get("wrecked") == true: # enter_vehicle refuses a wreck
			continue
		var d := sqrt(d_sq)
		if v is PlaneVehicle:
			var plane := v as PlaneVehicle
			if plane.driver != null or absf(from.y - vpos.y) > board_gap_m:
				continue
			var local := plane.to_local(from)
			var half := plane._size_m * 0.5
			var gap := Vector2(maxf(absf(local.x) - half.x, 0.0), maxf(absf(local.z) - half.z, 0.0))
			d = minf(d, gap.length() + enter_m - board_gap_m)
		if v is WatercraftVehicle and absf(from.y - vpos.y) < enter_m:
			d = minf(d, (v as WatercraftVehicle).hull_gap(from) + enter_m - board_gap_m)
		if d < best_d:
			best_d = d
			best = v
	return best


## Of everything in reach, the thing you stand nearest to. The engine gives them in no order, so at a
## counter the till could win from the customers' side and one press robbed the shop (2026-12-23). A
## robbery wins only close to the till, or where it is the only thing in reach: on foot (own_reach)
## that means within the till's own reach, not from the shop's door.
static func nearest_interactable(hits: Array[Dictionary], from: Vector3, own_reach := true) -> Interactable3D:
	var best: Interactable3D = null
	var best_sq := INF
	var till: Interactable3D = null
	for h in hits:
		var col := h.get("collider") as Interactable3D
		if col == null or not col.enabled:
			continue
		var dx := col.global_position.x - from.x
		var dz := col.global_position.z - from.z
		var d_sq := dx * dx + dz * dz
		if col.action_id == Interactable3D.ACT_ROB_REGISTER and d_sq > ROB_SQ:
			if not own_reach or d_sq <= col.trigger_radius * col.trigger_radius:
				till = col
		elif d_sq < best_sq:
			best_sq = d_sq
			best = col
	return best if best != null else till


static func scan_interactions(player: PlayerController) -> void:
	player._nearby_interactable = null
	player._nearby_vehicle = null
	var new_prompt := ""
	var device := InputManager.preferred_device()

	# 1) Nearest registered vehicle in reach
	player._nearby_vehicle = nearest_vehicle(player.global_position, PlayerController.ENTER_M, PlayerController.BOARD_GAP_M)
	var entry_binding := InputManager.binding_text("enter_exit", device)
	if player._nearby_vehicle != null and entry_binding != "—":
		var dn: Variant = player._nearby_vehicle.get("display_name")
		var v_name := str(dn) if dn != null else "Vehicle"
		new_prompt = "[%s] Enter %s" % [entry_binding, v_name]

	# 2) Physics overlap check for Interactable3D on Layer 8
	if player._foot_inter_q != null:
		var space := player.get_world_3d().direct_space_state
		player._foot_inter_q.transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3(0.0, 1.0, 0.0))
		player._nearby_interactable = nearest_interactable(space.intersect_shape(player._foot_inter_q, 8), player.global_position)
		var interaction_binding := InputManager.binding_text("interact", device)
		if player._nearby_interactable != null and interaction_binding != "—":
			var inter_txt := "[%s] %s" % [interaction_binding, player._nearby_interactable.get_prompt(player)]
			new_prompt = inter_txt if new_prompt.is_empty() else ("%s  |  %s" % [new_prompt, inter_txt])

	if new_prompt != player._active_prompt:
		player._active_prompt = new_prompt
		player.prompt_changed.emit(player._active_prompt)
