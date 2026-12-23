shader_type spatial;
// Rope, floats, plastic, metal and bulbs of Knot My Boat in one draw: COLOR.rgb is the colour (sRGB),
// UV.x roughness, UV.y metallic. COLOR.a below 1 is a lamp that comes on at night.
global uniform float world_night;
uniform float lamp_energy = 7.0;

varying vec3 tint;

void vertex() {
	tint = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = UV.x;
	METALLIC = UV.y;
	SPECULAR = 0.4;
	EMISSION = tint * (1.0 - COLOR.a) * mix(0.12, lamp_energy, world_night);
}
