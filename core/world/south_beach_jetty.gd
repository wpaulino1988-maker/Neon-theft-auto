class_name SouthBeachJetty
extends Node3D
## Code-built jetty off South Beach for the starter boats (Will's decision 9, 2026-12-20:
## "Make a jetty and dock for them"). A fixed timber pier runs from the sand below the coastal
## ring road out past the surf line, a short gangway steps down to a low floating dock (a
## T-head across the end), and the speedboat, Harbor Skiff and rowboat lie at the dock's south
## face (Will, 2026-12-22: "We have boats you could have used"; the jetski and Mini-Sub that lay
## here are plain blocks, still in the sandbox menu). Getting out lands on the dock. Everything is in world coordinates under a node at the origin.
## Built from MainBootstrapper._spawn_starter_fleet; checked by tests/starter_fleet_audit.gd.

## Fixed pier: centre x, from the sand (z start) to the gangway (z end); top 0.85 m above the sea.
const PIER_X := 475.0
const PIER_WIDTH := 3.5
const PIER_Z0 := 697.0
const PIER_Z1 := 737.0
const PIER_TOP := 0.85
## Floating dock (T-head): x range, z range, top 0.5 m above the sea (low enough that a boat's
## exit ray passes over it, see find_safe_exit's 1.0 / 1.1 m heights above the hull origin).
const DOCK_X0 := 459.0
const DOCK_X1 := 491.0
const DOCK_Z0 := 741.0
const DOCK_Z1 := 745.0
const DOCK_TOP := 0.5
## Gap between the dock edge and a moored hull.
const BERTH_GAP := 0.5
## Berths along the dock's south face: [vehicle key, x, half length, half beam]. Moored stern to
## the dock with the bow out to sea (yaw 0, +Z south), so holding forward pulls straight out into
## open water. Moored in a row bow to stern, the speedboat drove into the jetski ahead of it (demo
## play 2026-12-22). Getting out steps back onto the dock behind the stern.
const BERTHS := [
	["speedboat", 466.0, 5.0, 1.2], # the 10 m speedboat (WatercraftVehicle.SPEEDBOAT_SIZE)
	["boat_fishing", 476.0, 1.6, 0.66], # the Harbor Skiff
	["boat_old_rowboat", 483.0, 2.35, 0.95], # its oars reach 2.3 m each side
]
const BERTH_YAW := 0.0
const GROUP := &"south_beach_jetty"
const CULL_M := 480.0

var _wood: Material
var _wood_dark: Material
var _deck: Material
var _metal: Material
var _coastal_root: Node3D = null


## World position of berth i (spawn height 0.5 m; the hull settles onto the water).
static func berth_position(i: int) -> Vector3:
	var b: Array = BERTHS[i]
	return Vector3(float(b[1]), 0.5, DOCK_Z1 + BERTH_GAP + float(b[2]))  # b[2]: half length


func _ready() -> void:
	name = "SouthBeachJetty"
	_wood = Build.landmark_mat("wood", Color(0.46, 0.32, 0.20), 0.88)
	_wood_dark = Build.landmark_mat("wood", Color(0.30, 0.22, 0.15), 0.92)
	_deck = Build.landmark_mat("wood", Color(0.56, 0.42, 0.29), 0.86)
	_metal = Build.metal(Color(0.18, 0.19, 0.20), 0.6, 0.5)
	_coastal_root = Node3D.new()
	_coastal_root.name = "CoastalDockVisuals"
	_build_pier()
	_build_gangway()
	_build_dock()
	# Hold-to-dock berths along the dock's south face (Will, 2026-12-21).
	for b: Array in BERTHS:
		BoatBerth.place_local(self, Vector3(float(b[1]), 0.0, DOCK_Z1), Vector3(0.0, 0.0, 1.0), 9.0)
	_build_lamps()
	Build.merge_static_meshes(self)
	for c in get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).visibility_range_end = CULL_M
	if _coastal_root.get_child_count() > 0:
		add_child(_coastal_root)
	else:
		_coastal_root.free()
	_coastal_root = null


func _solid(size: Vector3, pos: Vector3, mat: Material, rot_deg := Vector3.ZERO) -> StaticBody3D:
	var body := Build.add_solid_box(self, size, pos, mat, PhysicsLayers.STATIC, rot_deg)
	body.add_to_group(GROUP)
	return body


