@tool
extends RefCounted
## Facade palettes, coping, trim and shop awnings for BuildingArchitect.

static func _harmonize_facade_tint(style: String, tint: Color, h_idx: int) -> Color:
	match style:
		"glass":
			var glass_pal: Array[Color] = [
				Color(0.54, 0.78, 0.94), # smoked sky blue
				Color(0.86, 0.72, 0.54), # warm bronze-amber curtain wall
				Color(0.52, 0.76, 0.72), # deep emerald-slate glazing
				Color(0.74, 0.83, 0.92), # crisp silver-blue low-E
				Color(0.48, 0.55, 0.66), # charcoal architectural glass
			]
			return tint.lerp(glass_pal[h_idx % glass_pal.size()], 0.62)
		"concrete":
			var conc_pal: Array[Color] = [
				Color(0.86, 0.80, 0.71), # warm limestone / travertine
				Color(0.78, 0.74, 0.68), # sand-washed precast
				Color(0.58, 0.62, 0.67), # cool slate concrete
				Color(0.74, 0.68, 0.61), # warm modernist taupe
			]
			return tint.lerp(conc_pal[h_idx % conc_pal.size()], 0.65)
		"brick":
			var brick_pal: Array[Color] = [
				Color(0.78, 0.42, 0.30), # sunlit terracotta
				Color(0.66, 0.33, 0.26), # classic russet red brick
				Color(0.79, 0.56, 0.38), # warm ochre clinker
				Color(0.48, 0.40, 0.37), # charcoal loft brick
			]
			return tint.lerp(brick_pal[h_idx % brick_pal.size()], 0.55)
		"stucco":
			var stucco_pal: Array[Color] = [
				Color(0.95, 0.91, 0.83), # warm cream ivory
				Color(0.92, 0.78, 0.69), # muted coastal terracotta blush
				Color(0.89, 0.85, 0.75), # sunlit sandstone
				Color(0.78, 0.86, 0.81), # soft coastal sage
			]
			return tint.lerp(stucco_pal[h_idx % stucco_pal.size()], 0.35)
		"industrial":
			var ind_pal: Array[Color] = [
				Color(0.76, 0.79, 0.82), # painted zinc-slate steel
				Color(0.78, 0.72, 0.64), # weathered industrial tan
				Color(0.64, 0.72, 0.80), # warehouse steel blue-grey
				Color(0.86, 0.84, 0.78), # light painted warehouse cream
			]
			return tint.lerp(ind_pal[h_idx % ind_pal.size()], 0.68)
	return tint

static func _trim_palette_for(style: String, facade_tint: Color, h_idx: int) -> Dictionary:
	match style:
		"glass":
			var is_bronze := (h_idx % 5) == 1
			return {
				"coping": Color(0.54, 0.47, 0.40) if is_bronze else Color(0.44, 0.48, 0.54),
				"podium": Color(0.68, 0.61, 0.52) if is_bronze else Color(0.58, 0.61, 0.66),
				"fin": Color(0.40, 0.36, 0.33) if is_bronze else Color(0.34, 0.38, 0.44),
				"canopy": Color(0.28, 0.26, 0.25) if is_bronze else Color(0.25, 0.28, 0.33),
				"deck": Color(0.24, 0.26, 0.29),
				"win_tint": facade_tint,
			}
		"stucco", "brick":
			return {
				"coping": Color(0.89, 0.84, 0.75), # sunlit limestone coping
				"podium": Color(0.84, 0.79, 0.70),
				"fin": facade_tint.darkened(0.16),
				"canopy": Color(0.30, 0.29, 0.28),
				"deck": Color(0.30, 0.29, 0.28),
				"win_tint": facade_tint.lerp(Color(0.64, 0.78, 0.90), 0.60),
			}
		"industrial":
			return {
				"coping": Color(0.52, 0.54, 0.56),
				"podium": Color(0.58, 0.56, 0.53),
				"fin": facade_tint.darkened(0.18),
				"canopy": Color(0.30, 0.32, 0.34),
				"deck": Color(0.27, 0.28, 0.30),
				"win_tint": Color(0.60, 0.72, 0.80),
			}
		_:
			return {
				"coping": facade_tint.lerp(Color(0.88, 0.84, 0.76), 0.55),
				"podium": facade_tint.lightened(0.08),
				"fin": facade_tint.darkened(0.15),
				"canopy": Color(0.28, 0.30, 0.33),
				"deck": Color(0.28, 0.29, 0.31),
				"win_tint": facade_tint.lerp(Color(0.62, 0.76, 0.89), 0.60),
			}

