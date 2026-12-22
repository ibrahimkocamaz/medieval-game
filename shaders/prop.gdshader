// Trees, the manor and other 3D props: their own colour in 3D, a soft ink-and-wash tint on paper.
shader_type spatial;

global uniform float paper_mix;
uniform vec3 albedo : source_color = vec3(0.3, 0.45, 0.2);
uniform float variation = 0.35;  // random colour variation per object

varying float shade;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	shade = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 c = albedo * (1.0 - variation * 0.5 + variation * shade);
	vec3 paper = mix(vec3(0.94, 0.9, 0.81), c * 1.4, 0.5);
	ALBEDO = mix(c, paper * 0.35, paper_mix);
	EMISSION = paper * 0.65 * paper_mix;
	ROUGHNESS = 0.9;
}
