// River and ponds: moving water in 3D, pale blue with ink ripple lines on paper.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

global uniform float paper_mix;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float w = sin(wpos.x * 0.4 + TIME * 1.3) * sin(wpos.z * 0.35 - TIME) * 0.5 + 0.5;
	vec3 water = mix(vec3(0.07, 0.18, 0.25), vec3(0.16, 0.33, 0.4), w * 0.35);
	vec3 paper = vec3(0.74, 0.83, 0.86);
	float r = wpos.z * 0.6 + sin(wpos.x * 0.12) * 0.8;
	float ripple = 1.0 - clamp(abs(fract(r + 0.5) - 0.5) / max(fwidth(r), 1e-4) - 0.5, 0.0, 1.0);
	paper = mix(paper, vec3(0.35, 0.45, 0.55), ripple * 0.35 * step(0.55, fract(wpos.x * 0.05 + floor(r) * 0.37)));
	ALBEDO = mix(water, paper * 0.3, paper_mix);
	EMISSION = paper * 0.72 * paper_mix;
	ROUGHNESS = mix(0.06, 1.0, paper_mix);
	SPECULAR = 0.6 * (1.0 - paper_mix);
	ALPHA = mix(0.85, 1.0, paper_mix);
}
