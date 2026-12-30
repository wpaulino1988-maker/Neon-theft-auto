extends RefCounted
## One batched, double-sided iron ticket grille. Local +Z faces the street.
const IRON := Color("183234")
const TEAL := Color("126060")
const GOLD := Color("d89942")
const IVORY := Color("fbe7ba")
const INK := Color("112929")


static func _display(parent: Node3D, kit: SignBuilder, title: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = kit.mesh()
	node.material_override = SignKit.material()
	node.visibility_range_end = 110.0
	parent.add_child(node)
	return node


static func _badge(b: SignBuilder, text: String, sub: String) -> void:
	b.cabinet(Vector2(3.9, 0.91), 0.14, TEAL, GOLD, Vector2(0, 3.34), 0.13, 0.04, 0.11)
	b.letters(text, "deco", 0.32, Vector2(0,3.48), 0.29, 0.024, IVORY, GOLD, 0.16, 3.34)
	b.letters(sub, "text", 0.145, Vector2(0,3.095), 0.29, 0.012, IVORY, GOLD, 0.12, 3.38)
	for x: float in [-1.76,1.76]:
		b.bulb(Vector2(x,3.34), 0.3, 0.067, GOLD, 0.28)


static func build(parent: Node3D, price: int) -> Node3D:
	var b := SignBuilder.new()
	for s: float in [-1,1]:
		for x: float in [1.24,3.46,4.63]:
			b.post(Vector2(s*x,0), -0.3, 3.12, 0.093, IRON)
			for y: float in [0.14,1.03,2.55,3.10]:
				b.post(Vector2(s*x,0), y, y+0.09, 0.116, GOLD)
		for y: float in [0.2,0.95,2.42,2.92]:
			b.bar(Vector3(1.24*s,y,0), Vector3(4.69*s,y,0), 0.082, IRON)
		for i in 16:
			var x := s*(1.38+i*0.206)
			if s > 0 and x < 3.44:
				continue
			b.bar(Vector3(x,0.18,0), Vector3(x,3.10,0), 0.037, IRON)
			b.bulb(Vector2(x,2.67), 0.01, 0.052, GOLD, 0.0)
		for i in 8:
			var x := s*(1.45+i*0.42)
			b.tube(SignBuilder.ellipse(Vector2(0.19,0.206),Vector2(x,2.67),12),true,0.021,0.0,IRON,0.0)
	b.bar(Vector3(-4.67,2.87,0),Vector3(4.67,2.87,0),0.16,IRON)
	_badge(b, "LIDO POOL", "RINSE   /   CHECK IN   /   $%d" % price)
	var rear := SignBuilder.new()
	_badge(rear, "EXIT", "END OF VISIT   /   NO RE-ENTRY")
	b.add_back(rear)
	# Brass shower rail and four downward rinse heads under the arch.
	for x: float in [-1.24, 1.24]:
		b.bar(Vector3(x,2.77,0), Vector3(x,2.77,2.3), 0.065,GOLD)
	b.bar(Vector3(-1.26,2.77,2.23),Vector3(1.26,2.77,2.23),0.075,TEAL)
	for x: float in [-0.87,-0.29,0.29,0.87]:
		b.post(Vector2(x,2.23),2.66,2.76,0.084,GOLD)
	# Street-facing counter and a recessed attendant window.
	b.cabinet(Vector2(2.1,1.18),0.31,TEAL,IRON,Vector2(2.36,0.40),0.60)
	b.cabinet(Vector2(2.37,0.16),1.19,GOLD,IRON,Vector2(2.36,1.05),-0.07)
	b.cabinet(Vector2(2.42,0.27),1.35,TEAL,GOLD,Vector2(2.36,2.42),-0.13)
	for x: float in [1.33,3.39]:
		b.post(Vector2(x,0.89),0.02,2.42,0.055,IRON)
	b.letters("TICKETS", "block",0.255,Vector2(2.36,0.67),0.935,0.014,IVORY,GOLD,0.1,1.58)
	b.letters("ONE VISIT", "text",0.128,Vector2(2.36,0.33),0.935,0.014,IVORY,GOLD,0.1,1.58)
	_display(parent,b,"TicketHall")
	# Low turnstile pivots about its post. The gate controller admits one person per turn.
	var rotor := SignBuilder.new()
	rotor.post(Vector2.ZERO, -0.3,1.12,0.11,TEAL)
	for i in 3:
		var dir := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/3.0)
		for y: float in [0.47,0.94]:
			rotor.bar(Vector3.UP*y,dir*1.84+Vector3.UP*y,0.054,GOLD)
		rotor.post(Vector2(dir.x,dir.z)*1.82,0.46,0.97,0.038,IRON)
	var turn := _display(parent,rotor,"Turnstile")
	turn.position.x = -0.92
	return turn


static func rinse(parent: Node3D) -> CPUParticles3D:
	var water := CPUParticles3D.new()
	water.name = "Rinse"
	water.emitting = false
	water.amount = 120
	water.lifetime = 0.55
	water.position = Vector3(0,2.64,2.23)
	water.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	water.emission_box_extents = Vector3(1.02,0.02,0.14)
	water.direction = Vector3.DOWN
	water.spread = 13
	water.initial_velocity_min = 2.8
	water.initial_velocity_max = 3.6
	water.gravity = Vector3.DOWN*9.8
	var drop := BoxMesh.new()
	drop.size = Vector3(0.012,0.105,0.012)
	drop.material = Build.matte(Color("90ddeb"))
	water.mesh = drop
	parent.add_child(water)
	return water
