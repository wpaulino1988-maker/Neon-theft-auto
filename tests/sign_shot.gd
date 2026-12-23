extends Node3D
## Pictures of the shops and their signs, one building at a time on a bare lot, by day and by
## night. Run with a window. Env: SNAP_DIR, SIGN_ONLY (names split by commas), SIGN_HOURS.

const STOPS := {
	"gas": ["stop_gas_northgate", "Northgate Fuel & Mart", 0, 0xFF8822], "wash": ["stop_wash_bayfront", "Salt-Spray Auto Wash", 1, 0x22EEFF],
	"pawn": ["stop_store_pawn", "Southside Cash & Pawn", 2, 0xFF3366], "pit": ["stop_pit_junction", "Crossroads Service Bay", 3, 0x33B5FF],
	"wine": ["stop_store_westgate", "Westgate Liquor & Lotto", 2, 0xFF3366], "six": ["stop_store_surf", "Tidewater QuickStop", 2, 0xFF3366],
	"liquor": ["stop_store_neon", "Afterhours Neon Liquor", 2, 0xFF3366],
}
const HEROES := {
	"bank": ["hero_bank_vault", 12.0], "parking": ["hero_parking_garage", 11.0], "club": ["hero_nightclub_lounge", 10.0], "diner": ["hero_city_diner", 6.0],
	"police": ["hero_police_precinct", 9.0], "market": ["hero_corner_market", 7.0], "warehouse": ["hero_shipping_warehouse", 11.0], "hangar": ["hero_airport_hangar", 16.0],
	"villa": ["hero_safehouse_villa", 8.0], "guns": ["hero_gun_store", 7.0], "autogarage": ["hero_auto_garage", 8.0],
}
const CREWS := {"apexish": "speed_shop_volt", "hiccups": "speed_shop_apex", "drifthr": "speed_shop_kurogane", "cussco": "speed_shop_veloce", "nein": "speed_shop_outlaws"}


