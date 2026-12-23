// Shared body of kit_prop.gdshader (cut-out leaves) and kit_prop_solid.gdshader (no cut-out,
// cheaper: Apple GPUs lose hidden-surface removal for any shader that can cut pixels out).
// Kit models with their own textures or flat colours, with the season and paper looks of
// prop.gdshader: leaves turn in autumn and go bare in winter, snow on top in winter, a soft
// ink-and-wash tint on the planning table.

global uniform float paper_mix;
global uniform vec2 season_look;  // x = autumn colours, y = snow
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform vec3 tint : source_color = vec3(1.0);
uniform bool recolor = false;  // use only the texture's light and dark, coloured with tint
uniform float alpha_cut = 0.0;  // > 0: cut-out leaves
uniform int foliage = 0;  // 1 = leaves that turn in autumn, 2 = evergreen needles
uniform bool snows = false;
uniform float variation = 0.15;  // random brightness per object
uniform bool sway = false;  // leaves move a little in the wind

varying float shade;
varying vec3 world_normal;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	shade = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (sway) {
		float w = max(VERTEX.y - 1.5, 0.0) * 0.012;
		VERTEX.x += sin(TIME * 1.3 + shade * 6.28 + VERTEX.y * 0.4) * w;
		VERTEX.z += cos(TIME * 1.1 + shade * 6.28) * w * 0.6;
	}
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	vec3 tex = recolor ? vec3(dot(t.rgb, vec3(0.3, 0.55, 0.15))) * 2.2 : t.rgb;
	vec3 c = tex * tint * (1.0 - variation * 0.5 + variation * fract(shade * 7.31));
	if (foliage == 1) {  // autumn reds and golds, bare brown-grey in winter
		float lum = dot(c, vec3(0.3, 0.55, 0.15));
		vec3 autumn = mix(vec3(0.55, 0.2, 0.04), vec3(0.62, 0.4, 0.06), fract(shade * 3.7)) * (0.6 + lum * 2.0);
		c = mix(c, autumn, season_look.x * 0.85);
		c = mix(c, vec3(0.26, 0.22, 0.18) * (0.6 + lum * 2.0), season_look.y * 0.75);
	}
	if (snows || foliage > 0) {
		float top = smoothstep(0.2, 0.7, world_normal.y);
		c = mix(c, vec3(0.88, 0.9, 0.94), season_look.y * top * 0.85);
	}
	vec3 paper = mix(vec3(0.94, 0.9, 0.81), c * 1.4, 0.5);
	ALBEDO = mix(c, paper * 0.35, paper_mix);
	EMISSION = paper * 0.65 * paper_mix;
	ROUGHNESS = 0.9;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
#ifdef CUTOUT
	if (alpha_cut > 0.0) {
		ALPHA = t.a;
		ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	}
#endif
}
