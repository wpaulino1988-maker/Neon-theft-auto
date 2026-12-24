class_name BoatShopModule
extends Node
## What Just Steve does at Knot My Boat (see HeroBoatShop): fixes a boat that lies at the South
## Beach jetty and fetches back the jetty's own boats when they're lost. She asks no questions, so
## unlike the speed shops she serves you with the police on your tail.
## Nothing runs until somebody talks to her. Off switch: SettingsManager.module_boat_shop.

const SHOP_ID := "hero_boat_shop"
const ACTION: StringName = &"boat_shop"
const FIX_PRICE := 75 # Will can change both
const FETCH_PRICE := 50
const JETTY_REACH_M := 60.0 # she works on boats this close to the dock
const AT_BERTH_M := 14.0 # nearer than this to its own berth a boat isn't lost
const FETCHED_HEALTH := 0.5 # a boat raised from the sea bed comes back half fixed

const HELLO: Array[String] = [
	"What do you need the anchor for? No. Don't tell me.",
	"Morning. Or evening. I don't ask.",
	"If it floats, I fix it. If it doesn't, I fix it slower.",
	"You look like somebody who lost a boat. They all do.",
	"Bait's fresh. Well. Bait's bait.",
]
const HELLO_WANTED: Array[String] = [
	"Sirens? I don't hear any sirens.",
	"I haven't seen you. I'm not seeing you now.",
]
const SAY_FIXED: Array[String] = [
	"Those were little round holes. I didn't ask.",
	"Good as new. New was a while ago.",
]
const SAY_FETCHED: Array[String] = [
	"Found it. Don't ask me where, I won't ask you why.",
	"It was exactly where you left it. Under water.",
]
const SAY_BROKE := "I take cash. That isn't enough cash."
const SAY_BLOCKED := "Something's lying in its spot. Move that first."
const SAY_DRIVEN := "There's somebody sitting in it. Even I noticed that."

var line := "" # what she said last
## One entry per berth: {key, name, pos, boat}. The boat is the one that lay there at the start.
var berths: Array[Dictionary] = []
var shop: HeroBoatShop = null
var _menu: BoatShopMenu = null
var _vehicles_root: Node = null


func _ready() -> void:
	GameSession.register_module("boat_shop", self)
	if GameSession.interaction_triggered.connect(_on_interaction) != OK:
		push_warning("BoatShopModule: failed to connect interaction_triggered")
	_menu = BoatShopMenu.new()
	_menu.name = "BoatShopMenu"
	add_child(_menu)
	learn_berths.call_deferred()


func _on_interaction(_actor: Node3D, _interactable: Node3D, action_id: StringName) -> void:
	if action_id == ACTION:
		open_shop()


func open_shop() -> void:
	var pol := GameSession.get_module("police")
	var lines := HELLO_WANTED if pol != null and int(pol.get("wanted_stars")) > 0 else HELLO
	var fishing := GameSession.get_module("fishing") as FishingModule
	line = SecretSets.hint(fishing.finds, fishing.sets_done) if fishing != null and randi() % 3 == 0 else ""
	if line.is_empty():
		line = lines[randi() % lines.size()]
	_menu.open_shop(self)


## Remembers which boat belongs to which berth: the one lying there when the game starts.
func learn_berths() -> void:
	berths.clear()
	for i in SouthBeachJetty.BERTHS.size():
		var key := str(SouthBeachJetty.BERTHS[i][0])
		var pos := SouthBeachJetty.berth_position(i)
		var boat := _nearest_boat(pos, AT_BERTH_M, key)
		var shown := boat.display_name if boat != null else key.capitalize()
		berths.append({"key": key, "name": shown, "pos": pos, "boat": boat})
		if boat != null and _vehicles_root == null:
			_vehicles_root = boat.get_parent()


static func boat_key(b: WatercraftVehicle) -> String:
	return b.model_id if b.model_id != "" else b.craft_kind


func _boats() -> Array[WatercraftVehicle]:
	var out: Array[WatercraftVehicle] = []
	for v: Variant in WorldRegistry.active_vehicles:
		if is_instance_valid(v) and v is WatercraftVehicle and not (v as Node).is_queued_for_deletion():
			out.append(v as WatercraftVehicle)
	return out


func _nearest_boat(pos: Vector3, reach: float, key := "") -> WatercraftVehicle:
	var best: WatercraftVehicle = null
	var best_d := reach
	for b in _boats():
		var d := _flat(b.global_position, pos)
		if d < best_d and (key == "" or boat_key(b) == key):
			best_d = d
			best = b
	return best


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func jetty_middle() -> Vector3:
	return Vector3(SouthBeachJetty.PIER_X, 0.0, SouthBeachJetty.DOCK_Z1)


