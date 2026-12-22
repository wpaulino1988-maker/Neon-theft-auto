class_name DowntownLayoutSouth
extends RefCounted
## Street furniture, kerb bays and service areas for the Downtown blocks south of the main
## avenue (chunk-local z > 0). Pure data. Building walls and ground heights come from the
## seed 1001 survey; a group is skipped if its wall is not there.
##
## frontages: axis "x" puts a prop at (dir * t, side * lateral), axis "z" at (side * lateral,
## dir * t). props: [asset, t, lateral, yaw offset]; offset 0 faces the road.
## bays: painted at lateral 5.3-7.46 from "start". cars: [preset, bay index].
## groups: the DistrictServiceDressing.GROUPS schema (dumpster hinges, local +X, go to the wall); "pad_y" is the pad top on raised ground.

const LAYOUTS := [
	{
		# Tuning shop beside an office tower. The shop's forecourt (x -50 to -29) stays open for
		# cars, so parts vans load just past it and visitors get meters round the corner.
		"id": "S1_speed_shop",
		"frontages": [
			{
				"axis": "x", "dir": -1, "side": 1,
				"props": [
					["city_drain", 24.0, 7.12, 0.0],
					["city_bin_commercial", 26.2, 10.45, 0.0],
					["street_sign_no_waiting", 52.6, 8.1, 0.0],
					["city_drain", 65.2, 7.12, 0.0],
					["city_utility_box", 67.5, 11.65, 0.0],
				],
				"bays": [{"start": 54.0, "count": 1, "len": 9.0, "kind": "loading", "cars": []}],
			},
			{
				"axis": "z", "dir": 1, "side": -1,
				"props": [
					["city_drain", 29.5, 7.12, 0.0],
					["street_litter_bin", 59.2, 10.45, 0.0],
				],
				"bays": [{"start": 33.0, "count": 3, "len": 6.5, "kind": "meter", "cars": [["sports", 1]]}],
			},
		],
		"groups": [
			{
				# Office tower's west side, out of sight of both streets.
				"wall": ["x-", -59.18, 59.0, 65.0],
				"pad": "apron",
				"props": [
					["city_dumpster", -60.15, 0.08, 63.60, 0.0, Vector3(1.44, 1.47, 2.13)],
					["city_bin_commercial", -59.65, 0.08, 61.40, PI, Vector3(0.6, 1.0, 0.6)],
					["street_trashbag_a", -59.75, 0.08, 60.25, 0.7, Vector3.ZERO],
					["street_pallet_stack", -59.95, 0.08, 58.50, 0.04, Vector3(1.25, 0.72, 1.05)],
				],
			},
		],
	},
	{
		# Central Parking. Drivers become pedestrians here: a seat, post box and bin sit west of
		# the ramp mouth (x 45-53), which stays open. Overflow meters line the south arm, past
		# the utility dig. The garage has no ground-floor walls, so no bins stand against it.
		"id": "S2_garage",
		"frontages": [
			{
				"axis": "x", "dir": 1, "side": 1,
				"props": [
					["city_drain", 25.5, 7.12, 0.0],
					["city_post_box", 29.0, 10.45, 0.0],
					["city_bench", 34.2, 10.6, 0.0],
					["street_litter_bin", 36.4, 10.45, 0.0],
					["street_sign_no_waiting", 42.6, 8.1, 0.0],
					["city_manhole", 56.5, 1.9, 0.0],
					["city_utility_box", 66.0, 11.65, 0.0],
				],
				"bays": [],
			},
			{
				"axis": "z", "dir": 1, "side": 1,
				"props": [
					["city_drain", 38.5, 7.12, 0.0],
					["street_litter_bin", 63.6, 10.45, 0.0],
				],
				"bays": [{"start": 41.0, "count": 4, "len": 6.5, "kind": "meter", "cars": [["sedan", 2]]}],
			},
		],
		"groups": [],
	},
	{
		# Two offices set well back on rising ground. Couriers share a double loading bay
		# beside the post box; the avenue bends 0.4 m toward this kerb, which leaves too little
		# room for parked cars. Both buildings turn their bins to the gap between them.
		"id": "S3_east",
		"frontages": [
			{
				"axis": "x", "dir": 1, "side": 1,
				"props": [
					["city_drain", 109.0, 7.12, 0.0],
					["city_bin_large", 119.4, 10.5, 0.0],
					["street_sign_no_waiting", 121.3, 8.4, 0.0],
					["city_post_box", 127.4, 10.45, 0.0],
					["city_drain", 147.5, 7.12, 0.0],
				],
				"bays": [
					{"start": 122.0, "count": 2, "len": 9.0, "kind": "loading", "cars": []},
				],
			},
		],
		"groups": [
			{
				# East office, west side.
				"wall": ["x-", 132.94, 33.0, 40.0],
				"pad": "apron",
				"pad_y": 0.13,
				"props": [
					["city_dumpster", 131.97, 0.13, 35.20, 0.0, Vector3(1.44, 1.47, 2.13)],
					["street_cardboard_closed", 132.45, 0.13, 37.30, 1.45, Vector3.ZERO],
					["city_bin_commercial", 132.45, 0.13, 38.60, PI - 0.08, Vector3(0.6, 1.0, 0.6)],
				],
			},
			{
				# West office, east side: bins only.
				"wall": ["x+", 125.86, 55.0, 59.0],
				"pad": "apron",
				"pad_y": 0.17,
				"props": [
					["city_bin_commercial", 126.32, 0.17, 56.20, 0.06, Vector3(0.6, 1.0, 0.6)],
					["city_bin_commercial", 126.35, 0.17, 57.30, -0.1, Vector3(0.6, 1.0, 0.6)],
				],
			},
		],
	},
	{
		# Quiet edge by the ring road. The road climbs above the walk here, so there is no kerb
		# parking; the few pieces gather at the city end, round the existing bench.
		"id": "S4_west",
		"frontages": [
			{
				"axis": "x", "dir": -1, "side": 1,
				"props": [
					["city_utility_box", 105.6, 11.65, 0.0],
					["street_litter_bin", 109.2, 10.45, 0.0],
					["city_post_box", 117.2, 10.45, 0.0],
				],
				"bays": [],
			},
		],
		"groups": [
			{
				# Recycling on the first tower's far side.
				"wall": ["x-", -127.53, 56.0, 61.0],
				"pad": "apron",
				"props": [
					["city_bin_commercial", -128.00, 0.08, 57.20, PI + 0.05, Vector3(0.6, 1.0, 0.6)],
					["city_bin_commercial", -128.05, 0.08, 58.35, PI - 0.1, Vector3(0.6, 1.0, 0.6)],
					["street_cardboard_open", -128.05, 0.08, 59.75, 1.3, Vector3.ZERO],
				],
			},
			{
				# Second tower's dumpster, on the side facing the open ground.
				"wall": ["z-", 82.25, -135.0, -129.0],
				"pad": "apron",
				"props": [
					["city_dumpster", -131.20, 0.08, 81.28, -PI * 0.5, Vector3(2.13, 1.47, 1.44)],
					["street_trashbag_b", -133.10, 0.08, 81.75, 0.5, Vector3.ZERO],
				],
			},
		],
	},
	{
		# The working block: three towers back onto one yard, so its kerb is a double loading bay
		# at the yard's entrance instead of meters, and the heaviest bins are inside.
		"id": "S5_south_west",
		"frontages": [
			{
				"axis": "z", "dir": 1, "side": -1,
				"props": [
					["city_drain", 111.0, 7.12, 0.0],
					["street_sign_no_waiting", 121.2, 8.35, 0.0],
					["city_bin_commercial", 143.4, 10.45, 0.0],
					["city_drain", 142.0, 7.12, 0.0],
				],
				"bays": [{"start": 122.0, "count": 2, "len": 9.0, "kind": "loading", "cars": []}],
			},
		],
		"groups": [
			{
				# Yard, east wall.
				"wall": ["x-", -48.38, 114.0, 121.0],
				"pad": "apron",
				"props": [
					["street_dumpster_open", -49.35, 0.08, 118.90, 0.0, Vector3(1.58, 1.47, 2.13)],
					["street_trashbag_a", -48.95, 0.08, 116.95, 0.3, Vector3.ZERO],
					["street_trashbag_b", -49.75, 0.08, 115.85, 2.2, Vector3.ZERO],
					["street_pallet_stack", -49.15, 0.08, 113.60, -0.05, Vector3(1.25, 0.72, 1.05)],
					["street_litter_small", -50.75, 0.08, 117.00, 2.1, Vector3.ZERO],
				],
			},
			{
				# Yard, west wall: a row of three bins and flattened boxes.
				"wall": ["x+", -59.62, 111.5, 117.0],
				"pad": "apron",
				"props": [
					["city_bin_commercial", -59.15, 0.08, 112.60, 0.08, Vector3(0.6, 1.0, 0.6)],
					["city_bin_commercial", -59.18, 0.08, 113.65, -0.05, Vector3(0.6, 1.0, 0.6)],
					["city_bin_commercial", -59.10, 0.08, 114.75, 0.12, Vector3(0.6, 1.0, 0.6)],
					["street_cardboard_open", -59.10, 0.08, 116.15, 1.8, Vector3.ZERO],
				],
			},
		],
	},
	{
		# One tower and a lot of open plaza: the place to sit. Two benches share a bin behind
		# three visitor meters; the post box is by the tower and its bins are round the back.
		"id": "S6_south_east",
		"frontages": [
			{
				"axis": "z", "dir": 1, "side": 1,
				"props": [
					["city_utility_box", 106.4, 11.65, 0.0],
					["city_drain", 117.5, 7.12, 0.0],
					["city_bench", 125.4, 10.6, 0.0],
					["city_bin_large", 127.4, 10.5, 0.0],
					["city_bench", 129.4, 10.6, 0.0],
					["city_post_box", 141.5, 10.45, 0.0],
				],
				"bays": [{"start": 119.5, "count": 3, "len": 6.5, "kind": "meter", "cars": [["suv", 2]]}],
			},
		],
		"groups": [
			{
				"wall": ["x+", 38.67, 136.0, 141.0],
				"pad": "apron",
				"props": [
					["city_bin_commercial", 39.13, 0.08, 137.30, -0.06, Vector3(0.6, 1.0, 0.6)],
					["city_bin_commercial", 39.16, 0.08, 138.40, 0.1, Vector3(0.6, 1.0, 0.6)],
					["street_cardboard_closed", 39.15, 0.08, 139.75, 1.7, Vector3.ZERO],
				],
			},
		],
	},
]
