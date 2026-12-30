// Walls, pavements and forecourts made of flat faces, textured in world metres.
// Godot's own world triplanar reads every picture three times and blends them; a flat face only
// ever needs one of the three. The side it faces is picked per corner, so each pixel does one read
// per picture. On faces square to the world this is pixel for pixel the same picture; on a turned
// building the pattern runs along the wall instead of being a blend of two stretched ones.
// Use it on boxes, slabs and strips, not on round shapes. Built by SurfaceBox (core/world/surface_box.gd).
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float scale = 0.4;            // repeats per metre
uniform float normal_depth = 1.0;
uniform float building_colour = 0.0;  // 1: times the colour each building brings along
uniform sampler2D texture_albedo : source_color, SURFACE_FILTER, repeat_enable, hint_default_white;
uniform sampler2D texture_normal : hint_roughness_normal, SURFACE_FILTER, repeat_enable;
#ifdef SURFACE_ROUGHNESS
uniform sampler2D texture_roughness : hint_roughness_r, SURFACE_FILTER, repeat_enable;
uniform float slabs = 0.0;            // paving cast in squares this many metres wide; 0: none
uniform vec2 courses = vec2(0.0);     // laid stones in one repeat of the photo: along a row, rows; 0: none

float slab_hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

// City paving: joints between the squares, every square poured on its own day, old gum on some.
float paving(vec2 metres) {
	vec2 p = metres / slabs;
	vec2 i = floor(p);
	vec2 off = (abs(fract(p) - 0.5) - 0.5) * -slabs; // metres from the nearest joint
	vec2 fw = max(fwidth(metres), vec2(1e-4));
	vec2 joint = clamp((0.009 - off) / fw + 0.5, 0.0, 1.0) * min(vec2(1.0), 0.018 / fw);
	float tone = mix(0.90, 1.07, slab_hash(i)) * (1.0 - 0.62 * max(joint.x, joint.y));
	vec2 g = metres * 1.9;
	vec2 at = fract(g) - 0.25 - 0.5 * vec2(slab_hash(floor(g) + 3.7), slab_hash(floor(g) + 9.1));
	float gum = step(0.80, slab_hash(floor(g) + 1.3)) * smoothstep(0.055, 0.035, length(at)) * clamp(0.03 / max(fw.x, fw.y), 0.0, 1.0);
	return tone * (1.0 - 0.38 * gum);
}
#endif

void vertex() {
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * scale;
	vec3 along;
	vec3 up;
	if (abs(n.y) > max(abs(n.x), abs(n.z))) {
		along = vec3(1.0, 0.0, 0.0);
		up = vec3(0.0, 0.0, -1.0);
		UV = p.xz;
	} else {
		// Along the wall, always towards +X; a wall that faces +X or -X runs towards -Z.
		float nz = abs(n.z) < 0.02 ? 0.0 : n.z;
		along = nz == 0.0 ? vec3(0.0, 0.0, -1.0) : normalize(vec3(nz, 0.0, -n.x) * sign(nz));
		up = vec3(0.0, 1.0, 0.0);
		UV = vec2(dot(p, along), -p.y);
	}
	mat3 to_model = inverse(MODEL_NORMAL_MATRIX);
	TANGENT = to_model * along;
	BINORMAL = to_model * up;
}

void fragment() {
	vec2 uv = UV;
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
#ifdef SURFACE_ROUGHNESS
	// Every row of stones is moved along by whole stones, so neither the repeat nor one long line shows.
	if (courses.y > 0.0) { uv.x += floor(slab_hash(vec2(floor(UV.y * courses.y), 7.0)) * courses.x) / courses.x; }
#endif
	ALBEDO = albedo.rgb * textureGrad(texture_albedo, uv, dx, dy).rgb * mix(vec3(1.0), COLOR.rgb, building_colour);
#ifdef SURFACE_ROUGHNESS
	if (slabs > 0.0) { ALBEDO *= paving(UV / scale); }
#endif
	METALLIC = metallic;
	// Reduce broad sun reflections on horizontal surfaces without dulling walls.
	float up_dot = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float distant = smoothstep(0.8, 0.98, up_dot) * smoothstep(45.0, 175.0, length(VERTEX));
	SPECULAR = mix(0.5, 0.16, distant);
#ifdef SURFACE_ROUGHNESS
	ROUGHNESS = roughness * textureGrad(texture_roughness, uv, dx, dy).r;
#else
	ROUGHNESS = roughness;
#endif
	ROUGHNESS = mix(ROUGHNESS, max(ROUGHNESS, 0.72), distant);
	NORMAL_MAP = textureGrad(texture_normal, uv, dx, dy).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
}
