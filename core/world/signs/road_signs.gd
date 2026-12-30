class_name RoadSigns
extends Node3D
## The signs that stand at the road: one for every shop, and the billboards. Every place in these
## tables was found by tools/signs/find_sites in the finished world and is checked again by
## tests/road_sign_audit. The plants keep clear of the posts (near_post).

const PLANTS_CLEAR_M := 4.0

## [sign, shop, x, z, yaw]
const STORES := [
	["road_club", "hero_nightclub_lounge", 327.9, -208.0, 0.000],
	["road_drift_hr", "speed_shop_kurogane", 352.1, -208.0, 0.000],
	["road_guns", "hero_gun_store_east", 383.0, 212.0, 1.571],
	["road_cussco", "speed_shop_veloce", -571.8, -97.7, -3.111],
	["road_guns", "hero_gun_store_west", -517.4, -17.8, 1.540],
	["road_nein", "speed_shop_outlaws", -537.4, 427.5, 1.595],
	["road_gas", "stop_gas_northgate", 36.0, -595.2, 2.278],
	["road_pit", "stop_pit_foothill", -241.6, -491.2, 1.345],
	["road_gas", "stop_gas_lookout", -618.1, -223.2, 2.766],
	["road_wine", "stop_store_westgate", -691.9, -79.7, 2.834],
	["road_wash", "stop_wash_canyon", -745.5, 117.3, 3.001],
	["road_pit", "stop_pit_tarmac", -374.7, 347.4, 1.571],
	["road_gas", "stop_gas_bridgeview", -206.7, -135.1, -0.036],
	["road_pawn", "stop_store_pawn", -164.6, 165.6, 0.072],
	["road_pit", "stop_pit_junction", 135.6, 345.9, 1.571],
	["road_gas", "stop_gas_dockside", -169.6, 638.0, -1.789],
	["road_wash", "stop_wash_bayfront", 184.7, 571.6, 1.147],
	["road_six", "stop_store_surf", 641.5, 407.8, -0.871],
	["road_gas", "stop_gas_eastgate", 734.4, 242.4, -0.463],
	["road_pit", "stop_pit_bluffs", 847.1, -67.5, 2.224],
	["road_liquor", "stop_store_neon", 477.9, -318.2, 3.142],
	["road_wash", "stop_wash_parkway", 267.9, -372.1, -1.571],
]

## [kind, x, z, yaw, ad on the front, ad on the back]. A quarter digital, a third old paper.
const BOARDS := [
	[Billboards.Kind.DIGITAL, 10.0, -513.2, -0.18, 2, 3], # central_ns_boulevard
	[Billboards.Kind.DIGITAL, 12.7, -290.8, -0.114, 4, 5], # central_ns_boulevard
	[Billboards.Kind.DIGITAL, 240.2, -196.0, 1.412, 5, 2], # city_st_n180
	[Billboards.Kind.DIGITAL, 411.4, -164.0, -1.729, 3, 4], # city_st_n180
	[Billboards.Kind.DIGITAL, 356.0, -285.8, -0.159, 4, 3], # city_ave_340
	[Billboards.Kind.DIGITAL, 208.6, 15.5, -1.64, 2, 5], # central_ew_boulevard_east
	[Billboards.Kind.OLD, 84.5, 654.1, 1.474, 7, 6], # coastal_ring_highway
	[Billboards.Kind.OLD, -185.9, 666.2, -1.945, 6, 1], # coastal_ring_highway
	[Billboards.Kind.OLD, 205.9, 344.0, 1.412, 7, 0], # city_st_s360
	[Billboards.Kind.OLD, 806.2, 191.1, -1.924, 6, 7], # spur_mystery_pier
	[Billboards.Kind.OLD, -719.6, 218.6, -0.138, 7, 3], # coastal_ring_highway
	[Billboards.Kind.OLD, 592.6, -450.3, -1.111, 1, 6], # spur_twin_falls
	[Billboards.Kind.OLD, -34.1, -732.4, 1.463, 6, 7], # coastal_ring_highway
	[Billboards.Kind.OLD, -400.5, 376.5, -0.613, 7, 1], # south_haul_west, inside the bend to the bridge
	[Billboards.Kind.PAPER, 17.0, 163.9, -0.145, 0, 1], # central_ns_boulevard
	[Billboards.Kind.PAPER, 169.9, 595.8, -2.154, 2, 0], # harbor_bayfront_rd
	[Billboards.Kind.PAPER, 704.3, 347.6, -0.87, 1, 3], # coastal_ring_highway
	[Billboards.Kind.PAPER, 759.4, 38.4, 3.102, 0, 2], # coastal_ring_highway
	[Billboards.Kind.PAPER, -225.5, -343.5, -1.729, 3, 1], # river_bridge_0
	[Billboards.Kind.PAPER, -354.2, 16.5, -1.729, 1, 0], # river_bridge_1
	[Billboards.Kind.PAPER, -565.3, 538.6, 1.408, 3, 2], # coastal_ring_highway
	[Billboards.Kind.PAPER, 562.0, -36.9, 1.316, 0, 3], # central_ew_boulevard_east
	[Billboards.Kind.PAPER, 474.0, 250.9, 2.983, 2, 0], # city_ave_490
	[Billboards.Kind.PAPER, 258.5, -691.1, 1.003, 1, 2], # coastal_ring_highway
]


## The bait shop's sign stands only when the bait shop is in the game (its own patch).
const BOAT_SHOP := "res://prefabs/buildings/hero_boat_shop.gd"
const BOAT_SIGN := ["road_boat", "hero_boat_shop", 455.0, 698.6, -1.571]


static func stores() -> Array:
	var open: bool = ResourceLoader.exists(BOAT_SHOP) and SettingsManager.get(&"module_boat_shop") != false
	return STORES + [BOAT_SIGN] if open else STORES


static func build(world: Node3D, ground: Callable) -> RoadSigns:
	var root := RoadSigns.new()
	root.name = "_RoadSigns"
	world.add_child(root)
	var body := StaticBody3D.new()
	body.name = "Posts"
	body.collision_layer = PhysicsLayers.PROP
	body.collision_mask = 0
	var post := CylinderShape3D.new()
	post.radius = 0.17
	post.height = SignKit.ROAD_Y
	for s: Array in stores():
		var at := Vector3(float(s[2]), 0.0, float(s[3]))
		at.y = float(ground.call(at.x, at.z))
		var mi := SignKit.mount(root, str(s[0]), at, float(s[4]))
		mi.name = "Road_" + str(s[1])
		var cs := CollisionShape3D.new()
		cs.shape = post
		cs.position = at + Vector3.UP * post.height * 0.5
		body.add_child(cs)
	root.add_child(body)
	Billboards.build(root, BOARDS, ground)
	return root


## Is this spot too close to a post for a tree or a bush?
static func near_post(x: float, z: float) -> bool:
	for s: Array in stores():
		if Vector2(x - float(s[2]), z - float(s[3])).length_squared() < PLANTS_CLEAR_M * PLANTS_CLEAR_M:
			return true
	for b: Array in BOARDS: # a palm in front of the paper hides the joke
		if Vector2(x - float(b[1]), z - float(b[2])).length_squared() < 64.0:
			return true
	return false
