// The river and ponds: SphereX Stylized Water (MIT, addons/spherex_water) with Medieval World's paper look
// on the planning table (PAPER in water_core.gdshaderinc).
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;
#define PAPER
#include "res://addons/spherex_water/shaders/water_core.gdshaderinc"
