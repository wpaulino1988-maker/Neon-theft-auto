class_name DistrictLook
extends RefCounted
## How each area is built: which wall a building gets, how tall its street level is, its window rhythm,
## its colours by day and its light lines at night. One table for the wall shader (facade.gdshaderinc),
## the builder (BuildingArchitect) and the pieces that stand out from the walls (CityBits).
## Will, 2026-12-23: "think palm beach and south beach with Manhattan as the main urban area".
## An area that isn't here yet keeps the fronts of round one.

## Wall kinds, 4 bits in BuildingArchitect.facade_code. The first five are round one's.
const CONCRETE := 0
const BRICK := 1
const STUCCO := 2
const SHED := 3
const CLOTH := 4
const DECO := 5 # South Beach: smooth pastel plaster, stripes, neon
const PALM := 6 # Palm Beach: cream plaster, arches, shutters
const PODIUM := 7 # polished stone foot of the glass towers
const LIMESTONE := 8 # Downtown: pale stone towers of the 1920s and 30s
const IRON := 9 # Midtown: painted cast iron and big windows
const TENEMENT := 10 # Midtown: brick with stone sills
const TRIM := 11 # bands, ledges and copings: plain stone or plaster, nothing drawn on it
const LOFT := 12 # Neon strip: dark brick, big steel windows, both sides painted from the ground to the roof
const HAVANA := 13 # Old Town: warm plaster, tall shuttered doors, painted signs
const WAREHOUSE := 14 # Harbor: brick with arched windows, loading doors and faded adverts
const RANCH := 15 # Suburbs: low plaster houses of the 1960s

const KINDS := {
	&"downtown": {"concrete": LIMESTONE, "glass": PODIUM},
	&"midtown": {"concrete": IRON, "brick": TENEMENT},
	&"marina": {"stucco": DECO},
	&"estates": {"stucco": PALM},
	&"neon": {"brick": LOFT, "glass": PODIUM},
	&"civic": {"stucco": HAVANA},
	&"industrial": {"industrial": WAREHOUSE},
	&"suburbs": {"stucco": RANCH, "brick": RANCH},
}

## Metres: height of the street level, narrowest shop, one storey, window to window.
const FORM: Array[Vector4] = [
	Vector4(4.3, 4.4, 3.6, 3.1), Vector4(4.3, 4.4, 3.5, 2.6), Vector4(4.3, 4.4, 3.3, 3.6), Vector4(0.0, 5.2, 9.0, 5.2),
	Vector4(0.0, 1.0, 1.0, 1.0), Vector4(4.3, 2.9, 3.3, 3.2), Vector4(4.2, 4.2, 3.2, 2.9), Vector4(7.0, 5.0, 3.6, 2.1),
	Vector4(7.0, 5.0, 3.6, 2.1), Vector4(4.8, 3.9, 3.9, 2.4), Vector4(4.3, 3.9, 3.5, 2.4), Vector4(0.0, 1.0, 1.0, 1.0),
	Vector4(4.3, 4.0, 3.9, 3.1), Vector4(4.3, 4.0, 3.4, 2.9), Vector4(0.0, 4.6, 3.7, 4.6), Vector4(0.0, 4.0, 2.7, 3.2)]

## Buildings lower than this have no shops, only a house door.
const SHOPS_FROM: Array[float] = [11.0, 11.0, 11.0, 999.0, 999.0, 7.5, 8.4, 0.0, 14.0, 11.0, 11.0, 999.0, 11.0, 8.4, 999.0, 999.0]

const PODIUM_HEIGHT := 7.6
const CORNER := 1.8 # radius of South Beach's round corners (CityBits builds them)

## Wall colours as they should look in white light.
const COATS := {
	LIMESTONE: [Color(0.84, 0.79, 0.69), Color(0.78, 0.74, 0.67), Color(0.87, 0.82, 0.74), Color(0.71, 0.68, 0.63), Color(0.80, 0.73, 0.62)],
	PODIUM: [Color(0.80, 0.75, 0.66), Color(0.20, 0.20, 0.21), Color(0.36, 0.30, 0.26), Color(0.17, 0.23, 0.20), Color(0.70, 0.67, 0.62)],
	IRON: [Color(0.84, 0.79, 0.67), Color(0.20, 0.30, 0.25), Color(0.62, 0.65, 0.66), Color(0.40, 0.17, 0.14), Color(0.88, 0.86, 0.81), Color(0.25, 0.30, 0.36)],
	TENEMENT: [Color(0.49, 0.27, 0.21), Color(0.40, 0.22, 0.18), Color(0.56, 0.38, 0.28), Color(0.34, 0.26, 0.23), Color(0.63, 0.51, 0.40), Color(0.46, 0.25, 0.21), Color(0.70, 0.66, 0.59)],
	DECO: [Color(0.95, 0.93, 0.88), Color(0.69, 0.88, 0.81), Color(0.96, 0.68, 0.58), Color(0.66, 0.83, 0.92), Color(0.97, 0.88, 0.62), Color(0.96, 0.78, 0.80), Color(0.97, 0.95, 0.92)],
	LOFT: [Color(0.36, 0.19, 0.16), Color(0.27, 0.25, 0.26), Color(0.48, 0.30, 0.23), Color(0.24, 0.20, 0.24), Color(0.58, 0.55, 0.52), Color(0.40, 0.24, 0.24)],
	HAVANA: [Color(0.90, 0.66, 0.34), Color(0.83, 0.47, 0.35), Color(0.50, 0.70, 0.68), Color(0.93, 0.82, 0.58), Color(0.84, 0.58, 0.52), Color(0.62, 0.70, 0.52), Color(0.42, 0.56, 0.68)],
	WAREHOUSE: [Color(0.50, 0.27, 0.20), Color(0.43, 0.26, 0.21), Color(0.57, 0.36, 0.26), Color(0.38, 0.27, 0.24), Color(0.60, 0.46, 0.36)],
	RANCH: [Color(0.93, 0.90, 0.80), Color(0.95, 0.82, 0.72), Color(0.76, 0.86, 0.80), Color(0.94, 0.88, 0.64), Color(0.74, 0.83, 0.88), Color(0.92, 0.91, 0.88)],
	PALM: [Color(0.94, 0.90, 0.81), Color(0.94, 0.80, 0.73), Color(0.78, 0.81, 0.70), Color(0.95, 0.94, 0.90), Color(0.93, 0.83, 0.66)],
}

