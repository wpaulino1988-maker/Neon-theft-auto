class_name SpeedShopMenu
extends CanvasLayer
## Interactive Speed Shop & Underground Crew Tuning UI.

var _panel: PanelContainer
var _title_lbl: Label
var _crew_lbl: Label
var _sign_btn: Button
var _status_lbl: Label
var _rim_opt: OptionButton
var _stage_box: VBoxContainer
var _perm_box: VBoxContainer

var _shop_id := "speed_shop_apex"
var _vehicle: Node3D = null
var _garage: GarageModule = null
var _wheel_pack: Array[Dictionary] = []

const STAGE_PRICES := [0, 750, 1600, 3200]
const PAINT_PRESETS := [
	["Orange", 0xf97316],
	["Pink", 0xec4899],
	["Green", 0x22c55e],
	["Red", 0xe11d48],
	["Blue", 0x1d4ed8],
	["White", 0xf1f5f9],
	["Black", 0x1f2937],
]
const UNDERGLOW_PRESETS := [
	["Off", Color(0, 0, 0, 0)],
	["Apex Orange", Color(0.98, 0.44, 0.12, 1.0)],
	["Kurogane Pink", Color(0.96, 0.18, 0.78, 1.0)],
	["Volt Green", Color(0.18, 0.96, 0.48, 1.0)],
	["Veloce Red", Color(0.92, 0.14, 0.20, 1.0)],
	["Outlaw Gold", Color(1.0, 0.72, 0.14, 1.0)],
	["Neon Cyan", Color(0.15, 0.85, 1.0, 1.0)],
]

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
	_panel.offset_left = -380
	_panel.offset_top = -270
	_panel.offset_right = 380
	_panel.offset_bottom = 270
	root.add_child(_panel)

	var scroll := ScrollContainer.new()
	_panel.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_title_lbl)

	_crew_lbl = Label.new()
	_crew_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_crew_lbl)

	_sign_btn = Button.new()
	_sign_btn.text = "Sign With Crew"
	if _sign_btn.pressed.connect(func() -> void:
		if _garage != null:
			_garage.sign_with_crew(_shop_id)
			_refresh()
	) != OK:
		push_warning("SpeedShopMenu: failed to connect sign_btn")
	vb.add_child(_sign_btn)

	_status_lbl = Label.new()
	vb.add_child(_status_lbl)

	# Repair & Personal Ride Row
	var util_row := HBoxContainer.new()
	vb.add_child(util_row)
	var repair_btn := Button.new()
	repair_btn.text = "Repair Chassis ($150)"
	repair_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if repair_btn.pressed.connect(_on_repair) != OK:
		push_warning("SpeedShopMenu: failed to connect repair_btn")
	util_row.add_child(repair_btn)

	var save_ride_btn := Button.new()
	save_ride_btn.text = "Set Personal Ride"
	save_ride_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if save_ride_btn.pressed.connect(func() -> void:
		if _garage != null and is_instance_valid(_vehicle):
			_garage.save_personal_ride(_vehicle)
	) != OK:
		push_warning("SpeedShopMenu: failed to connect save_ride_btn")
	util_row.add_child(save_ride_btn)

	var summon_btn := Button.new()
	summon_btn.text = "Summon Personal Ride"
	summon_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if summon_btn.pressed.connect(func() -> void:
		if _garage != null and is_instance_valid(_vehicle):
			var fwd := -_vehicle.global_transform.basis.z if _vehicle is CarVehicle else _vehicle.global_transform.basis.z
			var pos := _vehicle.global_position + fwd * 9.5 + Vector3(0.0, 0.8, 0.0)
			_garage.summon_personal_ride(pos, _vehicle.rotation.y)
			close_menu()
	) != OK:
		push_warning("SpeedShopMenu: failed to connect summon_btn")
	util_row.add_child(summon_btn)

	# Modular Rim Selector
	var rim_row := HBoxContainer.new()
	vb.add_child(rim_row)
	_rim_opt = OptionButton.new()
	_rim_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rim_opt.add_item("Stock Factory Rims (Free)")
	_rim_opt.set_item_metadata(0, "")
	_wheel_pack = VehicleVisuals.list_wheel_pack()
	for wp in _wheel_pack:
		_rim_opt.add_item("%s ($400)" % rim_label(str(wp["id"])))
		_rim_opt.set_item_metadata(_rim_opt.item_count - 1, str(wp["glb"]))
	rim_row.add_child(_rim_opt)
	var rim_btn := Button.new()
	rim_btn.text = "Fit Rims"
	if rim_btn.pressed.connect(_on_fit_rims) != OK:
		push_warning("SpeedShopMenu: failed to connect rim_btn")
	rim_row.add_child(rim_btn)

	# Body Paint Presets
	var paint_lbl := Label.new()
	paint_lbl.text = "Body Paint ($300):"
	vb.add_child(paint_lbl)
	var paint_row := HBoxContainer.new()
	vb.add_child(paint_row)
	for pp: Array in PAINT_PRESETS:
		var b := Button.new()
		b.text = str(pp[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hex_val: int = int(pp[1])
		if b.pressed.connect(func() -> void: _on_set_paint(hex_val)) != OK:
			push_warning("SpeedShopMenu: failed to connect paint button")
		paint_row.add_child(b)

	# Neon Underglow Presets
	var glow_lbl := Label.new()
	glow_lbl.text = "Neon Underglow ($650):"
	vb.add_child(glow_lbl)
	var glow_row := HBoxContainer.new()
	vb.add_child(glow_row)
	for gp: Array in UNDERGLOW_PRESETS:
		var b := Button.new()
		b.text = str(gp[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var col: Color = gp[1] as Color
		if b.pressed.connect(func() -> void: _on_set_underglow(col)) != OK:
			push_warning("SpeedShopMenu: failed to connect underglow button")
		glow_row.add_child(b)

	# Performance Stages
	var perf_lbl := Label.new()
	perf_lbl.text = "Performance Upgrades (Stage 3 requires Crew Allegiance):"
	vb.add_child(perf_lbl)
	_stage_box = VBoxContainer.new()
	vb.add_child(_stage_box)

	# Permanent upgrades (apply to every car you drive)
	var perm_lbl := Label.new()
	perm_lbl.text = "Permanent Upgrades (every car you drive):"
	vb.add_child(perm_lbl)
	_perm_box = VBoxContainer.new()
	vb.add_child(_perm_box)

	var close_btn := Button.new()
	close_btn.text = "Exit Speed Shop [Esc]"
	if close_btn.pressed.connect(close_menu) != OK:
		push_warning("SpeedShopMenu: failed to connect close_btn")
	vb.add_child(close_btn)

func open_for_vehicle(shop_id: String, vehicle: Node3D, garage: GarageModule) -> void:
	_shop_id = shop_id
	_vehicle = vehicle
	_garage = garage
	visible = true
	GameSession.open_modal("speed_shop")
	_refresh()
	UiNav.apply(_panel)

func close_menu() -> void:
	visible = false
	GameSession.close_modal("speed_shop")

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_menu()
		get_viewport().set_input_as_handled()

func _discount_mult() -> float:
	var mult := 0.8 if (_garage != null and _garage.pledged_crew_id == _shop_id) else 1.0
	var voice_mod := GameSession.get_module("voice_npc")
	if voice_mod != null and voice_mod.has_method("get_negotiated_discount_mult"):
		mult = minf(mult, float(voice_mod.call("get_negotiated_discount_mult", _shop_id)))
	return mult

func _try_spend(base_cost: int) -> bool:
	var cost := int(round(float(base_cost) * _discount_mult()))
	if not GameSession.spend_cash(cost):
		GameSession.notify("Need %s (have %s)" % [GameSession.format_money(cost), GameSession.format_money(GameSession.cash)], 2.5, "warn")
		return false
	AudioManager.play_sfx("coin", -2.5, 1.1)
	return true

func _refresh() -> void:
	var c: Dictionary = CrewCatalog.get_crew_def(_shop_id)
	var pledged_id: String = _garage.pledged_crew_id if _garage != null else ""
	var is_pledged: bool = (_garage != null and pledged_id == _shop_id)
	_title_lbl.text = "%s — Speed Shop" % str(c["crew_name"]).to_upper()
	_crew_lbl.text = "Specialty: %s  |  Status: %s" % [
		str(c["specialty_label"]),
		"ACTIVE CREW (-20% Discount & Stage 3 Unlocked)" if is_pledged else ("RIVAL CREW" if pledged_id != "" else "INDEPENDENT")
	]
	_sign_btn.disabled = is_pledged
	_sign_btn.text = "Signed With %s" % c["crew_name"] if is_pledged else "Sign With %s (-20%%)" % c["crew_name"]

	if is_instance_valid(_vehicle):
		var vname := str(_vehicle.get("display_name"))
		var hp_val := float(_vehicle.get("hp")) if _vehicle.get("hp") != null else 1000.0
		var max_hp := float(_vehicle.get("max_hp")) if _vehicle.get("max_hp") != null else 1000.0
		var cash_str: String = GameSession.format_money(GameSession.cash)
		_status_lbl.text = "Vehicle: %s  |  Chassis HP: %d/%d  |  Cash: %s" % [vname, int(hp_val), int(max_hp), cash_str]

	_refresh_permanent_upgrades()
	for ch in _stage_box.get_children():
		ch.queue_free()
	if not is_instance_valid(_vehicle) or not _vehicle.has_method("get_mod_state"):
		return
	var st: Dictionary = _vehicle.call("get_mod_state") as Dictionary
	var stages: Dictionary = st.get("perf_stage", {}) as Dictionary
	for cat: String in ["engine", "ecu", "handling", "brakes", "armor"]:
		var cur := int(stages.get(cat, 0))
		var row := HBoxContainer.new()
		_stage_box.add_child(row)
		var lbl := Label.new()
		lbl.text = "%s: Stage %d / 3" % [stage_label(cat), cur]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var btn := Button.new()
		if cur >= 3:
			btn.text = "MAXED"
			btn.disabled = true
		else:
			var next_s: int = cur + 1
			var locked_s3: bool = (next_s == 3 and not (is_pledged and str(c["specialty"]) == cat))
			var cost: int = int(round(float(STAGE_PRICES[next_s]) * _discount_mult()))
			if locked_s3:
				btn.text = "Stage 3 (Sign Crew Specialist)"
				btn.disabled = true
			else:
				btn.text = "Upgrade Stage %d ($%d)" % [next_s, cost]
				if btn.pressed.connect(func() -> void: _on_upgrade_stage(cat, next_s, STAGE_PRICES[next_s])) != OK:
					push_warning("SpeedShopMenu: failed to connect upgrade button")
		row.add_child(btn)

func _refresh_permanent_upgrades() -> void:
	for ch in _perm_box.get_children():
		ch.queue_free()
	if _garage == null:
		return
	for u: Dictionary in GarageModule.PERMANENT_UPGRADES:
		var uid: String = str(u["id"])
		var price: int = int(round(float(int(u["cost"])) * _discount_mult()))
		var row := HBoxContainer.new()
		_perm_box.add_child(row)
		var lbl := Label.new()
		lbl.text = "%s — %s" % [str(u["name"]), str(u["desc"])]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(lbl)
		var btn := Button.new()
		if _garage.has_upgrade(uid):
			btn.text = "OWNED"
			btn.disabled = true
		else:
			btn.text = "Buy (%s)" % GameSession.format_money(price)
			btn.disabled = not GameSession.can_afford(price)
			if btn.pressed.connect(func() -> void:
				if _garage != null and _garage.buy_permanent_upgrade(uid, price):
					_refresh()
			) != OK:
				push_warning("SpeedShopMenu: failed to connect permanent upgrade button")
		row.add_child(btn)
	_add_drift_rows()

## Drift HQ sells the drift package (Part 2b), only for cars that can take it.
static func drift_offer(shop_id: String, model_id: String) -> bool:
	return shop_id == "speed_shop_kurogane" and CarSpecAndModHelper.drift_eligible(model_id)


## Part photo for the shop row, if Will's PC has saved it (docs/third_party_images.md).
static func drift_icon_path(pid: String) -> String:
	for ext: String in ["png", "jpg"]:
		var p := "res://assets/ui/drift_parts/%s.%s" % [pid, ext]
		if ResourceLoader.exists(p):
			return p
	return ""


func _add_drift_rows() -> void:
	var car := _vehicle as CarVehicle
	if car == null or not drift_offer(_shop_id, car.model_id):
		return
	var head := Label.new()
	head.text = "Drift Parts"
	_perm_box.add_child(head)
	for pid: String in CarSpecAndModHelper.DRIFT_PARTS:
		var part: Dictionary = CarSpecAndModHelper.DRIFT_PARTS[pid]
		var price: int = int(round(float(int(part["price"])) * _discount_mult()))
		var row := HBoxContainer.new()
		_perm_box.add_child(row)
		var icon_path := drift_icon_path(pid)
		if icon_path != "":
			var icon := TextureRect.new()
			icon.texture = load(icon_path) as Texture2D
			icon.custom_minimum_size = Vector2(64.0, 64.0)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(icon)
		var lbl := Label.new()
		lbl.text = "%s — %s" % [str(part["name"]), str(part["desc"])]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(lbl)
		var btn := Button.new()
		var fitted: bool = car.drift_parts.get(pid, false) == true
		btn.text = "Remove (free)" if fitted else "Buy (%s)" % GameSession.format_money(price)
		btn.disabled = not fitted and not GameSession.can_afford(price)
		if btn.pressed.connect(func() -> void: _on_drift_part(pid, not fitted, int(part["price"]))) != OK:
			push_warning("SpeedShopMenu: failed to connect drift part button")
		row.add_child(btn)


func _on_drift_part(pid: String, fit: bool, base_cost: int) -> void:
	var car := _vehicle as CarVehicle
	if car == null:
		return
	if fit and not _try_spend(base_cost):
		return
	var parts: Dictionary = car.drift_parts.duplicate()
	if fit:
		parts[pid] = true
	else:
		parts.erase(pid)
	car.apply_mod_state({"drift_parts": parts})
	_refresh()


func _on_repair() -> void:
	if not is_instance_valid(_vehicle):
		return
	if _try_spend(150):
		if _vehicle.has_method("repair_full"):
			_vehicle.call("repair_full")
		else:
			_vehicle.set("hp", _vehicle.get("max_hp"))
		_refresh()

func _on_fit_rims() -> void:
	if not is_instance_valid(_vehicle) or not _vehicle.has_method("apply_mod_state"):
		return
	var sel := _rim_opt.selected
	var glb := str(_rim_opt.get_item_metadata(sel)) if sel >= 0 else ""
	var cost := 0 if glb == "" else 400
	if cost == 0 or _try_spend(cost):
		_vehicle.call("apply_mod_state", {"wheel_pack_glb": glb, "wheel_pack_id": _rim_opt.get_item_text(sel)})
		GameSession.notify("Fitted %s!" % _rim_opt.get_item_text(sel), 2.2)
		_refresh()

func _on_set_paint(hex_val: int) -> void:
	if not is_instance_valid(_vehicle) or not _vehicle.has_method("apply_mod_state"):
		return
	if _try_spend(300):
		_vehicle.call("apply_mod_state", {"paint_hex": hex_val, "apply_paint": true})
		GameSession.notify("Custom paint applied!", 2.0)
		_refresh()

func _on_set_underglow(col: Color) -> void:
	if not is_instance_valid(_vehicle) or not _vehicle.has_method("apply_mod_state"):
		return
	var cost := 0 if col.a <= 0.05 else 650
	if cost == 0 or _try_spend(cost):
		_vehicle.call("apply_mod_state", {"underglow_color": [col.r, col.g, col.b, col.a]})
		GameSession.notify("Underglow updated!", 2.0)
		_refresh()

func _on_upgrade_stage(cat: String, next_stage: int, base_cost: int) -> void:
	if not is_instance_valid(_vehicle) or not _vehicle.has_method("get_mod_state"):
		return
	if _try_spend(base_cost):
		var st: Dictionary = _vehicle.call("get_mod_state") as Dictionary
		var stages: Dictionary = (st.get("perf_stage", {}) as Dictionary).duplicate()
		stages[cat] = next_stage
		_vehicle.call("apply_mod_state", {"perf_stage": stages})
		GameSession.notify("%s upgraded to Stage %d!" % [stage_label(cat), next_stage], 2.4)
		_refresh()


## "wheel_07" reads as "Rim Style 7" in the shop.
static func rim_label(id: String) -> String:
	var num := id.get_slice("_", id.get_slice_count("_") - 1)
	return "Rim Style %d" % int(num) if num.is_valid_int() else id.replace("_", " ").capitalize()


const STAGE_LABELS := {"engine": "Engine", "ecu": "ECU Tune", "handling": "Handling", "brakes": "Brakes", "armor": "Armor"}


static func stage_label(cat: String) -> String:
	return str(STAGE_LABELS.get(cat, cat.capitalize()))
