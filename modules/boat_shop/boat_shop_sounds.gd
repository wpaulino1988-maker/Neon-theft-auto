class_name BoatShopSounds
extends Node3D
## What you hear at Knot My Boat: the bell and the screen door, the bait tank, the neon sign at night,
## the till, the ice chest, a ratchet, and now and then a boat against the dock. Real recordings only
## (assets/audio/sfx, look-plan/audio.md section H): a sound whose file isn't there stays silent.
## No work per frame: the shop calls tick() every half second, the doors tell when you walk through.

const NEAR_M := 25.0 # the two loops stop beyond this
const DOCK_M := 45.0 # and the boats aren't heard beyond this from the shop
const BUMP_EVERY_S := Vector2(9.0, 26.0)
const ONCE_DB := -10.0
const LOOP_DB := -14.0
const TANK := Vector3(-6.6, 1.0, -4.0)
const NEON := Vector3(0.0, 3.9, 3.7)
const ICE := Vector3(-5.25, 1.1, 2.6)
const DOOR_AT := Vector3(0.0, 2.2, 3.4)
const TILL := Vector3(-1.9, 1.4, -1.6)
const BENCH := Vector3(-1.9, 1.2, -2.6) # she mends at the back of her counter

static var banks := {} # name to its recordings; the test puts its own in here

var _once: AudioStreamPlayer3D = null
var _second: AudioStreamPlayer3D = null # a till and a bell can sound together
var _loops := {}
var _bump_in := 4.0


func _ready() -> void:
	var room := Area3D.new()
	room.name = "Inside"
	room.collision_layer = 0
	room.collision_mask = PhysicsLayers.PLAYER
	room.monitorable = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(HeroBoatShop.HX * 2.0 - 0.6, 2.4, HeroBoatShop.HZ * 2.0 - 0.6)
	shape.shape = box
	shape.position = Vector3(0.0, HeroBoatShop.DECK_TOP + 1.3, 0.0)
	room.add_child(shape)
	add_child(room)
	room.body_entered.connect(func(_who: Node3D) -> void: say("shop_door", DOOR_AT))
	room.body_exited.connect(func(_who: Node3D) -> void: say("screen_door", DOOR_AT))


## Every half second from the shop. focus: where the player is, in the world.
func tick(focus: Vector3, night: float, passed := 0.5) -> void:
	var far := global_position.distance_to(focus)
	_loop("bait_tank_loop", TANK, far < NEAR_M)
	_loop("neon_buzz_loop", NEON, far < NEAR_M and night > 0.45)
	if far > DOCK_M:
		return
	_bump_in -= passed
	if _bump_in <= 0.0:
		_bump_in = randf_range(BUMP_EVERY_S.x, BUMP_EVERY_S.y)
		say("hull_bump", to_local(SouthBeachJetty.berth_position(randi() % SouthBeachJetty.BERTHS.size())))


## One of the recordings of a sound, at a place in the shop.
func say(id: String, at: Vector3) -> void:
	var bank := _bank(id, false)
	if bank.is_empty():
		return
	if _once == null:
		_once = _speaker(ONCE_DB)
		_second = _speaker(ONCE_DB)
	var p := _second if _once.playing else _once
	p.position = at
	p.stream = bank[randi() % bank.size()]
	p.pitch_scale = randf_range(0.96, 1.04)
	p.play()


func _loop(id: String, at: Vector3, on: bool) -> void:
	var p := _loops.get(id) as AudioStreamPlayer3D
	if not on:
		if p != null and p.playing:
			p.stop()
		return
	var bank := _bank(id, true)
	if bank.is_empty():
		return
	if p == null:
		p = _speaker(LOOP_DB)
		p.unit_size = 2.5
		p.position = at
		_loops[id] = p
	if not p.playing:
		p.stream = bank[0]
		p.play()


func _speaker(db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.volume_db = db
	p.unit_size = 5.0
	p.max_distance = DOCK_M
	add_child(p)
	return p


## SfxFiles comes with the sound patches; without them there is nothing to play yet.
static func _bank(id: String, looped: bool) -> Array:
	if not banks.has(id):
		var path := "res://core/autoload/sfx_files.gd"
		banks[id] = (load(path) as GDScript).call("load_bank", id, looped) if ResourceLoader.exists(path) else []
	return banks[id]
