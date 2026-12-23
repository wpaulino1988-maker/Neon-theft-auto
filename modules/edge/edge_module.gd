class_name EdgeModule
extends Node
## Edge of the World: spots anything going over the lip, plays the fall its speed earned
## (EdgeFallPath) through the stars (EdgeFallStage), and puts you and your boat back in the water
## off the South Beach jetty. While a fall runs nothing can hurt you, you can't get out, and a
## save puts you on the jetty.

signal fall_started(ending: EdgeMath.Ending)
## leap_m is 0 unless the fall was flat out.
signal fall_ended(ending: EdgeMath.Ending, leap_m: float)

const SPLASH := Vector3(475.0, 0.0, 775.0) # 30 m off the jetty's dock
const SPLASH_STEP := 15.0 # along the shore, when a boat is already there
const DOCK_STAND := Vector3(475.0, 0.6, 743.0)
const DRAFT := 0.25
const BOAT_LEAD := 4.0 # at most: see _boat_lead
const WARM_UP_M := 1200.0 # this far inside the lip the set starts loading
const LOST_BELOW := -30.0 # an aircraft this far down past the lip isn't coming back
const SKIP_AFTER := 0.5
const REV_S := 0.8 # the engine races in empty air this long, then silence
const RING_FADE := Vector2(45.0, 85.0) # metres down over which the waterfall gives way to the set

static var _running: EdgeModule = null

var falls := 0
var best_m := 0.0

var _path: EdgeFallPath
var _stage: EdgeFallStage
var _boat: WatercraftVehicle # null when a swimmer went over
var _start := Vector3.ZERO
var _out := Vector3.BACK
var _leap := 0.0
var _t := 0.0
var _put_at := Vector3.ZERO # where the player was last put, to notice a loaded save
var _was_first_person := false
var _sweep_t := 0.0
var _flash: ColorRect
var _card: EdgeBillCard


static func is_falling() -> bool:
	return _running != null


## For anything that would move the player somewhere else: true, and says so, while a fall runs.
static func blocks_travel() -> bool:
	if is_falling():
		GameSession.notify("No fast travel while falling off the world.", 2.8, "info")
	return is_falling()


func _ready() -> void:
	name = "EdgeModule"
	GameSession.register_module("edge", self)
	_stage = EdgeFallStage.new()
	add_child(_stage)
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	_flash = ColorRect.new()
	_flash.color = Color(0.85, 0.95, 1.0, 0.0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_flash)
	_card = EdgeBillCard.new()
	add_child(_card)


func _exit_tree() -> void:
	if _running == self:
		_running = null


func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	if _running == self:
		_step(delta)
		return
	var sea := _sea()
	if sea == null:
		return
	_sweep_t += delta
	if _sweep_t > 1.0:
		_sweep_t = 0.0
		_remove_empty_craft(sea)
	var pl := GameSession.player as PlayerController
	if pl == null or not is_instance_valid(pl):
		return
	var riding := pl.current_vehicle if pl.is_in_vehicle else null
	var at := (riding if riding != null else pl as Node3D).global_position
	var r := _from_middle(at, sea)
	if r > sea.edge_radius - WARM_UP_M:
		_stage.warm_up()
	if riding is WatercraftVehicle and r > sea.edge_radius - _boat_lead(riding as WatercraftVehicle, at - sea.global_position):
		_begin(riding as WatercraftVehicle, at, (riding as WatercraftVehicle).linear_velocity, sea)
		return
	if r <= sea.edge_radius:
		return
	if at.y < LOST_BELOW:
		_lost(pl, riding)
	elif riding == null and not pl.flight_override and at.y < -0.5 and not pl.is_on_floor():
		_begin(null, at, pl.velocity, sea)


func _process(delta: float) -> void:
	if _flash.color.a > 0.0:
		_flash.color.a = maxf(0.0, _flash.color.a - delta * 1.6)
	if _running != self or GameSession.paused:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var depth := _path.depth(_t)
	_stage.update(_path.at(_t).origin, cam.global_position, depth, _path.space(_t))
	_show_edge(1.0 - smoothstep(RING_FADE.x, RING_FADE.y, depth) if _path.ending != EdgeMath.Ending.SLOW else 1.0)
	_direct_camera(cam, depth, delta)


## Straight to the splash, once you have seen a fall through.
func skip() -> void:
	if _running == self and falls >= 1 and _t >= SKIP_AFTER:
		_land()


## Ends a fall that no longer has its faller (a save was loaded, a new game started): no bill.
func abort() -> void:
	if _running != self:
		return
	var boat := _boat
	_stop()
	if is_instance_valid(boat):
		_float(boat)


