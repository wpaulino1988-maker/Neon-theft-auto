class_name ToyMachine
extends Node3D
## The Vending Machine That Hates You: the one that stands in Midtown already. A dollar gets you a cone, a
## volleyball, a live crab, or nothing. Hit it with a car and it pays you back.

const PRICE := 1
const PAYS_BACK := Vector2i(3, 11)
const HIT_MPS := 4.5
const SORRY_S := 25.0 # between two times it pays
const LEFT_S := 40.0 # how long what fell out lies about
const NOTHING: Array[String] = ["Nothing. It hums, happily.", "The light blinks. That's all you get.", "It says EXACT CHANGE. That was exact change."]
const GOT := {"cone": "A traffic cone. You pressed cola.", "volleyball": "A volleyball. Slightly chilled.", "crab": "A crab. Alive, and it blames you."}

var last := "" # tests read this
var paid_back := 0
var _busy := 0.0
var _sorry := 0.0
var _find := 0.0
var _tries := 8
var _way := 1.0 # the side things come out on
var _button: Interactable3D = null
var _things: Array[Node3D] = []
var _ages: Array[float] = []


func _ready() -> void:
	_look_for_it()


## It stands where DistrictProps put it.
func _look_for_it() -> void:
	var props := get_tree().root.find_child("DistrictProps", true, false)
	var site := props.get_node_or_null("vending") as Node3D if props != null else null
	if site == null:
		return
	global_transform = site.global_transform.orthonormalized()
	_button = Interactable3D.new()
	_button.prompt_text = "Put in $%d" % PRICE
	_button.action_id = "toy_vending"
	_button.trigger_radius = 2.1
	_button.position = Vector3(0.0, 1.0, 0.0)
	add_child(_button)
	_button.interacted.connect(func(_who: Node3D) -> void: buy())
	var feel := Area3D.new()
	feel.collision_layer = 0
	feel.collision_mask = PhysicsLayers.VEHICLE
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.8, 1.5)
	shape.shape = box
	shape.position.y = 1.0
	feel.add_child(shape)
	add_child(feel)
	feel.body_entered.connect(_on_hit)


func buy(roll := -1.0) -> void:
	if _busy > 0.0:
		return
	if not GameSession.spend_cash(PRICE):
		GameSession.notify("Not even a dollar. It knows.", 2.5, "warn")
		return
	_busy = 2.4
	MapToys.hear(self, "vending_coin", -3.0)
	await get_tree().create_timer(1.1).timeout
	var r := randf() if roll < 0.0 else roll
	last = "nothing" if r < 0.34 else ("cone" if r < 0.58 else ("volleyball" if r < 0.82 else "crab"))
	if last == "nothing":
		GameSession.notify(NOTHING[randi() % NOTHING.size()], 3.0, "info")
		return
	MapToys.hear(self, "vending_drop", -2.0)
	GameSession.notify(GOT[last], 3.0, "info")
	_drop(last)


func _drop(what: String) -> void:
	var thing: Node3D
	# It comes out on the side you paid from.
	var you := GameSession.active_pawn as Node3D if is_instance_valid(GameSession.active_pawn) else null
	_way = -1.0 if you != null and to_local(you.global_position).z < 0.0 else 1.0
	var out := global_transform * Vector3(0.0, 0.42, 0.95 * _way)
	if what == "cone":
		var cone := KnockableProp3D.new()
		cone.prop_type = "cone"
		thing = cone
	elif what == "volleyball":
		var ball := RigidBody3D.new()
		ball.collision_layer = PhysicsLayers.PROP
		ball.collision_mask = PhysicsLayers.PROP_MASK
		ball.mass = 0.5
		var pm := PhysicsMaterial.new()
		pm.bounce = 0.65
		ball.physics_material_override = pm
		var shape := CollisionShape3D.new()
		var round_ := SphereShape3D.new()
		round_.radius = 0.12
		shape.shape = round_
		ball.add_child(shape)
		var look := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.12
		mesh.height = 0.24
		look.mesh = mesh
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/toy_ball.gdshader") as Shader
		look.material_override = mat
		look.visibility_range_end = 50.0
		ball.add_child(look)
		thing = ball
	else:
		thing = Node3D.new()
		var crab := VehicleVisuals.instantiate_glb("res://assets/immersion/crab.glb") if ResourceLoader.exists("res://assets/immersion/crab.glb") else null
		if crab != null:
			thing.add_child(crab)
			VehicleVisuals.apply_lod_culling(crab, 40.0, false)
			for ap in crab.find_children("*", "AnimationPlayer", true, false):
				var names := (ap as AnimationPlayer).get_animation_list()
				if not names.is_empty():
					(ap as AnimationPlayer).play(names[mini(1, names.size() - 1)])
		thing.set_meta("crab", randf_range(-0.6, 0.6))
	get_parent().add_child(thing)
	thing.global_position = out if what != "crab" else Vector3(out.x, global_position.y + 0.02, out.z)
	if thing is RigidBody3D:
		(thing as RigidBody3D).sleeping = false
		(thing as RigidBody3D).linear_velocity = global_basis.z * _way * 1.8 + Vector3.UP * 0.8
	_things.append(thing)
	_ages.append(0.0)


func _on_hit(body: Node3D) -> void:
	var v: Vector3 = body.get("linear_velocity") if body.get("linear_velocity") is Vector3 else Vector3.ZERO
	if v.length() < HIT_MPS or _sorry > 0.0 or body != GameSession.active_pawn:
		return
	_sorry = SORRY_S
	paid_back = randi_range(PAYS_BACK.x, PAYS_BACK.y)
	MapToys.hear(self, "vending_hit", 0.0)
	GameSession.add_cash(paid_back)
	GameSession.notify("It pays you back. %s, all in ones." % GameSession.format_money(paid_back), 3.5, "info")


func _process(delta: float) -> void:
	_busy = maxf(0.0, _busy - delta)
	_sorry = maxf(0.0, _sorry - delta)
	if _button == null:
		_find -= delta
		if _find <= 0.0 and _tries > 0:
			_tries -= 1
			_find = 2.0
			_look_for_it()
		return
	for i in range(_things.size() - 1, -1, -1):
		_ages[i] += delta
		var t := _things[i]
		if not is_instance_valid(t):
			_things.remove_at(i)
			_ages.remove_at(i)
			continue
		if t.has_meta("crab"): # sideways, as they do, and in a hurry
			var way := (global_basis.z * _way).rotated(Vector3.UP, float(t.get_meta("crab")) + sin(_ages[i] * 0.9) * 0.7)
			var to := t.global_position + way * 0.7 * delta
			if not WorldRegistry.is_point_on_road(to, 0.2) or WorldRegistry.is_point_on_road(t.global_position, 0.0):
				t.global_position = to
			t.rotation.y = atan2(way.x, way.z) + PI * 0.5
		if _ages[i] > LEFT_S and MapToys.far(t.global_position) > 12.0:
			t.queue_free()
			_things.remove_at(i)
			_ages.remove_at(i)
