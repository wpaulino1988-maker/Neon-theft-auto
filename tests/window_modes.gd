extends Node
## Native-window test. Run via tools/observe.ps1 in a fresh profile.
var ok := true

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	var menu := PauseSettingsMenu.new()
	add_child(menu)
	menu.toggle(true)
	await get_tree().process_frame
	menu._screen.show_page("display")
	await get_tree().process_frame
	var button := menu.find_child("WindowMode", true, false) as OptionButton
	if button == null:
		print("WINDOW control missing")
		get_tree().quit(1)
		return
	var original := DisplayServer.window_get_size()
	print("WINDOW initial ",original," native=",DisplayServer.screen_get_size(DisplayServer.window_get_current_screen()))
	for mode: String in ["fullscreen","windowed","borderless","fullscreen","windowed"]:
		var index := ["windowed","borderless","fullscreen"].find(mode)
		button.select(index)
		button.item_selected.emit(index)
		await get_tree().create_timer(0.6).timeout
		check(mode,original)
		if "--capture" in OS.get_cmdline_user_args():
			await RenderingServer.frame_post_draw
			var dir := ProjectSettings.globalize_path("res://build/city-review/")
			DirAccess.make_dir_recursive_absolute(dir)
			var image := get_viewport().get_texture().get_image()
			ok = image.save_png(dir + mode + ".png") == OK and ok
			image.resize(640,360,Image.INTERPOLATE_LANCZOS)
			image.save_png(dir + mode + "-preview.png")
		SettingsManager.window_mode = "invalid"
		SettingsManager.load_settings()
		ok = ok and SettingsManager.window_mode == mode
		SettingsManager.apply_all()
		await get_tree().create_timer(0.3).timeout
		check(mode,original)
	print("WINDOW PASS" if ok else "WINDOW FAIL")
	get_tree().quit(0 if ok else 1)

func check(mode: String, original: Vector2i) -> void:
	var actual := DisplayServer.window_get_mode()
	var size := DisplayServer.window_get_size()
	var native := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	var expected := DisplayServer.WINDOW_MODE_WINDOWED
	if mode == "borderless":
		expected = DisplayServer.WINDOW_MODE_FULLSCREEN
	elif mode == "fullscreen":
		expected = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	var matches := actual == expected and SettingsManager.window_mode == mode
	matches = matches and (size == original if mode == "windowed" else size == native)
	print("WINDOW requested=",mode," stored=",SettingsManager.window_mode," actual=",actual," expected=",expected," size=",size," native=",native," ok=",matches)
	ok = ok and matches
