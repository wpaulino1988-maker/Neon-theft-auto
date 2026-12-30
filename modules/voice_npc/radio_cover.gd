extends Control
## Static vector sleeves. A reveal tween can modulate this Control without
## rebuilding the geometry every frame.
const INK := Color("090d20")
const GOLD := Color("fff2ae")
const SKY := Color("211939")
var _index := 0
var _accent := Color("ff669c")

func configure(index: int, accent: Color) -> void:
	_index = clampi(index, 0, 8)
	_accent = accent
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()

func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	draw_set_transform(Vector2.ZERO, 0.0, size / Vector2(510, 290))
	_wash(0, 290, SKY, _accent.darkened(0.15))
	for i in range(61):
		draw_circle(Vector2((i * 137) % 510, (i * i * 13) % 173), 0.5 + (i % 3) * 0.3, Color.WHITE * 0.7)
	match _index:
		0:
			_sun(Vector2(304, 126), 99)
			_city(87, 15, SKY)
			_city(135, 25, INK)
		1:
			_city(145, 20, SKY)
			_microphone()
		2:
			_voltage()
		3:
			_sun(Vector2(317, 114), 79)
			_desert()
		4:
			_sun(Vector2(209, 121), 84)
			_ocean(209)
			_palm(Vector2(395, 69), 1.0)
			_palm(Vector2(74, 118), 0.64)
		5:
			_speakers()
		6:
			_record()
		7:
			_signal(true)
		8:
			_signal(false)
	_wash(145, 252, Color(INK, 0.0), INK)
	draw_rect(Rect2(0, 252, 510, 38), INK)

func _wash(top: float, bottom: float, upper: Color, lower: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(510, top), Vector2(510, bottom), Vector2(0, bottom)]),
		PackedColorArray([upper, upper, lower, lower]))

func _sun(center: Vector2, radius: float) -> void:
	draw_circle(center, radius, GOLD, true, -1, true)
	for i in range(8):
		var dy := float(i) * radius / 9.0
		var half_width := sqrt(radius * radius - dy * dy)
		draw_line(center + Vector2(-half_width, dy), center + Vector2(half_width, dy), SKY.lerp(_accent, 0.46), 1.5 + i * 0.8)

func _city(horizon: float, spacing: int, shade: Color) -> void:
	for i in range(ceili(510.0 / spacing)):
		var x := i * spacing
		var y := horizon + (i * i * 17 + i * 11 + spacing) % 69
		draw_rect(Rect2(x, y, spacing + 1, 290 - y), shade)
		if i % 4 == 2:
			draw_rect(Rect2(x + 4, y - 8, spacing - 8, 9), shade)
			draw_line(Vector2(x + 7, y), Vector2(x + 7, y - 25), shade, 2)
			draw_circle(Vector2(x + 7, y - 25), 1.5, _accent)
		for j in range(12):
			if (i * 5 + j * j + j) % 7 < 4:
				draw_rect(Rect2(x + 4 + j % 2 * 6, y + 5 + floori(j * 0.5) * 8, 3, 3), _accent.darkened(0.23))

func _microphone() -> void:
	var center := Vector2(255, 105)
	draw_circle(center, 94, Color(INK, 0.72))
	for side: int in [-1, 1]:
		for i in range(17):
			var x := 255 + side * (83 + i * 10)
			var h := 5 + i * i * 7 % 43
			draw_line(Vector2(x, 105 - h), Vector2(x, 105 + h), _accent, 4)
		draw_line(center + Vector2(side * 55, -4), center + Vector2(side * 55, 16), GOLD, 6)
	draw_arc(center + Vector2(0, 16), 55, 0, PI, 48, GOLD, 6, true)
	draw_line(Vector2(255, 174), Vector2(255, 214), GOLD, 7)
	for y: int in [74, 119]:
		draw_circle(Vector2(255, y), 36, _accent)
	draw_rect(Rect2(219, 74, 72, 46), _accent)
	for i in range(6):
		draw_rect(Rect2(231, 65 + i * 11, 48, 5), INK)

func _voltage() -> void:
	for i in range(17):
		var x := i * 39 - 25
		draw_line(Vector2(x, 0), Vector2(x - 157, 230), Color(_accent, 0.22), 3 + i % 4)
	draw_circle(Vector2(258, 125), 101, INK)
	draw_arc(Vector2(258, 125), 93, 0.2, TAU - 0.4, 96, _accent, 2, true)
	var bolt := PackedVector2Array([Vector2(278, 18), Vector2(341, 18), Vector2(276, 102), Vector2(327, 102), Vector2(189, 225), Vector2(232, 136), Vector2(180, 136)])
	draw_colored_polygon(bolt, _accent)
	draw_line(Vector2(278, 18), Vector2(180, 136), GOLD, 4, true)

