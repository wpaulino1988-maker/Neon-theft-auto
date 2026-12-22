class_name ShopHours
extends RefCounted
## Opening hours by kind of place (Will's pick 8, 2026-12-22). A closed place has nobody
## at the counter, so it cannot be robbed or used until it opens. Hours are local game
## time; a closing hour below the opening hour runs past midnight.

const ALWAYS := &"always"
const DINER := &"diner"
const STORE := &"store"
const SPEED_SHOP := &"speed_shop"
const MARKET := &"market"
const GAS := &"gas"

## kind -> [open_hour, close_hour]
const HOURS := {
	DINER: [6.0, 2.0],
	STORE: [8.0, 22.0],
	SPEED_SHOP: [8.0, 20.0],
	MARKET: [0.0, 24.0],
	GAS: [0.0, 24.0],
	ALWAYS: [0.0, 24.0],
}


## The kind of place a shop id and POI category stand for. Precinct, cargo contacts,
## Harbor posts and anything unknown are ALWAYS (the Harbor keeps its own night rule).
static func kind_for(shop_id: String, category: String) -> StringName:
	var id := shop_id.to_lower()
	if "diner" in id:
		return DINER
	if "market" in id or "24_7" in id:
		return MARKET
	if category == "gas" or "gas_station" in id or id.begins_with("gas_"):
		return GAS
	if id.begins_with("speed_shop_") or category == "pit_stop" or "pit_stop" in id:
		return SPEED_SHOP
	if category == "shop" or category == "gun_store" or "store" in id:
		return STORE
	return ALWAYS


static func open_at(kind: StringName, hour: float) -> bool:
	var h: Array = HOURS.get(kind, HOURS[ALWAYS])
	var o := float(h[0])
	var c := float(h[1])
	if c - o >= 24.0:
		return true
	var t := fposmod(hour, 24.0)
	if c > o:
		return t >= o and t < c
	return t >= o or t < c


static func opens_at(kind: StringName) -> float:
	var h: Array = HOURS.get(kind, HOURS[ALWAYS])
	return float(h[0])


## "8 AM" style label for a closed sign.
static func hour_label(hour: float) -> String:
	var h := int(hour) % 24
	var suffix := "AM" if h < 12 else "PM"
	var h12 := h % 12
	return "%d %s" % [12 if h12 == 0 else h12, suffix]


## Kind of place nearest pos among WorldRegistry POIs within radius (ALWAYS if none).
static func kind_near(pos: Vector3, radius := 40.0) -> StringName:
	var best := radius * radius
	var kind := ALWAYS
	for poi: Dictionary in WorldRegistry.pois:
		var p: Vector3 = poi.get("position", poi.get("pos", Vector3.INF))
		if not p.is_finite():
			continue
		var d2 := Vector2(p.x - pos.x, p.z - pos.z).length_squared()
		if d2 < best:
			best = d2
			kind = kind_for(str(poi.get("id", "")), str(poi.get("category", "")))
	return kind
