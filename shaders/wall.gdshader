// Stone wall blocks: courses of stone drawn from world position, paper tint on the planning table.
shader_type spatial;

global uniform float paper_mix;

varying vec3 wpos;
varying vec3 wnormal;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Running bond: rows 0.5 m high, stones 0.9 m long, every other row shifted.
	float along = abs(wnormal.x) > abs(wnormal.z) ? wpos.z : wpos.x;
	float row = floor(wpos.y / 0.5);
	float shifted = along / 0.9 + row * 0.5;
	vec2 stone = vec2(floor(shifted), row);
	float mortar_y = abs(fract(wpos.y / 0.5) - 0.5);
	float mortar_x = abs(fract(shifted) - 0.5);
	float mortar = (wnormal.y > 0.7) ? 0.0 : step(0.44, max(mortar_y, mortar_x * 0.9));
	vec3 c = vec3(0.47, 0.44, 0.39) * (0.8 + 0.3 * hash21(stone));
	c = mix(c, vec3(0.3, 0.28, 0.25), mortar);
	c = pow(c, vec3(2.2));  // colours above are written as on screen (sRGB); shaders work in linear light
	vec3 paper = vec3(0.58, 0.36, 0.3);
	ALBEDO = mix(c, paper * 0.35, paper_mix);
	EMISSION = paper * 0.65 * paper_mix;
	ROUGHNESS = 0.9;
}
