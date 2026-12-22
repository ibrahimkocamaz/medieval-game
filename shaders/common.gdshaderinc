// Shared by the terrain and planning-overlay shaders.
// plan_tex holds one plan value per grid square (see Territory.Plan).

uniform sampler2D plan_tex : filter_nearest, repeat_disable;
uniform sampler2D progress_tex : filter_nearest, repeat_disable;  // 0 = planned, 1 = built
uniform sampler2D project_tex : filter_nearest, repeat_disable;  // order id, 2 bytes
uniform sampler2D demolish_tex : filter_nearest, repeat_disable;  // 1 = marked for demolition
uniform int highlight_project = 0;  // order under the mouse in the orders list
uniform float map_cells = 256.0;
uniform float cell_size = 2.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

int plan_at(ivec2 c) {
	if (c.x < 0 || c.y < 0 || c.x >= int(map_cells) || c.y >= int(map_cells)) {
		return 0;
	}
	return int(texelFetch(plan_tex, c, 0).r * 255.0 + 0.5);
}

// Distance (in squares) from point f inside square c to the nearest side
// where the neighbouring square has a different plan: the outline of a plan shape.
float plan_edge(ivec2 c, vec2 f, int p) {
	float d = 10.0;
	if (plan_at(c + ivec2(-1, 0)) != p) { d = min(d, f.x); }
	if (plan_at(c + ivec2(1, 0)) != p) { d = min(d, 1.0 - f.x); }
	if (plan_at(c + ivec2(0, -1)) != p) { d = min(d, f.y); }
	if (plan_at(c + ivec2(0, 1)) != p) { d = min(d, 1.0 - f.y); }
	return d;
}

float progress_at(ivec2 c) {
	return texelFetch(progress_tex, c, 0).r;
}

int project_at(ivec2 c) {
	vec2 rg = texelFetch(project_tex, c, 0).rg;
	return int(rg.r * 255.0 + 0.5) + int(rg.g * 255.0 + 0.5) * 256;
}

bool marked_for_demolition(ivec2 c) {
	return texelFetch(demolish_tex, c, 0).r > 0.001;  // stored as 1 of 255
}

bool highlighted(ivec2 c) {
	return highlight_project != 0 && project_at(c) == highlight_project;
}
