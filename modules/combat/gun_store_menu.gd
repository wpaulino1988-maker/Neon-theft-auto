class_name GunStoreMenu
extends CanvasLayer
## Ironclad Armory Gun Store UI: 17 categories, 133+ firearms, live 3D rotating preview,
## purchase/equip, and magazine ammo restocking.

var _panel: PanelContainer
var _cat_list: ItemList
var _gun_list: ItemList
var _info_lbl: Label
var _buy_btn: Button
var _ammo_btn: Button
var _preview_root: Node3D
var _preview_cam: Camera3D
var _preview_mesh: Node3D = null

var _combat: CombatModule = null
var _cats: Array[String] = []
var _cur_weapons: Array[Dictionary] = []
var _sel_weapon: Dictionary = {}

func _ready() -> void:
	layer = 26
	visible = false
	var theme_res := load("res://core/ui/theme/base_theme.tres") as Theme
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	if theme_res != null:
		root.theme = theme_res
	add_child(root)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -460
	_panel.offset_top = -290
	_panel.offset_right = 460
	_panel.offset_bottom = 290
	root.add_child(_panel)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 8)
	_panel.add_child(main_vb)

	var hdr := Label.new()
	hdr.text = "IRONCLAD ARMORY — LICENSED FIREARMS & ORDNANCE"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main_vb.add_child(hdr)

	var hbox := HBoxContainer.new()
	hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 8)
	main_vb.add_child(hbox)

	_cat_list = ItemList.new()
	_cat_list.custom_minimum_size = Vector2(210, 0)
	if _cat_list.item_selected.connect(_on_cat_selected) != OK:
		push_warning("GunStoreMenu: failed to connect cat_list")
	hbox.add_child(_cat_list)

	_gun_list = ItemList.new()
	_gun_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _gun_list.item_selected.connect(_on_gun_selected) != OK:
		push_warning("GunStoreMenu: failed to connect gun_list")
	hbox.add_child(_gun_list)

	var right_vb := VBoxContainer.new()
	right_vb.custom_minimum_size = Vector2(280, 0)
	right_vb.add_theme_constant_override("separation", 6)
	hbox.add_child(right_vb)

	# 3D SubViewport rotating weapon preview
	var svc := SubViewportContainer.new()
	svc.custom_minimum_size = Vector2(270, 190)
	svc.stretch = true
	right_vb.add_child(svc)

	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	svc.add_child(sv)

	_preview_cam = Camera3D.new()
	_preview_cam.position = Vector3(0.0, 0.05, 0.95)
	sv.add_child(_preview_cam)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.6, 0.5, 0.0)
	sv.add_child(light)
	_preview_root = Node3D.new()
	sv.add_child(_preview_root)

	_info_lbl = Label.new()
	_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vb.add_child(_info_lbl)

	_buy_btn = Button.new()
	if _buy_btn.pressed.connect(_on_buy_or_equip) != OK:
		push_warning("GunStoreMenu: failed to connect buy_btn")
	right_vb.add_child(_buy_btn)

	_ammo_btn = Button.new()
	if _ammo_btn.pressed.connect(_on_buy_ammo) != OK:
		push_warning("GunStoreMenu: failed to connect ammo_btn")
	right_vb.add_child(_ammo_btn)

	var close_btn := Button.new()
	close_btn.text = "Leave Armory [Esc]"
	if close_btn.pressed.connect(close_menu) != OK:
		push_warning("GunStoreMenu: failed to connect close_btn")
	main_vb.add_child(close_btn)
	set_process(false)

func _process(delta: float) -> void:
	if visible and _preview_root != null:
		_preview_root.rotation.y += 1.1 * delta

func open_store(combat: CombatModule) -> void:
	_combat = combat
	visible = true
	set_process(true)
	GameSession.open_modal("gun_store")

	_cat_list.clear()
	_cats.clear()
	for c in WeaponDB.get_categories():
		if c == "melee":
			continue
		_cats.append(c)
		_cat_list.add_item(WeaponDB.category_label(c))
	if not _cats.is_empty():
		_cat_list.select(0)
		_on_cat_selected(0)
	UiNav.apply(_panel)

func close_menu() -> void:
	visible = false
	set_process(false)
	GameSession.close_modal("gun_store")

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_menu()
		get_viewport().set_input_as_handled()

