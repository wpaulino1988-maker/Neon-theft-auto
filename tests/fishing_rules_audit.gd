extends Node
## The tug of war itself, played by four made-up players without the game around it:
## one who does it right lands small and big fish in 15 to 75 seconds; one who only holds the
## trigger snaps the line on anything big; one who does nothing lands nothing; one who pulls at the
## first little tap scares it off. The bite always comes, and the wait is never boring.
## Also the list of catches: every entry whole, prices sane, the odd finds in five sets of four.
## Failures print "Assertion failed: ...".

const DT := 1.0 / 60.0
const ROUNDS := 60

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


## Plays one line in the water. who: good, masher, sleeper, nervous. Returns how it ended and how long the fight took.
func _play(who: String, strength: float, seed_n: int) -> Dictionary:
	var run := FishingRun.new()
	run.rng.seed = seed_n
	run.start()
	var fight := 0.0
	var waited := 0.0
	var t := 0.0
	while t < 200.0 and not run.over():
		var pull := 0.0
		var lean := 0.0
		match run.state:
			FishingRun.WIND:
				pull = 1.0 if t < 0.8 else 0.0
			FishingRun.WAIT:
				waited += DT
				if who == "nervous" and run.nibbles_done > 0:
					pull = 1.0
			FishingRun.BITE:
				pull = 1.0 if who != "sleeper" and run.state_t > 0.35 else 0.0
			FishingRun.FIGHT:
				fight += DT
				match who:
					"good":
						# A person: sees the run 0.3 s late, eases off when the line sings.
						var running: bool = run.running and run.phase_t > 0.3
						pull = 0.0 if running or run.strain > 0.8 else 1.0
						lean = -run.run_side if running else 0.0
					"masher":
						pull = 1.0
		run.step(DT, pull, lean)
		t += DT
	return {"end": run.state, "why": run.why, "fight": fight, "waited": waited, "nibbles": run.nibbles_done}


func _rate(who: String, strength: float) -> Dictionary:
	var landed := 0
	var time := 0.0
	var longest_wait := 0.0
	var why := {}
	for i in ROUNDS:
		FishingRun.test_strength = strength
		var r := _play(who, strength, 1000 + i)
		if r["end"] == FishingRun.LANDED:
			landed += 1
			time += float(r["fight"])
		why[r["why"]] = int(why.get(r["why"], 0)) + 1
		longest_wait = maxf(longest_wait, float(r["waited"]))
	return {"share": float(landed) / ROUNDS, "time": time / maxf(1.0, landed), "wait": longest_wait, "why": why}


func _ready() -> void:
	var small := _rate("good", 0.2)
	var big := _rate("good", 1.0)
	_check(small["share"] > 0.95 and small["time"] > 8.0 and small["time"] < 35.0, "a good player lands %d%% of small fish in %.0f s" % [roundi(small["share"] * 100.0), small["time"]])
	_check(big["share"] > 0.75 and big["time"] > 25.0 and big["time"] < 75.0, "a good player lands %d%% of big fish in %.0f s" % [roundi(big["share"] * 100.0), big["time"]])
	var mash_small := _rate("masher", 0.1)
	var mash_big := _rate("masher", 0.7)
	_check(mash_small["share"] > 0.5, "holding the trigger lands only %d%% of the smallest fish" % roundi(mash_small["share"] * 100.0))
	_check(mash_big["share"] < 0.1 and mash_big["why"].has("snapped"), "holding the trigger lands %d%% of big fish" % roundi(mash_big["share"] * 100.0))
	var sleeper := _rate("sleeper", 0.4)
	_check(sleeper["share"] == 0.0 and sleeper["why"].has("missed"), "a sleeping player catches fish")
	var nervous := _rate("nervous", 0.4)
	_check(nervous["share"] < 0.6 and nervous["why"].has("early"), "pulling at the little taps costs nothing")
	_check(small["wait"] <= FishingRun.BITE_LATEST + 0.1 and small["wait"] > FishingRun.BITE_SOONEST, "the longest wait for a bite was %.0f s" % small["wait"])
	print("  good small %s | good big %s | hold small %s | hold big %s | nervous %s" % [small, big, mash_small, mash_big, nervous])
	_audit_list()
	print("PASS fishing_rules_audit: %d checks" % _checks if _failures == 0 else "FAIL fishing_rules_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _audit_list() -> void:
	var all := FishingCatches.all()
	var ids := {}
	var sets := {}
	var jetty := 0
	var broken := ""
	for c: Dictionary in all:
		if str(c.get("id", "")) == "" or ids.has(c["id"]) or str(c.get("name", "")) == "" or str(c.get("line", "")) == "":
			broken = str(c)
		ids[c["id"]] = true
		var kg: Array = c.get("kg", [])
		if kg.size() != 2 or float(kg[0]) <= 0.0 or float(kg[1]) < float(kg[0]) or float(c.get("price", -1)) < 0.0 or float(c.get("price", 0)) > 500.0:
			broken = "weight or price of %s" % c["id"]
		if c.has("set"):
			sets[c["set"]] = int(sets.get(c["set"], 0)) + 1
			if "jetty" in (c["where"] as Array):
				broken = "%s is a find for the edge, not the jetty" % c["id"]
		if "jetty" in (c["where"] as Array):
			jetty += 1
	_check(broken == "", "the list of catches is broken: " + broken)
	_check(jetty >= 8, "only %d kinds of catch off the jetty" % jetty)
	_check(sets.size() == 5 and sets.values().all(func(n: int) -> bool: return n == 4), "the odd finds aren't five sets of four: %s" % sets)
	# What the jetty really gives over a thousand casts.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var money := 0.0
	var seen := {}
	for i in 1000:
		var got := FishingCatches.pick("jetty", rng, 0.0)
		seen[got["id"]] = int(seen.get(got["id"], 0)) + 1
		money += float(got["worth"])
	_check(seen.size() == jetty, "%d of %d kinds came up in a thousand casts" % [seen.size(), jetty])
	_check(money / 1000.0 > 10.0 and money / 1000.0 < 60.0, "a catch off the jetty is worth $%.0f on average" % (money / 1000.0))
