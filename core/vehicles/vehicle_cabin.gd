extends RefCounted
## Add stock furnishings once to raw body space, before VehicleVisuals rotates the body.
## Local +Z is forward, +X is the driver's left. Measurements use body-local centimetres.

# Authored interiors with independent trim, cockpit geometry, steering or seating.
const PRESERVE := {
	"fender_blender":"open roadster with exposed original controls",
	"ferrari_f40":"cockpit panels, instruments, dials and upholstery",
	"ghs_sports_car":"fitted leather, screen, speaker grilles and wood trim",
	"gmc_motorhome":"dedicated full-length interior",
	"lime_and_punishment":"alcantara seats, cage and dashboard",
	"mclaren_elva":"open leather cockpit and half windshield",
	"police_crown_vic":"original terminal, steering wheel and upholstered seats",
	"rattle_cage":"exposed seats and integrated roll cage",
	"reheat_88":"carpet, leather, perforated inserts and piping",
	"tesla_model_3":"original seats, belts, carpet and display",
	"town_bus":"passenger seats, handrails and driver area",
	"toyota_ae86":"original right-side wheel, seatbelts and trim",
	"toyota_celica":"original gauge needles, seats and stitching",
	"toyota_hilux":"steering, seat mechanism and fitted upholstery",
}

# Only two cars have no existing seat backs. Body-local fit, in cm:
# half-width, belt line, cowl, front seat Z, floor, seat top, rear limit,
# driver X, steering Z, rear row [Z, top], upholstery and piping.
const FULL := {
	"four_sight": [68,98,60,-23,41,122,-124,35,21,[[-96,109]],"494850","f18448"],
	"pocket_mustard": [64,98,43,-35,39,124,-155,33,8,[[-112,121]],"33416b","ebbb30"],
}