## Stripes, fluted panels and door frames of South Beach; one goes with each building.
const DECO_ACCENTS: Array[Color] = [Color(0.10, 0.52, 0.55), Color(0.90, 0.36, 0.34), Color(0.20, 0.42, 0.66), Color(0.93, 0.60, 0.22), Color(0.42, 0.68, 0.60), Color(0.80, 0.38, 0.52)]
const DECO_NEON: Array[Color] = [Color(1.0, 0.16, 0.52), Color(0.08, 0.90, 0.95), Color(0.58, 0.26, 1.0), Color(1.0, 0.36, 0.16)]
const HAVANA_WOOD: Array[Color] = [Color(0.38, 0.21, 0.11), Color(0.11, 0.36, 0.35), Color(0.46, 0.28, 0.15), Color(0.16, 0.33, 0.20)]
const RANCH_DOORS: Array[Color] = [Color(0.05, 0.42, 0.44), Color(0.86, 0.38, 0.22), Color(0.92, 0.66, 0.18), Color(0.55, 0.16, 0.20)]
const PALM_SHUTTERS: Array[Color] = [Color(0.13, 0.27, 0.21), Color(0.36, 0.52, 0.55), Color(0.23, 0.15, 0.10), Color(0.46, 0.55, 0.42)]

## Light lines the builder adds (shop band, crown, corners). An empty list: none in that area.
const LIGHT_LINES := {
	&"downtown": [Color(1.0, 0.80, 0.48), Color(1.0, 0.90, 0.74), Color(0.86, 0.92, 1.0)],
	&"midtown": [], # its neon is in the signs and windows
	&"marina": [],
	&"estates": [],
	&"neon": [Color(1.0, 0.16, 0.52), Color(0.08, 0.90, 0.95), Color(0.58, 0.26, 1.0), Color(1.0, 0.45, 0.12)],
	&"civic": [],
	&"industrial": [],
	&"suburbs": [],
}

## The sign boards that suit an area until shop_boards.json says so itself ("look"). Sixteen each,
## so two shops next to each other never get the same.
const BOARDS := {
	LIMESTONE: [3, 21, 10, 42, 11, 20, 37, 54, 0, 47, 9, 14, 43, 52, 53, 57],
	PODIUM: [3, 21, 10, 42, 11, 20, 37, 54, 0, 47, 9, 14, 43, 52, 53, 57],
	DECO: [4, 15, 48, 57, 53, 58, 8, 59, 26, 43, 31, 62, 45, 40, 0, 11],
	LOFT: [4, 6, 8, 29, 58, 59, 26, 32, 44, 56, 16, 23, 49, 36, 30, 62],
	HAVANA: [17, 19, 28, 50, 63, 39, 56, 34, 36, 45, 52, 30, 13, 48, 23, 7],
	PALM: [11, 53, 57, 9, 43, 36, 3, 54, 48, 47, 0, 50, 10, 42, 37, 21],
}


static func has(look: StringName) -> bool:
	return KINDS.has(look)


## Wall kind of a building in this area; -1: this wall has no new front here. pick: the building's own
## number. One Harbor building in three stays a sheet-metal shed.
static func kind_of(look: StringName, style: String, pick := 0) -> int:
	var here: Dictionary = KINDS.get(look, {})
	if look == &"industrial" and pick % 3 == 2:
		return -1
	return int(here.get(style, -1))


## Kinds under a hipped roof of tiles (CityBits), with no flat roof below it.
static func pitched(kind: int) -> bool:
	return kind == PALM or kind == RANCH


## Lofts have their two sides painted by an artist, with no shops or windows there.
static func mural(kind: int, seed_: int, face: int) -> bool:
	return kind == LOFT and face >> 1 != (seed_ & 3) >> 1


## A ranch house has one floor, now and then two, whatever the lot asked for.
static func height_of(kind: int, height: float) -> float:
	return height if kind != RANCH else (3.0 if height < 8.0 else 5.7)


static func coat(kind: int, pick: int) -> Color:
	var list: Array = COATS[kind]
	return list[posmod(pick, list.size())]


static func has_shops(kind: int, height: float) -> bool:
	return height >= SHOPS_FROM[kind]


## The board of a shop: any of the 64, or one of the area's own sixteen.
static func board_of(kind: int, id: int) -> int:
	return int((BOARDS[kind] as Array)[id % 16]) if BOARDS.has(kind) else id % 64


## Shops in a front of this width: x = how many, y = metres each. South Beach always has a middle one.
static func shop_row(width: float, kind: int) -> Vector2:
	var n := maxf(1.0, floorf((width - 1.2) / FORM[kind].y))
	if kind == DECO:
		n = 3.0 if width >= 8.4 else 1.0
	return Vector2(n, (width - 1.2) / n)


## Upper windows across a front: x = how many, y = metres each, in the middle of the front.
static func window_row(kind: int, width: float) -> Vector2:
	var n := maxf(1.0, floorf((width - 1.8) / FORM[kind].w))
	return Vector2(n, (width - 1.8) / n)
