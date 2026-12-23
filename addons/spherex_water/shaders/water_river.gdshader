// SphereX Stylized Water (MIT). River: full quality, ripples and foam follow a flow map along the mesh UV.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;
#define FLOW_MAP
#include "res://addons/spherex_water/shaders/water_core.gdshaderinc"