func _desert() -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(0, 150), Vector2(65, 126), Vector2(83, 83), Vector2(143, 83), Vector2(161, 153), Vector2(277, 166), Vector2(381, 133), Vector2(403, 92), Vector2(446, 92), Vector2(474, 146), Vector2(510, 148), Vector2(510, 290), Vector2(0, 290)]), SKY)
	draw_colored_polygon(PackedVector2Array([Vector2(259, 159), Vector2(270, 159), Vector2(505, 290), Vector2(36, 290)]), INK)
	for i in range(5):
		draw_rect(Rect2(262 - i, 164 + i * i * 4, 3 + i, 2 + i * 2), GOLD)
	for x: int in [62, 358, 449]:
		var y := 77 + x % 52
		draw_rect(Rect2(x, y, 10, 125), INK)
		for side: int in [-1, 1]:
			var arm := Vector2(x + 5 + side * 21, y + 40 + side * 9)
			draw_line(arm, arm - Vector2(side * 21, 0), INK, 8)
			draw_line(arm + Vector2(0, 4), arm - Vector2(0, 26), INK, 8)

func _ocean(reflection: float) -> void:
	_wash(147, 290, _accent, INK)
	for i in range(47):
		draw_rect(Rect2(reflection - 44 + i * 37 % 66, 147 + i * 2, 11 + i * 23 % 48, 1.5), GOLD)

func _palm(crown: Vector2, scale_factor: float) -> void:
	draw_line(crown, crown + Vector2(31, 196) * scale_factor, INK, 12 * scale_factor)
	for i in range(8):
		var direction := Vector2.from_angle(-PI + i * PI / 7)
		var leaf := PackedVector2Array([crown])
		for j in range(1, 13):
			var t := j / 12.0
			leaf.append(crown + (direction * t * 111 + Vector2(0, 70 * t * t - sin(PI * t) * 15)) * scale_factor)
		for j in range(11, 0, -1):
			var t := j / 12.0
			leaf.append(crown + (direction * t * 111 + Vector2(0, 70 * t * t + sin(PI * t) * (3 + 10 * (j % 2)))) * scale_factor)
		draw_colored_polygon(leaf, INK)

func _speakers() -> void:
	for i in range(3):
		draw_line(Vector2(0, 146 + 21 * i), Vector2(510, 37 + 21 * i), [Color("fc695d"), GOLD, _accent][i], 17)
	for x: int in [129, 381, 255]:
		var y := 108 if x == 255 else 135
		draw_rect(Rect2(x - 63, y - 86, 126, 220), INK)
		draw_rect(Rect2(x - 57, y - 80, 114, 208), SKY)
		for offset: int in [-49, 33]:
			var center := Vector2(x, y + offset)
			var radius := 25 if offset < 0 else 50
			draw_circle(center, radius, INK)
			draw_arc(center, radius - 4, 0, TAU, 64, _accent, 2, true)
			draw_circle(center, radius * 0.4, _accent.darkened(0.35))

func _record() -> void:
	var center := Vector2(262, 140)
	draw_circle(center, 126, INK)
	for i in range(16):
		draw_arc(center, 48 + i * 5, 0, TAU, 100, Color(_accent, 0.25), 1, true)
	for angle: float in [-1.2, 1.94]:
		draw_arc(center, 84, angle, angle + 0.45, 48, Color(GOLD, 0.16), 72)
	draw_circle(center, 43, _accent)
	draw_circle(center, 6, INK)
	draw_polyline(PackedVector2Array([Vector2(427, 46), Vector2(414, 132), Vector2(363, 166)]), GOLD, 8, true)
	draw_circle(Vector2(427, 46), 17, INK)

func _signal(active: bool) -> void:
	var center := Vector2(255, 115)
	for i in range(6):
		draw_arc(center, 84 + i * 27, 0, TAU, 100, Color(_accent, 0.6 - i * 0.09), 3, true)
	draw_circle(center, 71, INK)
	if active:
		draw_colored_polygon(PackedVector2Array([Vector2(234, 78), Vector2(295, 115), Vector2(234, 152)]), _accent)
	else:
		draw_arc(center, 37, -1.1, 4.24, 60, _accent, 7, true)
		draw_line(center, center - Vector2(0, 46), _accent, 7)
