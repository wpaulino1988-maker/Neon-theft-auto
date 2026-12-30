class_name IslandMap
extends Control
## The island from above at night: a painted chart of coast, hills and houses, with the game's
## own roads drawn over it as lit streets, and its districts and places by name. The pause menu
## shows a corner of it, the world map all of it. The picture is loaded while a map is on the
## screen and let go when the last one closes.

const PICTURE := "res://core/ui/map/island_map.webp"
const ICONS := "res://core/ui/map/place_icons.webp"
const SPAN_M := 2400.0
enum Pic { BANK, PARKING, SPEED_SHOP, STORE, FOOD, CLUB, POLICE, GUNS, WAREHOUSE, MARINA, PARK, HOUSE, LOOKOUT, PLANE, GAS, PIT, WASH, LIQUOR, PAWN, RACE, SIGHT, YOU, WAYPOINT, PLAIN }
## Which picture a place gets, by the first word of its id or name that fits.
const BY_WORD := [
	["bank", Pic.BANK], ["garage", Pic.PARKING], ["parking", Pic.PARKING], ["speed shop", Pic.SPEED_SHOP], ["speed_shop", Pic.SPEED_SHOP],
	["armory", Pic.GUNS], ["gun", Pic.GUNS], ["police", Pic.POLICE], ["precinct", Pic.POLICE], ["diner", Pic.FOOD], ["lounge", Pic.CLUB], ["club", Pic.CLUB],
	["warehouse", Pic.WAREHOUSE], ["gas", Pic.GAS], ["fuel", Pic.GAS], ["marina", Pic.MARINA], ["dock", Pic.MARINA], ["villa", Pic.HOUSE], ["safehouse", Pic.HOUSE], ["hangar", Pic.PLANE], ["airfield", Pic.PLANE],
	["motorsport", Pic.RACE], ["wash", Pic.WASH], ["foam", Pic.WASH], ["liquor", Pic.LIQUOR], ["pawn", Pic.PAWN], ["pit stop", Pic.PIT], ["repair", Pic.PIT], ["service", Pic.PIT],
	["wine", Pic.LIQUOR], ["stop_pit", Pic.PIT], ["stop_store", Pic.STORE], ["boat_shop", Pic.MARINA],
	["market", Pic.STORE], ["quickstop", Pic.STORE], ["park", Pic.PARK], ["overlook", Pic.LOOKOUT], ["skywalk", Pic.LOOKOUT],
]
## The legend, and the order in which places get their names when there isn't room for all.
const LEGEND := [
	[Pic.SPEED_SHOP, "Speed shop"], [Pic.GUNS, "Guns"], [Pic.GAS, "Gas"], [Pic.PIT, "Repairs"], [Pic.WASH, "Car wash"], [Pic.POLICE, "Police"],
	[Pic.BANK, "Bank"], [Pic.PAWN, "Pawn shop"], [Pic.LIQUOR, "Liquor"], [Pic.RACE, "Race track"], [Pic.HOUSE, "Safehouse"], [Pic.SIGHT, "Worth the drive"],
]

var center := Vector2.ZERO ## world metres in the middle of the control
var metres := 2400.0 ## how many metres fit in the control's height
var names := true
var hover := Vector2(-1, -1)

var _pic: Texture2D
var _icons: Texture2D
var _t := 0.0


func _init() -> void:
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if is_visible_in_tree():
			_pic = load(PICTURE) as Texture2D if ResourceLoader.exists(PICTURE) else null
			_icons = load(ICONS) as Texture2D if ResourceLoader.exists(ICONS) else null
			queue_redraw()
		else:
			_pic = null
			_icons = null


## The ring around the player breathes. Everything is redrawn for it, ten times a second.
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	if int(_t * 10.0) != int((_t - delta) * 10.0):
		queue_redraw()


func px_per_m() -> float:
	return maxf(size.y, 1.0) / metres


func to_screen(x: float, z: float) -> Vector2:
	return size * 0.5 + (Vector2(x, z) - center) * px_per_m()


func to_world(at: Vector2) -> Vector2:
	return center + (at - size * 0.5) / px_per_m()


static func pic_of(poi: Dictionary) -> int:
	var words := (str(poi.get("id", "")) + " " + str(poi.get("name", ""))).to_lower()
	for pair: Array in BY_WORD:
		if words.contains(str(pair[0])):
			return int(pair[1])
	return Pic.SIGHT


static func icon_region(pic: int) -> Rect2:
	return Rect2(float(pic % 8) * 128.0, float(pic >> 3) * 128.0, 128.0, 128.0)