func _ready() -> void:
	var out := OS.get_environment("SNAP_DIR")
	DisplayServer.window_set_size(Vector2i(1600, 900))
	SettingsManager.graphics_quality = "medium"
	var sky := WorldAtmosphere.new()
	add_child(sky)
	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(300, 300)
	pm.material = Build.matte(Color(0.16, 0.17, 0.18), 0.92)
	floor_mesh.mesh = pm
	floor_mesh.position.y = -0.02
	add_child(floor_mesh)
	for lamp_x: float in [-9.0, 9.0]: # what street lamps give the front of a shop
		var l := OmniLight3D.new()
		l.position = Vector3(lamp_x, 7.5, 20.0)
		l.omni_range = 26.0
		l.light_energy = 2.2
		l.light_color = Color(1.0, 0.82, 0.62)
		l.name = "Lamp"
		add_child(l)
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	if OS.has_environment("SIGN_BOARDS"): # the three kinds of billboard side by side
		var boards := Billboards.build(self, [[0, -13.5, 0.0, 0.10, 0, 1], [1, 0.0, -2.0, 0.0, 6, 7], [2, 13.5, 0.0, -0.10, 4, 5]], func(_x: float, _z: float) -> float: return 0.0)
		for l: Node in find_children("Lamp*", "OmniLight3D", false, false):
			(l as OmniLight3D).position.z = 8.0
		for hour: float in [15.0, 22.0]:
			sky.apply_state(hour, "clear")
			for l: Node in find_children("Lamp*", "OmniLight3D", false, false):
				(l as OmniLight3D).visible = hour > 18.0
			for view: Array in [["all", Vector3(0.0, 1.7, 27.0), Vector3(0.0, 6.4, 0.0), 68.0], ["old", Vector3(3.2, 3.0, 11.0), Vector3(0.3, 7.6, -2.0), 62.0], ["digital", Vector3(11.5, 2.4, 11.0), Vector3(13.0, 7.4, 0.0), 62.0], ["back", Vector3(-24.0, 1.7, -14.0), Vector3(-10.0, 6.4, 0.0), 60.0]]:
				cam.position = view[1]
				cam.look_at(view[2])
				cam.fov = view[3]
				for i in 10:
					await RenderingServer.frame_post_draw
				var shot := "boards_%s_%s" % [view[0], "night" if hour > 18.0 else "day"]
				print("SIGN_SHOT ", shot, " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " ", get_viewport().get_texture().get_image().save_png(out.path_join(shot + ".png")))
		boards.queue_free()
	var road := OS.get_environment("SIGN_ROAD").split(",", false) # road signs in a row, five to a picture
	for at in range(0, road.size(), 5):
		var row: Array[Node] = []
		for i in mini(5, road.size() - at):
			var mi := SignKit.mount(self, road[at + i], Vector3((i - 2) * 5.6, 0.0 if road[at + i].begins_with("road") else 4.6, 0.0))
			print("SIGN_TRIS ", road[at + i], " ", mi.mesh.surface_get_array_len(0) / 3, " ", mi.mesh.get_aabb())
			row.append(mi)
		for l: Node in find_children("Lamp*", "OmniLight3D", false, false):
			(l as OmniLight3D).position.z = 9.0
		for hour: float in [15.0, 22.0]:
			sky.apply_state(hour, "clear")
			for l: Node in find_children("Lamp*", "OmniLight3D", false, false):
				(l as OmniLight3D).visible = hour > 18.0
			cam.position = Vector3(1.0, 1.8, 19.0)
			cam.look_at(Vector3(0.0, 4.9, 0.0))
			cam.fov = 48.0
			for i in 10:
				await RenderingServer.frame_post_draw
			var shot := "road%d_%s" % [at / 5, "night" if hour > 18.0 else "day"]
			print("SIGN_SHOT ", shot, " ", get_viewport().get_texture().get_image().save_png(out.path_join(shot + ".png")))
		for n in row:
			n.queue_free()
	for want: String in OS.get_environment("SIGN_ONLY").split(",", false):
		var b: HeroBuildingBase
		var front := 8.0
		if STOPS.has(want):
			var s: Array = STOPS[want]
			var r := HeroRoadsideStop.new()
			r.configure(s[0], s[1], s[2], Color.hex((int(s[3]) << 8) | 0xff))
			b = r
			front = 7.6 if want == "gas" else 4.2
		elif CREWS.has(want):
			var c := CrewCatalog.get_crew_def(CREWS[want])
			var h := HeroSpeedShop.new()
			h.configure(c["shop_id"], c["crew_name"], c["color"], c["showcase_model"], c["showcase_wheel"])
			b = h
		else:
			b = (load("res://prefabs/buildings/%s.gd" % HEROES[want][0]) as GDScript).new() as HeroBuildingBase
			front = HEROES[want][1]
		add_child(b)
		for i in 6:
			await get_tree().process_frame
		var draws := 0
		for hour: String in (OS.get_environment("SIGN_HOURS") if OS.has_environment("SIGN_HOURS") else "15,22").split(","):
			sky.apply_state(hour.to_float(), "clear")
			for l: Node in find_children("Lamp*", "OmniLight3D", false, false):
				(l as OmniLight3D).visible = hour.to_float() > 18.0
			for view: Array in [["", Vector3(-7.5, 1.9, front + 15.0), Vector3(0.0, 4.0, front), 58.0], ["_close", Vector3(3.6, 2.2, front + 6.5), Vector3(0.2, 4.9, front), 62.0]]:
				if view[0] == "_close" and OS.has_environment("SIGN_FAR"):
					continue
				cam.position = view[1]
				cam.look_at(view[2])
				cam.fov = view[3]
				for i in 10:
					await RenderingServer.frame_post_draw
				draws = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
				var img := get_viewport().get_texture().get_image()
				print("SIGN_SHOT %s %s%s draws=%d %d" % [want, "night" if hour.to_float() > 18.0 else "day", view[0], draws, img.save_png(out.path_join("%s_%s%s.png" % [want, "night" if hour.to_float() > 18.0 else "day", view[0]]))])
		b.queue_free()
		await get_tree().process_frame
	get_tree().quit()
