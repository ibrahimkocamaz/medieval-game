// SphereX Stylized Water (MIT). River, lite: flow map, baked depth, no screen reads.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;
#define FLOW_MAP
#define LITE
#include "res://addons/spherex_water/shaders/water_core.gdshaderinc"