func _on_cat_selected(idx: int) -> void:
	if idx < 0 or idx >= _cats.size():
		return
	_cur_weapons = WeaponDB.weapons_in_category(_cats[idx])
	_gun_list.clear()
	for w in _cur_weapons:
		var wid := str(w["id"])
		var owned: bool = _combat != null and bool(_combat.is_owned(wid))
		var tag := "[OWNED]" if owned else "$%d" % _price(int(w.get("price", 500)))
		_gun_list.add_item("%s — %s" % [str(w["name"]), tag])
	if not _cur_weapons.is_empty():
		_gun_list.select(0)
		_on_gun_selected(0)

func _on_gun_selected(idx: int) -> void:
	if idx < 0 or idx >= _cur_weapons.size():
		return
	_sel_weapon = _cur_weapons[idx]
	_update_preview_and_details()

func _update_preview_and_details() -> void:
	if _sel_weapon.is_empty():
		return
	if _preview_mesh != null and is_instance_valid(_preview_mesh):
		_preview_mesh.queue_free()
		_preview_mesh = null
	var glb := str(_sel_weapon.get("glb", ""))
	if glb != "":
		_preview_mesh = VehicleVisuals.instantiate_glb(glb)
		if _preview_mesh != null:
			_preview_mesh.rotation.y = PI * 0.5
			_preview_root.add_child(_preview_mesh)
			_frame_preview_mesh(_preview_mesh)

	var wid := str(_sel_weapon["id"])
	var owned: bool = _combat != null and _combat.is_owned(wid)
	var cash_str: String = GameSession.format_money(GameSession.cash)
	var cat := str(_sel_weapon.get("slot_category", "sidearms"))
	var reserve: int = _combat.get_ammo_reserve(cat) if _combat != null else 0
	_info_lbl.text = "%s\nCaliber: %s\nDMG: %.0f  |  RPM: %.0f  |  Mag: %d\nReserve (%s): %d  |  Cash: %s" % [
		str(_sel_weapon["name"]), str(_sel_weapon.get("caliber_id", "")),
		float(_sel_weapon.get("damage", 20.0)), float(_sel_weapon.get("rpm", 300.0)),
		int(_sel_weapon.get("mag_size", 15)), cat, reserve, cash_str
	]
	if owned:
		_buy_btn.text = "Equip Weapon"
	else:
		_buy_btn.text = "Buy & Equip ($%d)" % _price(int(_sel_weapon.get("price", 500)))
	var ap := _price(int(_sel_weapon.get("ammo_price", 60)))
	_ammo_btn.text = "Buy Ammo Pack ($%d)" % ap
	_ammo_btn.disabled = not owned

func _price(base: int) -> int:
	return _combat.store_price(base) if _combat != null else base

func _on_buy_or_equip() -> void:
	if _combat == null or _sel_weapon.is_empty():
		return
	var wid := str(_sel_weapon["id"])
	if _combat.is_owned(wid):
		_combat.equip_weapon(wid)
	else:
		_combat.buy_weapon(wid)
	var sel_cat := _cat_list.get_selected_items()
	var sel_gun := _gun_list.get_selected_items()
	if not sel_cat.is_empty():
		_on_cat_selected(sel_cat[0])
	if not sel_gun.is_empty() and sel_gun[0] < _gun_list.item_count:
		_gun_list.select(sel_gun[0])
		_on_gun_selected(sel_gun[0])

func _frame_preview_mesh(mesh_root: Node3D) -> void:
	var has_bounds := false
	var min_v := Vector3.ZERO
	var max_v := Vector3.ZERO
	var stack: Array[Node] = [mesh_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var aabb := (n as MeshInstance3D).mesh.get_aabb()
			for cx: float in [0.0, 1.0]:
				for cy: float in [0.0, 1.0]:
					for cz: float in [0.0, 1.0]:
						var pt := aabb.position + aabb.size * Vector3(cx, cy, cz)
						if not has_bounds:
							min_v = pt
							max_v = pt
							has_bounds = true
						else:
							min_v = min_v.min(pt)
							max_v = max_v.max(pt)
		for ch in n.get_children():
			stack.append(ch)
	if has_bounds:
		var center := (min_v + max_v) * 0.5
		var span := (max_v - min_v).length()
		mesh_root.position = Vector3(center.z, -center.y, -center.x)
		if _preview_cam != null:
			_preview_cam.position = Vector3(0.0, 0.0, clampf(span * 1.15, 0.34, 2.2))

func _on_buy_ammo() -> void:
	if _combat == null or _sel_weapon.is_empty():
		return
	_combat.buy_ammo(str(_sel_weapon["id"]))
	_update_preview_and_details()