static func _coping_of(kind: int, wall: Color) -> Color:
	match kind:
		DistrictLook.DECO:
			return Color(0.78, 0.75, 0.69)
		DistrictLook.PALM:
			return Color(0.62, 0.27, 0.16)
		DistrictLook.TENEMENT:
			return Color(0.10, 0.085, 0.07)
		DistrictLook.LOFT:
			return Color(0.09, 0.09, 0.10)
		DistrictLook.HAVANA:
			return Color(0.56, 0.25, 0.15)
		DistrictLook.WAREHOUSE:
			return Color(0.30, 0.28, 0.25)
	return wall

## Round two's trim: only what the wall shader can't draw flat, and what CityBits doesn't hang there.
static func _add_look_trim(arch: BuildingArchitect, cx: int, cz: int, pos: Vector3, width: float, depth: float, height: float, turn: Basis,
		kind: int, f_seed: int, has_shops: bool, wall: Color, dressed: bool) -> void:
	var fl := BuildingArchitect.floors_of(kind, height, not has_shops)
	var stone := Color(wall * 1.06, BuildingArchitect.facade_code(DistrictLook.TRIM, 0, true))
	if kind == DistrictLook.LIMESTONE:
		arch._push_box(cx, cz, "facade", Transform3D(turn, pos + Vector3(0.0, fl.x - 0.14, 0.0)).scaled_local(Vector3(width + 0.6, 0.28, depth + 0.6)), stone)
		arch._push_box(cx, cz, "facade", Transform3D(turn, pos + Vector3(0.0, height - 1.02 - 2.0 * fl.y, 0.0)).scaled_local(Vector3(width + 0.4, 0.24, depth + 0.4)), stone)
	elif kind == DistrictLook.IRON and has_shops:
		arch._push_box(cx, cz, "facade", Transform3D(turn, pos + Vector3(0.0, fl.x - 0.12, 0.0)).scaled_local(Vector3(width + 0.56, 0.24, depth + 0.56)), stone)
	if dressed:
		return
	if has_shops and kind in [DistrictLook.TENEMENT, DistrictLook.IRON, DistrictLook.DECO, DistrictLook.PALM]:
		for face: int in 4:
			_add_awnings(arch, cx, cz, pos, width, depth, turn, face, f_seed, kind)
	if kind == DistrictLook.DECO: # eyebrows over the windows
		var plaster := Color(Color(0.94, 0.92, 0.88).srgb_to_linear(), BuildingArchitect.facade_code(DistrictLook.TRIM, 0, true))
		for i: int in int(fl.z):
			var y := fl.x + fl.y * float(i) + 0.95 + minf(1.45, fl.y - 1.3) + 0.17
			arch._push_box(cx, cz, "facade", Transform3D(turn, pos + Vector3(0.0, y, 0.0)).scaled_local(Vector3(width + 1.1, 0.14, depth + 1.1)), plaster)
		if has_shops:
			arch._push_box(cx, cz, "facade", Transform3D(turn, pos + Vector3(0.0, fl.x - 0.07, 0.0)).scaled_local(Vector3(width + 1.5, 0.14, depth + 1.5)), plaster)

