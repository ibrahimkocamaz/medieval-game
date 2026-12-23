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

// The stone (the Castle Wall Kit's brick when present, else the Quaternius village kit's), projected
// from the three axes so any shape of wall, tower or gate gets it without UVs. Set by main.gd.
uniform sampler2D stone_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone_rough : filter_linear_mipmap, repeat_enable;
uniform bool has_texture = true;  // the kit stone (main.gd sets the textures); false = the old drawn stones
global uniform float stone_tile;  // metres of wall per repeat of the texture (main.gd)
global uniform vec4 stone_rough_mask;  // which channel of stone_rough holds the roughness (main.gd)
global uniform vec3 stone_tint;  // multiplies the stone's colour (main.gd)

vec4 triplanar(sampler2D tex, vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	float tile = max(stone_tile, 0.1);
	return texture(tex, p.zy / tile) * w.x + texture(tex, p.xz / tile) * w.y + texture(tex, p.xy / tile) * w.z;
}

void fragment() {
	vec3 c;
	float rough = 0.9;
	if (has_texture) {
		c = triplanar(stone_albedo, wpos, wnormal).rgb * stone_tint;
		rough = dot(triplanar(stone_rough, wpos, wnormal), stone_rough_mask);
	} else {
		// Running bond: rows 0.5 m high, stones 0.9 m long, every other row shifted.
		float along = abs(wnormal.x) > abs(wnormal.z) ? wpos.z : wpos.x;
		float row = floor(wpos.y / 0.5);
		float shifted = along / 0.9 + row * 0.5;
		vec2 stone = vec2(floor(shifted), row);
		float mortar_y = abs(fract(wpos.y / 0.5) - 0.5);
		float mortar_x = abs(fract(shifted) - 0.5);
		float mortar = (wnormal.y > 0.7) ? 0.0 : step(0.44, max(mortar_y, mortar_x * 0.9));
		c = vec3(0.47, 0.44, 0.39) * (0.8 + 0.3 * hash21(stone));
		c = mix(c, vec3(0.3, 0.28, 0.25), mortar);
		c = pow(c, vec3(2.2));  // colours above are written as on screen (sRGB); shaders work in linear light
	}
	vec3 paper = vec3(0.58, 0.36, 0.3);
	ALBEDO = mix(c, paper * 0.35, paper_mix);
	EMISSION = paper * 0.65 * paper_mix;
	ROUGHNESS = rough;
}