func _collider(size: Vector3, pos: Vector3, rot_deg := Vector3.ZERO) -> void:
	var body := Build.static_box_body(size, pos, PhysicsLayers.STATIC)
	body.rotation_degrees = rot_deg
	body.add_to_group(GROUP)
	add_child(body)


func _piling(x: float, z: float, top: float) -> void:
	# Visual only (no collider), so a boat never snags on one; reaches well into the sea bed.
	var floor_y := WorldRegistry.get_terrain_height(x, z)
	var bottom := minf(floor_y, -0.5) - 1.0
	var h := top - bottom
	var mi := Build.put_cyl(self, 0.17, h, Vector3(x, bottom + h * 0.5, z), _wood_dark, 8)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_pier() -> void:
	var length := PIER_Z1 - PIER_Z0
	var zc := (PIER_Z0 + PIER_Z1) * 0.5
	var use_pier_glb := CoastalModelLibrary.has_model("second_set", "Pier-section")
	if use_pier_glb:
		_collider(Vector3(PIER_WIDTH, 0.4, length), Vector3(PIER_X, PIER_TOP - 0.2, zc))
		var pier_tfs: Array[Transform3D] = []
		var z_sec := PIER_Z0 + 2.0
		while z_sec < PIER_Z1 - 0.01:
			pier_tfs.append(Transform3D(Basis.IDENTITY, Vector3(PIER_X, PIER_TOP - 0.053, z_sec)))
			z_sec += 4.0
		CoastalModelLibrary.add_multimesh_lod_pair(_coastal_root, "second_set", "Pier-section", pier_tfs, 70.0, CULL_M, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	else:
		_solid(Vector3(PIER_WIDTH, 0.4, length), Vector3(PIER_X, PIER_TOP - 0.2, zc), _deck)
	# Ramp up from the sand (terrain ~0.71 m at the land end) so nobody trips on the step.
	var sand_y := WorldRegistry.get_terrain_height(PIER_X, PIER_Z0 - 2.5)
	var rise := PIER_TOP - sand_y
	if rise > 0.03:
		var run := 2.6
		var ang := atan2(rise, run)
		var ramp_len := sqrt(run * run + rise * rise) + 0.3
		_solid(Vector3(PIER_WIDTH, 0.2, ramp_len), Vector3(PIER_X, (PIER_TOP + sand_y) * 0.5 - 0.1, PIER_Z0 - run * 0.5), _deck, Vector3(-rad_to_deg(ang), 0.0, 0.0))
	# Rail colliders (always kept solid so nobody walks off the pier).
	for side: float in [-1.0, 1.0]:
		var rx := PIER_X + side * (PIER_WIDTH * 0.5 - 0.08)
		_collider(Vector3(0.1, 1.0, length), Vector3(rx, PIER_TOP + 0.5, zc))
		if not use_pier_glb:
			var sx := PIER_X + side * (PIER_WIDTH * 0.5 - 0.06)
			var trim := Build.put_box(self, Vector3(0.14, 0.32, length), Vector3(sx, PIER_TOP - 0.3, zc), _wood_dark)
			trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var z := PIER_Z0 + 1.0
			while z < PIER_Z1:
				_piling(PIER_X + side * (PIER_WIDTH * 0.5 - 0.25), z, PIER_TOP - 0.2)
				z += 5.0
			var rail := Build.put_box(self, Vector3(0.12, 0.1, length), Vector3(rx, PIER_TOP + 1.0, zc), _wood)
			rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var mid := Build.put_box(self, Vector3(0.08, 0.08, length), Vector3(rx, PIER_TOP + 0.55, zc), _wood)
			mid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			z = PIER_Z0
			while z <= PIER_Z1 + 0.01:
				var post := Build.put_box(self, Vector3(0.14, 1.05, 0.14), Vector3(rx, PIER_TOP + 0.5, z), _wood)
				post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				z += 2.5


func _build_gangway() -> void:
	# Short end rails either side of the gangway at the pier head.
	var gap := (PIER_WIDTH - 2.6) * 0.5
	for side: float in [-1.0, 1.0]:
		var ex := PIER_X + side * (1.3 + gap * 0.5)
		_collider(Vector3(gap, 1.0, 0.1), Vector3(ex, PIER_TOP + 0.5, PIER_Z1 - 0.08))
		var end_rail := Build.put_box(self, Vector3(gap, 0.1, 0.12), Vector3(ex, PIER_TOP + 1.0, PIER_Z1 - 0.08), _wood)
		end_rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var run := DOCK_Z0 - PIER_Z1
	var drop := PIER_TOP - DOCK_TOP
	var ang := atan2(drop, run)
	var glen := sqrt(run * run + drop * drop) + 0.5
	var zc := (PIER_Z1 + DOCK_Z0) * 0.5
	var use_gw_glb := CoastalModelLibrary.has_model("second_set", "Gangway")
	if use_gw_glb:
		_collider(Vector3(2.6, 0.2, glen), Vector3(PIER_X, (PIER_TOP + DOCK_TOP) * 0.5 - 0.1, zc), Vector3(rad_to_deg(ang), 0.0, 0.0))
		for side: float in [-1.0, 1.0]:
			var rx := PIER_X + side * 1.25
			var mid_y := (PIER_TOP + DOCK_TOP) * 0.5
			_collider(Vector3(0.08, 1.0, glen), Vector3(rx, mid_y + 0.5, zc), Vector3(rad_to_deg(ang), 0.0, 0.0))
		var built := CoastalModelLibrary.build_lod_node(
			"second_set", "Gangway", 65.0, CULL_M,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			{"Hinge": ["Moving | hinge"]}
		)
		if not built.is_empty():
			var pivot := Node3D.new()
			pivot.name = "GangwayPivot"
			pivot.position = Vector3(PIER_X, PIER_TOP - 0.053, PIER_Z1)
			pivot.rotation_degrees = Vector3(rad_to_deg(ang), 0.0, 0.0)
			var gw := built["root"] as Node3D
			gw.position = Vector3(0.0, 0.0, run * 0.5)
			pivot.add_child(gw)
			_coastal_root.add_child(pivot)
	else:
		_solid(Vector3(2.6, 0.2, glen), Vector3(PIER_X, (PIER_TOP + DOCK_TOP) * 0.5 - 0.1, zc), _deck, Vector3(rad_to_deg(ang), 0.0, 0.0))
		for side: float in [-1.0, 1.0]:
			var rx := PIER_X + side * 1.25
			var mid_y := (PIER_TOP + DOCK_TOP) * 0.5
			_collider(Vector3(0.08, 1.0, glen), Vector3(rx, mid_y + 0.5, zc), Vector3(rad_to_deg(ang), 0.0, 0.0))
			var rail := Build.put_box(self, Vector3(0.07, 0.07, glen), Vector3(rx, mid_y + 0.95, zc), _metal)
			rail.rotation_degrees = Vector3(rad_to_deg(ang), 0.0, 0.0)
			rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_dock() -> void:
	var w := DOCK_X1 - DOCK_X0
	var d := DOCK_Z1 - DOCK_Z0
	var xc := (DOCK_X0 + DOCK_X1) * 0.5
	var zc := (DOCK_Z0 + DOCK_Z1) * 0.5
	_solid(Vector3(w, 0.35, d), Vector3(xc, DOCK_TOP - 0.175, zc), _deck)
	# Floats under the deck (12x Pontoon-float modular drums).
	if CoastalModelLibrary.has_model("second_set", "Pontoon-float"):
		var float_tfs: Array[Transform3D] = []
		for i in 6:
			var fx := DOCK_X0 + 2.5 + float(i) * (w - 5.0) / 5.0
			for fz: float in [DOCK_Z0 + 0.9, DOCK_Z1 - 0.9]:
				float_tfs.append(Transform3D(Basis.IDENTITY, Vector3(fx, DOCK_TOP - 0.72, fz)))
		CoastalModelLibrary.add_multimesh_lod_pair(_coastal_root, "second_set", "Pontoon-float", float_tfs, 55.0, CULL_M, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	else:
		for i in 6:
			var fx := DOCK_X0 + 2.5 + float(i) * (w - 5.0) / 5.0
			for fz: float in [DOCK_Z0 + 0.9, DOCK_Z1 - 0.9]:
				var drum := Build.put_box(self, Vector3(2.0, 0.4, 1.2), Vector3(fx, DOCK_TOP - 0.5, fz), _metal)
				drum.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Modular EPDM fenders along the 32 m south berth face (20 x 1.6 m, ribs face +Z).
	if CoastalModelLibrary.has_model("second_set", "Dock-fender"):
		var fender_tfs: Array[Transform3D] = []
		var count := int(round(w / 1.6))
		for i in count:
			var fx := DOCK_X0 + 0.8 + float(i) * 1.6
			fender_tfs.append(Transform3D(Basis.IDENTITY, Vector3(fx, DOCK_TOP - 0.25, DOCK_Z1)))
		CoastalModelLibrary.add_multimesh_lod_pair(_coastal_root, "second_set", "Dock-fender", fender_tfs, 55.0, CULL_M, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	else:
		var fender := Build.put_box(self, Vector3(w, 0.22, 0.12), Vector3(xc, DOCK_TOP - 0.2, DOCK_Z1 + 0.04), _wood_dark)
		fender.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Corner guide pilings (visual only) and cleats at each berth's bow and stern.
	for px: float in [DOCK_X0 + 0.3, DOCK_X1 - 0.3]:
		for pz: float in [DOCK_Z0 + 0.3, DOCK_Z1 - 0.3]:
			_piling(px, pz, DOCK_TOP + 1.1)
	if CoastalModelLibrary.has_model("second_set", "Mooring-cleat"):
		var cleat_tfs: Array[Transform3D] = []
		for b: Array in BERTHS:
			var half_beam := float(b[3])
			for dx: float in [-half_beam, half_beam]:
				cleat_tfs.append(Transform3D(Basis.IDENTITY, Vector3(float(b[1]) + dx, DOCK_TOP, DOCK_Z1 - 0.25)))
		CoastalModelLibrary.add_multimesh_lod_pair(_coastal_root, "second_set", "Mooring-cleat", cleat_tfs, 40.0, CULL_M, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	else:
		for b: Array in BERTHS:
			var half_beam := float(b[3])
			for dx: float in [-half_beam, half_beam]:
				var cleat := Build.put_box(self, Vector3(0.34, 0.1, 0.12), Vector3(float(b[1]) + dx, DOCK_TOP + 0.06, DOCK_Z1 - 0.25), _metal)
				cleat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_lamps() -> void:
	# Warm lamp posts at the land end and the dock corners (night-aware lens shader).
	var spots: Array[Vector3] = [
		Vector3(PIER_X - PIER_WIDTH * 0.5 + 0.08, PIER_TOP, PIER_Z0 + 0.3),
		Vector3(PIER_X + PIER_WIDTH * 0.5 - 0.08, PIER_TOP, PIER_Z0 + 0.3),
		Vector3(DOCK_X0 + 0.6, DOCK_TOP, DOCK_Z0 + 0.4),
		Vector3(DOCK_X1 - 0.6, DOCK_TOP, DOCK_Z0 + 0.4),
	]
	if CoastalModelLibrary.has_model("second_set", "Pier-lantern"):
		var lens_mat := WorldPropAssets.get_lamp_lens_mat(Color(1.0, 0.78, 0.42))
		var sep := {"LanternLens": ["Optic | Lantern lens"]}
		for i in spots.size():
			var built := CoastalModelLibrary.build_lod_node(
				"second_set", "Pier-lantern", 55.0, CULL_M,
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, sep, ["LanternLens"]
			)
			if built.is_empty():
				continue
			var ln := built["root"] as Node3D
			ln.name = "PierLantern_%d" % i
			ln.position = spots[i]
			for gdict: Dictionary in [built["groups_near"] as Dictionary, built["groups_far"] as Dictionary]:
				for lmi: MeshInstance3D in (gdict.get("LanternLens", []) as Array):
					lmi.material_override = lens_mat
			_coastal_root.add_child(ln)
		return
	var glow := Build.glow(Color(1.0, 0.78, 0.42), 2.2)
	for p in spots:
		var pole := Build.put_cyl(self, 0.06, 2.6, p + Vector3(0.0, 1.3, 0.0), _metal, 6)
		pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var bulb := Build.put_sphere(self, 0.2, p + Vector3(0.0, 2.7, 0.0), glow)
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
