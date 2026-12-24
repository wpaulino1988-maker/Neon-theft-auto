shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// High and Ultra: clear coat and metal flake.
#define COAT
#define FLAKE
#include "res://shaders/traffic_car.gdshaderinc"
