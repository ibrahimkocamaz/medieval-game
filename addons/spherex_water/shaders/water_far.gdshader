// SphereX Stylized Water (MIT). Far / LOD: cheapest variant for distant chunks. No screen or depth reads.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;
#define LITE
#define FAR
#include "res://addons/spherex_water/shaders/water_core.gdshaderinc"