## What stands out from a new front: the stone band over the shops, awnings, balconies and ledges.
## Ledges and balconies sit on floor lines, so none of them cuts a window.
static func _add_front_trim(arch: BuildingArchitect, cx: int, cz: int, pos: Vector3, width: float, depth: float, height: float, turn: Basis,
		kind: int, f_seed: int, has_shops: bool, band_col: Color) -> void:
	var fl := BuildingArchitect.floors_of(kind, height, not has_shops)
	if has_shops:
		var band := Transform3D(turn, pos + Vector3(0.0, 4.2, 0.0)).scaled_local(Vector3(width + 0.5, 0.26, depth + 0.5))
		arch._push_box(cx, cz, "concrete:trim", band, band_col)
		for face: int in 4:
			_add_awnings(arch, cx, cz, pos, width, depth, turn, face, f_seed)
	if kind == 2 and height >= 10.0 and height <= 28.0:
		for k: int in [1, 2, 3]:
			var y := pos.y + fl.x + float(k) * fl.y
			if k >= int(fl.z) or y >= pos.y + height - 2.0:
				break
			arch._push_box(cx, cz, "concrete:trim", Transform3D(turn, Vector3(pos.x, y, pos.z)).scaled_local(Vector3(width + 0.92, 0.28, depth + 0.92)), Color(0.93, 0.90, 0.84))
			arch._push_box(cx, cz, "glass:win", Transform3D(turn, Vector3(pos.x, y + 0.46, pos.z)).scaled_local(Vector3(width + 0.95, 0.52, depth + 0.95)), Color(0.60, 0.82, 0.92))
	elif kind < 2 and height >= 18.0:
		for i: int in 3:
			var k := roundf((13.5 + 14.0 * float(i) - fl.x) / fl.y)
			var y := fl.x + k * fl.y
			if y >= height - 5.0:
				break
			arch._push_box(cx, cz, "concrete:trim", Transform3D(turn, Vector3(pos.x, pos.y + y, pos.z)).scaled_local(Vector3(width + 0.52, 0.40, depth + 0.52)), band_col)

## A sloping cloth plate and its front flap over some of the open shops, in the same bucket as the wall.
static func _add_awnings(arch: BuildingArchitect, cx: int, cz: int, pos: Vector3, width: float, depth: float, turn: Basis, face: int, f_seed: int, kind := 0) -> void:
	const OUT := 1.2
	const DROP := 0.39
	var out_dir: Vector3 = [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT][face]
	var along := Vector3.UP.cross(out_dir)
	var wide := width if face < 2 else depth
	var to_wall := (depth if face < 2 else width) * 0.5
	var row := BuildingArchitect.shop_row(wide, kind)
	var slope := (out_dir * OUT - Vector3.UP * DROP).normalized()
	for bay: int in int(row.x):
		var shop := BuildingArchitect.shop_at(f_seed, face, bay, int(row.x), kind)
		if not shop["awning"]:
			continue
		var c: Color = BuildingArchitect._shop_paints()[shop["board"]].srgb_to_linear()
		c.a = BuildingArchitect.facade_code(BuildingArchitect.FACADE_AWNING, int(shop["id"]) % 64, false)
		var at := along * (-wide * 0.5 + 0.6 + row.y * (float(bay) + 0.5)) + out_dir * to_wall
		var cloth := row.y - 0.5
		var plate := Transform3D(Basis(along, slope.cross(along), slope), at + out_dir * OUT * 0.5 + Vector3.UP * (3.02 - DROP * 0.5))
		var flap := Transform3D(Basis(along, Vector3.UP, out_dir), at + out_dir * (OUT - 0.01) + Vector3.UP * (3.02 - DROP - 0.09))
		var home := Transform3D(turn, pos)
		arch._push_box(cx, cz, "facade", (home * plate).scaled_local(Vector3(cloth, 0.03, Vector2(OUT, DROP).length())), c)
		arch._push_box(cx, cz, "facade", (home * flap).scaled_local(Vector3(cloth, 0.20, 0.025)), c)
