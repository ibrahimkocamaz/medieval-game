// A shape drawn in ink on the planning table (e.g. a round tower's outline), on top of the map.
// Invisible in the 3D view; fades in with paper_mix.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

global uniform float paper_mix;
uniform vec3 ink : source_color = vec3(0.32, 0.12, 0.08);
uniform float fill = 0.7;  // opacity of the wash
uniform float hatching = 0.0;  // opacity of cross-hatch lines

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float vis = smoothstep(0.7, 1.0, paper_mix);
	if (vis < 0.001) {
		discard;
	}
	vec2 d = vec2(wpos.x + wpos.z, wpos.x - wpos.z) / 1.4;
	vec2 dist = abs(fract(d + 0.5) - 0.5) / max(fwidth(d), vec2(1e-4));
	float lines = 1.0 - clamp(min(dist.x, dist.y) - 0.6, 0.0, 1.0);
	ALBEDO = ink;
	ALPHA = clamp(max(fill, lines * hatching), 0.0, 1.0) * vis;
}