## A place's own colour, never too dark to read on the chart.
static func readable(c: Color) -> Color:
	return Color.from_hsv(c.h, minf(c.s, 0.62), maxf(c.v, 0.94))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), NeonUi.INK)
	var k := px_per_m()
	if _pic != null:
		var half := SPAN_M * 0.5
		draw_texture_rect(_pic, Rect2(to_screen(-half, -half), Vector2.ONE * SPAN_M * k), false)
	_draw_roads(k)
	var spots := _places_in_view()
	var big := clampf(15.0 + 15.0 * k, 17.0, 30.0)
	var taken: Array[Rect2] = []
	for s: Array in spots:
		taken.append(Rect2((s[0] as Vector2) - Vector2.ONE * big * 0.62, Vector2.ONE * big * 1.24))
	_draw_places(spots, big)
	_draw_district_names(k, taken)
	_draw_place_names(k, spots, big, taken)
	if GameSession.has_waypoint:
		var w := to_screen(GameSession.waypoint_pos.x, GameSession.waypoint_pos.z)
		draw_circle(w, 3.5, NeonUi.SODIUM)
		_stamp(Pic.WAYPOINT, w - Vector2(0, 20), 40.0, NeonUi.SODIUM)
	_draw_player()


static func _road_lines(lanes: Array[Dictionary]) -> Array[PackedVector3Array]:
	# RoadSpline3D registers opposite offsets in reverse sample order.
	var reverse := {}
	for lane in lanes:
		var id := str(lane.get("id", ""))
		if id.ends_with("_rev"):
			reverse[id.trim_suffix("_rev")] = lane.get("points", PackedVector3Array())
	var lines: Array[PackedVector3Array] = []
	for lane in lanes:
		var id := str(lane.get("id", ""))
		if not id.ends_with("_fwd"):
			continue
		var points: PackedVector3Array = lane.get("points", PackedVector3Array())
		if points.size() < 2:
			continue
		var other: PackedVector3Array = reverse.get(id.trim_suffix("_fwd"), PackedVector3Array())
		if other.size() == points.size():
			points = points.duplicate()
			for i in points.size():
				points[i] = points[i].lerp(other[-1 - i], 0.5)
		lines.append(points)
	return lines


func _draw_roads(k: float) -> void:
	var lit := NeonUi.CYAN
	var roads := _road_lines(WorldRegistry.road_lanes)
	for wide: bool in [true, false]:
		for pts3 in roads:
			var line := PackedVector2Array()
			line.resize(pts3.size())
			for i in pts3.size():
				line[i] = to_screen(pts3[i].x, pts3[i].z)
			if wide:
				draw_polyline(line, Color(lit, 0.13), maxf(7.0, 26.0 * k), true)
			else:
				draw_polyline(line, Color(lit.darkened(0.05), 0.88), maxf(1.8, 7.0 * k), true)


