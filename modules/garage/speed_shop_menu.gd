class_name SpeedShopMenu
extends CanvasLayer
## Interactive Speed Shop & Underground Crew Tuning UI. Shared look: NeonScreen, with the middle of
## the screen left clear so the car shows its new paint, rims and glow the moment they're fitted.

const PERF_PARTS := ["engine", "ecu", "handling", "brakes", "armor"]

var _panel: Control
var _screen: NeonScreen
var _entries: Dictionary[String, Button] = {}
var _drift_entry: Button
var _drift_box: VBoxContainer
var _crew_lbl: Label
var _facts: Dictionary = {}
var _sign_btn: Button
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
	_screen = NeonScreen.new("SPEED SHOP", 60, 0.275, Vector2(0.625, 0.975), 7)
	add_child(_screen)
	add_child(PadBack.new())
	_panel = _screen

	# Repair & Personal Ride
	var car := _screen.page("car", "", "")
	var nums := HBoxContainer.new()
	nums.add_theme_constant_override("separation", 10)
	car.add_child(nums)
	for f: String in ["Body", "Your cash"]:
		_facts[f] = NeonUi.fact(nums, f)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8.0
	car.add_child(gap)
	NeonUi.tile(car, "Repair the body, $150", _on_repair, 60.0)
	NeonUi.tile(car, "Save as personal ride", func() -> void:
		if _garage != null and is_instance_valid(_vehicle):
			_garage.save_personal_ride(_vehicle)
	, 60.0)
	NeonUi.tile(car, "Bring personal ride here", func() -> void:
		if _garage != null and is_instance_valid(_vehicle):
			var fwd := -_vehicle.global_transform.basis.z if _vehicle is CarVehicle else _vehicle.global_transform.basis.z
			var pos := _vehicle.global_position + fwd * 9.5 + Vector3(0.0, 0.8, 0.0)
			var recalled := _garage.summon_personal_ride(pos, _vehicle.rotation.y) as CarVehicle
			if recalled != null and recalled.energy_fraction <= 0.0:
				recalled.energy_fraction = 0.05
				GameSession.notify("Emergency reserve · 5% — top up at Taxaco", 3.0, "info")
			close_menu()
	, 60.0)

	# Body Paint and Neon Underglow Presets: the colour is the button
	var paint_grid := NeonUi.grid(_screen.page("paint", "Paint", "$300 a coat. It dries while you watch."), 2, 10)
	for pp: Array in PAINT_PRESETS:
		NeonUi.swatch(paint_grid, str(pp[0]), Color.hex((int(pp[1]) << 8) | 0xff), _on_set_paint.bind(int(pp[1])))
	var glow_grid := NeonUi.grid(_screen.page("glow", "Underglow", "$650 a tube. Taking it off is free."), 2, 10)
	for gp: Array in UNDERGLOW_PRESETS:
		var col: Color = gp[1] as Color
		NeonUi.swatch(glow_grid, str(gp[0]), col if col.a > 0.05 else Color(0.10, 0.13, 0.14), _on_set_underglow.bind(col))

	# Modular Rim Selector
	var rims := _screen.page("rims", "Rims", "$400 a set. The factory ones are free.")
	_rim_opt = OptionButton.new()
	_rim_opt.custom_minimum_size.y = 60.0
	_rim_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rim_opt.add_item("Factory rims, free")
	_rim_opt.set_item_metadata(0, "")
	_wheel_pack = VehicleVisuals.list_wheel_pack()
	for wp in _wheel_pack:
		_rim_opt.add_item("%s ($400)" % rim_label(str(wp["id"])))
		_rim_opt.set_item_metadata(_rim_opt.item_count - 1, str(wp["glb"]))
	rims.add_child(_rim_opt)
	PadBack.let_leave(_rim_opt.get_popup())
	NeonUi.tile(rims, "Fit selected rims", _on_fit_rims, 60.0)

	_stage_box = _screen.page("stages", "Upgrades", "Stage 3 is for the crew that knows the part.")
	_perm_box = _screen.page("perm", "For every car", "Bought once, fitted to whatever you drive.")
	_drift_box = _screen.page("drift", "Drift parts", "Only for cars that like going sideways.")
	var crew := _screen.page("crew", "The crew", "")
	_crew_lbl = NeonUi.para(crew, "")
	_sign_btn = NeonUi.tile(crew, "", func() -> void:
		if _garage != null:
			_garage.sign_with_crew(_shop_id)
			_refresh()
	, 60.0)
	NeonUi.para(_screen.page("leave", "Leave"), "")

	for e: Array in [["This car", "car"], ["Paint", "paint"], ["Underglow", "glow"], ["Rims", "rims"], ["Upgrades", "stages"], ["For every car", "perm"]]:
		var id := str(e[1])
		_entries[id] = _screen.entry(str(e[0]), id, Callable(), 29)
	_drift_entry = _screen.entry("Drift parts", "drift", Callable(), 29)
	_entries["drift"] = _drift_entry
	_entries["crew"] = _screen.entry("The crew", "crew", Callable(), 29)
	_screen.entry("Leave", "leave", close_menu, 29)

