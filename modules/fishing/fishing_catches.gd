class_name FishingCatches
extends RefCounted
## What can hang on the hook: modules/fishing/catches.json, read once.
## Every entry: id, name, line (what's said when you hold it up), kg [least, most], price (dollars at
## its usual weight), where [jetty, edge], odds, strength 0 to 1. Odd finds also have a set.

const FILE := "res://modules/fishing/catches.json"

static var _all: Array = []


static func all() -> Array:
	if _all.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if data is Dictionary:
			_all = (data as Dictionary).get("catches", [])
	return _all


static func by_id(id: String) -> Dictionary:
	for c: Dictionary in all():
		if c["id"] == id:
			return c
	return {}


static func odd_count() -> int:
	return all().filter(func(c: Dictionary) -> bool: return c.has("set")).size()


## Draws one for this spot, with its weight and what Steve pays. have: finds that hang on the wall
## already, which never come up twice. bait 0 to 1 makes the rare ones a little less rare.
static func pick(where: String, rng: RandomNumberGenerator, bait: float, have: Array = []) -> Dictionary:
	var pool: Array[Dictionary] = []
	var sum := 0.0
	for c: Dictionary in all():
		if not where in (c["where"] as Array) or (c.has("set") and c["id"] in have):
			continue
		var odds := pow(float(c["odds"]), lerpf(1.0, 0.75, bait))
		pool.append({"c": c, "odds": odds})
		sum += odds
	var at := rng.randf() * sum
	for p in pool:
		at -= float(p["odds"])
		if at <= 0.0:
			return weighed(p["c"], rng)
	return weighed(pool[-1]["c"], rng) if not pool.is_empty() else {}


## Mostly ordinary ones, now and then a record: the square keeps the big ones rare.
static func weighed(c: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var lo := float(c["kg"][0])
	var hi := float(c["kg"][1])
	var t := pow(rng.randf(), 2.0)
	var out := c.duplicate()
	out["weight"] = snappedf(lerpf(lo, hi, t), 0.01)
	out["worth"] = maxi(0, roundi(float(c["price"]) * lerpf(0.8, 1.9, t))) if not c.has("set") else int(c["price"])
	out["pull"] = clampf(float(c["strength"]) + t * 0.15, 0.0, 1.0)
	return out
