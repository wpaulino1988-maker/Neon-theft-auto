class_name VehicleSpawner
extends Object
## Factory for spawning any of the 5 core vehicle classes cleanly into the world.

static func spawn(parent: Node, vehicle_key: String, world_pos: Vector3, yaw := 0.0) -> Node3D:
	var v: Node3D = null
	match vehicle_key:
		"sedan":
			var c := CarVehicle.new()
			c.display_name = "Metro Sedan"
			c.style = "sedan"
			c.paint_hex = 0x3b82f6
			c.engine_power = 360.0
			v = c
		"sports":
			var c := CarVehicle.new()
			c.display_name = "Veloce Sports"
			c.style = "sports"
			c.paint_hex = 0xe11d48
			c.engine_power = 480.0
			c.max_speed_mps = 48.0
			v = c
		"suv":
			var c := CarVehicle.new()
			c.display_name = "Highland SUV"
			c.style = "suv"
			c.paint_hex = 0x1e293b
			c.engine_power = 440.0
			v = c
		"hyper":
			var c := CarVehicle.new()
			c.display_name = "Apex Hypercar"
			c.style = "hyper"
			c.paint_hex = 0xf59e0b
			c.engine_power = 560.0
			c.max_speed_mps = 56.0
			v = c
		"f1":
			var c := CarVehicle.new()
			c.display_name = "McLaren MCL35M F1"
			c.style = "f1"
			c.paint_hex = 0xff8000
			c.engine_power = 640.0
			c.max_speed_mps = 64.0
			v = c
		"bike":
			var b := BikeVehicle.new()
			b.display_name = "Apex Street Bike"
			b.paint_hex = 0x16a34a
			v = b
		"speedboat":
			var w := WatercraftVehicle.new()
			w.display_name = "WaveRunner Speedboat"
			w.craft_kind = "speedboat"
			v = w
		"jetski":
			var w := WatercraftVehicle.new()
			w.display_name = "AquaJet Personal Craft"
			w.craft_kind = "jetski"
			w.accent_color = Color(0.96, 0.42, 0.14)
			v = w
		"submarine":
			var w := WatercraftVehicle.new()
			w.display_name = "DeepSea Mini-Sub"
			w.craft_kind = "submarine"
			v = w
		"helicopter":
			var h := HelicopterVehicle.new()
			h.display_name = "UH-60 Utility Helicopter"
			v = h
		"plane":
			var p := PlaneVehicle.new()
			p.display_name = "Horizon 787 Airliner"
			v = p
		_:
			var c := CarVehicle.new()
			c.display_name = "Metro Sedan"
			c.style = "sedan"
			v = c

	parent.add_child(v)
	v.global_position = world_pos
	v.rotation.y = yaw
	return v
