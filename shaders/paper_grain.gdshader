// Full-screen paper texture: grain, fibres and a soft vignette, faded in with paper_mix.
shader_type canvas_item;
render_mode blend_mul;

global uniform float paper_mix;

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

void fragment() {
	vec2 p = FRAGCOORD.xy;
	float grain = vnoise(p * 0.9) * 0.5 + vnoise(p * 0.12) * 0.5;
	float fibres = vnoise(vec2(p.x * 0.015, p.y * 0.5));
	vec2 uv = SCREEN_UV - 0.5;
	float vignette = 1.0 - dot(uv, uv) * 0.6;
	vec3 tint = vec3(1.0, 0.97, 0.92) * (0.9 + 0.1 * grain) * (0.96 + 0.04 * fibres) * vignette;
	COLOR = vec4(mix(vec3(1.0), tint, paper_mix), 1.0);
}
