class_name SecretSets
extends RefCounted
## Only the finds Steve has hung count. The catch list owns set membership.
const LINE := "Leave the keys. Go look at the water."
const UPGRADES := {"mower_power": "ecu_stage_1", "wet_feet": "all_weather_tires", "full_of_gas": "nitrous_system"}
const HINTS := {
	"mower_power": "That mower's been running since it fell off. What's it running on? No. Don't tell me.",
	"wet_feet": "That cone's got better grip than your car does. Just saying.",
	"full_of_gas": "Chicken's got a tank on. I wouldn't light a match.",
	"all_green": "Light never turns red on that one. Makes a boat brave in the corners.",
	"cant_sink": "I've thrown that ticket back four times. Steadiest thing in the bay.",
}


static func counts(finds: Array) -> Dictionary:
	var out := {}
	for c: Dictionary in FishingCatches.all():
		if c.has("set") and c["id"] in finds:
			var key := str(c["set"])
			out[key] = int(out.get(key, 0)) + 1
	return out


static func reward(finds: Array, done: Array, economy: PlayerEconomy) -> bool:
	var paid := false
	var hung := counts(finds)
	for key: String in hung:
		if hung[key] != 4 or key in done:
			continue
		var id := str(UPGRADES.get(key, ""))
		if id != "" and economy == null:
			continue # try again on the next sale
		done.append(key)
		paid = true
		if id == "":
			continue
		if economy.has_upgrade(id):
			for item in GarageModule.PERMANENT_UPGRADES:
				if item["id"] == id:
					economy.add_cash(int(item["cost"]))
					break
		else:
			economy.grant_upgrade(id)
	return paid


static func hint(finds: Array, done: Array) -> String:
	var choices: Array[String] = []
	var hung := counts(finds)
	for key: String in hung:
		if hung[key] < 4 and key not in done:
			choices.append(HINTS[key])
	return "" if choices.is_empty() else choices.pick_random()


static func for_driver(driver: Node3D) -> Array:
	if driver == null or driver != GameSession.player:
		return []
	var fishing := GameSession.get_module("fishing") as FishingModule
	return fishing.sets_done if fishing != null else []


static func chicken(size: Vector3) -> Node3D:
	if not ResourceLoader.exists(FishingRig.FINDS) or (OS.has_feature("editor") and not FileAccess.file_exists(FishingRig.FINDS)):
		return null
	var bird := FishingRig.build_catch(FishingCatches.by_id("diving_chicken"))
	bird.name = "DivingChicken"
	var box := FishingRig.bounds(bird)
	bird.position = Vector3(-box.get_center().x, size.y * 0.65 - box.position.y, size.z * 0.38 - box.get_center().z)
	return bird


static func cow_horn() -> void:
	for stem: String in ["cow_01", "cow_02"]:
		for ext: String in ["ogg", "wav"]:
			var path := "%s/%s.%s" % [AmbientOneshotSpawner.WORLD_AUDIO_DIR, stem, ext]
			if ResourceLoader.exists(path) and (not OS.has_feature("editor") or FileAccess.file_exists(path)):
				var stream := load(path) as AudioStream
				if stream != null:
					AudioManager.play_stream_2d(stream)
					return


## Hold the car button to burn. Once empty the whole tank must refill.
class Tank:
	const BURN := 3.5
	const REFILL := 8.0
	var fuel := 1.0
	var active := false
	var empty := false

	func step(pressed: bool, delta: float) -> void:
		active = pressed and not empty
		if active:
			fuel -= delta / BURN
			if fuel < 0.000001:
				fuel = 0.0
				empty = true
		else:
			fuel += delta / REFILL
			if fuel > 0.999999:
				fuel = 1.0
				empty = false

	## Keep the normal hull drag. Limit only the extra acceleration near the ceiling.
	func extra_push(accel: float, speed: float, top: float, delta: float) -> float:
		if not active:
			return 0.0
		return clampf((1.2 * top - speed) / delta, 0.0, 0.45 * accel)
