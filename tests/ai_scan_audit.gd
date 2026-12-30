extends Node3D
## Deterministic scan fixtures. Timings are diagnostic, never pass thresholds.

class Walker extends PedestrianAgent:
	func _ready() -> void:
		pass

class Candidate extends Node3D:
	var model_id := ""
	var reads := 0
	var light := true
	var wears_light: bool:
		get:
			reads += 1
			return light

func _ready() -> void:
	var peds: Array[PedestrianAgent] = []
	var cars: Array[Node3D] = []
	for i in 40:
		var ped := Walker.new()
		ped.position = Vector3((i % 8) * 1.25, i % 3, (i / 8) * 2.5)
		ped.velocity = Vector3(1 if i % 2 == 0 else -1, 0, 0)
		ped._ai_lod = 1 if i % 4 == 3 else 0
		add_child(ped)
		peds.append(ped)
		var car := Candidate.new()
		car.position = Vector3(i + 10, 0, 0)
		car.model_id = str(i)
		add_child(car)
		cars.append(car)
	var far := cars.back() as Candidate
	var tie := cars[1] as Candidate
	tie.position.x = -10.0
	var near := cars[2] as Candidate
	near.light = false
	near.position = Vector3.ZERO
	var winner := TrafficDirector.nearest_light_car(Vector3.ZERO, cars)
	var reads := far.reads
	PedUpkeep.update_separation(peds)
	var pushes := PackedVector3Array()
	for ped in peds:
		pushes.append(ped.separation_push)
	print("SCAN pushes=", hash(pushes), " winner=", winner, " distant_reads=", reads)
	var walkers := []
	var vehicles := []
	for sample in 7:
		var start := Time.get_ticks_usec()
		for i in 300:
			PedUpkeep.update_separation(peds)
		walkers.append(Time.get_ticks_usec() - start)
		start = Time.get_ticks_usec()
		for i in 300:
			TrafficDirector.nearest_light_car(Vector3.ZERO, cars)
		vehicles.append(Time.get_ticks_usec() - start)
	walkers.sort()
	vehicles.sort()
	print("SCAN median_us_per_300 walkers=", walkers[3], " vehicles=", vehicles[3])
	var ok := reads == 0 and winner == "1" and pushes[3] == Vector3.ZERO and pushes[0].x < 0.0
	print("PASS ai_scan_audit" if ok else "FAIL ai_scan_audit")
	get_tree().quit(0 if ok else 1)