func open_for_vehicle(shop_id: String, vehicle: Node3D, garage: GarageModule) -> void:
	_shop_id = shop_id
	_vehicle = vehicle
	_garage = garage
	visible = true
	GameSession.open_modal("speed_shop")
	_refresh()
	_screen.start()

func close_menu() -> void:
	visible = false
	GameSession.close_modal("speed_shop")

func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	if not _screen.back():
		close_menu()
	get_viewport().set_input_as_handled()

## The car on the lift, or null for a bike and once the car is gone.
func _car() -> CarVehicle:
	return _vehicle as CarVehicle if is_instance_valid(_vehicle) else null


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
	var on_page := _screen.open_page if _screen.in_page() else "" # a rebuilt page keeps its focus
	var at := _screen.focusable(on_page).find(get_viewport().gui_get_focus_owner()) if on_page != "" else 0
	var c: Dictionary = CrewCatalog.get_crew_def(_shop_id)
	var crew_name := str(c["crew_name"])
	var pledged_id: String = _garage.pledged_crew_id if _garage != null else ""
	var is_pledged: bool = (_garage != null and pledged_id == _shop_id)
	_screen.title.text = crew_name.to_upper()
	_screen.title.font_size = clampi(int(352.0 / maxf(4.0, crew_name.length() * 0.60)), 30, 84)
	_screen.title.buzz = crew_name.length() - 2
	_screen.set_page_text("crew", crew_name, "Good at: %s." % str(c["specialty_label"]))
	_crew_lbl.text = "This is your crew. Everything here is 20% off, and their part goes to Stage 3." if is_pledged else ("You ride with a rival crew. Signing here means leaving them." if pledged_id != "" else "Sign with them and everything here is 20% off, and their part goes to Stage 3.")
	_sign_btn.disabled = is_pledged
	_sign_btn.text = "Signed with %s" % crew_name if is_pledged else "Sign with %s" % crew_name

	if is_instance_valid(_vehicle):
		var hp_val := float(_vehicle.get("hp")) if _vehicle.get("hp") != null else 1000.0
		var max_hp := float(_vehicle.get("max_hp")) if _vehicle.get("max_hp") != null else 1000.0
		_screen.set_page_text("car", str(_vehicle.get("display_name")), VehicleNames.line(str(_vehicle.get("model_id"))) if VehicleNames.OF.has(str(_vehicle.get("model_id"))) else "On the lift.")
		(_facts["Body"] as Label).text = "%d%%" % int(round(100.0 * hp_val / maxf(1.0, max_hp)))
		(_facts["Your cash"] as Label).text = GameSession.format_money(GameSession.cash)

	_refresh_permanent_upgrades()
	_refresh_stages(c, is_pledged)
	_refresh_drift_parts()
	if on_page != "":
		if _screen.focusable(on_page).is_empty():
			var entry := _entries.get(on_page) as Button
			if entry != null and entry.is_visible_in_tree():
				entry.grab_focus()
			else:
				_screen.start()
		else:
			_screen.keep_focus(on_page, at)


func _refresh_stages(c: Dictionary, is_pledged: bool) -> void:
	_clear(_stage_box)
	if not is_instance_valid(_vehicle) or not _vehicle.has_method("get_mod_state"):
		return
	var st: Dictionary = _vehicle.call("get_mod_state") as Dictionary
	var stages: Dictionary = st.get("perf_stage", {}) as Dictionary
	for cat: String in PERF_PARTS:
		var cur := int(stages.get(cat, 0))
		var row := NeonUi.row(_stage_box, 66.0)
		var lbl := NeonUi.label(stage_label(cat), NeonUi.FACE_TEXT_BOLD, 21)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		NeonUi.stage_lamps(row, cur)
		var btn := _price_btn(row)
		if cur >= 3:
			btn.text = "Maxed"
			btn.disabled = true
			continue
		var next_s: int = cur + 1
		if next_s == 3 and not (is_pledged and str(c["specialty"]) == cat):
			btn.text = "Crew only"
			btn.tooltip_text = "Stage 3 is fitted by the crew that specializes in it, for its own members."
			btn.disabled = true
			continue
		btn.text = GameSession.format_money(int(round(float(STAGE_PRICES[next_s]) * _discount_mult())))
		if btn.pressed.connect(func() -> void: _on_upgrade_stage(cat, next_s, STAGE_PRICES[next_s])) != OK:
			push_warning("SpeedShopMenu: failed to connect upgrade button")