## The board in the shop: a row per jetty boat, then any other hurt boat lying at the jetty.
## Each: {name, state, action: "" | "fix" | "fetch", price, boat, berth}
func rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var own: Array[WatercraftVehicle] = []
	for i in berths.size():
		var e := berths[i]
		var boat := e["boat"] as WatercraftVehicle if is_instance_valid(e["boat"]) else null
		var row := {"name": e["name"], "berth": i, "boat": boat, "action": "", "price": 0, "state": "At the dock, not a scratch"}
		if boat == null or boat.is_queued_for_deletion():
			row["boat"] = null
			row["state"] = "At the bottom of the sea"
			row["action"] = "fetch"
		else:
			own.append(boat)
			var near := _flat(boat.global_position, jetty_middle()) <= JETTY_REACH_M
			var hurt := boat.wrecked or boat.hp < boat.max_hp - 0.5
			if near and hurt:
				row["state"] = "Sunk at the dock" if boat.wrecked else "%d%% of a boat" % roundi(boat.hp / boat.max_hp * 100.0)
				row["action"] = "fix"
			elif near and _flat(boat.global_position, e["pos"]) > AT_BERTH_M:
				row["state"] = "Tied up a bit further along"
			elif not near:
				row["state"] = "Wrecked, %s" % _far(boat) if boat.wrecked else "Left %s" % _far(boat)
				row["action"] = "fetch"
		row["price"] = _price(row["action"])
		out.append(row)
	for b in _boats():
		if not b in own and _flat(b.global_position, jetty_middle()) <= JETTY_REACH_M and (b.wrecked or b.hp < b.max_hp - 0.5):
			out.append({"name": b.display_name, "berth": -1, "boat": b, "action": "fix", "price": _price("fix"), "state": "Sunk at the dock" if b.wrecked else "%d%% of a boat" % roundi(b.hp / b.max_hp * 100.0)})
	# Her other trade: rods, bait, and your catch.
	var fishing := GameSession.get_module("fishing")
	if fishing != null:
		out.append_array(fishing.call("shop_rows"))
	var toys := GameSession.get_module("map_toys")
	if toys != null:
		out.append_array(toys.call("board_rows"))
	return out


func _far(b: WatercraftVehicle) -> String:
	var d := _flat(b.global_position, jetty_middle())
	return "%d m away" % (roundi(d / 10.0) * 10) if d < 1000.0 else "%.1f km away" % (d / 1000.0)


func _price(action: String) -> int:
	if action == "":
		return 0
	var base := FIX_PRICE if action == "fix" else FETCH_PRICE
	var voice := GameSession.get_module("voice_npc")
	if voice == null or not voice.has_method("get_negotiated_discount_mult"):
		return base
	return int(round(float(base) * float(voice.call("get_negotiated_discount_mult", SHOP_ID))))


## Does what a row offers. True when it's done and paid; money moves only then.
func do_row(row: Dictionary) -> bool:
	match str(row.get("action", "")):
		"fix":
			return _fix(row["boat"])
		"fetch":
			return _fetch(int(row["berth"]))
		"fishing":
			var said := str(GameSession.get_module("fishing").call("shop_do", str(row["what"]), int(row["price"])))
			line = said if said != "" else SAY_BROKE
			if said != "":
				AudioManager.play_sfx("coin", -2.0, 1.0)
				_hear("ice_chest" if str(row["what"]) == "sell" else "till_drawer")
			return said != ""
	return false


func _fix(boat: Variant) -> bool:
	if not is_instance_valid(boat):
		return false
	if not _pay(_price("fix")):
		return false
	(boat as WatercraftVehicle).repair_full()
	_hear("ratchet")
	line = SAY_FIXED[randi() % SAY_FIXED.size()]
	return true


func _fetch(i: int) -> bool:
	if i < 0 or i >= berths.size():
		return false
	var e := berths[i]
	var boat := e["boat"] as WatercraftVehicle if is_instance_valid(e["boat"]) else null
	if boat != null and boat.driver != null:
		line = SAY_DRIVEN
		return false
	if not _berth_free(i, boat):
		line = SAY_BLOCKED
		return false
	if not _pay(_price("fetch")):
		return false
	var health := boat.hp / boat.max_hp if boat != null and not boat.wrecked else FETCHED_HEALTH
	if boat != null:
		boat.queue_free()
	var root := _vehicles_root if is_instance_valid(_vehicles_root) else get_parent()
	var fresh := VehicleSpawner.spawn(root, str(e["key"]), e["pos"], SouthBeachJetty.BERTH_YAW) as WatercraftVehicle
	e["boat"] = fresh
	if fresh != null and health < 0.999:
		fresh.take_damage(fresh.max_hp * (1.0 - health))
	line = SAY_FETCHED[randi() % SAY_FETCHED.size()]
	return true


## Nothing in the berth: no other boat, no swimmer.
func _berth_free(i: int, own: WatercraftVehicle) -> bool:
	var b: Array = SouthBeachJetty.BERTHS[i]
	var box := BoxShape3D.new()
	box.size = Vector3(float(b[3]) * 2.0 + 0.3, 3.0, float(b[2]) * 2.0 + 0.3)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = Transform3D(Basis(Vector3.UP, SouthBeachJetty.BERTH_YAW), (berths[i]["pos"] as Vector3) + Vector3.UP * 0.6)
	q.collision_mask = PhysicsLayers.VEHICLE | PhysicsLayers.PLAYER | PhysicsLayers.NPC
	if own != null:
		q.exclude = [own.get_rid()]
	return get_viewport().world_3d.direct_space_state.intersect_shape(q, 1).is_empty()


func _pay(price: int) -> bool:
	if GameSession.spend_cash(price):
		AudioManager.play_sfx("coin", -2.0, 1.0)
		_hear("till_drawer")
		return true
	line = SAY_BROKE
	return false


func _hear(id: String) -> void:
	if is_instance_valid(shop) and shop.sounds != null:
		shop.sounds.say(id, {"ice_chest": BoatShopSounds.ICE, "ratchet": BoatShopSounds.BENCH}.get(id, BoatShopSounds.TILL))
