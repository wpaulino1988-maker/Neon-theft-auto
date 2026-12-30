class_name DowntownLayoutNorth
extends RefCounted
## Street dressing for the Downtown blocks north of the avenue (chunk-local z < 0). Pure data,
## built by the block dresser. Frontage props are [asset, t, lateral, yaw offset], in metres along
## and out from the street centre; group props are [asset, x, y, z, yaw, collider size].
## An optional fifth value replaces t in the Downtown preview, to keep a shop door clear.
## Positions were checked against the seed 1001 building layout and ray-measured ground.

const APRON := DistrictServiceDressing.APRON_Y
const WHEELIE := Vector3(0.6, 1.0, 0.6)

const LAYOUTS := [
	{
		# Bank: security first. The door (t 34) is guarded by bollards, the only kerb space beside
		# it is for the cash van, and customers park round the corner beside the blank side wall.
		"id": "N1_bank",
		"frontages": [
			{
				"axis": "x", "dir": -1, "side": -1,
				"props": [
					["street_bollard_steel", 31.0, 8.0, 0.0],
					["street_bollard_steel", 32.5, 8.0, 0.0],
					["street_bollard_steel", 34.0, 8.0, 0.0],
					["street_bollard_steel", 35.5, 8.0, 0.0],
					["street_bollard_steel", 37.0, 8.0, 0.0],
					["street_sign_no_waiting", 49.6, 8.1, 0.0],
					["city_post_box", 53.5, 10.45, 0.0],
					["city_drain", 38.6, 7.12, 0.0],
					["city_drain", 64.0, 7.12, 0.0],
				],
				"bays": [{"start": 40.0, "count": 1, "len": 9.0, "kind": "loading", "cars": []}],
			},
			{
				"axis": "z", "dir": -1, "side": -1,
				"props": [
					["city_bench_concrete", 30.5, 10.5, 0.0],
					["street_litter_bin", 32.6, 10.45, 0.0],
					["city_drain", 33.0, 7.12, 0.0],
					["city_drain", 66.0, 7.12, 0.0],
				],
				"bays": [{"start": 36.0, "count": 4, "len": 6.5, "kind": "meter", "cars": [["sedan", 2]]}],
			},
		],
		"groups": [
			{
				# Two cash machines in the wall between the door and the east window, lamp above.
				# Wall-mounted: y is the bottom of the panel (0.92 m tall), not a ground height.
				"hero": true,
				"lamp_wall": ["z+", -17.75],
				"props": [
					["city_atm", -31.25, 0.75, -17.69, 0.0, Vector3.ZERO],
					["city_atm", -30.15, 0.75, -17.69, 0.0, Vector3.ZERO],
				],
			},
		],
	},
	{
		# Side street of the pilot block: the trench works fill its south half, so past them there
		# is only a bin for the existing bench and the street's own ironwork.
		"id": "N2_pilot_side",
		"frontages": [
			{
				"axis": "z", "dir": -1, "side": 1,
				"props": [
					["street_litter_bin", 49.3, 10.45, 0.0],
					["city_drain", 58.0, 7.12, 0.0],
					["city_manhole", 63.0, 1.9, 0.0],
				],
				"bays": [],
			},
		],
		"groups": [],
	},
	{
		# Office tower lobby: lunch-break seating beside the entrance and a post box toward the
		# crossing. No bays: the avenue bends up to 0.5 m away from this kerb.
		"id": "N3_east",
		"frontages": [
			{
				"axis": "x", "dir": 1, "side": -1,
				"props": [
					["city_drain", 99.5, 7.12, 0.0],
					["city_post_box", 107.5, 10.45, 0.0],
					["city_bin_large", 119.2, 10.45, 0.0],
					["city_bench_concrete", 121.6, 10.5, 0.0],
					["city_bench_concrete", 125.4, 10.5, 0.0, 123.9],
					["city_manhole", 131.0, 1.9, 0.0],
				],
				"bays": [],
			},
		],
		"groups": [],
	},
	{
		# Edge of the core, where the avenue climbs above the walk to the ring road: nobody parks
		# or lingers here, so the street is bare and the life is in the yard behind the towers.
		"id": "N4_west",
		"frontages": [
			{
				"axis": "x", "dir": -1, "side": -1,
				"props": [
					["street_litter_bin", 109.0, 10.45, 0.0],
					["city_utility_box", 126.5, 11.65, 0.0],
				],
				"bays": [],
			},
		],
		"groups": [
			{
				# Main refuse point on the front tower's rear wall, off the street.
				"wall": ["z-", -31.48, -119.0, -112.0],
				"pad": "apron",
				"props": [
					["city_dumpster", -116.60, APRON, -32.45, -PI * 0.5, Vector3(2.13, 1.47, 1.44)],
					["street_trashbag_b", -114.70, APRON, -32.15, 1.9, Vector3.ZERO],
					["city_bin_commercial", -113.40, APRON, -32.00, PI + 0.06, WHEELIE],
					["street_litter_small", -114.40, APRON, -33.50, 0.8, Vector3.ZERO],
				],
			},
			{
				# Side door of the slim tower, opening on the same yard: flattened deliveries.
				"wall": ["x+", -131.65, -40.0, -35.0],
				"pad": "apron",
				"props": [
					["street_cardboard_closed", -131.10, APRON, -36.10, 1.45, Vector3.ZERO],
					["street_cardboard_open", -130.95, APRON, -37.35, 0.3, Vector3.ZERO],
					["city_bin_commercial", -131.15, APRON, -38.60, PI * 0.5, WHEELIE],
				],
			},
		],
	},
	{
		# Towers set far back behind an open forecourt: a row of benches makes it a sitting-out
		# spot, with one delivery bay for both towers, whose bins share the yard between them.
		"id": "N5_north_west",
		"frontages": [
			{
				"axis": "z", "dir": -1, "side": -1,
				"props": [
					["street_sign_no_waiting", 123.4, 8.1, 0.0],
					["city_bench", 135.5, 10.6, 0.0],
					["street_litter_bin", 137.9, 10.45, 0.0],
					["city_bench", 140.3, 10.6, 0.0],
					["city_bench", 146.8, 10.6, 0.0],
					["city_drain", 120.5, 7.12, 0.0],
				],
				"bays": [{"start": 124.0, "count": 1, "len": 9.0, "kind": "loading", "cars": []}],
			},
		],
		"groups": [
			{
				# Dumpster on the north tower's yard side, hidden from the forecourt.
				"wall": ["x-", -43.53, -146.0, -139.0],
				"pad": "apron",
				"props": [
					["city_dumpster", -44.50, APRON, -141.20, 0.0, Vector3(1.44, 1.47, 2.13)],
					["street_trashbag_b", -44.10, APRON, -143.25, 0.7, Vector3.ZERO],
				],
			},
			{
				# The other tower recycles only: a row of three bins facing the same yard.
				"wall": ["z-", -126.62, -64.0, -57.0],
				"pad": "apron",
				"props": [
					["city_bin_commercial", -58.60, APRON, -127.15, PI + 0.05, WHEELIE],
					["city_bin_commercial", -59.70, APRON, -127.10, PI - 0.08, WHEELIE],
					["city_bin_commercial", -60.95, APRON, -127.20, PI + 0.14, WHEELIE],
				],
			},
		],
	},
	{
		# Shops-and-offices kerb with a tower close to the street: short-stay parking before the
		# far tower, post box and bins where people leave their cars.
		"id": "N6_north_east",
		"frontages": [
			{
				"axis": "z", "dir": -1, "side": 1,
				"props": [
					["city_bin_commercial", 121.0, 10.40, 0.0],
					["city_post_box", 139.8, 10.45, 0.0],
					["city_utility_box", 148.0, 11.65, 0.0],
					["city_drain", 109.5, 7.12, 0.0],
					["city_drain", 144.0, 7.12, 0.0],
					["city_manhole", 128.0, 1.9, 0.0],
				],
				"bays": [{"start": 112.0, "count": 3, "len": 6.5, "kind": "meter", "cars": [["suv", 0], ["sedan", 1]]}],
			},
		],
		"groups": [
			{
				# Street tower's back door, on the wall away from the avenue.
				"wall": ["x+", 38.79, -154.0, -147.0],
				"pad": "apron",
				"props": [
					["city_dumpster", 39.76, APRON, -151.60, PI, Vector3(1.44, 1.47, 2.13)],
					["city_bin_commercial", 39.30, APRON, -149.70, PI * 0.5, WHEELIE],
					["street_cardboard_closed", 39.30, APRON, -148.50, 1.5, Vector3.ZERO],
				],
			},
		],
	},
]
