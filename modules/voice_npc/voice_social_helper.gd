class_name VoiceSocialHelper
extends RefCounted
## Talkable target lookup, speaker identity keys, and ambient sound context
## extracted from VoiceNpcModule.


static func find_nearest_talkable(mod: Node, max_dist: float, shop := "") -> Node3D:
	var pawn: Node3D = GameSession.active_pawn
	if pawn == null or not is_instance_valid(pawn):
		return null
	var best: Node3D = null
	var best_sq: float = max_dist * max_dist
	var ppos: Vector3 = pawn.global_position
	var tree: SceneTree = mod.get_tree()
	if tree != null:
		for grp: StringName in [VoiceRoleCatalog.GROUP_UNIVERSAL, VoiceRoleCatalog.GROUP_LEGACY]:
			for node: Node in tree.get_nodes_in_group(grp):
				if node is Node3D and is_instance_valid(node):
					var n3 := node as Node3D
					if not n3.visible:
						continue
					var dsq: float = n3.global_position.distance_squared_to(ppos)
					if dsq < best_sq:
						if shop != "" and VoiceRoleCatalog.resolve_npc_profile(n3)["shop_id"] != shop:
							continue
						best_sq = dsq
						best = n3
	if shop != "":
		return best
	var police: Node = GameSession.get_module("police")
	if police != null and police.has_method("get_active_officers"):
		var officers: Variant = police.call("get_active_officers")
		if officers is Array:
			for o: Variant in (officers as Array):
				if o is Node3D and is_instance_valid(o):
					var o3 := o as Node3D
					var dsq: float = o3.global_position.distance_squared_to(ppos)
					if dsq < best_sq:
						best_sq = dsq
						best = o3
	return best


static func is_active_police_officer(npc: Node3D) -> bool:
	var police: Node = GameSession.get_module("police")
	if police != null and police.has_method("get_active_officers"):
		var officers: Variant = police.call("get_active_officers")
		if officers is Array:
			# A talk target can be a clerk, which a typed officer array cannot accept.
			for officer: Variant in (officers as Array):
				if is_same(officer, npc):
					return true
	return false


static func person_key(npc: Node3D) -> String:
	if not is_instance_valid(npc):
		return ""
	var id := str(npc.get_meta(&"voice_npc_key", ""))
	if not id.is_empty():
		return "person:" + id
	if npc is NpcClerkProp and not npc.shop_id.is_empty():
		return "counter:%s/%s/%s" % [npc.shop_id, npc.npc_role, npc.display_name]
	return "temporary:" + str(npc.get_instance_id())


static func host_key(info: Dictionary) -> String:
	return "host:%s/%s" % [str(info.get("station_id", "")), str(info.get("host_id", ""))]


static func observe_sound(mod: Node, kind: String, pos: Vector3, talk_range_m: float) -> void:
	if not bool(mod.get("enabled")):
		return
	var sound := ""
	match kind:
		"gunshot": sound = "Gunfire nearby"
		"explosion": sound = "A nearby explosion"
		"vehicular_assault", "vehicular_manslaughter": sound = "A nearby impact"
		_: return
	var active_npc: Variant = mod.get("_active_npc")
	var listener := active_npc as Node3D if is_instance_valid(active_npc) else find_nearest_talkable(mod, talk_range_m)
	if not is_instance_valid(listener) or not listener.is_visible_in_tree():
		return
	var radius := 65.0 if kind == "explosion" else (38.0 if kind == "gunshot" else 15.0)
	if listener.global_position.distance_squared_to(pos) > radius * radius:
		return
	mod.set("_heard", {"key": person_key(listener), "sound": sound, "until": Time.get_ticks_msec() + 12000})


static func social_context(mod: Node, key: String, role: String, broadcast := false) -> Dictionary:
	var social: Variant = mod.get("_social")
	var info: Dictionary = social.call("context", key, role)
	info.scene = "%s, %02d:00, %s" % [GameSession.current_district, int(GameSession.time_hours), GameSession.weather.replace("_", " ")]
	info.nearby = ""
	var heard: Dictionary = mod.get("_heard") as Dictionary
	if broadcast:
		info.erase("facts")
	elif heard.get("key") == key and Time.get_ticks_msec() < int(heard.until):
		info.nearby = str(heard.sound) + ". You heard it but did not see who caused it."
		heard.clear()
	return info


static func on_crime_committed(mod: Node, crime_type: StringName, world_pos: Vector3, _severity: int) -> void:
	var district: String = GameSession.current_district if GameSession.current_district != "" else "Downtown"
	var ct: String = String(crime_type)
	mod.call("_observe_sound", ct, world_pos)
	if ct == "store_robbery":
		mod.call("record_street_deed", "robbed a store in %s" % district)
	elif ct == "gunshot" or ct == "explosion":
		mod.call("record_street_deed", "started a shootout in %s" % district)
	elif ct == "carjack":
		mod.call("record_street_deed", "jacked a car in %s" % district)
	elif ct == "vehicular_assault" or ct == "vehicular_manslaughter":
		await_witness_deed(mod, "ran someone down in %s" % district, world_pos)


static func await_witness_deed(mod: Node, deed: String, pos: Vector3) -> void:
	mod.call("_connect_police_reports")
	var r_sq: float = float(mod.get("WITNESS_DEED_RADIUS")) * float(mod.get("WITNESS_DEED_RADIUS"))
	var last_pos: Vector3 = mod.get("_last_report_pos") as Vector3
	if int(mod.get("_last_report_frame")) == Engine.get_process_frames() and last_pos.distance_squared_to(pos) <= r_sq:
		mod.call("record_street_deed", deed)
		return
	var pending: Array = mod.get("_pending_deeds") as Array
	pending.append({"deed": deed, "pos": pos, "at": Time.get_ticks_msec()})
	var max_pending: int = int(mod.get("MAX_PENDING_DEEDS"))
	while pending.size() > max_pending:
		pending.pop_front()


