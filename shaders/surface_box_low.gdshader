shader_type spatial;
// Low: no roughness picture and plain filtering, as Low's walls had before.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
#define SURFACE_FILTER filter_linear_mipmap
#include "res://shaders/surface_box.gdshaderinc"
