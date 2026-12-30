class_name FishingModule
extends Node
## Fishing at the South Beach jetty (Will, 2026-12-23: "fishing would be kinda fun and funny", then
## "Yes, all three": tug of war with rumble, normal fish here and the weird finds at the edge of the
## world, Steve buys the catch). FishingRun has the rules, FishingRig what you see, FishingHud the
## screen. Nothing runs until you stand at a spot and press the button. Off switch:
## SettingsManager.module_fishing.

const ACTION: StringName = &"fish"
const LB := 2.20462
## Steve's shelf. Will can change the prices.
const RODS := [{}, {"name": "Fishing Rod", "price": 60, "hold": 0.0, "say": "It's bent already. Saves you the trouble."},
	{"name": "Deep Sea Rod", "price": 250, "hold": 1.0, "say": "That one holds a truck. Ask me how I know. Don't."}]
const BAITS := {"shrimp": {"name": "Shrimp, 10 pieces", "price": 5, "pull": 0.5, "say": "Bait's fresh. Well. Bait's bait."},
	"squid": {"name": "Squid, 10 pieces", "price": 20, "pull": 1.0, "say": "Big fish like squid. Big fish aren't picky people."}}
const BAIT_PACK := 10
const BAG_MAX := 20
const AGAIN_S := 1.1 # after a miss, until you can throw again
## The jetty's two spots: beside the rails, clear of the dock and the boats' way out.
const JETTY_SPOTS := [[Vector3(476.2, 0.85, 733.0), Vector3.RIGHT], [Vector3(473.8, 0.85, 733.0), Vector3.LEFT]]

var rod := 0 # 0 none, 1 or 2
var bait := {"shrimp": 0, "squid": 0}
var bag: Array[Dictionary] = [] # {id, kg, worth}
var best := {} # id -> heaviest kg
var finds: Array = [] # odd finds on Steve's wall
var sets_done: Array[String] = []
var edge_bites := 0 # so far; the turtle leaves beginners alone
var said := "" # what the last find did to you

var run := FishingRun.new()
var active := false
var spot: FishingSpot = null
var catch_now := {}
var _player: PlayerController = null
var _rig: FishingRig = null
var _ahead := ReadAhead.new()
var _hud: FishingHud = null
var _weapon := ""
var _hp := 0.0
var _again := 0.0
var _pressed: Dictionary[String, bool] = {} # buttons that went down while fishing


func _ready() -> void:
	GameSession.register_module("fishing", self)
	if GameSession.interaction_triggered.connect(_on_interaction) != OK:
		push_warning("FishingModule: failed to connect interaction_triggered")
	set_process(false)
	_add_spots.call_deferred()


static func install(modules_root: Node) -> FishingModule:
	if modules_root == null or not SettingsManager.module_fishing:
		return null
	var m := FishingModule.new()
	m.name = "FishingModule"
	modules_root.add_child(m)
	return m


func _add_spots() -> void:
	for s: Array in JETTY_SPOTS:
		add_spot("jetty", s[0], s[1])
	if get_tree().has_group(EdgeScenery.GROUP):
		add_spot(FishingEdge.WHERE, FishingEdge.feet(), FishingEdge.THROW)
	_hang_finds()


func add_spot(where: String, feet: Vector3, throw_to: Vector3) -> FishingSpot:
	var out := FishingSpot.new()
	out.name = "Fish_%s_%s" % [where, "left" if throw_to.x < 0.0 else "right"]
	out.where = where
	out.throw_to = throw_to
	out.position = feet + Vector3.UP
	add_child(out)
	return out


func _on_interaction(actor: Node3D, thing: Node3D, action_id: StringName) -> void:
	if action_id == ACTION and not active and thing is FishingSpot:
		begin(actor as PlayerController, thing as FishingSpot)


func begin(player: PlayerController, at: FishingSpot) -> bool:
	if active or player == null or at == null or player.is_in_vehicle:
		return false
	if rod == 0:
		GameSession.notify("You need a rod. Just Steve sells them at Knot My Boat.", 3.0, "info")
		return false
	if bag.size() >= BAG_MAX:
		GameSession.notify("Your bag is full. Steve buys fish. She doesn't ask where from.", 3.0, "info")
		return false
	active = true
	spot = at
	_player = player
	_hp = player.hp
	_hold_still(true)
	_pressed.clear()
	if _rig == null:
		_rig = FishingRig.new()
		add_child(_rig)
		_hud = FishingHud.new()
		add_child(_hud)
	_rig.start(player, at)
	_throw_again()
	_hud.show_run(self)
	set_process(true)
	return true


func stop() -> void:
	if not active:
		return
	active = false
	set_process(false)
	_rig.finish()
	_hud.hide_all()
	_hold_still(false)
	catch_now = {}
	spot = null
	_player = null