static func on_crime_reported(mod: Node, _severity: int, pos: Vector3) -> void:
	mod.set("_last_report_pos", pos)
	mod.set("_last_report_frame", Engine.get_process_frames())
	var now := Time.get_ticks_msec()
	var wait_ms: int = int(mod.get("WITNESS_DEED_WAIT_MSEC"))
	var r_sq: float = float(mod.get("WITNESS_DEED_RADIUS")) * float(mod.get("WITNESS_DEED_RADIUS"))
	var pending: Array = mod.get("_pending_deeds") as Array
	for i in range(pending.size() - 1, -1, -1):
		var d: Dictionary = pending[i]
		if now - int(d["at"]) > wait_ms:
			pending.remove_at(i)
		elif (d["pos"] as Vector3).distance_squared_to(pos) <= r_sq:
			pending.remove_at(i)
			mod.call("record_street_deed", str(d["deed"]))


static func on_interaction_triggered(mod: Node, _actor: Node3D, interactable: Node3D, kind: StringName) -> void:
	var chat: bool = bool(mod.get("enabled")) and not bool(mod.call("_is_headless"))
	var k: String = String(kind).to_lower()
	var district: String = GameSession.current_district if GameSession.current_district != "" else "Downtown"
	var bark_event: String = ""
	if k == "pit_service":
		bark_event = "shop_mod"
	elif k.contains("speed_shop") or k.contains("mod_vehicle") or k.contains("pit_stop"):
		bark_event = "shop_mod"
		if chat:
			mod.call("record_street_deed", "upgraded their ride in %s" % district)
	elif k.contains("precinct") or k.contains("clear_wanted"):
		bark_event = "precinct_clear"
		if chat:
			mod.call("record_street_deed", "paid off a warrant at the precinct")
	elif k.contains("rob"):
		bark_event = "robbery_alarm"
	elif k.contains("diner") or k.contains("meal") or k.contains("snack"):
		bark_event = "diner_order"
	elif k.contains("wash"):
		bark_event = "car_wash"
		if chat:
			mod.call("record_street_deed", "washed off police heat at a car wash")
	elif k.contains("flight"):
		bark_event = "flight_ops"
	elif k.contains("armory") or k.contains("gun") or k.contains("browse") or k.contains("store"):
		bark_event = "store_browse"
	if bark_event == "":
		return
	var building: Node = interactable
	while building != null and not building is HeroBuildingBase:
		building = building.get_parent()
	var shop := (building as HeroBuildingBase).poi_id if building != null else ""
	var near_range: float = float(mod.get("BARK_NEAR_RANGE_M"))
	var npc: Node3D = mod.call("_find_nearest_talkable", near_range, shop) as Node3D
	var spoken: Variant = mod.get("spoken")
	# Wash bays have no staffed post. The voice comes from the attendant's station.
	if bark_event == "car_wash" and npc == null and shop.begins_with("stop_wash_") \
			and int(spoken.call("pick", shop, bark_event, VoiceRoleCatalog.ACTION_FALLBACK_BARKS[bark_event].size(), true)) >= 0:
		interactable.set_meta(&"shop_id", shop)
		mod.call("trigger_npc_bark", interactable, bark_event, {"recorded_only": true})
		return
	if npc == null and chat and shop != "":
		npc = mod.call("_find_nearest_talkable", near_range) as Node3D
	if npc != null:
		mod.call("trigger_npc_bark", npc, bark_event, {"recorded_only": true} if k == "pit_service" else {})


static func serialize_state(mod: Node) -> Dictionary:
	var shunned: Array[String] = []
	var shunned_map: Dictionary = mod.get("_shunned_npcs") as Dictionary
	for key: Variant in shunned_map:
		if key is String:
			shunned.append(key)
	var social: Variant = mod.get("_social")
	var d_days: Dictionary = mod.get("_discount_day_by_shop") as Dictionary
	var d_mults: Dictionary = mod.get("_discount_mult_by_shop") as Dictionary
	return {
		"people": social.call("dump"),
		"shunned": shunned,
		"day": int(mod.get("_game_day")),
		"discount_days": d_days.duplicate(),
		"discounts": d_mults.duplicate(),
	}


static func deserialize_state(mod: Node, state: Dictionary) -> void:
	mod.call("_end_voice_session", "load")
	var social: Variant = mod.get("_social")
	social.call("restore", state.people if state.get("people") is Dictionary else {})
	var shunned_map: Dictionary = mod.get("_shunned_npcs") as Dictionary
	shunned_map.clear()
	if state.get("shunned") is Array:
		for key: Variant in state.shunned:
			if key is String:
				shunned_map[key] = true
	mod.set("_game_day", maxi(0, str(state.get("day", 0)).to_int()))
	mod.set("_last_time_hours", GameSession.time_hours)
	mod.set("_discount_day_by_shop", state.discount_days.duplicate() if state.get("discount_days") is Dictionary else {})
	mod.set("_discount_mult_by_shop", state.discounts.duplicate() if state.get("discounts") is Dictionary else {})
	(mod.get("_recent_deeds") as Array).clear()
	(mod.get("_pending_deeds") as Array).clear()
	mod.set("_last_report_frame", -1)
	(mod.get("_heard") as Dictionary).clear()
	(mod.get("_history") as Array).clear()
	(mod.get("_radio_call_info") as Dictionary).clear()
