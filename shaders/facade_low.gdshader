shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Building fronts for Low: the same windows and shops, drawn flat, no bump pictures.
#define FACADE_FILTER filter_linear_mipmap
#include "res://shaders/facade.gdshaderinc"
