// Trees, the manor and other 3D props: their own colour in 3D, a soft ink-and-wash tint on paper.
shader_type spatial;

global uniform float paper_mix;
uniform vec3 albedo : source_color = vec3(0.3, 0.45, 0.2);
uniform float variation = 0.35;  // random colour variation per object
uniform bool clothing = false;  // pick a different everyday clothing colour per person

const vec3 CLOTHING[6] = vec3[6](vec3(0.55, 0.45, 0.32), vec3(0.32, 0.38, 0.52), vec3(0.55, 0.25, 0.2),
		vec3(0.36, 0.42, 0.26), vec3(0.62, 0.58, 0.5), vec3(0.4, 0.3, 0.38));

varying float shade;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	shade = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 base = clothing ? pow(CLOTHING[int(shade * 6.0) % 6], vec3(2.2)) : albedo;
	vec3 c = base * (1.0 - variation * 0.5 + variation * fract(shade * 7.31));
	vec3 paper = mix(vec3(0.94, 0.9, 0.81), c * 1.4, 0.5);
	ALBEDO = mix(c, paper * 0.35, paper_mix);
	EMISSION = paper * 0.65 * paper_mix;
	ROUGHNESS = 0.9;
}