func _begin(boat: WatercraftVehicle, at: Vector3, vel: Vector3, sea: WaterVolume3D) -> void:
	_running = self
	_boat = boat
	_out = EdgeMath.outward(at - sea.global_position)
	_start = at
	_t = 0.0
	_put_at = at
	var out_speed := vel.dot(_out)
	# A swimmer never gets up any speed; theirs is the ordinary fall.
	var ending := EdgeMath.ending_for(out_speed) if boat != null else EdgeMath.Ending.MEDIUM
	_leap = EdgeMath.leap_m(out_speed, vel.y) if ending == EdgeMath.Ending.FLAT_OUT else 0.0
	var from := boat.global_transform if boat != null else Transform3D(Basis(Vector3.UP, atan2(_out.x, _out.z)), at)
	_path = EdgeFallPath.new(ending, from, vel, _out, maxf(0.0, sea.edge_radius - _from_middle(at, sea)))
	if boat != null:
		boat.set_falling(true)
		AudioManager.set_vehicle_engine(true, WatercraftVehicle.audio_profile_for(boat.model_id, boat.craft_kind), 1.0, 0.0)
	_stage.place(at, _out)
	var rig := GameSession.camera_rig as CameraRig
	if rig != null:
		_was_first_person = rig.first_person
		rig.first_person = false
		rig.directed = true
	if falls >= 1:
		GameSession.notify("Hold on, or press %s to skip" % InputManager.prompt_badge("interact"), 3.0, "info")
	fall_started.emit(ending)


func _step(delta: float) -> void:
	var pl := GameSession.player as PlayerController
	var gone := pl == null or not is_instance_valid(pl)
	if not gone and _boat != null:
		gone = not is_instance_valid(_boat) or not pl.is_in_vehicle or pl.current_vehicle != _boat
	elif not gone:
		gone = pl.is_in_vehicle or pl.global_position.distance_to(_put_at) > 2.0
	if gone:
		abort()
		return
	if _boat != null and _t < REV_S and _t + delta >= REV_S:
		AudioManager.set_vehicle_engine(false)
	_t += delta
	if _t >= _path.duration():
		_land()
		return
	var x := _path.at(_t)
	if _boat != null:
		_boat.global_transform = x
	else:
		pl.global_position = x.origin
		_put_at = x.origin
	if pl.wants_interact():
		skip()


func _land() -> void:
	var ending := _path.ending
	var boat := _boat
	_stop()
	var at := DOCK_STAND
	if boat != null:
		at = _float(boat)
		_splash(at)
	else:
		_stand_on_dock(GameSession.player as PlayerController)
	AudioManager.play_sfx("splash", 2.0, 0.55)
	_flash.color.a = 0.9
	_bill(_leap)
	fall_ended.emit(ending, _leap)


## Puts everything a fall changed back, the faller aside.
func _stop() -> void:
	_running = null
	_boat = null
	_stage.finish()
	_show_edge(1.0)
	AudioManager.set_vehicle_engine(false)
	var rig := GameSession.camera_rig as CameraRig
	if rig != null and is_instance_valid(rig):
		rig.directed = false
		rig.first_person = _was_first_person
		# Behind a boat (or a swimmer) facing out to sea, not wherever the fall left it.
		rig.yaw = PI
		rig.pitch = CameraChaseMath.DEFAULT_VEHICLE_PITCH


## Sets the boat down off the jetty, bow out to sea, clear of any other. Returns where.
func _float(boat: WatercraftVehicle) -> Vector3:
	var at := SPLASH
	for i in 10:
		var clear := true
		for v in WorldRegistry.active_vehicles:
			var other := v as WatercraftVehicle
			if is_instance_valid(other) and other != boat and other.hull_gap(at) < 8.0:
				clear = false
		if clear:
			break
		at.x += SPLASH_STEP
	boat.global_transform = Transform3D(Basis.IDENTITY, at + Vector3.DOWN * DRAFT)
	boat.set_falling(false)
	return at


## An aircraft (or anyone on foot) far below the sea past the lip: no show, just the way home.
func _lost(pl: PlayerController, craft: Node3D) -> void:
	if craft != null:
		pl.exit_current_vehicle()
		craft.queue_free()
	_stand_on_dock(pl)
	_flash.color.a = 0.9
	_bill(0.0)
	fall_ended.emit(EdgeMath.Ending.MEDIUM, 0.0)


## The rescue isn't free, but nobody is left owing: what you can't pay goes to the turtle.
func _bill(leap: float) -> void:
	falls += 1
	var paid := GameSession.spend_cash(EdgeMath.fee(falls))
	var record := leap > best_m
	best_m = maxf(best_m, leap)
	_card.show_bill(EdgeBillCard.lines(falls, paid, leap, best_m, record))


