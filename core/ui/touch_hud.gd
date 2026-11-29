class_name TouchHUD
extends CanvasLayer
## Upgraded context-aware Mobile Touch Overlay (auto-enabled on Android/iOS or when
## SettingsManager.show_touch_hud == "on"). Provides action buttons for Pause, Map,
## Sandbox Menu, Interact/Vehicle, Jump/Climb, Sprint/Boost, Fire, and Exo-Suit.

func _ready() -> void:
	layer = 15
	_sync_visibility()
	if has_node("/root/SettingsManager"):
		get_node("/root/SettingsManager").changed.connect(_sync_visibility)
	_build_buttons()

func _sync_visibility() -> void:
	var mode := "auto"
	if has_node("/root/SettingsManager"):
		mode = get_node("/root/SettingsManager").show_touch_hud
	if mode == "on":
		visible = true
	elif mode == "off":
		visible = false
	else:
		visible = DisplayServer.is_touchscreen_available()

func _build_buttons() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top-left utility row (Pause, Map, Sandbox)
	var top_hb := HBoxContainer.new()
	top_hb.position = Vector2(18, 16)
	root.add_child(top_hb)
	_add_action_btn(top_hb, "PAUSE", "pause")
	_add_action_btn(top_hb, "MAP", "map_toggle")
	_add_action_btn(top_hb, "SANDBOX", "sandbox_menu")

	# Bottom-right action cluster (Jump, Interact, Fire, Suit)
	var act_grid := GridContainer.new()
	act_grid.columns = 2
	act_grid.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	act_grid.offset_left = -210
	act_grid.offset_top = -230
	act_grid.offset_right = -18
	act_grid.offset_bottom = -110
	root.add_child(act_grid)
	_add_action_btn(act_grid, "JUMP", "jump")
	_add_action_btn(act_grid, "ENTER", "enter_exit")
	_add_action_btn(act_grid, "FIRE", "fire")
	_add_action_btn(act_grid, "SUIT", "suit_toggle")

func _add_action_btn(parent: Control, caption: String, action_name: String) -> void:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size = Vector2(84, 48)
	b.button_down.connect(func(): Input.action_press(action_name))
	b.button_up.connect(func(): Input.action_release(action_name))
	parent.add_child(b)
