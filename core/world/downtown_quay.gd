class_name DowntownQuay
extends RefCounted
## Sugar park, blocks 07/08. XZ are island metres, Y is relative to finished
## paving. The two tongues alone cross the service strip east of X -228.
## Unrun invariants: 1 mesh, 1 collider, 3 ground segments. Both 3.2 m gates
## terminate at X -226.8, Y 1.60. No fixtures within the 19 x 21 m cork slab
## or the Z -90 view except the low railing. The tank kit owns its own solids.
const W := preload("res://core/world/downtown_waterfront.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const BANK := -254.0
const SPINE := -251.45
const LAWN := -248.0
const EAST := -228.0
const SEAM := W.LANDING_NORTH.x - DowntownWalk.HALF
const N := -117.0
const NORTH_IN := -113.8
const S := -18.0
const SOUTH_IN := -21.2
const CORK := Rect2(-248.0,-53.0,19.0,21.0)
const WOOD := Color("bd713f")
const SLAT := Color("df985c")
const BLACK := Color("3d4749")
const EDGE := Color("8c502e")
const STONE := DowntownWalk.STONE
const CLEAR := DowntownWalk.HIDDEN
const TURF := Color("819642")
const MINT := Color("829d59")

var _kit := DowntownWalk.new()


static func build(chunk: DistrictChunk3D) -> bool:
	if not W.active or not is_instance_valid(chunk) or chunk.district_id != "downtown":
		return false
	var parent := chunk._gen_root
	if not is_instance_valid(parent) or parent.is_queued_for_deletion() or parent.has_node("SugarQuay"):
		return false
	var walk := parent.get_node_or_null("SteelWalk") as Node3D
	if not is_instance_valid(walk) or not walk.has_node("Promenade") or not _fits(chunk, walk):
		return false
	var park := DowntownQuay.new()
	park._ground()
	park._rail()
	for z: float in [-106.5, -76.5, -60.4, -25.4]:
		park._bench(z)
	for z: float in [-109.4, -73.5, -63.3, -28.4]:
		park._border(z)
	for p: Vector3 in [Vector3(-231.8,4.2,-105.0), Vector3(-232.6,3.9,-74.8),
			Vector3(-231.3,4.6,-62.1), Vector3(-235.6,3.8,-25.2)]:
		park._tree(p)
	park._attach(chunk)
	return true


static func _fits(chunk: DistrictChunk3D, walk: Node3D) -> bool:
	if not chunk.global_basis.is_equal_approx(Basis.IDENTITY) or walk.is_queued_for_deletion():
		return false
	var local: PackedVector3Array = walk.get_meta(&"ground", PackedVector3Array())
	var lower := chunk.global_transform * local
	if lower.size() != 8 or not lower[0].is_equal_approx(W.LANDING_NORTH) or not lower[-1].is_equal_approx(W.LANDING_SOUTH):
		return false
	if lower[1].x < lower[0].x or lower[-2].x < lower[-1].x or absf(lower[-1].x-lower[0].x) > 0.001:
		return false
	var zone := AABB(Vector3(BANK,0,N), Vector3(SEAM-BANK,8,S-N))
	if VegetationPlacement.intersects_demo_bridge_corridor(zone):
		return false
	for seg: Dictionary in chunk._road_segments:
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var test := zone.grow(float(seg["half_w"]) + 1.0)
		var p := Vector3(a.x,W.PAVING,a.y)
		var q := Vector3(b.x,W.PAVING,b.y)
		if test.has_point(p) or test.intersects_segment(p,q) != null:
			return false
	var terrain := WorldRegistry.terrain_node as IslandTerrain3D
	if not is_instance_valid(terrain) or not terrain._road_carving_active:
		return false
	# Include the settled 7.5 m lattice and both ends of the waterfront strip.
	for i in 15:
		var z := clampf(-120.0+7.5*i,N,S)
		for x: float in [BANK,-247.5,-240.0,-232.5,EAST,SEAM]:
			var h := terrain.sample_mesh_height(x,z)
			if not is_finite(h) or h > W.PAVING-0.01 or h < W.PAVING-0.18:
				return false
			if h <= WorldRegistry.get_water_level_at(Vector3(x,h,z)):
				return false
	return true


func _attach(chunk: DistrictChunk3D) -> void:
	var root := Node3D.new()
	root.name = &"SugarQuay"
	root.position = chunk.to_local(Y*W.PAVING)
	var a := Vector3(SPINE,W.PAVING,W.LANDING_NORTH.z)
	var b := Vector3(SPINE,W.PAVING,W.LANDING_SOUTH.z)
	# Registration continues over the existing flat pads to close the 1.8 m
	# centreline gap. The physical mesh stops at the pad edges.
	var lines: Array[PackedVector3Array] = [PackedVector3Array([a,b]),
			PackedVector3Array([a,W.LANDING_NORTH]), PackedVector3Array([b,W.LANDING_SOUTH])]
	root.set_meta(&"segments", lines)
	root.set_meta(&"playground_xz", CORK)
	_kit._ground.attach(root, &"QuayFloor", true)
	var cell: DowntownWalk.Cell = _kit._cells[0]
	cell.attach(root,0,chunk._low_quality,DowntownWalk._finish())
	chunk._gen_root.add_child(root)
	chunk.footpaths.append_array(lines)


func _flat(x0: float, x1: float, z0: float, z1: float, paint: Color, solid := false) -> void:
	_kit._quad(Vector3(x0,0,z0), Vector3(x1,0,z0), Vector3(x1,0,z1), Vector3(x0,0,z1),
			Y,paint,0,_kit._ground if solid else null)


func _ground() -> void:
	# Five coplanar collision panels. No second surface under the steel walk.
	_flat(BANK,EAST,N,NORTH_IN,CLEAR,true)
	_flat(BANK,EAST,NORTH_IN,SOUTH_IN,CLEAR,true)
	_flat(BANK,EAST,SOUTH_IN,S,CLEAR,true)
	_flat(EAST,SEAM,N,NORTH_IN,CLEAR,true)
	_flat(EAST,SEAM,SOUTH_IN,S,CLEAR,true)
	# Cut stone, narrow iron inlay and a separate furnishing strip. All joints
	# are real colour boundaries in the floor rather than floating decals.
	_flat(BANK,-253.49,N,S,Color("a09279"))
	_flat(-253.49,-253.40,N,S,BLACK)
	_flat(-249.72,-249.57,N,S,EDGE)
	_flat(-249.57,LAWN,N,S,Color("ae9878"))
	for i in 50:
		var z := lerpf(N,S,float(i)/50.0)
		var end := lerpf(N,S,float(i+1)/50.0)
		_flat(-253.40,-249.72,z,end-0.019,STONE.lightened(float((i*7)%5)*0.017))
		_flat(-253.40,-249.72,end-0.019,end,Color("786f62"))
	_flat(LAWN,SEAM,N,NORTH_IN,STONE)
	_flat(LAWN,SEAM,SOUTH_IN,S,STONE)
	_grass(NORTH_IN,-56.2)
	_flat(LAWN,EAST,-56.2,CORK.position.y,STONE)
	_flat(LAWN,CORK.end.x,CORK.position.y,CORK.end.y,Color("b67651"))
	_flat(CORK.end.x,EAST,CORK.position.y,CORK.end.y,Color("a58f72"))
	_flat(LAWN,EAST,CORK.end.y,-28.8,STONE)
	_grass(-28.8,SOUTH_IN)
	var a := Vector3(BANK,0,N)
	var b := Vector3(BANK,0,S)
	_kit._quad(a,b,b-Y*1.35,a-Y*1.35,-X,DowntownWalk.SHADOW)


func _grass(lo: float, hi: float) -> void:
	# Low weathered edging and lengthwise mowing stripes. The middle stays
	# entirely open for the view from N90 and the long view toward the bridge.
	_flat(LAWN,LAWN+0.13,lo,hi,EDGE)
	_flat(EAST-0.13,EAST,lo,hi,EDGE)
	for i in 9:
		var x := lerpf(LAWN+0.13,EAST-0.13,float(i)/9.0)
		var end := lerpf(LAWN+0.13,EAST-0.13,float(i+1)/9.0)
		_flat(x,end,lo,hi,TURF if i%2 == 0 else TURF.lightened(0.06))


func _rail() -> void:
	var a := Vector3(BANK+0.23,0,N+0.07)
	var b := Vector3(a.x,0,S-0.07)
	_kit._beam(a+Y*0.55,b+Y*0.55,X*0.064,Y*0.55,CLEAR,0,_kit._ground)
	_kit._beam(a+Y*1.06,b+Y*1.06,X*0.067,Y*0.04,DowntownWalk.ZINC)
	_kit._beam(a+Y*0.09,b+Y*0.09,X*0.053,Y*0.052,BLACK)
	for h: float in [0.27,0.46,0.65,0.84]:
		_kit._beam(a+Y*h,b+Y*h,X*0.009,Y*0.009,DowntownWalk.CABLE,1,null,false)
	for i in 43:
		var p := a.lerp(b,float(i)/42.0)
		_kit._beam(p,p+Y*1.03,X*0.037,Z*0.037,BLACK,0,null,false)
		_kit._beam(p,p+Y*0.18,X*0.065,Z*0.066,EDGE,1)
		if i == 42:
			continue
		# Thin welded mesh reads only at walking distance.
		for j in range(1,8):
			var q := a.lerp(b,(float(i)+float(j)/8.0)/42.0)
			for normal: Vector3 in [X,-X]:
				var foot := q+Y*0.14
				_kit._quad(foot-Z*0.006,foot+Z*0.006,q+Y*1.03+Z*0.006,q+Y*1.03-Z*0.006,normal,BLACK,2)


func _bench(z: float) -> void:
	var p := Vector3(-248.93,0,z)
	var seat := p+Y*0.44
	var back := p+X*0.275+Y*0.70
	var rise := (Y+X*0.18).normalized()
	var face := (X-Y*0.18).normalized()
	_kit._beam(seat-Z*1.18,seat+Z*1.18,X*0.275,Y*0.046,WOOD,0,_kit._ground)
	_kit._beam(back-Z*1.18,back+Z*1.18,face*0.033,rise*0.212,WOOD,0,_kit._ground)
	for side: float in [-1.0,1.0]:
		var leg := p+Z*0.90*side
		_kit._beam(leg,leg+Y*0.407,X*0.155,Z*0.037,BLACK)
		_kit._beam(leg+X*0.206,leg+X*0.31+Y*0.85,face*0.029,Z*0.030,BLACK,1)
	for j in 4:
		var plank := seat+X*(0.134*(float(j)-1.5))+Y*0.05
		_kit._beam(plank-Z*1.17,plank+Z*1.17,X*0.061,Y*0.006,SLAT,1)
		plank = back+rise*(0.103*(float(j)-1.5))-face*0.036
		_kit._beam(plank-Z*1.17,plank+Z*1.17,rise*0.045,face*0.005,SLAT,1)


func _border(z: float) -> void:
	var p := Vector3(-248.95,0,z)
	_kit._beam(p+Y*0.13-Z*1.12,p+Y*0.13+Z*1.12,Y*0.13,X*0.54,EDGE,0,_kit._ground)
	for j in 5:
		var shrub := p+Y*0.41+Z*(j-2)*0.44+X*(0.11 if j%2 != 0 else -0.11)
		_crown(shrub,0.36,0.29,float(j),MINT if j%2 != 0 else Color("657f37"),0)
		var flower := shrub+Y*0.23-X*0.22
		_kit._beam(flower,flower+Y*0.09,X*0.067,Z*0.067,Color("e9bd4c"),2)


func _tree(p: Vector3) -> void:
	var foot := p*Vector3(1,0,1)
	var fork := foot+Y*2.35
	_kit._beam(foot,p,X*0.105,Z*0.105,Color("694836"),0,_kit._ground)
	_crown(p,1.42,1.55,p.z,TURF,0)
	for s: float in [-1.0,1.0]:
		var tip := p+Vector3(0.76*s,-0.43,0.87*s)
		var across := (tip-fork).cross(Y).normalized()
		_kit._beam(fork,tip,across*0.061,(tip-fork).cross(across).normalized()*0.061,EDGE,1)
		_crown(tip,1.13,1.10,p.x*s,Color("628441"),1)
	_crown(p+Y*1.03,1.02,0.86,p.x,Color("a4b34a"),1)


func _crown(p: Vector3, radius: float, height: float, yaw: float, leaf: Color, detail: int) -> void:
	var rim := PackedVector3Array()
	for i in 4:
		rim.append(X.rotated(Y,yaw+i*PI*0.5)*radius)
	for side: float in [-1.0,1.0]:
		var cap := p+Y*height*side
		var tint := leaf if side > 0.0 else leaf.darkened(0.24)
		for i in 4:
			var u := rim[i]
			var v := rim[(i+1)%4]
			_kit._quad(p+u,p+v,cap+v*0.48,cap+u*0.48,u+v,tint,detail)
		_kit._quad(cap+rim[0]*0.48,cap+rim[1]*0.48,cap+rim[2]*0.48,cap+rim[3]*0.48,Y*side,tint,detail)
