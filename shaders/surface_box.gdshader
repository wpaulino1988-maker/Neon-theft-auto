shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
#define SURFACE_FILTER filter_linear_mipmap_anisotropic
#define SURFACE_ROUGHNESS
#include "res://shaders/surface_box.gdshaderinc"
