// SphereX Stylized Water (MIT). Lite: no screen or depth texture reads, depth from a baked map. Compatibility, Web, low-end phones.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;
#define LITE
#include "res://addons/spherex_water/shaders/water_core.gdshaderinc"
