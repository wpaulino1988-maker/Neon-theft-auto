extends Node
## Headless check that the centre HUD pieces never draw over each other (Will's demo note:
## pop-up text drawn over the delivery card and its arrow). In the UI sizes the game uses
## (16:9, 16:10, 4:3 and ultrawide; canvas_items stretch keeps the width at least 1600), it
## shows everything at once: radio tuner, delivery card, a long message, conversation or
## voice prompt, DJ subtitle, a walker's line, the interaction prompt and the recovery bar,
## plus the side panels, and checks no two visible rectangles overlap.
## Failures print "Assertion failed: ...".

const SIZES: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080),
	Vector2i(1600, 1000), Vector2i(1600, 1200), Vector2i(2100, 900),
]

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	for size in SIZES:
		for convo: bool in [false, true]:
			await _one(size, convo)
	print("PASS hud_layout_audit: %d checks" % _checks if _failures == 0 else "FAIL hud_layout_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _one(size: Vector2i, convo: bool) -> void:
	var vp := SubViewport.new()
	vp.size = size
	vp.disable_3d = true
	add_child(vp)
	var hud := CoreHUD.new()
	vp.add_child(hud)
	var voice := VoiceHud.new()
	voice.force_build_for_test = true
	vp.add_child(voice)
	var radio := RadioHud.new()
	radio.force_build_for_test = true
	vp.add_child(radio)
	await get_tree().process_frame
	hud._obj_panel.visible = true
	hud._obj_title_label.text = "DELIVER: Hot cargo to the Harbor Freight Warehouse"
	hud._obj_meta_label.text = "812 m   |   02:41"
	hud._compass_label.text = "<<<   LEFT"
	GameSession.notify("A witness called the police. Lose them before more units arrive, or pay the fine at the precinct desk.", 5.0, "warn")
	hud._on_prompt("[E] Talk to the Diner Server")
	radio.show_tuner("Neon FM", "DJ Vex", "Midnight Drive")
	radio.show_dj_line("DJ Vex", "That was Midnight Drive, and the cops are busy Downtown tonight, so drive careful out there.")
	if convo:
		voice.show_dialogue("Diner Server", 3, 4, "What can I get you, hon? The pie is fresh tonight.")
	else:
		voice.set_proximity_prompt("Diner Server")
	voice.show_bark("Passer-by", "Hey, watch it! That's a sidewalk, not a racetrack!", "npc_3d", 4.0)
	# The demo's goals panel, top left, at its widest line.
	var demo := DemoDirector.new()
	vp.add_child(demo)
	demo._build_ui()
	demo.done = [true, false, false]
	demo._goals_label.text = demo.goals_text()
	await get_tree().process_frame
	await get_tree().process_frame
	var pieces: Array[Control] = []
	for n in get_tree().get_nodes_in_group(HudStack.GROUP_TOP) + get_tree().get_nodes_in_group(HudStack.GROUP_BOTTOM):
		var c := n as Control
		if c != null and c.is_visible_in_tree() and vp.is_ancestor_of(c):
			pieces.append(c)
	# Side panels (cash and clock, police bar, vehicle, radar) must stay clear of the centre too.
	for side: Control in hud.find_children("*", "PanelContainer", true, false):
		if side.is_visible_in_tree() and not side.is_in_group(HudStack.GROUP_TOP) and not side.is_in_group(HudStack.GROUP_BOTTOM) and side.get_parent() == hud.get_child(0):
			pieces.append(side)
	var goals := demo.find_child("DemoGoals", true, false) as Control
	_check(goals != null and goals.is_visible_in_tree(), "%s: the demo's goals are on the screen" % size)
	var voice_on := 0
	for v in voice.find_children("*", "Control", true, false):
		voice_on += int((v as Control).is_visible_in_tree() and (v is Label or v is RichTextLabel) and not str(v.get("text")).is_empty())
	_check(voice_on >= (2 if convo else 1), "%s: the voice panel shows its words (%d)" % [size, voice_on])
	if goals != null and goals.is_visible_in_tree():
		pieces.append(goals)
	var overlaps: Array[String] = []
	var off_screen: Array[String] = []
	var screen := Rect2(Vector2.ZERO, Vector2(size))
	for i in pieces.size():
		var a := pieces[i].get_global_rect()
		if not screen.encloses(a):
			off_screen.append("%s %s" % [pieces[i].name, a])
		for j in range(i + 1, pieces.size()):
			var b := pieces[j].get_global_rect()
			if a.grow(-0.5).intersects(b.grow(-0.5)):
				overlaps.append("%s %s / %s %s" % [pieces[i].name, a, pieces[j].name, b])
	var names: Array[String] = []
	for c in pieces:
		names.append(String(c.name) + str(c.get_global_rect()))
	print("hud ", size, " ", ", ".join(names))
	_check(pieces.size() >= 8, "%s: the HUD pieces were shown (%d)" % [size, pieces.size()])
	_check(overlaps.is_empty() and off_screen.is_empty(), "%s%s: nothing on the HUD covers anything else (%s) and all is on screen (%s)" % [size, " in a conversation" if convo else "", "; ".join(overlaps), "; ".join(off_screen)])
	vp.queue_free()
	await get_tree().process_frame
