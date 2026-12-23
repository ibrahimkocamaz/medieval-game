// The ground. In the 3D view it looks like land, with plans marked by pegged string.
// As paper_mix goes to 1 it turns into a washed, paper-like map with height contour lines.
shader_type spatial;
render_mode cull_back;

#include "res://shaders/common.gdshaderinc"

global uniform float paper_mix;
global uniform vec2 season_look;  // x = autumn colours, y = snow
uniform sampler2D ground_tex : source_color, filter_linear, repeat_disable;
uniform sampler2D deposit_tex : filter_nearest, repeat_disable;  // iron veins tint the ground rusty, clay ochre
uniform sampler2D btype_tex : filter_nearest, repeat_disable;  // look + 1 (zones: what ground they have)

varying vec3 wpos;
varying vec3 wnormal;

// Plan numbers match Territory.Plan: 1 wall, 2 road, 3 field, 5 gate, 6 tower, 7 building, 8 pasture.
vec3 plan_tint(int p) {
	if (p == 2) { return vec3(0.55, 0.42, 0.28); }
	if (p == 3) { return vec3(0.62, 0.58, 0.25); }
	if (p == 7) { return vec3(0.6, 0.45, 0.3); }
	if (p == 8) { return vec3(0.4, 0.55, 0.25); }
	if (p == 9) { return vec3(0.5, 0.36, 0.2); }
	if (p == 10) { return vec3(0.6, 0.5, 0.35); }
	return vec3(0.55, 0.5, 0.45);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = NORMAL;
}

void fragment() {
	vec2 cf = wpos.xz / cell_size;
	vec3 base = texture(ground_tex, cf / map_cells).rgb;
	float n = vnoise(wpos.xz * 0.6) * 0.6 + vnoise(wpos.xz * 3.1) * 0.4;
	base *= 0.82 + 0.36 * n;
	float steep = smoothstep(0.8, 0.55, wnormal.y);
	base = mix(base, vec3(0.42, 0.4, 0.37) * (0.85 + 0.3 * n), steep);
	int deposit = int(texelFetch(deposit_tex, ivec2(floor(cf)), 0).r * 255.0 + 0.5);  // 1 = iron, 2 = clay
	float vein = smoothstep(0.3, 0.7, vnoise(wpos.xz * 0.9));
	if (deposit == 1) { base = mix(base, vec3(0.45, 0.24, 0.14) * (0.8 + 0.4 * n), 0.6 * vein); }
	if (deposit == 2) { base = mix(base, vec3(0.58, 0.42, 0.28) * (0.8 + 0.4 * n), 0.45 * vein); }
	// Autumn turns the grass golden brown.
	float grassy = smoothstep(0.0, 0.08, base.g - max(base.r, base.b));
	base = mix(base, base * vec3(1.25, 0.95, 0.55), season_look.x * grassy * 0.7);

	// Plans in the 3D world: marked with pegged string, then built step by step.
	ivec2 c = ivec2(floor(cf));
	int p = plan_at(c);
	if (p > 0) {
		float mark = 1.0 - paper_mix;
		float built = progress_at(c);
		vec2 f = fract(cf);
		if (p == 2 || p == 5) {  // road, or the passage through a gate: packed dirt
			base = mix(base, vec3(0.5, 0.4, 0.28) * (0.85 + 0.3 * n), p == 5 ? step(0.001, built) : built);
		} else if (p == 8) {  // pasture: grazed grass, a little greener and patchier
			float patch = vnoise(wpos.xz * 0.35);
			vec3 grazed = mix(vec3(0.3, 0.42, 0.16), vec3(0.42, 0.44, 0.22), patch) * (0.85 + 0.3 * n);
			base = mix(base, grazed, built * 0.7);
		} else if (p == 10) {  // zones: trampled earth, a mown range, or garden beds
			int look = int(texelFetch(btype_tex, c, 0).r * 255.0 + 0.5) - 1;
			vec3 ground_col = vec3(0.52, 0.43, 0.3) * (0.85 + 0.3 * n);  // yards, market, stockyard
			if (look == 32) { ground_col = vec3(0.36, 0.46, 0.2) * (0.85 + 0.3 * n) * (0.9 + 0.1 * step(0.5, fract(cf.x * 0.5))); }
			if (look == 35) {
				float bed = step(0.35, fract(cf.x * 2.0));
				ground_col = mix(vec3(0.33, 0.24, 0.15), vec3(0.3, 0.45, 0.17) * (0.8 + 0.4 * vnoise(wpos.xz * 4.0)), bed);
			}
			base = mix(base, ground_col, built);
		} else if (p != 3) {  // walls, towers, buildings: trampled building site while being built
			// A finished round tower leaves grass around its base, so no square patch shows.
			float site = step(0.001, built) * (p == 6 ? 1.0 - step(0.999, built) : 1.0);
			base = mix(base, vec3(0.4, 0.34, 0.26) * (0.85 + 0.3 * n), site);
		} else {  // field: ploughed furrows
			float furrow = 0.5 + 0.5 * sin(cf.x * 6.2832 * 3.0);
			base = mix(base, vec3(0.34, 0.25, 0.16) * (0.75 + 0.35 * furrow), built);
		}
		float d = plan_edge(c, f, p);
		float dash = step(0.4, fract((cf.x + cf.y) * 1.5));
		float string_line = (1.0 - smoothstep(0.035, 0.07, d)) * dash * (1.0 - built);
		base = mix(base, plan_tint(p), 0.3 * mark * (1.0 - built));
		base = mix(base, vec3(0.96, 0.93, 0.85), string_line * 0.9 * mark);
		if (marked_for_demolition(c)) {  // red paint on the ground around things to tear down
			base = mix(base, vec3(0.7, 0.12, 0.08), 0.35 * mark);
		}
		if (highlighted(c)) {
			base = mix(base, vec3(1.0, 0.82, 0.3), (0.35 + 0.15 * sin(TIME * 5.0)) * mark);
		}
	}

	// Winter snow on level ground, thinner on roads.
	float level = smoothstep(0.7, 0.9, wnormal.y);
	float snow = season_look.y * level * (0.7 + 0.3 * n) * ((p == 2 || p == 5) ? 0.45 : 1.0);
	base = mix(base, vec3(0.9, 0.91, 0.94), snow);

	// Paper filter: the same land, washed out like ink and watercolour on parchment.
	vec3 paper = vec3(0.94, 0.9, 0.81);
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	vec3 wash = mix(vec3(lum), base, 0.7) * 1.7;
	vec3 washed = mix(paper, wash * paper, 0.45);
	float hc = wpos.y / 2.0;  // contour line every 2 m of height
	float contour = 1.0 - clamp(abs(fract(hc + 0.5) - 0.5) / max(fwidth(hc), 1e-4) - 0.5, 0.0, 1.0);
	float h10 = wpos.y / 10.0;  // stronger line every 10 m
	float major = 1.0 - clamp(abs(fract(h10 + 0.5) - 0.5) / max(fwidth(h10), 1e-4) - 0.8, 0.0, 1.0);
	washed = mix(washed, vec3(0.5, 0.4, 0.3), max(contour * 0.3, major * 0.55));

	ALBEDO = mix(base, washed * 0.35, paper_mix);
	EMISSION = washed * 0.72 * paper_mix;
	ROUGHNESS = 0.95;
}
