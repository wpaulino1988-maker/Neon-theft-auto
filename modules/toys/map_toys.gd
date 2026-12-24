class_name MapToys
extends Node
## Things to mess about with on the map (Will, 2026-12-23: "fun stuff for you to mess around on the
## map"; he picked 1, 2, 3, 6 and 7): the Big Ball on South Beach's sand, Gutter Ball in a harbor yard,
## Steve's Long Jump off the jetty, the Vending Machine That Hates You, and the Party Raft once the
## All Green finds hang on Steve's wall. No markers, no jobs. Each toy sleeps until something touches it.

const BALL_NEAR := Vector2(478.0, 566.0)
const PINS_NEAR := Vector2(-118.0, 446.0)
const RAMP_AT := Vector3(560.0, 0.0, 840.0)
const RAMP_YAW := 1.25 # along the coast: a long run-up on both sides
const RAFT_AT := Vector3(400.0, 0.0, 860.0)
const ALL_GREEN: Array[String] = ["light_bar", "dj_desk", "green_light", "line_guitar"]

var best_jump := 0.0 # metres, on Steve's board
var best_pins := 0
var ball: ToyBall = null
var pins: ToyPins = null
var ramp: ToyRamp = null
var machine: ToyMachine = null
var raft: ToyRaft = null
var _look := 0.0
static var _banks: Dictionary = {}


static func install(root: Node) -> MapToys:
	var toys := MapToys.new()
	toys.name = "MapToys"
	root.add_child(toys)
	return toys


func _ready() -> void:
	GameSession.register_module("map_toys", self)
	await get_tree().physics_frame
	await get_tree().physics_frame
	place()


func place() -> void:
	var world := get_parent().get_parent()
	if world == null:
		world = self
	var spot := clear_spot(BALL_NEAR, 3.2)
	if spot.is_finite():
		ball = ToyBall.new()
		_put(world, ball, spot + Vector3.UP * (ToyBall.RADIUS + 0.05), 0.0)
	spot = clear_spot(PINS_NEAR, 5.5, 2.6)
	if spot.is_finite():
		pins = ToyPins.new()
		pins.scored.connect(func(n: int) -> void: best_pins = maxi(best_pins, n))
		_put(world, pins, spot, 0.0)
	ramp = ToyRamp.new()
	ramp.jumped.connect(_on_jump)
	_put(world, ramp, RAMP_AT, RAMP_YAW)
	machine = ToyMachine.new()
	machine.name = "ToyMachine"
	world.add_child(machine)
	_hang_raft(world)


func _put(world: Node, toy: Node3D, at: Vector3, yaw: float) -> void:
	toy.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	world.add_child(toy)


func _process(delta: float) -> void:
	_look -= delta
	if _look > 0.0:
		return
	_look = 2.0
	if raft == null and ramp != null:
		_hang_raft(ramp.get_parent())


## The club's desk turns up out in the bay once Steve has all four parts of the All Green set.
func _hang_raft(world: Node) -> void:
	var fishing := GameSession.get_module("fishing")
	var finds: Array = fishing.get("finds") if fishing != null else []
	if ALL_GREEN.all(func(id: String) -> bool: return id in finds):
		raft = ToyRaft.new()
		_put(world, raft, RAFT_AT, 0.4)


func _on_jump(metres: float) -> void:
	if metres > best_jump:
		best_jump = metres
		GameSession.notify("%d m. The longest yet. Steve chalks it on her board." % roundi(metres), 4.0, "info")
	else:
		GameSession.notify("%d m. The board says %d." % [roundi(metres), roundi(best_jump)], 3.0, "info")


## One line on Steve's board, once you've jumped.
func board_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if best_jump > 0.0:
		out.append({"name": "Longest jump", "state": "%d m, in chalk" % roundi(best_jump), "action": "", "price": 0})
	return out


## Flat, dry, off the road and empty, nearest to a place. INF without one.
func clear_spot(center: Vector2, radius: float, high := 2.0) -> Vector3:
	var space := get_viewport().world_3d.direct_space_state
	var probe := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0 * radius, high, 2.0 * radius)
	probe.shape = box
	probe.collision_mask = PhysicsLayers.STATIC | PhysicsLayers.VEHICLE | PhysicsLayers.PROP
	for i in 90:
		var p := center + Vector2.RIGHT.rotated(i * 2.4) * sqrt(float(i)) * 4.0
		var y := WorldRegistry.get_terrain_height(p.x, p.y)
		var top := y
		var flat := y > 0.7
		for c: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var h := WorldRegistry.get_terrain_height(p.x + c.x * radius, p.y + c.y * radius)
			flat = flat and absf(h - y) < 0.12 * radius
			top = maxf(top, h)
		if not flat or WorldRegistry.is_point_on_road(Vector3(p.x, y, p.y), radius + 3.0):
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 3.0, p.y), Vector3(p.x, y - 1.0, p.y), PhysicsLayers.WORLD_SOLID))
		if hit.is_empty() or absf((hit["position"] as Vector3).y - y) > 0.3:
			continue
		probe.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, top + high * 0.5 + 0.25, p.y))
		if space.intersect_shape(probe, 1).is_empty():
			return hit["position"]
	return Vector3.INF


## How far the player is, for toys that rest while nobody is about.
static func far(from: Vector3) -> float:
	var pawn := GameSession.active_pawn as Node3D if is_instance_valid(GameSession.active_pawn) else null
	return from.distance_to(pawn.global_position) if pawn != null else INF


## A real recording at a place, if it's installed (assets/audio/sfx, tools/sounds/sound_cuts.tsv).
static func hear(owner: Node3D, id: String, db := -4.0, pitch := 1.0) -> void:
	if not _banks.has(id):
		_banks[id] = SfxFiles.load_bank(id)
	var bank: Array = _banks[id]
	if bank.is_empty() or not owner.is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = bank[randi() % bank.size()]
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.unit_size = 9.0
	p.max_distance = 90.0
	owner.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func serialize_state() -> Dictionary:
	return {"jump": best_jump, "pins": best_pins}


func deserialize_state(d: Dictionary) -> void:
	var j: Variant = d.get("jump", 0.0)
	best_jump = clampf(float(j), 0.0, 500.0) if j is float or j is int else 0.0
	var n: Variant = d.get("pins", 0)
	best_pins = clampi(int(n), 0, 10) if n is float or n is int else 0
	if raft != null:
		raft.queue_free() # the finds of this save decide
		raft = null
	_look = 0.0
