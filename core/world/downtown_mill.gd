class_name DowntownMill
extends RefCounted
## ART-010. Private candidate for DowntownParks. Dimensions follow refinery.py.
## Mesh vertices and shape centres use glTF axes (Blender X, Z, -Y).

const Batches := preload("res://core/world/downtown_batches.gd")
const Waterfront := preload("res://core/world/downtown_waterfront.gd")
const MILL := &"dulce_mill"
const TANKS := &"tanks_playground"
const WEST := -PI * 0.5
# The distant vault has no frame geometry. Draw the near model's frame on the glass
# (dimensions from refinery.py) so the roof keeps its look across the 140 m swap.
const FAR_GLASS := """
shader_type spatial;
render_mode cull_disabled;
const vec3 FRAME = vec3(0.009, 0.022, 0.040);
varying vec3 local_pos;
varying vec3 local_normal;
varying vec3 to_eye;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
	// The mill is placed without scale, so the transpose undoes its rotation.
	vec3 offset = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	to_eye = transpose(mat3(MODEL_MATRIX)) * offset;
}

// Pixel-filtered share of a repeating bar centred on multiples of spacing.
float bars(float p, float spacing, float width) {
	float x = p / spacing;
	float w = max(fwidth(x), 0.0001);
	float duty = clamp(width / spacing, 0.0, 1.0);
	float a = x + 0.5 * (duty + w);
	float b = a - w;
	float hit = floor(a) * duty + min(fract(a), duty) - floor(b) * duty - min(fract(b), duty);
	return clamp(hit / w, 0.0, 1.0);
}

void fragment() {
	vec3 n = normalize(local_normal);
	vec3 eye = normalize(to_eye);
	float facing = max(abs(dot(n, eye)), 0.15);
	// Raised bars hide more glass at a shallow view.
	float rise_x = abs(eye.x) / facing;
	float rise_arc = abs(dot(eye, vec3(0.0, -n.z, n.y))) / facing;
	float arc = atan(local_pos.y - 29.4, abs(local_pos.z)) * 9.4;
	float ribs = bars(local_pos.x + 24.4, 2.03333, 0.116 + 0.116 * max(1.0, rise_x));
	float purlins = bars(arc, 1.47655, 0.147 + 0.074 * rise_arc) * step(-0.1, arc);
	float posts = bars(local_pos.z, 1.42, 0.127);
	float rails = bars(local_pos.y - 27.0, 1.75, 0.086);
	float end_wall = step(0.9, abs(n.x));
	float across = mix(ribs, posts, end_wall);
	float along = mix(purlins, rails, end_wall);
	float frame = 1.0 - (1.0 - across) * (1.0 - along);
	// The coarser distant bands sit about one tint step above the near panes.
	// The river side (+Z) carries pale glints up close, so it needs less darkening.
	float tone = mix(0.73, 0.98, smoothstep(0.0, 9.4, local_pos.z));
	// The near vault varies its tint across 48 columns and 20 arch segments.
	float ring = arc / 1.47655;
	float column = (local_pos.x + 24.4) / (48.8 / 48.0);
	float band = local_pos.z >= 0.0 ? ring : 20.0 - ring;
	vec2 cell = floor(vec2(column, band));
	float seed = mod(cell.x * 17.0 + cell.y * 13.0 + cell.x * cell.y * 3.0, 31.0);
	float tint = seed < 5.0 ? 0.67 : (seed > 25.0 ? 1.24 : 1.04);
	// Converge to the original tint when a pixel covers several panes.
	float footprint = max(fwidth(column), fwidth(ring));
	float resolved = 1.0 - smoothstep(0.45, 1.35, footprint);
	tone *= mix(1.0, tint, resolved);
	vec3 pane = COLOR.rgb * mix(tone, 1.0, end_wall);
	ALBEDO = mix(pane, FRAME, frame);
	METALLIC = mix(0.16, 0.0, frame);
	ROUGHNESS = mix(0.28, 0.76, frame);
}
"""


static func handles(kind: StringName) -> bool:
	return kind == MILL or kind == TANKS


## Swap the glass on private copies of the distant mesh. The imported file is untouched.
static func frame_far_glass(parts: Array[Dictionary]) -> void:
	for part: Dictionary in parts:
		var source: Mesh = part["mesh"] as Mesh
		if source == null:
			continue
		for surface: int in source.get_surface_count():
			var glass: Material = source.surface_get_material(surface)
			if glass == null or glass.resource_name != "Sky glass":
				continue
			var shader: Shader = Shader.new()
			shader.code = FAR_GLASS
			var framed: ShaderMaterial = ShaderMaterial.new()
			framed.resource_name = "Sky glass framed"
			framed.shader = shader
			var mesh: Mesh = source.duplicate() as Mesh
			mesh.surface_set_material(surface, framed)
			part["mesh"] = mesh
			var mats: Array[Material] = part["surface_mats"]
			mats[surface] = framed
			break