## District names sit over their streets, moved up or down until they are clear of the places.
func _draw_district_names(k: float, taken: Array[Rect2]) -> void:
	if not names:
		return
	var f := NeonUi.font(NeonUi.FACE_SHOUT)
	var px := int(clampf(33.0 * k, 17.0, 40.0))
	for d: Dictionary in WorldRegistry.districts:
		var c: Vector3 = d.get("center", Vector3.ZERO)
		var words := str(d.get("name", "")).to_upper().split(" & ")
		var at := to_screen(c.x, c.z)
		var lines: Array = []
		var wide := 0.0
		for i in words.size():
			var s := words[i] + (" &" if i < words.size() - 1 else "")
			var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			lines.append([s, w])
			wide = maxf(wide, w)
		var tall := px * 1.05 * lines.size()
		var best := Rect2()
		var least := INF
		for step in [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, -6, 6]:
			var r := Rect2(at + Vector2(-wide * 0.5, -tall * 0.5 + step * px * 0.8), Vector2(wide, tall)).grow(3.0)
			var hit := absf(step) * 2.0
			for t: Rect2 in taken:
				if t.intersects(r):
					hit += t.intersection(r).get_area()
			if hit < least:
				least = hit
				best = r
		taken.append(best)
		for i in lines.size():
			var p := Vector2(best.get_center().x - float(lines[i][1]) * 0.5, best.position.y + 3.0 + px * (0.88 + 1.05 * i))
			draw_string_outline(f, p, str(lines[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, px, 10, Color(NeonUi.INK, 0.80))
			draw_string(f, p, str(lines[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, px, NeonUi.PAPER)


func _places_in_view() -> Array:
	var spots: Array = []
	var nearest := 18.0
	var hovered := -1
	for poi: Dictionary in WorldRegistry.pois:
		var c: Vector3 = poi.get("pos", Vector3.ZERO)
		var at := to_screen(c.x, c.z)
		if Rect2(Vector2.ZERO, size).grow(-4.0).has_point(at):
			spots.append([at, pic_of(poi), readable(poi.get("color", Color.WHITE) as Color), str(poi.get("name", "")), false])
			var distance := hover.distance_to(at)
			if distance < nearest:
				nearest = distance
				hovered = spots.size() - 1
	if hovered >= 0:
		spots[hovered][4] = true
	spots.sort_custom(func(a: Array, b: Array) -> bool:
		if a[4] != b[4]:
			return bool(a[4])
		return _rank(int(a[1])) < _rank(int(b[1])))
	return spots


## Keep the map position fixed and shrink nearby disks on the full chart.
func _place_radius(index: int, spots: Array, big: float) -> float:
	var radius := big * 0.66
	if not names:
		return radius
	var at: Vector2 = spots[index][0]
	for other_index in spots.size():
		if index == other_index:
			continue
		var other: Vector2 = spots[other_index][0]
		radius = minf(radius, maxf(4.0, at.distance_to(other) * 0.5 - 1.0))
	return radius


func _draw_places(spots: Array, big: float) -> void:
	for i in spots.size():
		var s: Array = spots[i]
		var at: Vector2 = s[0]
		var radius := _place_radius(i, spots, big)
		draw_circle(at, radius, Color(NeonUi.PANEL, 0.96))
		draw_arc(at, radius, 0.0, TAU, 24, Color(s[2] as Color, 0.55), 1.2, true)
		_stamp(int(s[1]), at, minf(big * 0.86, radius * 1.65), s[2] as Color)


## The place nearest the pointer has its name; the others only where the name has room.
func _draw_place_names(k: float, spots: Array, big: float, taken: Array[Rect2]) -> void:
	if not names:
		return
	var f := NeonUi.font(NeonUi.FACE_TEXT_BOLD)
	var px := int(clampf(17.0 * k + 6.0, 15.0, 20.0))
	for s: Array in spots:
		var w := f.get_string_size(str(s[3]), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var at: Vector2 = s[0]
		var gap := big * 0.66 + 6.0
		for off: Vector2 in [Vector2(gap, px * 0.36), Vector2(-gap - w, px * 0.36), Vector2(-w * 0.5, gap + px * 0.8), Vector2(-w * 0.5, -gap - px * 0.2)]:
			var r := Rect2(at + off - Vector2(2, px * 0.9), Vector2(w + 4, px * 1.2))
			var free := Rect2(Vector2.ZERO, size).encloses(r)
			for t: Rect2 in taken:
				if t.intersects(r):
					free = false
					break
			if free or bool(s[4]):
				draw_string_outline(f, at + off, str(s[3]), HORIZONTAL_ALIGNMENT_LEFT, -1, px, 7, Color(NeonUi.INK, 0.9))
				draw_string(f, at + off, str(s[3]), HORIZONTAL_ALIGNMENT_LEFT, -1, px, (s[2] as Color).lerp(NeonUi.PAPER, 0.45))
				taken.append(r)
				break


static func _rank(pic: int) -> int:
	for i in LEGEND.size():
		if int((LEGEND[i] as Array)[0]) == pic:
			return i
	return -1 # the one-of-a-kind places first


func _draw_player() -> void:
	var pawn := GameSession.active_pawn
	if not is_instance_valid(pawn):
		return
	var at := to_screen(pawn.global_position.x, pawn.global_position.z)
	var beat := fmod(_t * 0.7, 1.0)
	draw_circle(at, 17.0, Color(NeonUi.CYAN, 0.20))
	draw_arc(at, 12.0 + beat * 22.0, 0.0, TAU, 40, Color(NeonUi.CYAN, 0.75 * (1.0 - beat)), 2.5, true)
	var fwd := -pawn.global_transform.basis.z
	draw_set_transform(at, Vector2(0, -1).angle_to(Vector2(fwd.x, fwd.z)))
	_stamp(Pic.YOU, Vector2(0, 0), 34.0, Color(NeonUi.INK, 0.9))
	_stamp(Pic.YOU, Vector2(0, 0), 26.0, NeonUi.PAPER)
	draw_set_transform(Vector2.ZERO)


func _stamp(pic: int, at: Vector2, px: float, color: Color) -> void:
	if _icons != null:
		draw_texture_rect_region(_icons, Rect2(at - Vector2.ONE * px * 0.5, Vector2.ONE * px), icon_region(pic), color)
	else:
		draw_circle(at, px * 0.35, color)