## A row with a name, what it does under it, and its price on the right.
func _offer_row(parent: Control, what: String, why: String, icon_path := "") -> Button:
	var row := NeonUi.row(parent, 74.0)
	if icon_path != "":
		var icon := TextureRect.new()
		icon.texture = load(icon_path) as Texture2D
		icon.custom_minimum_size = Vector2(58.0, 58.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	words.add_child(NeonUi.label(what, NeonUi.FACE_TEXT_BOLD, 21))
	NeonUi.para(words, why).add_theme_font_size_override("font_size", 17)
	return _price_btn(row)


func _price_btn(row: Control) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(118.0, 46.0)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(btn)
	return btn


static func _clear(box: Node) -> void:
	for ch in box.get_children():
		box.remove_child(ch)
		ch.queue_free()


func _refresh_permanent_upgrades() -> void:
	_clear(_perm_box)
	if _garage == null:
		return
	for u: Dictionary in GarageModule.PERMANENT_UPGRADES:
		var uid: String = str(u["id"])
		var price: int = int(round(float(int(u["cost"])) * _discount_mult()))
		var btn := _offer_row(_perm_box, str(u["name"]), str(u["desc"]).replace("[Shift]", "[%s]" % InputManager.action_label("sprint")))
		if _garage.has_upgrade(uid):
			btn.text = "Yours"
			btn.disabled = true
		else:
			btn.text = GameSession.format_money(price)
			btn.disabled = not GameSession.can_afford(price)
			if btn.pressed.connect(func() -> void:
				if _garage != null and _garage.buy_permanent_upgrade(uid, price):
					_refresh()
			) != OK:
				push_warning("SpeedShopMenu: failed to connect permanent upgrade button")


## For what the car already wears: say so and take no money.
func _has_it(already: bool) -> bool:
	if already:
		GameSession.notify("It already has that.", 2.0, "info")
	return already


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


func _refresh_drift_parts() -> void:
	_clear(_drift_box)
	var car := _car()
	_drift_entry.visible = car != null and drift_offer(_shop_id, car.model_id)
	if not _drift_entry.visible:
		return
	for pid: String in CarSpecAndModHelper.DRIFT_PARTS:
		var part: Dictionary = CarSpecAndModHelper.DRIFT_PARTS[pid]
		var price: int = int(round(float(int(part["price"])) * _discount_mult()))
		var btn := _offer_row(_drift_box, str(part["name"]), str(part["desc"]), drift_icon_path(pid))
		var fitted: bool = car.drift_parts.get(pid, false) == true
		btn.text = "Take off" if fitted else GameSession.format_money(price)
		btn.disabled = not fitted and not GameSession.can_afford(price)
		if btn.pressed.connect(func() -> void: _on_drift_part(pid, not fitted, int(part["price"]))) != OK:
			push_warning("SpeedShopMenu: failed to connect drift part button")


func _on_drift_part(pid: String, fit: bool, base_cost: int) -> void:
	var car := _car()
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
	if not bool(_vehicle.get("wrecked")) and float(_vehicle.get("hp")) >= float(_vehicle.get("max_hp")) - 0.5 and _vehicle.get("_damage") == null:
		GameSession.notify("Not a scratch on it.", 2.0, "info")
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
	if _vehicle.has_meta(&"embedded_bike_wheels"):
		GameSession.notify("This bike keeps its original wheels.", 2.2)
		return
	var sel := _rim_opt.selected
	var glb := str(_rim_opt.get_item_metadata(sel)) if sel >= 0 else ""
	var cost := 0 if glb == "" else 400
	if _has_it(cost > 0 and glb == str(_vehicle.get("wheel_pack_glb"))):
		return
	if cost == 0 or _try_spend(cost):
		_vehicle.call("apply_mod_state", {"wheel_pack_glb": glb, "wheel_pack_id": _rim_opt.get_item_text(sel)})
		GameSession.notify("Fitted %s!" % _rim_opt.get_item_text(sel), 2.2)
		_refresh()

func _on_set_paint(hex_val: int) -> void:
	if not is_instance_valid(_vehicle) or not _vehicle.has_method("apply_mod_state"):
		return
	if _has_it(bool(_vehicle.get("custom_painted")) and int(_vehicle.get("paint_hex")) == hex_val):
		return
	if _try_spend(300):
		_vehicle.call("apply_mod_state", {"paint_hex": hex_val, "apply_paint": true})
		GameSession.notify("Custom paint applied!", 2.0)
		_refresh()

func _on_set_underglow(col: Color) -> void:
	if not is_instance_valid(_vehicle) or not _vehicle.has_method("apply_mod_state"):
		return
	var cost := 0 if col.a <= 0.05 else 650
	if _has_it(cost > 0 and col.is_equal_approx(_vehicle.get("underglow_color") as Color)):
		return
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
