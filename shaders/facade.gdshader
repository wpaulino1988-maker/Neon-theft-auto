shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Building fronts for Medium and up: windows and shops are set back into the wall (one depth step, near only).
#define FACADE_DEPTH
#define FACADE_FILTER filter_linear_mipmap_anisotropic
#include "res://shaders/facade.gdshaderinc"