# Stock upholstery, piping, front inserts, rear inserts, controls.
# Insert = [centre X, width, bottom Y, bottom Z, top Y, top Z], in cm.
# Measured independently on the two sides of each imported cabin.
const TRIM := {
	"audi_r8_v10": ["413e44","cd4f38",[[36,32,66,-17.5,99,-22.8],[-36,32,66,-17.5,99,-22.9],[36,8,102,-23.1,111,-25.6],[-36,8,102,-23.1,111,-25.6]],[],[[0,32,69,54.7,78,53.7]]],
	"bmw_e34": ["494450","c49463",[[36,24,72,-11.5,96,-20.1],[-36,24,72,-11.4,96,-20.1],[36,16,99,-19.9,111,-21.9],[-40,16,99,-19.9,111,-21.9]],[[36,32,72,-102.8,99,-115.4],[-36,32,72,-103,102,-117.1]],[[0,32,75,60.3,87,63.2]]],
	"bmw_e36_m3": ["384454","6999c5",[[32,16,72,-19.2,87,-22.4],[-32,16,72,-19.2,87,-22.4],[32,16,108,-25.1,114,-25.1],[-32,16,108,-25.1,114,-25.1]],[[36,32,72,-127,90,-127.8],[-36,32,72,-127,90,-127.8]],[[0,24,78,63.8,87,64.8]]],
	"bmw_m3_e30": ["46434a","b75242",[[32,32,72,-24.7,84,-29],[-36,32,72,-23.6,84,-27.9],[32,16,90,-28.3,102,-32.3],[-36,16,90,-27.1,102,-31.1]],[],[[0,16,75,52.9,84,53]]],
	"lamborghini_countach": ["773534","d7b58f",[[28,16,84,-30.6,96,-30.9],[-36,16,84,-28.4,96,-28.6]],[],[]],
	"mclaren_f1_1993": ["373840","df643d",[[0,16,63,-15.4,81,-17.9],[0,8,84,-18.1,90,-18.4]],[],[]],
	"mercedes_maybach_2022": ["bba285","644936",[[48,32,81,1.4,111,-11.2],[-44,32,81,-1.8,111,-14.4],[48,16,120,-12.5,129,-15.5],[-40,16,114,-15.5,123,-16.1]],[[48,24,81,-100.6,105,-116.2],[-40,32,81,-103.7,105,-119.3]],[[0,16,81,66,96,73.3]]],
	"oldsmobile_cutlass_71": ["694442","d0a171",[[40,32,84,-16.9,99,-22],[-40,32,84,-16.9,99,-22],[40,24,105,-22.8,111,-21.9],[-40,24,105,-22.8,111,-21.9]],[[36,32,84,-114.4,105,-114.4],[-36,32,84,-114.4,105,-114.4]],[[0,32,84,59,99,59]]],
	"passenger_compact": ["3a5060","d0b552",[[36,16,99,-46.1,132,-52],[-40,16,99,-41.1,129,-46.4]],[[36,24,99,-140.5,111,-142.7],[-28,24,99,-136.3,129,-141.7]],[[40,16,114,54.8,123,57.2]]],
	"passenger_coupe": ["5b4553","bc9479",[[36,32,81,-57.5,105,-61.8],[-40,32,81,-55.2,102,-58.9]],[],[[36,16,87,34.2,96,36.6]]],
	"passenger_hatchback": ["424654","bb9b47",[[32,16,87,-31.1,114,-35.8],[-32,16,87,-31.3,114,-36.1]],[[36,32,84,-117.8,99,-120.4],[-32,32,84,-118,99,-120.6]],[[36,16,96,58.2,105,60.7]]],
	"passenger_minivan": ["665f55","bbb394",[[44,32,111,39.7,138,34.9],[-40,32,111,36.4,138,31.7]],[[40,32,111,-84.2,141,-89.5],[-32,32,111,-87,135,-91.3]],[[44,8,126,114.3,132,115.9]]],
	"passenger_offroad": ["4a5047","d79d42",[[40,32,126,-45.7,156,-50.9],[-44,32,126,-45.7,156,-51]],[[40,32,120,-136.6,156,-143],[-40,32,120,-136.6,156,-143]],[[48,16,135,29.6,144,32.1]]],
	"passenger_pickup": ["55463d","cf7e4e",[[36,32,111,28.9,135,24.7],[-36,32,111,28.9,135,24.7]],[],[[40,16,117,91.9,126,94.3]]],
	"passenger_sedan": ["4d555e","8eafbd",[[36,24,87,-14.8,114,-19.6],[-36,24,87,-15.1,114,-19.9]],[[44,32,81,-106.9,108,-111.7],[-40,32,81,-107.2,108,-112]],[[36,16,93,63.4,102,65.8]]],
	"passenger_sport": ["414146","c7413a",[[36,32,60,-31,93,-44.8],[-32,32,60,-32,93,-45.8]],[],[[36,16,75,57.9,84,60.6]]],
	"passenger_suv": ["5a4f46","c99868",[[44,32,117,-11.3,144,-16.1],[-40,32,117,-11,141,-15.3]],[[32,32,114,-99.6,144,-104.9],[-32,32,114,-99.4,144,-104.7]],[[44,24,120,64.6,129,67.1]]],
	"passenger_wagon": ["485266","a59478",[[40,24,90,-12.4,117,-17.2],[-32,24,90,-17.2,117,-21.9]],[[36,24,81,-106.4,111,-111.7],[-36,24,81,-111.1,111,-116.4]],[[36,8,102,69.5,108,71.1]]],
	"porsche_911_930": ["67483f","cbaa77",[[28,16,78,-34.7,102,-42.2],[-32,16,81,-34.8,102,-41.2]],[],[[28,16,78,50.4,84,48.8]]],
	"porsche_911_carrera_4s": ["48464c","d8b572",[[32,8,78,-41.3,90,-45.1],[-32,8,78,-41.3,90,-45.1]],[],[]],
}


static var _geometry: Dictionary = {}
static var _finish: StandardMaterial3D


