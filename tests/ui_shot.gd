extends Node
## Pictures of every menu over a still of the game. Run with a window, never headless.
## Env: SNAP_DIR, UI_BACK (png), UI_ONLY (comma list, optional). No save or settings file is touched.

var _out := OS.get_environment("SNAP_DIR")
var _only := OS.get_environment("UI_ONLY").split(",", false)


func _ready() -> void:
	SaveSystem.save_dir = OS.get_user_data_dir().path_join("ui_shot_saves")
	DirAccess.make_dir_recursive_absolute(SaveSystem.save_dir)
	var size := Vector2i(1920, 1080)
	if OS.has_environment("UI_SIZE"):
		var s := OS.get_environment("UI_SIZE").split("x")
		size = Vector2i(int(s[0]), int(s[1]))
	DisplayServer.window_set_size(size)
	get_tree().root.size = size
	var back := CanvasLayer.new()
	back.layer = -10
	add_child(back)
	var pic := TextureRect.new()
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var img := Image.load_from_file(OS.get_environment("UI_BACK"))
	if img != null:
		pic.texture = ImageTexture.create_from_image(img)
	back.add_child(pic)
	GameSession.cash = 48250
	GameSession.time_hours = 21.5
	GameSession.current_district = "Downtown Plaza"
	if OS.has_environment("UI_MAP"):
		_fake_world(OS.get_environment("UI_MAP"))
	await _run()
	get_tree().quit()


## Roads, districts and places of the real island from tools/ui/dump_map, so the maps show true.
func _fake_world(path: String) -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for r: Dictionary in d["roads"]:
		var pts := PackedVector3Array()
		for p: Array in r["points"]:
			pts.append(Vector3(p[0], 0, p[1]))
		WorldRegistry.road_lanes.append({"id": r["id"], "points": pts})
	for x: Dictionary in d["districts"]:
		WorldRegistry.districts.append({"name": x["name"], "center": Vector3(x["x"], 0, x["z"]), "radius": x["r"], "color": Color(str(x["color"]))})
	for x: Dictionary in d["pois"]:
		WorldRegistry.pois.append({"id": x["id"], "name": x["name"], "pos": Vector3(x["x"], 0, x["z"]), "color": Color(str(x["color"])), "fast_travel": true})
	var you := Node3D.new()
	add_child(you)
	you.global_position = Vector3(12, 0, 44)
	you.rotation.y = -0.6
	GameSession.active_pawn = you


func _want(n: String) -> bool:
	return _only.is_empty() or _only.has(n)


func _snap(n: String, frames := 8) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	print("UI_SHOT ", n, " ", img.get_size(), " ", img.save_png(_out.path_join(n + ".png")))


func _focus(root: Node, text: String) -> void:
	for b: Node in root.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(text) and (b as Button).is_visible_in_tree():
			(b as Button).grab_focus()
			return


func _run() -> void:
	if _want("pause"):
		var m := PauseSettingsMenu.new()
		add_child(m)
		SaveSystem.save_slot(1)
		GameSession.current_district = "South Beach"; GameSession.cash = 1200
		SaveSystem.save_slot(2)
		SaveSystem.active_slot = 1
		GameSession.current_district = "Downtown Plaza"; GameSession.cash = 48250
		m.toggle(true)
		await _snap("pause_1_open", 30)
		var scr := m.find_children("*", "NeonScreen", true, false)
		if not scr.is_empty():
			for e: Array in [["Save & Load", "saves"], ["Play Demo", "demo"], ["Display", "display"], ["Sound", "sound"], ["Gameplay", "gameplay"], ["Controls", "controls"]]:
				_focus(m, e[0])
				await _snap("pause_2_%s_entry" % e[1], 24)
				if e[1] in ["display", "sound", "controls", "saves"]:
					(scr[0] as NeonScreen).enter_page()
					await _snap("pause_3_%s_in" % e[1], 24)
			m.call("_toggle_keybinds_section")
			await _snap("pause_4_keys", 24)
		else:
			_focus(m, "Window")
			await _snap("pause_2_scrolled")
			m.call("_toggle_keybinds_section")
			await _snap("pause_4_keys")
		m.toggle(false)
		m.queue_free()
	if _want("map"):
		var w := (load("res://scenes/main.tscn") as PackedScene).instantiate() if OS.has_environment("UI_WORLD") else null
		if w != null:
			add_child(w)
			for i in 30:
				await get_tree().physics_frame
		var m := WorldMapScreen.new()
		add_child(m)
		GameSession.set_waypoint(Vector3(175, 0, 548), "CUSTOM WAYPOINT")
		m.toggle(true)
		await _snap("map", 20)
		m.toggle(false)
	if _want("sandbox"):
		var m := SandboxQuickMenu.new()
		add_child(m)
		m.toggle(true)
		await _snap("sandbox", 20)
		for e: Node in m.find_children("*", "NeonScreen", true, false):
			_focus(m, "Go somewhere")
			(e as NeonScreen).enter_page()
			await _snap("sandbox_go", 24)
		m.toggle(false)
		m.queue_free()
	if _want("race"):
		var r := RacingUI.new()
		add_child(r)
		r.setup(RacingModule.RACE_TIERS)
		r.open_menu({"speed_shop_apex": 14, "speed_shop_volt": 9})
		await _snap("race_events", 20)
		r.close_menu()
		r.queue_free()
	if _want("gun"):
		var c := CombatModule.new()
		add_child(c)
		var g := GunStoreMenu.new()
		add_child(g)
		g.open_store(c)
		if g._cats.has("firearms_pistols_iconic_modern"):
			g._cat_list.select(g._cats.find("firearms_pistols_iconic_modern"))
			g._on_cat_selected(g._cats.find("firearms_pistols_iconic_modern"))
		await _snap("gun_store", 20)
		g.close_menu()
		g.queue_free()
	if _want("shop"):
		var box := Node3D.new()
		add_child(box)
		var gar := GarageModule.new()
		add_child(gar)
		var car := VehicleSpawner.spawn(box, "toyota_ae86", Vector3.ZERO, 0.0)
		var s := SpeedShopMenu.new()
		add_child(s)
		s.open_for_vehicle("speed_shop_kurogane", car, gar)
		await _snap("speed_shop", 20)
		for e: Node in s.find_children("*", "NeonScreen", true, false):
			for word: String in ["Paint", "Upgrades", "Drift", "For every", "The crew"]:
				_focus(s, word)
				(e as NeonScreen).enter_page()
				await _snap("speed_shop_" + word.to_lower().replace(" ", "_"), 24)
		s.close_menu()
		s.queue_free()
	if _want("hud"):
		var h := CoreHUD.new()
		add_child(h)
		GameSession.notify("Vacancy: one getaway car, slightly used.", 30.0, "info")
		h._on_prompt("[E]  Rob the register")
		await _snap("hud", 20)
		h.queue_free()
	if _want("cards"):
		var b := EdgeBillCard.new()
		add_child(b)
		b.show_bill(EdgeBillCard.lines(2, true, 214.0, 214.0, true))
		await _snap("edge_bill", 12)
		b.queue_free()
		var d := DemoDirector.new()
		add_child(d)
		d._build_ui()
		d._refresh_goals()
		d.elapsed = 812.0
		d.top_stars = 3
		d.escaped_by = "water"
		await _snap("demo_goals", 8)
		d._show_card()
		await _snap("demo_end", 12)
		d.queue_free()