func serialize_state() -> Dictionary:
	return {"falls": falls, "best_m": best_m}


## An empty dictionary (an older save, a new game) means never been.
## Every load and new game comes through here, so a fall or a bill still up ends with the old game.
func deserialize_state(d: Dictionary) -> void:
	abort()
	_card.clear()
	falls = int(_number(d.get("falls")))
	best_m = _number(d.get("best_m"))


## How far short of the lip a boat's middle is when it goes: as its foremost float points reach the
## last of the water, before it noses under.
static func _boat_lead(boat: WatercraftVehicle, rel: Vector3) -> float:
	var out := EdgeMath.outward(rel)
	var half := HullForces.float_points(boat._size_m)[0]
	return minf(BOAT_LEAD, absf(boat.global_basis.z.dot(out)) * half.z + absf(boat.global_basis.x.dot(out)) * half.x + 0.2)


static func _number(v: Variant) -> float:
	var n := float(v) if v is float or v is int else 0.0
	return n if is_finite(n) and n > 0.0 else 0.0


func _stand_on_dock(pl: PlayerController) -> void:
	pl._reset_knockdown_state() # nor does a climb the fall cut short carry on
	pl.global_position = DOCK_STAND
	pl.velocity = Vector3.ZERO


## What nobody is in and has gone over: there is no bottom out there, it would fall for ever.
func _remove_empty_craft(sea: WaterVolume3D) -> void:
	for v in WorldRegistry.active_vehicles.duplicate():
		var craft := v as Node3D
		if not is_instance_valid(craft) or craft.get("driver") != null:
			continue
		var gone_below := -4.0 if craft is WatercraftVehicle else LOST_BELOW
		if craft.global_position.y < gone_below and _from_middle(craft.global_position, sea) > sea.edge_radius:
			craft.queue_free()


func _direct_camera(cam: Camera3D, depth: float, delta: float) -> void:
	var rig := GameSession.camera_rig as CameraRig
	if rig == null:
		return
	var look := _out.rotated(Vector3.UP, deg_to_rad(55.0)) + Vector3.DOWN * 0.22 # from the side: the lip, and the drop past it
	var rate := 2.2
	match _path.ending:
		EdgeMath.Ending.SLOW:
			look = _out.rotated(Vector3.UP, deg_to_rad(65.0)) + Vector3.DOWN * (0.5 if _t < 3.5 else 0.8)
		EdgeMath.Ending.FLAT_OUT:
			look = _out.rotated(Vector3.UP, deg_to_rad(75.0)) + Vector3.DOWN * 0.05
	if _path.ending != EdgeMath.Ending.SLOW and depth > 48.0:
		if depth < 105.0:
			look = _out * 0.6 + Vector3.DOWN # down past the bobber
		else:
			look = (_start - _out * 170.0 + Vector3.DOWN * 225.0) - cam.global_position # the turtle's face
			look = look.rotated(Vector3.UP, deg_to_rad(17.0)) # the boat beside its face, not over it
			rate = 3.0
	look = look.normalized()
	var k := 1.0 - exp(-rate * minf(delta, 0.05))
	rig.yaw = lerp_angle(rig.yaw, atan2(-look.x, -look.z), k)
	rig.pitch = lerpf(rig.pitch, clampf(asin(look.y), -1.25, 0.6), k)


func _show_edge(share: float) -> void:
	get_tree().call_group(EdgeScenery.GROUP, "set_shown", share)
	var sea := _sea()
	var top := sea.get_node_or_null("WaterSurface") as Node3D if sea != null else null
	if top != null:
		top.visible = share > 0.0 and sea.render_surface


func _splash(at: Vector3) -> void:
	var n := EdgeModels.make("Jetty-splash")
	if n == null:
		return
	add_child(n)
	n.global_position = at
	n.scale = Vector3(2.0, 0.2, 2.0)
	var tw := n.create_tween()
	tw.tween_property(n, "scale", Vector3(2.8, 2.5, 2.8), 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(n, "scale", Vector3(3.6, 0.1, 3.6), 0.85).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(n.queue_free)


## The sea with a round edge, or null.
func _sea() -> WaterVolume3D:
	for v in WorldRegistry.water_volumes:
		var w := v as WaterVolume3D
		if is_instance_valid(w) and w.edge_radius > 0.0:
			return w
	return null


static func _from_middle(at: Vector3, sea: WaterVolume3D) -> float:
	return Vector2(at.x - sea.global_position.x, at.z - sea.global_position.z).length()