## The player stands where the spot is and leaves the walking, the guns and the crouch alone.
func _hold_still(on: bool) -> void:
	if not is_instance_valid(_player):
		return
	var combat := GameSession.get_module("combat") as CombatModule
	if on:
		_player.velocity = Vector3.ZERO
		_player.global_position = spot.stand()
		_player.set_physics_process(false)
		if combat != null:
			_weapon = str(combat.get_current_weapon().get("id", "fists"))
			combat.equip_weapon("fists")
			combat.set_hands_full(true)
	else:
		_player.set_physics_process(true)
		if combat != null:
			combat.set_hands_full(false)
			combat.equip_weapon(_weapon)


func _throw_again() -> void:
	run.rng.randomize()
	run.line_hold = float(RODS[rod]["hold"])
	run.bait_pull = float(BAITS[_bait_on()]["pull"]) if _bait_on() != "" else 0.0
	run.start()
	catch_now = {}
	said = ""
	_again = 0.0


## Squid first: whoever pays for it wants the big ones.
func _bait_on() -> String:
	for b: String in ["squid", "shrimp"]:
		if int(bait[b]) > 0:
			return b
	return ""


func _process(delta: float) -> void:
	_rig.hold_sound(GameSession.paused)
	if GameSession.paused:
		_pressed.clear() # Circle there leaves the menu, not the fishing
		return
	if not is_instance_valid(_player) or _player.hp < _hp - 0.5 or _player.is_in_vehicle \
			or _player.global_position.distance_to(spot.stand()) > 1.5:
		stop()
		return
	tick(delta, _pull(), _lean(), _let_go("interact"), _let_go("crouch"))


## Counts when the button comes up again: on the press the player, free to move at once, would crouch.
func _let_go(action: String) -> bool:
	if Input.is_action_just_pressed(action):
		_pressed[action] = true
	return not Input.is_action_pressed(action) and _pressed.erase(action)


func _pull() -> float:
	return maxf(Gamepad.trigger_right(), 1.0 if Input.is_action_pressed("fire") and Gamepad.trigger_right() < 0.05 else 0.0)


func _lean() -> float:
	var stick := Gamepad.move().x
	return clampf(stick + Input.get_action_strength("move_right") - Input.get_action_strength("move_left"), -1.0, 1.0)


## One moment of fishing with the hands given, so a test can play it too.
func tick(delta: float, pull: float, lean: float, keep: bool, leave: bool) -> void:
	if not active:
		return
	var before := run.state
	if before == FishingRun.LANDED:
		if keep or leave:
			_answer_catch(keep)
	elif leave:
		stop()
		return
	elif before == FishingRun.LOST:
		_again += delta
		if _again > AGAIN_S and pull < 0.1:
			_throw_again()
	else:
		run.step(delta, pull, lean)
		if run.state != before:
			_entered(run.state)
			if not active:
				return
	_feel()
	_rig.show_run(run, lean, catch_now, delta)
	_hud.show_run(self)


func _entered(state: StringName) -> void:
	match state:
		FishingRun.FLY:
			_rig.sound(&"cast")
			var b := _bait_on()
			if b != "":
				bait[b] = int(bait[b]) - 1
		FishingRun.BITE:
			var edge := spot.where == FishingEdge.WHERE
			edge_bites += 1 if edge else 0
			run.turtle = edge and FishingEdge.turtle_bites(edge_bites, run.rng)
			catch_now = FishingEdge.TURTLE.duplicate() if run.turtle else FishingCatches.pick(spot.where, run.rng, run.bait_pull, finds_had())
			run.strength = float(catch_now["pull"])
			_ahead.want(FishingRig.files(catch_now))
		FishingRun.LANDED:
			said = FishingEdge.does(catch_now, _player.global_position)
		FishingRun.LOST:
			if run.why == "turtle":
				var who := _player
				stop()
				FishingEdge.pull_over(who)


## Finds never come up twice: not the ones on her wall, nor the ones in your bag.
func finds_had() -> Array:
	var out := finds.duplicate()
	for c in bag:
		if FishingCatches.by_id(str(c["id"])).has("set"):
			out.append(c["id"])
	return out


## Shows them on the wall of the shop, where there is one.
func _hang_finds() -> void:
	get_tree().call_group(HeroBoatShop.GROUP, "hang_finds", finds)


## What the pad says. Everything it says is on the screen too, for a player without rumble.
func _feel() -> void:
	for e in run.events:
		match e:
			&"tap":
				Gamepad.pulse(0.25, 0.0, 0.09)
			&"bite":
				Gamepad.pulse(0.9, 1.0, 0.40)
			&"run":
				Gamepad.pulse(0.3, 0.5, 0.18)
			&"snap":
				Gamepad.pulse(1.0, 0.3, 0.12)
			&"landed":
				Gamepad.pulse(0.2, 0.7, 0.25)
		_rig.sound(e)
	run.events.clear()
	var hum := run.hum()
	if hum != Vector2.ZERO:
		Gamepad.set_engine(hum.x, hum.y)


