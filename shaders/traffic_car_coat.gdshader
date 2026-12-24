shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Medium: with a clear coat.
#define COAT
#include "res://shaders/traffic_car.gdshaderinc"
