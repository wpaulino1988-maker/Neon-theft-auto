class_name GunStoreMenu
extends CanvasLayer
## Ironclad Armory Gun Store UI: 17 categories, 133+ firearms, live 3D rotating preview,
## purchase/equip, and magazine ammo restocking. Shared look: the motel wall holds the kinds of
## gun, the rack is beside it, and the one you look at turns under the shop's lights on the right.

var _panel: Control
var _cat_list: ItemList
var _gun_list: ItemList
var _name_lbl: Label
var _facts: Dictionary = {}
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
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = load("res://core/ui/theme/base_theme.tres") as Theme
	add_child(root)
	add_child(PadBack.new())
	_panel = root
	var dim := TextureRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.texture = NeonUi.shade(Color(NeonUi.INK, 0.94), Color(NeonUi.INK, 0.78))
	dim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	root.add_child(dim)

	var side := NeonUi.sign_wall(root, NeonText.new("GUNS", 92, NeonUi.NEON, 2), 0.245, 38)
	side.add_theme_constant_override("separation", 4)
	side.add_child(NeonUi.label("Bass Pro Shots", NeonUi.FACE_SHOUT, 26, NeonUi.CYAN))
	_cat_list = _rack(17)
	_cat_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cat_list.add_theme_font_override("font", NeonUi.font(NeonUi.FACE_SHOUT))
	_cat_list.add_theme_font_size_override("font_size", 21)
	_cat_list.add_theme_constant_override("v_separation", 5)
	_cat_list.add_theme_stylebox_override("panel", NeonUi.box(Color(NeonUi.INK, 0.62), Vector2(6, 6)))
	if _cat_list.item_selected.connect(_on_cat_selected) != OK:
		push_warning("GunStoreMenu: failed to connect cat_list")
	side.add_child(_cat_list)
	var close_btn := NeonUi.wall_button("Leave", 28)
	if close_btn.pressed.connect(close_menu) != OK:
		push_warning("GunStoreMenu: failed to connect close_btn")
	side.add_child(close_btn)

	_gun_list = _rack(20)
	_gun_list.anchor_left = 0.27
	_gun_list.anchor_right = 0.535
	_gun_list.anchor_top = 0.06
	_gun_list.anchor_bottom = 0.90
	if _gun_list.item_selected.connect(_on_gun_selected) != OK:
		push_warning("GunStoreMenu: failed to connect gun_list")
	root.add_child(_gun_list)

	# 3D SubViewport rotating weapon preview, under a warm lamp and a cold one
	var svc := SubViewportContainer.new()
	svc.anchor_left = 0.55
	svc.anchor_right = 0.97
	svc.anchor_top = 0.06
	svc.anchor_bottom = 0.50
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(svc)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	svc.add_child(sv)
	_preview_cam = Camera3D.new()
	_preview_cam.position = Vector3(0.0, 0.05, 0.95)
	sv.add_child(_preview_cam)
	for lamp: Array in [[Vector3(-0.6, 0.6, 0.0), Color(1.0, 0.86, 0.66), 1.7], [Vector3(0.35, -2.3, 0.0), NeonUi.CYAN, 1.3], [Vector3(-1.4, 0.0, 0.0), Color.WHITE, 0.5]]:
		var light := DirectionalLight3D.new()
		light.rotation = lamp[0]
		light.light_color = lamp[1]
		light.light_energy = lamp[2]
		sv.add_child(light)
	_preview_root = Node3D.new()
	sv.add_child(_preview_root)

	var card := PanelContainer.new()
	card.anchor_left = 0.55
	card.anchor_right = 0.97
	card.anchor_top = 0.515
	card.anchor_bottom = 0.90
	root.add_child(card)
	var right_vb := VBoxContainer.new()
	right_vb.add_theme_constant_override("separation", 10)
	card.add_child(right_vb)
	_name_lbl = NeonUi.label("", NeonUi.FACE_SHOUT, 28)
	_name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_lbl.max_lines_visible = 2
	_name_lbl.add_theme_constant_override("line_spacing", -4)
	right_vb.add_child(_name_lbl)
	var nums := HBoxContainer.new()
	nums.add_theme_constant_override("separation", 10)
	right_vb.add_child(nums)
	for f: String in ["Damage", "Shots a minute", "Magazine"]:
		_facts[f] = NeonUi.fact(nums, f)
	_info_lbl = NeonUi.para(right_vb, "")
	_info_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var buys := HBoxContainer.new()
	buys.add_theme_constant_override("separation", 10)
	right_vb.add_child(buys)
	_buy_btn = NeonUi.tile(buys, "", _on_buy_or_equip, 60.0)
	_ammo_btn = NeonUi.tile(buys, "", _on_buy_ammo, 60.0)
	# Cross goes on from the kind to the rack and from the gun to the till. It buys nothing by itself.
	if _cat_list.item_activated.connect(_gun_list.grab_focus.unbind(1)) != OK \
			or _gun_list.item_activated.connect(_buy_btn.grab_focus.unbind(1)) != OK:
		push_warning("GunStoreMenu: failed to connect the lists")
	# The pad walks wall, rack, till: right goes on, left goes back.
	_cat_list.focus_neighbor_right = _cat_list.get_path_to(_gun_list)
	_cat_list.focus_neighbor_bottom = _cat_list.get_path_to(close_btn)
	close_btn.focus_neighbor_right = close_btn.get_path_to(_gun_list)
	_gun_list.focus_neighbor_left = _gun_list.get_path_to(_cat_list)
	_gun_list.focus_neighbor_right = _gun_list.get_path_to(_buy_btn)
	_buy_btn.focus_neighbor_left = _buy_btn.get_path_to(_gun_list)

	var keys := MarginContainer.new()
	keys.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	keys.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	keys.grow_vertical = Control.GROW_DIRECTION_BEGIN
	keys.offset_right = -56.0
	keys.offset_bottom = -26.0
	keys.add_child(NeonUi.select_back_hints("Leave"))
	root.add_child(keys)
	set_process(false)

static func _rack(font_px: int) -> ItemList:
	var l := ItemList.new()
	l.add_theme_font_override("font", NeonUi.font(NeonUi.FACE_TEXT_BOLD))
	l.add_theme_font_size_override("font_size", font_px)
	return l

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
	_cat_list.grab_focus()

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
		var tag := "yours" if owned else GameSession.format_money(_price(int(w.get("price", 500))))
		_gun_list.add_item("%s   %s" % [tag, str(w["name"])])
		if owned:
			_gun_list.set_item_custom_fg_color(_gun_list.item_count - 1, NeonUi.CYAN)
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
	_name_lbl.text = str(_sel_weapon["name"])
	(_facts["Damage"] as Label).text = "%.0f" % float(_sel_weapon.get("damage", 20.0))
	(_facts["Shots a minute"] as Label).text = "%.0f" % float(_sel_weapon.get("rpm", 300.0))
	(_facts["Magazine"] as Label).text = str(int(_sel_weapon.get("mag_size", 15)))
	_info_lbl.text = "%s\nTakes %s.  You carry %d for it and %s." % [WeaponNames.line(wid), WeaponNames.ammo(cat), reserve, cash_str]
	if owned:
		_buy_btn.text = "Take it with you"
	else:
		_buy_btn.text = "Buy it, %s" % GameSession.format_money(_price(int(_sel_weapon.get("price", 500))))
	var ap := _price(int(_sel_weapon.get("ammo_price", 60)))
	_ammo_btn.text = "Ammo, %s" % GameSession.format_money(ap)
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
