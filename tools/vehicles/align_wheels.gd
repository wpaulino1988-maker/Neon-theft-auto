extends SceneTree
## Reusable wheel & body alignment generator for cars, trucks, buses, and wheeled vehicles.
## Reads assets/vehicles/vehicle_catalog.json (never modifies original GLBs or UIDs).
## Computes Y-axis yaw correction (yaw_deg) and lateral centering (x_offset) in runtime
## vehicle space (-Z forward, -X left) so axles are perpendicular to the forward axis
## and centered on X=0, without altering wheelbase, track width, suspension, or handling.
##
## Usage:
##   godot --headless --path . --script tools/vehicles/align_wheels.gd -- --dry-run
##   godot --headless --path . --script tools/vehicles/align_wheels.gd -- --write
##   godot --headless --path . --script tools/vehicles/align_wheels.gd -- --write --model my_new_truck
##   --tol <deg>   minimum axle yaw (deg) to generate an entry (default 0.5)
##   --xtol <m>    minimum lateral centre offset (m) to generate an entry (default 0.025)

const CATALOG_PATH := "res://assets/vehicles/vehicle_catalog.json"
const OUT_PATH := "res://assets/vehicles/wheel_alignment.json"
const BACKWARDS_MODELS := [
	"mclaren_f1_1993", "toyota_hilux", "bmw_e34",
	"toyota_ae86", "toyota_celica", "audi_r8_v10",
	"oldsmobile_cutlass_71", "porsche_911_930", "scooter",
]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var write_out := "--write" in args
	var filter_model := ""
	var yaw_tol := 0.5
	var x_tol := 0.025
	for i in args.size():
		if args[i] == "--model" and i + 1 < args.size():
			filter_model = args[i + 1]
		elif args[i] == "--tol" and i + 1 < args.size():
			yaw_tol = float(args[i + 1])
		elif args[i] == "--xtol" and i + 1 < args.size():
			x_tol = float(args[i + 1])

	var file := FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if file == null:
		push_error("Cannot open " + CATALOG_PATH)
		quit(1)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary) or not (parsed as Dictionary).has("vehicles"):
		push_error("Invalid catalog JSON")
		quit(1)
		return

	var result := {}
	if FileAccess.file_exists(OUT_PATH) and filter_model != "":
		var ef := FileAccess.open(OUT_PATH, FileAccess.READ)
		if ef != null:
			var ep: Variant = JSON.parse_string(ef.get_as_text())
			ef.close()
			if ep is Dictionary and (ep as Dictionary).has("models") and (ep["models"] is Dictionary):
				result = (ep["models"] as Dictionary).duplicate(true)

	var vehicles: Array = parsed["vehicles"]
	var changed := 0
	for v_raw: Variant in vehicles:
		if not (v_raw is Dictionary):
			continue
		var v: Dictionary = v_raw
		var id := str(v.get("id", ""))
		if id.is_empty() or (filter_model != "" and id != filter_model):
			continue
		if str(v.get("vehicle_class", "")) == "bike":
			continue
		var sockets_raw: Variant = v.get("wheel_sockets", {})
		if not (sockets_raw is Dictionary):
			continue
		var flip_180 := not (id in BACKWARDS_MODELS)
		var front_left := Vector3.INF
		var front_right := Vector3.INF
		var rear_left := Vector3.INF
		var rear_right := Vector3.INF
		for slot_key: Variant in (sockets_raw as Dictionary).keys():
			var s: Variant = sockets_raw[slot_key]
			if not (s is Dictionary):
				continue
			var gpos: Array = s.get("godot_pos", [0.0, 0.35, 0.0])
			var wx := -float(gpos[0]) if flip_180 else float(gpos[0])
			var wy := float(gpos[1])
			var wz := -float(gpos[2]) if flip_180 else float(gpos[2])
			var p := Vector3(wx, wy, wz)
			if wz < 0.0:
				if wx < 0.0:
					if not front_left.is_finite() or wz < front_left.z:
						front_left = p
				else:
					if not front_right.is_finite() or wz < front_right.z:
						front_right = p
			else:
				if wx < 0.0:
					if not rear_left.is_finite() or wz > rear_left.z:
						rear_left = p
				else:
					if not rear_right.is_finite() or wz > rear_right.z:
						rear_right = p
		if not (front_left.is_finite() and front_right.is_finite() and rear_left.is_finite() and rear_right.is_finite()):
			continue

		var df := front_right - front_left
		var dr := rear_right - rear_left
		var yaw_f := atan2(df.z, df.x)
		var yaw_r := atan2(dr.z, dr.x)
		var mean_yaw := (yaw_f + yaw_r) * 0.5
		var mean_yaw_deg := rad_to_deg(mean_yaw)

		# Rotate all four corners by +mean_yaw around +Y to measure residual X offset.
		var rot := Basis(Vector3.UP, mean_yaw)
		var rfl := rot * front_left
		var rfr := rot * front_right
		var rrl := rot * rear_left
		var rrr := rot * rear_right
		var mean_x := (rfl.x + rfr.x + rrl.x + rrr.x) * 0.25
		var x_offset := -mean_x

		if absf(mean_yaw_deg) >= yaw_tol or absf(x_offset) >= x_tol:
			result[id] = {
				"yaw_deg": snappedf(mean_yaw_deg, 0.01),
				"x_offset": snappedf(x_offset, 0.001),
				"source_yaw_front_deg": snappedf(rad_to_deg(yaw_f), 0.01),
				"source_yaw_rear_deg": snappedf(rad_to_deg(yaw_r), 0.01),
			}
			changed += 1
			print("ALIGN %-24s yaw_deg=%+6.2f x_offset=%+6.3f (front=%+5.2f rear=%+5.2f)" % [
				id, mean_yaw_deg, x_offset, rad_to_deg(yaw_f), rad_to_deg(yaw_r)])
		else:
			print("CLEAN %-24s (front=%+5.2f rear=%+5.2f mean_x=%+6.3f)" % [
				id, rad_to_deg(yaw_f), rad_to_deg(yaw_r), mean_x])

	var payload := {
		"description": "Runtime visual+socket alignment corrections (Y yaw in deg, X offset in m) for skewed vehicle GLBs. Generated by tools/vehicles/align_wheels.gd.",
		"models": result,
	}
	if write_out:
		var out := FileAccess.open(OUT_PATH, FileAccess.WRITE)
		if out == null:
			push_error("Cannot write " + OUT_PATH)
			quit(1)
			return
		out.store_string(JSON.stringify(payload, "  ") + "\n")
		out.close()
		print("WROTE %s (%d entries)" % [OUT_PATH, result.size()])
	else:
		print("DRY RUN (%d models need alignment; re-run with --write to save)" % changed)
	quit(0)