func _answer_catch(keep: bool) -> void:
	var id := str(catch_now["id"])
	var kg := float(catch_now["weight"])
	best[id] = maxf(float(best.get(id, 0.0)), kg)
	if keep:
		bag.append({"id": id, "kg": kg, "worth": int(catch_now["worth"])})
	_rig.sound(&"keep" if keep else &"back")
	if bag.size() >= BAG_MAX:
		GameSession.notify("Your bag is full. Steve buys fish.", 3.0, "info")
		stop()
	else:
		_throw_again()


static func pounds(kg: float) -> String:
	var lb := kg * LB
	return "%.1f lb" % lb if lb < 20.0 else "%d lb" % roundi(lb)


# --- At Steve's counter ------------------------------------------------------------------------

func bag_worth() -> int:
	var sum := 0
	for c in bag:
		sum += int(c["worth"])
	return sum


func shop_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not bag.is_empty():
		out.append({"name": "Your catch", "state": "%d in the bag" % bag.size(), "action": "fishing", "what": "sell", "label": "Sell it all", "price": bag_worth()})
	if rod < RODS.size() - 1:
		var next: Dictionary = RODS[rod + 1]
		out.append({"name": next["name"], "state": "You have none" if rod == 0 else "Holds the big ones better", "action": "fishing", "what": "rod", "label": "Buy", "price": next["price"]})
	for b: String in BAITS:
		out.append({"name": BAITS[b]["name"], "state": "You have %d" % int(bait[b]), "action": "fishing", "what": b, "label": "Buy", "price": BAITS[b]["price"]})
	return out


## Returns what Steve says, or "" when there wasn't enough money.
func shop_do(what: String, price: int) -> String:
	if what == "sell":
		var got := bag_worth()
		if got > 0:
			GameSession.add_cash(got)
		var before := finds.size()
		finds = finds_had()
		bag.clear()
		if finds.is_empty() and get_tree().has_group(EdgeScenery.GROUP):
			return "%s. The odd ones bite at Last Chance, past the last buoy. Don't lean over." % GameSession.format_money(got)
		if finds.size() != before:
			_hang_finds()
		var economy := get_tree().get_first_node_in_group(&"player_economy") as PlayerEconomy
		if SecretSets.reward(finds, sets_done, economy):
			return SecretSets.LINE
		if finds.size() == before:
			return "%s. I've seen worse. I've eaten worse." % GameSession.format_money(got)
		if finds.size() == FishingCatches.odd_count():
			return "%s. That's all %d. The wall is full. Now I have questions." % [GameSession.format_money(got), finds.size()]
		return "%s. This one goes on the wall. I won't ask." % GameSession.format_money(got)
	if what == "rod" and rod >= RODS.size() - 1:
		return ""
	if not GameSession.spend_cash(price):
		return ""
	if what == "rod":
		rod += 1
		_ahead.want(FishingRig.files())
		return str(RODS[rod]["say"])
	bait[what] = int(bait[what]) + BAIT_PACK
	return str(BAITS[what]["say"])


# --- Saved with the game -----------------------------------------------------------------------

func serialize_state() -> Dictionary:
	return {"rod": rod, "bait": bait.duplicate(), "bag": bag.duplicate(true), "best": best.duplicate(), "finds": finds.duplicate(), "edge_bites": edge_bites,
		"sets_done": sets_done.duplicate()}


func deserialize_state(d: Dictionary) -> void:
	stop()
	rod = clampi(int(d.get("rod", 0)) if d.get("rod", 0) is float or d.get("rod", 0) is int else 0, 0, RODS.size() - 1)
	_ahead.want(FishingRig.files() if rod > 0 else ([] as Array[String]))
	var b: Variant = d.get("bait", {})
	for k: String in BAITS:
		var n: Variant = (b as Dictionary).get(k, 0) if b is Dictionary else 0
		bait[k] = clampi(int(n), 0, 999) if n is float or n is int else 0
	bag.clear()
	var saved: Variant = d.get("bag", [])
	for c: Variant in (saved as Array if saved is Array else []):
		if c is Dictionary and not FishingCatches.by_id(str((c as Dictionary).get("id", ""))).is_empty() and bag.size() < BAG_MAX:
			bag.append({"id": str(c["id"]), "kg": float(c.get("kg", 1.0)), "worth": clampi(int(c.get("worth", 0)), 0, 1000)})
	best = (d.get("best", {}) as Dictionary).duplicate() if d.get("best", {}) is Dictionary else {}
	finds.clear()
	var hung: Variant = d.get("finds", [])
	for id: Variant in (hung as Array if hung is Array else []):
		if FishingCatches.by_id(str(id)).has("set") and not str(id) in finds:
			finds.append(str(id))
	sets_done.clear()
	var done: Variant = d.get("sets_done", [])
	if done is Array:
		var counts := SecretSets.counts(finds)
		for key: String in counts:
			if counts[key] == 4 and key in done:
				sets_done.append(key)
	var bites: Variant = d.get("edge_bites", 0)
	edge_bites = maxi(0, int(bites)) if bites is float or bites is int else 0
	if is_inside_tree():
		_hang_finds()