static func stage_lot(arch: BuildingArchitect, lot: Dictionary) -> bool:
	var kind := StringName(lot.get("kind", &""))
	if not handles(kind) or not (lot.get("transform") is Transform3D):
		return false
	var chunk := Batches.owner_chunk(arch)
	if not is_instance_valid(chunk):
		return false
	var xf: Transform3D = lot["transform"]
	var anchor := chunk.to_local(Waterfront.MILL if kind == MILL else Waterfront.PLAYGROUND)
	if not xf.is_finite() or not anchor.is_finite() or xf.origin.distance_to(anchor) > 0.18:
		return false
	# v2.3 samples terrain at the tank pivot. Its cork surface sits 10 cm higher.
	# The mill already faces west. The tank lot's square reservation has zero yaw.
	var west := Basis(Vector3.UP, WEST)
	if not xf.basis.is_equal_approx(west):
		if kind != TANKS or not xf.basis.is_equal_approx(Basis.IDENTITY):
			return false
		xf.basis = west
	xf.origin = anchor
	if not Batches.add(arch, kind, xf, Color.WHITE, false):
		return false
	var body := StaticBody3D.new()
	body.name = &"DulceMill" if kind == MILL else &"TankPlayground"
	body.transform = xf
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	if kind == MILL:
		_mill(body)
		# Only opaque masonry occludes. Leave the glazed vault and sign out.
		arch._occluder_boxes.append({
			"center": xf * Vector3(0, 13, 0), "size": Vector3(53, 25, 22), "rot_y": WEST
		})
	else:
		body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.METAL)
		_tanks(body)
	# All bodies leave with the staged architect on a rejected generation.
	arch.add_child(body)
	return true


static func _shape(body: StaticBody3D, at: Vector3, shape: Shape3D) -> void:
	var part := CollisionShape3D.new()
	part.position = at
	part.shape = shape
	body.add_child(part)


static func _box(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_shape(body, at, shape)


static func _hull(body: StaticBody3D, at: Vector3, points: PackedVector3Array) -> void:
	var shape := ConvexPolygonShape3D.new()
	shape.margin = 0.01
	shape.points = points
	_shape(body, at, shape)


## Each pair is local elevation and radius. Centre each shape near its own origin.
static func _lathe(body: StaticBody3D, centre: Vector3, profile: Array[Vector2]) -> void:
	var points := PackedVector3Array()
	for ring: Vector2 in profile:
		for i in 16:
			var angle := TAU * i / 16.0
			points.append(Vector3(cos(angle) * ring.y, ring.x, sin(angle) * ring.y))
	_hull(body, centre, points)


static func _mill(body: StaticBody3D) -> void:
	# The 25.41 m depth includes the projecting stack. Keep both shoulders clear.
	_box(body, Vector3(0, 13.11, 0), Vector3(54.53, 26.22, 23.53))
	_box(body, Vector3(0, 26.685, 0), Vector3(53.4, 0.93, 22.4))
	_box(body, Vector3(1.3, 13.4, 12.16), Vector3(4.28, 26.8, 2.5))
	_box(body, Vector3(1.3, 26.68, 12.25), Vector3(4.7, 0.61, 2.79))
	_lathe(body, Vector3(1.3, 26.96, 11.72), [
		Vector2(0, 1.89), Vector2(17.55, 1.71), Vector2(17.765, 1.49)
	])
	var vault := PackedVector3Array()
	for x: float in [-24.4, 24.4]:
		vault.append(Vector3(x, -3.1, -9.4))
		vault.append(Vector3(x, -3.1, 9.4))
		for i in 21:
			var angle := PI * i / 20.0
			vault.append(Vector3(x, 9.4 * sin(angle), 9.4 * cos(angle)))
	_hull(body, Vector3(0, 29.4, 0), vault)
	for x: float in [-21.0, -15.0, 16.0, 22.0]:
		_box(body, Vector3(x, 27.85, -7), Vector3(4, 1.59, 5.2))


static func _tanks(body: StaticBody3D) -> void:
	# Separate drums and balcony keep the spaces below the tubes and rail open.
	_lathe(body, Vector3(2, 0, -1.9), [
		Vector2(0, 1.93), Vector2(7.29, 2.02), Vector2(7.88, 1.025), Vector2(8, 1.025)
	])
	_lathe(body, Vector3(-1, 0, 1.7), [
		Vector2(0, 1.55), Vector2(5.09, 1.64), Vector2(5.68, 0.812), Vector2(5.8, 0.812)
	])
	_lathe(body, Vector3(-1, 2.46, 1.7), [Vector2(0, 2.2), Vector2(0.96, 2.2)])
	var faces := PackedVector3Array()
	_slide(faces, Vector3(1,5.36,-1.9), Vector3(-5,5.33,-3), Vector3(-3,0.72,-1), Vector3(-8.4,0.72,0.1))
	_slide(faces, Vector3(-1,2.99,2), Vector3(-6,2.8,2), Vector3(-3,0.7,3), Vector3(-6.5,0.7,4))
	_slide(faces, Vector3(-1,2.99,2), Vector3(-1,2.9,6), Vector3(-3,0.7,5), Vector3(-3.5,0.7,7.3))
	var tubes := ConcavePolygonShape3D.new()
	tubes.backface_collision = true
	tubes.set_faces(faces)
	_shape(body, Vector3.ZERO, tubes)


## Same cubic paths and 12 spans as the art. Open ends, no runout boxes.
static func _slide(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var previous := PackedVector3Array()
	for k in 13:
		var t := k / 12.0
		var mid := a.bezier_interpolate(b, c, d, t)
		var tangent := a.bezier_derivative(b, c, d, t).normalized()
		var side := Vector3.UP.cross(tangent).normalized()
		var up := tangent.cross(side)
		var ring := PackedVector3Array()
		for j in 12:
			var angle := TAU * j / 12.0
			ring.append(mid + 0.58 * (side * cos(angle) + up * sin(angle)))
		if k > 0:
			for j in 12:
				faces.append(previous[j - 1])
				faces.append(previous[j])
				faces.append(ring[j])
				faces.append(previous[j - 1])
				faces.append(ring[j])
				faces.append(ring[j - 1])
		previous = ring
