class_name VoiceIntentRules
extends RefCounted
## Hard game rules enforced over local Voice AI intents: daily shop discount caps,
## low-heat bribe/let-go gates, alarms/kick-outs/police reports, and pooled staff keys.


static func compute_allowed_intents(mod: VoiceNpcModule) -> PackedStringArray:
	var base: Array = VoiceNpcModule.BASE_INTENTS.get(mod._active_archetype, ["none", "warn", "kick_out", "alarm"]) as Array
	var out := PackedStringArray()
	for i: Variant in base:
		out.append(str(i))
	var stars: int = mod._get_wanted_stars()
	if mod._active_archetype == "cop" or mod._active_archetype == "desk_sergeant":
		if stars >= 1 and stars <= VoiceNpcModule.MAX_STARS_FOR_BRIBE and GameSession.can_afford(VoiceNpcModule.BRIBE_COST):
			out.append("bribe_ok")
		if stars >= 1 and stars <= VoiceNpcModule.MAX_STARS_FOR_LET_GO:
			out.append("let_go")
	elif mod._active_archetype == "armed_guard":
		if stars <= VoiceNpcModule.MAX_STARS_FOR_LET_GO:
			out.append("let_go")
	elif mod._active_archetype == "store_clerk" or mod._active_archetype == "mechanic":
		if discount_available(mod, mod._active_shop_id):
			out.append("discount")
	return out


## Shops that charge money. Clerks elsewhere (diners, gas, pit stops) have nothing to discount,
## so they never promise one.
const PRICED_SHOPS: Array[String] = ["speed_shop_", "hero_gun_store_", "hero_boat_shop"]

static func sells_goods(shop_id: String) -> bool:
	return PRICED_SHOPS.any(func(p: String) -> bool: return shop_id.begins_with(p))


static func discount_available(mod: VoiceNpcModule, shop_id: String) -> bool:
	return sells_goods(shop_id) and int(mod._discount_day_by_shop.get(shop_id, -1)) != mod._game_day


static func sanitize_intent(mod: VoiceNpcModule, intent: String) -> String:
	if compute_allowed_intents(mod).has(intent):
		return intent
	return "warn" if VoiceNpcModule.HOSTILE_ARCHETYPES.has(mod._active_archetype) else "none"


## Hard game rules over the AI: only allowed intents act, and talking never cancels an alarm,
## a kick-out or a police report (only an allowed bribe_ok / let_go clears heat).
static func apply_gameplay_consequence(mod: VoiceNpcModule, raw_intent: String) -> void:
	var intent: String = sanitize_intent(mod, raw_intent)
	var police: Node = mod._get_police_module()
	var npc_pos: Vector3 = mod._active_npc.global_position if is_instance_valid(mod._active_npc) else Vector3.ZERO
	if mod._active_archetype == "cop" or mod._active_archetype == "desk_sergeant":
		if intent == "bribe_ok" and GameSession.spend_cash(VoiceNpcModule.BRIBE_COST):
			if police != null and police.has_method("clear_wanted"):
				police.call("clear_wanted", true)
			mod.record_street_deed("bribed a cop in %s" % GameSession.current_district)
			GameSession.notify("%s cleared your heat for %s." % [mod._active_name, GameSession.format_money(VoiceNpcModule.BRIBE_COST)], 3.2, "info")
			mod._end_dialogue("bribed")
		elif intent == "let_go" and mod._patience >= 2:
			if police != null and police.has_method("clear_wanted"):
				police.call("clear_wanted", true)
			GameSession.notify("Talked your way out of a ticket.", 3.0, "info")
			mod._end_dialogue("talked_out")
		elif intent == "escalate" or mod._patience <= 0:
			mod._set_police_bust_paused(false)
			if police != null and police.has_method("report_crime"):
				police.call("report_crime", 1, npc_pos)
			GameSession.notify("%s lost patience — backup called!" % mod._active_name, 3.0, "warn")
			mod._end_dialogue("escalated")
	elif mod._active_archetype == "armed_guard":
		if intent == "escalate" or mod._patience <= 0:
			if police != null and police.has_method("report_crime"):
				police.call("report_crime", 1, npc_pos)
			GameSession.notify("%s had enough — watch yourself!" % mod._active_name, 3.0, "warn")
			shun_active_npc(mod)
			mod._end_dialogue("escalated")
		elif intent == "let_go":
			GameSession.notify("%s waved you through." % mod._active_name, 2.6, "info")
			mod._end_dialogue("let_go")
	elif mod._active_archetype == "store_clerk" or mod._active_archetype == "mechanic":
		if intent == "alarm" or mod._patience <= 0:
			GameSession.crime_committed.emit(&"store_robbery", npc_pos, 1)
			GameSession.notify("%s hit the panic button!" % mod._active_name, 3.0, "warn")
			shun_active_npc(mod)
			mod._end_dialogue("alarm")
		elif intent == "discount" and discount_available(mod, mod._active_shop_id):
			mod._discount_day_by_shop[mod._active_shop_id] = mod._game_day
			mod._discount_mult_by_shop[mod._active_shop_id] = maxf(VoiceNpcModule.MIN_DISCOUNT_MULT, VoiceNpcModule.DISCOUNT_MULT)
			mod.discounts_granted += 1
			GameSession.notify("%s agreed to a %d%% discount for today!" % [mod._active_name, int(round((1.0 - VoiceNpcModule.DISCOUNT_MULT) * 100.0))], 3.0, "info")
		elif intent == "kick_out":
			GameSession.notify("%s wants you out%s." % [mod._active_name, (" of " + mod._active_shop) if mod._active_shop != "" else ""], 2.8, "warn")
			shun_active_npc(mod)
			mod._end_dialogue("kicked_out")
	else:
		if intent == "alarm" or intent == "escalate" or mod._patience <= 0:
			if police != null and police.has_method("report_crime"):
				police.call("report_crime", 1, npc_pos)
			GameSession.notify("%s called NCPD on you!" % mod._active_name, 2.8, "warn")
			shun_active_npc(mod)
			mod._end_dialogue("alarm")
		elif intent == "kick_out":
			GameSession.notify("%s is done talking." % mod._active_name, 2.4, "warn")
			shun_active_npc(mod)
			mod._end_dialogue("kicked_out")


## An NPC who raised the alarm or threw you out will not be talked round.
static func shun_active_npc(mod: VoiceNpcModule) -> void:
	if mod._active_npc != null and is_instance_valid(mod._active_npc):
		mod._shunned_npcs[npc_key(mod._active_npc)] = true


## Pooled staff (StaffManager) move between posts, so they carry a per-post key.
static func npc_key(npc: Node) -> Variant:
	return npc.get_meta(&"voice_npc_key", npc.get_instance_id())