static func apply(body: Node3D, id: String) -> void:
	if body == null or (not FULL.has(id) and not TRIM.has(id)) or body.has_node("TrimPack"):
		return
	if not _geometry.has(id):
		if _finish == null:
			_finish = StandardMaterial3D.new()
			_finish.resource_name = "Woven upholstery"
			_finish.vertex_color_use_as_albedo = true
			_finish.vertex_color_is_srgb = true
			_finish.roughness = 0.73
		var builder := Furniture.new()
		_geometry[id] = builder.build(id, _finish)
	var part := MeshInstance3D.new()
	part.name = "TrimPack"
	part.mesh = _geometry[id]
	if id in VehicleVisuals.BACKWARDS_MODELS:
		part.rotation.y = PI
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(part)


class Furniture:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var distant := PackedInt32Array()
	var fine := false

	var trim := Color("3a414a")
	var upholstery := Color("4d535b")
	var pad := Color("626b75")
	var accent := Color("bd5c37")
	var metal := Color("a5a8ac")
	var rubber := Color("202126")
	var recess := Color("10161e")
	var readout := Color("89dbda")
	var w := 0.0
	var sill := 0.0
	var cowl := 0.0
	var back := 0.0
	var floor_y := 0.0
	var head := 0.0
	var tail := 0.0
	var driver_x := 0.0

	# Convex faces with one flat normal per face and Godot's clockwise front winding.
	func face(points: Array, outward: Vector3, color: Color) -> void:
		var origin := verts.size()
		var a: Vector3 = points[0]
		var b: Vector3 = points[1]
		var c: Vector3 = points[2]
		var normal := (b-a).cross(c-a).normalized()
		var reverse := normal.dot(outward) >= 0.0
		if not reverse:
			normal = -normal
		for point: Vector3 in points:
			verts.append(point)
			normals.append(normal)
			colors.append(color)
		for i in range(1, points.size()-1):
			var x := origin + i + int(reverse)
			var y := origin + i + int(not reverse)
			indices.append(origin)
			indices.append(x)
			indices.append(y)
			if not fine:
				distant.append(origin)
				distant.append(x)
				distant.append(y)

	func join_rings(lo: Array, hi: Array, center: Vector3, axis: Vector3, color: Color) -> void:
		for i in lo.size():
			var j := (i+1) % lo.size()
			var radial: Vector3 = (lo[i]+lo[j]+hi[i]+hi[j])*0.25-center
			face([lo[i],lo[j],hi[j],hi[i]],radial,color)
		face(lo,-axis,color)
		face(hi,axis,color)

	# Sloped cushion backs and tapered dashboards use the same closed section as the trim.
	func block(p: Vector3, size: Vector3, color: Color, rake := 0.0, taper := 1.0, bevel := 0.0) -> void:
		var x := size.x*0.5
		var y := size.y*0.5
		var z := size.z*0.5
		var lo := []
		var hi := []
		var b := minf(bevel,minf(x,z)*0.85)
		var outline := [Vector2(-x,-z),Vector2(x,-z),Vector2(x,z),Vector2(-x,z)]
		if b > 0:
			outline = [Vector2(-x+b,-z),Vector2(x-b,-z),Vector2(x,-z+b),Vector2(x,z-b),
				Vector2(x-b,z),Vector2(-x+b,z),Vector2(-x,z-b),Vector2(-x,-z+b)]
		for v: Vector2 in outline:
			lo.append(p+Vector3(v.x,-y,v.y-rake*0.5))
			hi.append(p+Vector3(v.x*taper,y,v.y+rake*0.5))
		join_rings(lo,hi,p,Vector3.UP,color)

	func rod(a: Vector3, b: Vector3, radius: float, color: Color, sides := 5) -> void:
		var axis := (b-a).normalized()
		var u := axis.cross(Vector3.UP if absf(axis.y)<0.95 else Vector3.RIGHT).normalized()
		var v := axis.cross(u)
		var lo := []
		var hi := []
		for i in sides:
			var angle := TAU*i/sides
			var offset := radius*(cos(angle)*u+sin(angle)*v)
			lo.append(a+offset)
			hi.append(b+offset)
		join_rings(lo,hi,(a+b)*0.5,axis,color)

	func wheel(p: Vector3, radius: float) -> void:
		var up := Vector3(0,0.94,0.342).normalized()
		var normal := Vector3.RIGHT.cross(up)
		var depth := normal*0.012
		rod(p,p+normal*0.19,0.039,rubber,7)
		var hub := p-normal*0.008
		rod(hub-depth,hub+depth,0.052,trim,8)
		for i in 16:
			var a := i*TAU/16.0
			var b := (i+1)*TAU/16.0
			var u := cos(a)*Vector3.RIGHT+sin(a)*up
			var v := cos(b)*Vector3.RIGHT+sin(b)*up
			var p0 := p+u*radius
			var p1 := p+v*radius
			var p2 := p+v*(radius-0.022)
			var p3 := p+u*(radius-0.022)
			var cover := accent if i == 4 else rubber
			face([p0-depth,p1-depth,p2-depth,p3-depth],-normal,cover)
			face([p0+depth,p1+depth,p2+depth,p3+depth],normal,cover)
			face([p0-depth,p1-depth,p1+depth,p0+depth],u+v,cover)
			face([p2-depth,p3-depth,p3+depth,p2+depth],-u-v,cover)
		for dir: Vector3 in [Vector3.RIGHT,Vector3.LEFT,-up]:
			rod(p+dir*0.036,p+dir*(radius-0.010),0.015,metal,4)
		rod(hub-depth*1.25,hub-depth,0.020,accent,6)

	func seat(x: float, z: float, width: float, top: float) -> void:
		var sitting := sill-0.295
		var tall := top-sitting
		var rise := tall*0.72
		var lean := minf(0.12,rise*0.26)
		var base := Vector3(x,sitting-0.055,z+0.19)
		var spine := Vector3(x,sitting+rise*0.49,z-lean*0.5)
		fine = false
		block(base,Vector3(width,0.13,0.435),upholstery,0.0,0.94,0.05)
		block(spine,Vector3(width,rise,0.115),upholstery,-lean,0.80,0.036)
		var top_z := z-lean
		var rest_h := tall-rise-0.018
		block(Vector3(x,top-rest_h*0.5,top_z),Vector3(width*0.54,rest_h,0.133),upholstery,-0.02,0.89,0.039)
		fine = true
		block(base+Vector3(0,0.068,0.01),Vector3(width*0.65,0.026,0.348),pad,0.0,0.95,0.02)
		block(spine+Vector3(0,0,0.065),Vector3(width*0.60,rise*0.89,0.025),pad,-lean*0.89,0.88)
		# Reheat-inspired saddle stitching, a padded crown and shoulder bolsters.
		for k in 4:
			var dy := (float(k)-1.5)*0.153
			block(spine+Vector3(0,rise*dy,0.079-lean*dy),Vector3(width*0.432,0.005,0.005),upholstery)
			block(base+Vector3(0,0.082,dy*0.46),Vector3(width*0.52,0.004,0.005),upholstery)
		var patch := Vector3(x,top-rest_h*0.49,top_z+0.066)
		block(patch,Vector3(width*0.34,rest_h*0.57,0.007),pad,-0.011)
		block(patch+Vector3(0,0.005,0.005),Vector3(width*0.205,0.009,0.004),accent)
		var buckle := Vector3(x-signf(x)*width*0.51,sitting+0.04,z+0.085)
		block(buckle,Vector3(0.033,0.079,0.05),rubber,0.019)
		block(buckle+Vector3(0,0.041,0.009),Vector3(0.023,0.005,0.032),Color("bf4338"))
		for side: float in [-1.0,1.0]:
			var edge := side*width
			block(spine+Vector3(edge*0.366,-0.01,0.06),Vector3(width*0.16,rise*0.87,0.10),
				upholstery,-lean*0.87,0.78,0.021)
			block(spine+Vector3(edge*0.281,0.0,0.085),Vector3(0.009,rise*0.82,0.011),accent,-lean*0.82)
			block(base+Vector3(edge*0.344,0.058,0.0),Vector3(width*0.135,0.082,0.357),upholstery,0.0,0.8,0.019)
			var post := Vector3(x+edge*0.145,sitting+rise-0.02,top_z)
			rod(post,post+Vector3.UP*0.066,0.009,metal,4)
			block(spine+Vector3(edge*0.146,rise*0.244,0.059),Vector3(width*0.17,0.038,0.012),rubber,-0.008)

	func bench(z: float, top: float) -> void:
		var sitting := sill-0.268
		var span := w*1.68
		var rise := top-sitting-0.113
		fine = false
		block(Vector3(0,sitting-0.043,z+0.175),Vector3(span,0.119,0.379),upholstery,0.0,0.94,0.035)
		block(Vector3(0,sitting+rise*0.5,z-0.045),Vector3(span,rise,0.113),upholstery,-0.096,0.93,0.038)
		for side: float in [-1.0,1.0]:
			var x := side*w*0.49
			fine = false
			block(Vector3(x,top-0.061,z-0.096),Vector3(0.211,0.122,0.113),upholstery,-0.016,0.90,0.036)
			fine = true
			block(Vector3(x,sitting+rise*0.5,z+0.021),Vector3(w*0.46,rise*0.88,0.027),pad,-0.084,0.9)
			block(Vector3(x*0.52,sitting+rise*0.5,z+0.024),Vector3(0.013,rise*0.87,0.019),accent,-0.084)

	func doors() -> void:
		var length := cowl-tail-0.12
		var middle := (tail+cowl)*0.5
		var height := sill-floor_y
		fine = false
		block(Vector3(0,floor_y,middle),Vector3(w*1.92,0.04,length+0.11),recess)
		for side: float in [-1.0,1.0]:
			fine = false
			block(Vector3(side*(w-0.019),floor_y+height*0.47,middle),Vector3(0.049,height*0.91,length),trim)
			fine = true
			block(Vector3(side*(w-0.05),sill-0.091,middle),Vector3(0.019,0.03,length*0.94),accent)
			block(Vector3(side*(w-0.069),sill-0.205,back+0.26),Vector3(0.078,0.062,0.403),pad,0.0,0.8,0.019)
			block(Vector3(side*(w-0.063),sill-0.13,back+0.384),Vector3(0.029,0.021,0.109),metal)
		fine = false
		block(Vector3(0,sill-0.075,tail+0.060),Vector3(w*1.87,0.06,0.152),trim)

	func dashboard(steer_z: float) -> void:
		var dash := Vector3(0,sill-0.087,cowl-0.123)
		var fascia := cowl-0.253
		fine = false
		block(dash,Vector3(w*1.91,0.177,0.253),trim,0.018,0.951,0.042)
		block(Vector3(driver_x,sill+0.016,fascia+0.056),Vector3(0.322,0.078,0.175),rubber,0.012,0.83,0.032)
		fine = true
		block(Vector3(0,sill-0.093,fascia),Vector3(w*1.74,0.028,0.021),accent)
		# Instrument cluster and tachometer. Dial faces look back toward the driver.
		for side: float in [-1.0,1.0]:
			var dial := Vector3(driver_x+side*0.061,sill-0.005,fascia-0.037)
			rod(dial,dial+Vector3.BACK*0.039,0.052,metal,10)
			rod(dial-Vector3.BACK*0.003,dial,0.043,recess,10)
			rod(dial-Vector3.BACK*0.006,dial+Vector3(side*0.023,0.026,-0.006),0.004,readout,4)
			for j in 7:
				var angle := PI*(j-0.5)/6.0
				var start := dial + Vector3(cos(angle)*0.035,sin(angle)*0.035,-0.005)
				block(start,Vector3(0.004,0.005,0.003),metal)
			var vent := Vector3(side*w*0.80,sill-0.054,fascia)
			block(vent,Vector3(0.107,0.047,0.018),rubber)
			for j in 2:
				block(vent+Vector3(0,j*0.014-0.007,-0.011),Vector3(0.093,0.004,0.005),metal)
		if steer_z != 0.0:
			wheel(Vector3(driver_x,sill-0.046,steer_z),0.148)
		var glove := Vector3(-w*0.49,sill-0.096,fascia-0.009)
		block(glove,Vector3(0.335,0.085,0.016),rubber)
		block(glove-Vector3.BACK*0.009,Vector3(0.321,0.076,0.009),trim)
		block(glove+Vector3(0,0.017,-0.016),Vector3(0.06,0.008,0.006),metal)
		var screen := Vector3(0,sill-0.058,fascia-0.017)
		block(screen,Vector3(0.21,0.133,0.039),recess)
		block(screen+Vector3(0,0.008,-0.021),Vector3(0.181,0.075,0.007),Color("2d5965"))
		for i in 3:
			var origin := screen+Vector3(-0.052+i*0.051,-0.048,-0.032)
			rod(origin,origin+Vector3.BACK*0.020,0.012,metal,6)
			block(screen+Vector3(-0.035,0.025-i*0.016,-0.026),Vector3(0.085-i*0.017,0.006,0.005),readout)

	func console_box() -> void:
		var shifter_z := back+(cowl-back)*0.51
		var height := sill-floor_y-0.226
		fine = false
		block(Vector3(0,floor_y+height*0.5,(back+cowl)*0.5),Vector3(0.178,height,cowl-back),rubber,0.0,0.85,0.025)
		fine = true
		block(Vector3(0,sill-0.207,back+0.105),Vector3(0.145,0.083,0.204),pad,0.0,0.93,0.029)
		var base := Vector3(0,sill-0.224,shifter_z)
		block(base,Vector3(0.12,0.024,0.145),metal)
		block(base+Vector3.UP*0.013,Vector3(0.09,0.018,0.105),rubber)
		var knob := base+Vector3(0,0.114,-0.036)
		rod(base,knob,0.011,metal,5)
		block(knob,Vector3(0.046,0.057,0.056),upholstery,0.004,0.85,0.015)

	# Chamfered and tapered pads sit directly on the stock seat. The rear ring
	# sinks 12 mm into the measured face and front shoulders roll into two seams.
	func insert(row: Array, rear: bool) -> void:
		var width := float(row[1])*0.0098
		var height := float(row[4]-row[2])*0.01
		var rake := float(row[5]-row[3])*0.01
		var p := Vector3(float(row[0])*0.01,float(row[2]+row[4])*0.005,float(row[3]+row[5])*0.005)
		var fabric := Color("151821").lerp(upholstery,0.26 if rear else 0.41)
		if fabric.v > 0.21:
			fabric.v = 0.21
		var thread := fabric.lerp(accent,0.18)
		var outline := [Vector2(-0.31,-0.49),Vector2(0.31,-0.49),
			Vector2(0.47,-0.32),Vector2(0.42,0.14),Vector2(0.30,0.41),
			Vector2(0.10,0.49),Vector2(-0.10,0.49),Vector2(-0.30,0.41),
			Vector2(-0.42,0.14),Vector2(-0.47,-0.32)]
		var lo := []
		var hi := []
		var crown := []
		for v: Vector2 in outline:
			var extent := Vector3(width*v.x,height*v.y,rake*v.y)
			lo.append(p+extent-Vector3.BACK*0.012)
			hi.append(p+extent*0.964+Vector3.BACK*0.011)
			crown.append(p+extent*0.79+Vector3.BACK*0.019)
		fine = false
		for i in outline.size():
			var j := (i+1)%outline.size()
			var radial: Vector3 = (lo[i]+lo[j])*0.5-p
			face([lo[i],lo[j],hi[j],hi[i]],radial,fabric.darkened(0.36))
			face([hi[i],hi[j],crown[j],crown[i]],Vector3.BACK,fabric.darkened(0.13))
		face(crown,Vector3.BACK,fabric)
		face(lo,Vector3.FORWARD,fabric.darkened(0.36))
		fine = true
		if width>0.097 and height>0.105:
			quilt(p,width,height,rake,thread,rear)

	# Broken contrasting stitches taper with the shoulders, no horizontal label.
	func quilt(p: Vector3,width: float,height: float,rake: float,thread: Color,rear: bool) -> void:
		var count := 5 if rear else 8
		var seam_width := minf(0.0027,width*0.014)
		for side: float in [-1.0,1.0]:
			for i in count:
				var t := float(i)/count
				var dy := -0.274+t*0.548
				var dx := (0.292-0.114*t*t)*side
				var a := p+Vector3(dx*width,dy*height,dy*rake+0.020)
				var b := a+Vector3(-0.155*side*width*t/count,0.372*height/count,0.372*rake/count)
				var offset := Vector3.RIGHT*seam_width*0.5
				face([a-offset,a+offset,b+offset,b-offset],Vector3.BACK,thread)

	# The stock wheel, console and screen, where present, keep their locations.
	# Center panels receive a radio strip. Driver cowls receive a compact gauge set.
	func controls(row: Array) -> void:
		var width := float(row[1])*0.0095
		var height := float(row[4]-row[2])*0.01
		var rake := float(row[5]-row[3])*0.01
		var p := Vector3(float(row[0])*0.01,float(row[2]+row[4])*0.005,float(row[3]+row[5])*0.005)
		fine = false
		block(p,Vector3(width,height,0.03),trim,rake,0.98)
		fine = true
		if row[0] == 0:
			block(p+Vector3(0,0,-0.017),Vector3(width*0.64,height*0.54,0.008),recess,rake*0.54)
			for sign_x: float in [-1.0,1.0]:
				var knob := p+Vector3(sign_x*width*0.402,0,-0.032)
				rod(knob,knob+Vector3.BACK*0.022,0.012,metal,6)
			for i in 3:
				var dy := 0.012*(1-i)
				block(p+Vector3(-0.008,dy,-0.023+dy*rake/height),Vector3(width*(0.43-i*0.065),0.005,0.005),readout)
		else:
			var radius := minf(width*0.195,height*0.36)
			for sign_x: float in [-1.0,1.0]:
				var dial := p+Vector3(sign_x*width*0.24,0,-0.029)
				rod(dial,dial+Vector3.BACK*0.026,radius,metal,8)
				rod(dial-Vector3.BACK*0.003,dial,radius*0.84,recess,8)
				var hand := dial-Vector3.BACK*0.005
				rod(hand,hand+Vector3(sign_x*0.47,0.54,0)*radius,0.0025,readout,4)

	# Frame the aperture left by the two open body variants. The luggage shelf
	# stays behind the occupants and ends at the top of the rear bulkhead.
	func parcel_shelf(hatch: bool) -> void:
		var mid := -0.544 if hatch else -0.347
		var span := 1.999 if hatch else 1.847
		var side_x := 0.635 if hatch else 0.680
		var rear := -1.37 if hatch else -1.134
		var height := 0.987 if hatch else 1.011
		var half := 0.667 if hatch else 0.694
		fine = false
		block(Vector3(0,0.66,rear),Vector3(w*1.94,0.608,0.073),rubber)
		block(Vector3(0,0.621,cowl-0.064),Vector3(w*1.98,0.482,0.068),rubber)
		block(Vector3(0,height-0.025,rear-0.133),Vector3(half*2,0.049,0.392),trim,0.0,0.96,0.021)
		var toe := 0.383 if hatch else 0.562
		block(Vector3(0,height-0.026,toe),Vector3(half*1.972,0.046,0.132),trim,-0.04,0.991,0.031)
		for side: float in [-1.0,1.0]:
			fine = false
			block(Vector3(side*side_x,height-0.028,mid),Vector3(0.081,0.056,span),trim,0.0,0.933,0.014)
			fine = true
			block(Vector3(side*(side_x-0.034),height-0.02,mid),Vector3(0.007,0.012,span*0.98),upholstery)
			var speaker := Vector3(side*0.405,height-0.003,rear-0.125)
			rod(speaker,speaker+Vector3.UP*0.012,0.079,recess,10)
			for z: float in [-0.028,0.028]:
				block(speaker+Vector3(0,0.013,z),Vector3(0.134,0.004,0.006),trim)

	# Two original headrests survive as split fins. Sleeve their sides and crown,
	# retaining the front surface supporting the measured inserts.
	func carrera_covers() -> void:
		fine = false
		block(Vector3(0,0.692,-0.724),Vector3(1.22,0.278,0.126),rubber,-0.102,0.91)
		block(Vector3(0,0.838,-0.952),Vector3(1.086,0.041,0.504),trim,0.0,0.91,0.034)
		for side: float in [-1.0,1.0]:
			var x := side*0.308
			fine = false
			block(Vector3(x,0.665,-0.468),Vector3(0.421,0.203,0.219),upholstery,-0.052,0.89,0.045)
			block(Vector3(x,0.853,-0.534),Vector3(0.224,0.224,0.161),upholstery,-0.023,0.94,0.025)
			block(Vector3(x,0.963,-0.53),Vector3(0.238,0.043,0.206),upholstery,-0.008,0.92,0.041)
			fine = true
			for edge: float in [-1.0,1.0]:
				var p := Vector3(x+edge*0.114,0.844,-0.491)
				block(p,Vector3(0.044,0.199,0.168),trim,-0.038,0.91,0.019)
				block(p+Vector3(0,0,0.085),Vector3(0.005,0.178,0.005),trim.lerp(accent,0.27),-0.035)

	func rearview(hatch: bool) -> void:
		var p := Vector3(0,1.228,-0.116) if hatch else Vector3(0,1.217,0.031)
		fine = false
		block(p,Vector3(0.211,0.057,0.035),rubber,0.004,0.96,0.01)
		fine = true
		block(p-Vector3.BACK*0.019,Vector3(0.194,0.044,0.005),Color("687883"),0.004)
		rod(p+Vector3.UP*0.015,p+Vector3(0,0.094,-0.021),0.01,rubber,5)

	func restyle(id: String, fit: Array) -> void:
		palette(str(fit[0]),str(fit[1]))
		for row: Array in fit[2]:
			insert(row,false)
		for row: Array in fit[3]:
			insert(row,true)
		for row: Array in fit[4]:
			controls(row)
		if id == "porsche_911_carrera_4s":
			# Stock headrests, no cowl or wheel in the measured driver bay.
			w = 0.66
			sill = 0.88
			cowl = 0.65
			driver_x = 0.34
			dashboard(0.245)
			carrera_covers()

	func palette(cloth: String, piping: String) -> void:
		upholstery = Color(cloth)
		accent = Color(piping)
		pad = upholstery.lightened(0.18)
		trim = rubber.lerp(upholstery,0.37)

	func furnish(fit: Array) -> void:
		w = float(fit[0])*0.01
		sill = float(fit[1])*0.01
		cowl = float(fit[2])*0.01
		back = float(fit[3])*0.01
		floor_y = float(fit[4])*0.01
		head = float(fit[5])*0.01
		tail = float(fit[6])*0.01
		driver_x = float(fit[7])*0.01
		palette(str(fit[10]),str(fit[11]))
		doors()
		var width := minf(w*0.678,(w-driver_x-0.058)*2.0)
		for sign_x: float in [-1.0,1.0]:
			seat(sign_x*driver_x,back,width,head)
		for row: Array in fit[9]:
			bench(float(row[0])*0.01,float(row[1])*0.01)
		dashboard(float(fit[8])*0.01)
		console_box()

	func build(id: String, finish: StandardMaterial3D) -> ArrayMesh:
		if FULL.has(id):
			furnish(FULL[id])
			rearview(id == "pocket_mustard")
			parcel_shelf(id == "pocket_mustard")
		else:
			restyle(id,TRIM[id])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{0.035:distant})
		mesh.surface_set_material(0,finish)
		return mesh
