// Building walls: plaster with dark timber framing (beams), or plain colour; paper tint on the planning table.
shader_type spatial;

global uniform float paper_mix;
uniform vec3 wall_color : source_color = vec3(0.86, 0.8, 0.66);
uniform bool timber = true;

varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = wall_color;
	if (timber && abs(wnormal.y) < 0.5) {
		float along = abs(wnormal.x) > abs(wnormal.z) ? wpos.z : wpos.x;
		float post = abs(fract(along / 1.4) - 0.5);  // upright beams every 1.4 m
		float rail = abs(fract(wpos.y / 1.6) - 0.5);  // horizontal beams every 1.6 m
		float beam = max(step(0.44, post), step(0.45, rail));
		c = mix(c, pow(vec3(0.27, 0.18, 0.12), vec3(2.2)), beam);
	}
	vec3 paper = vec3(0.6, 0.48, 0.36);
	ALBEDO = mix(c, paper * 0.35, paper_mix);
	EMISSION = paper * 0.65 * paper_mix;
	ROUGHNESS = 0.9;
}
