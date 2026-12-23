// The planning table: drawn on top of the terrain only in the top-down view.
// Squared-paper grid, the existing manor and the lord's plans in ink, plus the brush cursor.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

#include "res://shaders/common.gdshaderinc"

global uniform float paper_mix;
uniform sampler2D struct_tex : filter_nearest, repeat_disable;
uniform sampler2D building_tex : filter_nearest, repeat_disable;  // building id, 2 bytes
uniform sampler2D btype_tex : filter_nearest, repeat_disable;  // building type + 1
uniform sampler2D hover_tex : filter_nearest, repeat_disable;  // squares under the brush / piece cursor
uniform sampler2D ground_type_tex : filter_nearest, repeat_disable;  // Territory.Ground per square
uniform sampler2D deposit_tex : filter_nearest, repeat_disable;  // Territory.Deposit per square (1 = iron, 2 = clay)
uniform sampler2D look_palette : filter_nearest, repeat_disable;  // wash colour per building look (Blueprints.LOOKS)
uniform sampler2D fertility_tex : filter_nearest, repeat_disable;  // soil quality per square
uniform bool show_fertility = false;
uniform sampler2D door_tex : filter_nearest, repeat_disable;  // door side bits per square: 1 N, 2 E, 4 S, 8 W
uniform vec3 hover_door = vec3(-1.0, -1.0, 0.0);  // the door of the building being placed: square x, y and side bits
uniform vec4 area_rect = vec4(-10.0, -10.0, -11.0, -11.0);  // area a workplace draws on (first and last square)
uniform vec4 hover_color : source_color = vec4(0.3, 0.2, 0.1, 1.0);

varying vec3 wpos;

const vec3 INK = vec3(0.22, 0.17, 0.12);

int struct_at(ivec2 c) {
	if (c.x < 0 || c.y < 0 || c.x >= int(map_cells) || c.y >= int(map_cells)) {
		return 0;
	}
	return int(texelFetch(struct_tex, c, 0).r * 255.0 + 0.5);
}

float struct_edge(ivec2 c, vec2 f) {
	float d = 10.0;
	if (struct_at(c + ivec2(-1, 0)) == 0) { d = min(d, f.x); }
	if (struct_at(c + ivec2(1, 0)) == 0) { d = min(d, 1.0 - f.x); }
	if (struct_at(c + ivec2(0, -1)) == 0) { d = min(d, f.y); }
	if (struct_at(c + ivec2(0, 1)) == 0) { d = min(d, 1.0 - f.y); }
	return d;
}

int building_at(ivec2 c) {
	if (c.x < 0 || c.y < 0 || c.x >= int(map_cells) || c.y >= int(map_cells) || (plan_at(c) != 7 && plan_at(c) != 10)) {
		return 0;
	}
	vec2 rg = texelFetch(building_tex, c, 0).rg;
	return int(rg.r * 255.0 + 0.5) + int(rg.g * 255.0 + 0.5) * 256;
}

// Distance to the building's outline. Where its door is, the outline is left open,
// like a doorway on an architect's plan (door = side bits: 1 north, 2 east, 4 south, 8 west).
float building_edge_open(ivec2 c, vec2 f, int b, int door) {
	float d = 10.0;
	if (building_at(c + ivec2(-1, 0)) != b && (door & 8) == 0) { d = min(d, f.x); }
	if (building_at(c + ivec2(1, 0)) != b && (door & 2) == 0) { d = min(d, 1.0 - f.x); }
	if (building_at(c + ivec2(0, -1)) != b && (door & 1) == 0) { d = min(d, f.y); }
	if (building_at(c + ivec2(0, 1)) != b && (door & 4) == 0) { d = min(d, 1.0 - f.y); }
	return d;
}

float building_edge(ivec2 c, vec2 f, int b) {
	return building_edge_open(c, f, b, 0);
}

int door_at(ivec2 c) {
	return int(texelFetch(door_tex, c, 0).r * 255.0 + 0.5);
}


bool wallish(int p) {
	return p == 1 || p == 5 || p == 6 || p == 9;
}

// Wash colour per building look (Blueprints.LOOKS, sent as a one-row palette).
vec3 building_color(int type) {
	return texelFetch(look_palette, ivec2(clamp(type, 0, 63), 0), 0).rgb;
}

// A pasture's fence runs along every side that doesn't touch more pasture or a barn
// (barns stand on the pasture's edge: their walls close the fence).
bool fenced_from(ivec2 n) {
	int p = plan_at(n);
	if (p == 8) { return false; }
	if (p == 7 && int(texelFetch(btype_tex, n, 0).r * 255.0 + 0.5) == 12) { return false; }
	return true;
}

float fence_edge(ivec2 c, vec2 f) {
	float d = 10.0;
	if (fenced_from(c + ivec2(-1, 0))) { d = min(d, f.x); }
	if (fenced_from(c + ivec2(1, 0))) { d = min(d, 1.0 - f.x); }
	if (fenced_from(c + ivec2(0, -1))) { d = min(d, f.y); }
	if (fenced_from(c + ivec2(0, 1))) { d = min(d, 1.0 - f.y); }
	return d;
}

bool hovered(ivec2 c) {
	if (c.x < 0 || c.y < 0 || c.x >= int(map_cells) || c.y >= int(map_cells)) {
		return false;
	}
	return texelFetch(hover_tex, c, 0).r > 0.5;
}

vec4 over(vec4 base, vec3 c, float a) {
	a = clamp(a, 0.0, 1.0);
	return vec4(mix(base.rgb, c, a), base.a + a * (1.0 - base.a));
}

// Anti-aliased line: d and width in squares, px = squares per screen pixel.
float ink_line(float d, float width, float px) {
	return 1.0 - smoothstep(width, width + px * 1.5, d);
}

float hatch(float v, float freq, float width, float px) {
	return ink_line(abs(fract(v * freq + 0.5) - 0.5) / freq, width, px);
}

// A door: one simple diagonal line, the open door leaf, like the city gates' doors
// (door = side bits; drawn in the door square, from one side of the opening inwards).
// Returns (x) the distance to the leaf and (y) the distance to the doorway itself (the
// opening in the outline), both in squares; 10 when there is no door.
vec2 door_shape(vec2 f, int door) {
	if (door == 0) { return vec2(10.0); }
	// Turn the square so the doorway is on its right edge (g.x = 1).
	vec2 g = f;
	if ((door & 8) != 0) { g = vec2(1.0 - f.x, f.y); }
	else if ((door & 1) != 0) { g = vec2(1.0 - f.y, f.x); }
	else if ((door & 4) != 0) { g = vec2(f.y, f.x); }
	vec2 hinge = vec2(1.0, 0.12);
	vec2 ab = vec2(-0.62, 0.62);
	float t = clamp(dot(g - hinge, ab) / dot(ab, ab), 0.0, 1.0);
	float leaf = length(g - hinge - ab * t);
	float opening = (g.y > 0.12 && g.y < 0.88) ? abs(g.x - 1.0) : 10.0;
	return vec2(leaf, opening);
}

// Draws a door so it reads on paper and over roofs alike: a light paper edge first,
// then the doorway as a light gap and the leaf in dark ink.
vec4 draw_door(vec4 col, vec2 f, int door, vec3 ink, float lw, float px) {
	vec2 d = door_shape(f, door);
	if (d.x > 5.0) { return col; }
	vec3 paper = vec3(0.97, 0.94, 0.86);
	col = over(col, paper, ink_line(min(d.x, d.y), lw * 5.5, px) * 0.95);
	col = over(col, ink, ink_line(d.x, lw * 3.4, px));
	return col;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float vis = smoothstep(0.7, 1.0, paper_mix);
	if (vis < 0.001) {
		discard;
	}
	vec2 cf = wpos.xz / cell_size;
	float px = max(fwidth(cf.x), fwidth(cf.y));
	ivec2 c = ivec2(floor(cf));
	vec2 f = fract(cf);  // position inside the square, 0..1
	vec4 col = vec4(0.0);

	// Squared paper: every square, and a stronger line every 8 squares (16 m).
	float minor_fade = 1.0 - smoothstep(0.08, 0.3, px);
	vec2 g = abs(fract(cf + 0.5) - 0.5) / px;
	col = over(col, INK, (1.0 - clamp(min(g.x, g.y) - 0.3, 0.0, 1.0)) * 0.2 * minor_fade);
	vec2 g8 = abs(fract(cf / 8.0 + 0.5) - 0.5) * 8.0 / px;
	col = over(col, INK, (1.0 - clamp(min(g8.x, g8.y) - 0.6, 0.0, 1.0)) * 0.32);

	float lw = px * 1.3;  // outlines keep the same thickness on screen at any zoom

	// Resources: rock as grey stone hatching, forest as a green wash (Territory.Ground: 1 forest, 3 rock).
	int ground = int(texelFetch(ground_type_tex, c, 0).r * 255.0 + 0.5);
	if (ground == 3) {
		vec3 rock = vec3(0.42, 0.42, 0.44);
		col = over(col, rock, 0.35);
		col = over(col, rock * 0.6, max(hatch(cf.x - cf.y, 2.5, 0.03, px), hatch(cf.x + cf.y, 2.5, 0.03, px)) * 0.5);
	} else if (ground == 1) {
		col = over(col, vec3(0.3, 0.5, 0.2), 0.2);
	}
	int deposit = int(texelFetch(deposit_tex, c, 0).r * 255.0 + 0.5);
	if (deposit == 1) {  // iron: rust-red wash with ore dots
		vec3 iron = vec3(0.62, 0.25, 0.12);
		col = over(col, iron, 0.4);
		vec2 dot_pos = fract(cf * 2.0) - 0.5;
		col = over(col, iron * 0.6, 1.0 - smoothstep(0.12, 0.12 + px * 3.0, length(dot_pos)));
	} else if (deposit == 2) {  // clay: ochre wash with short dashes
		vec3 clay = vec3(0.72, 0.5, 0.3);
		col = over(col, clay, 0.3);
		col = over(col, clay * 0.6, hatch(cf.y, 3.0, 0.03, px) * step(0.5, fract(cf.x * 1.5)) * 0.6);
	}
	if (show_fertility && plan_at(c) == 0 && ground != 1) {  // soil: brown = poor, green = rich
		float fert = texelFetch(fertility_tex, c, 0).r;
		col = over(col, mix(vec3(0.6, 0.42, 0.22), vec3(0.2, 0.55, 0.15), fert), 0.45);
	}

	if (struct_at(c) > 0) {
		col = over(col, vec3(0.55, 0.5, 0.45), 0.6);
		col = over(col, INK, hatch(cf.x - cf.y, 2.0, 0.03, px) * 0.6);
		col = over(col, INK, ink_line(struct_edge(c, f), lw * 1.8, px));
	}

	// Plans: outlined and lightly washed while only planned, solid ink once built.
	int p = plan_at(c);
	float built = progress_at(c);
	if (p == 1) {  // wall: red-brown ink, thick outline
		vec3 wall_ink = vec3(0.45, 0.16, 0.1);
		col = over(col, wall_ink, mix(0.2, 0.85, built));
		col = over(col, wall_ink, hatch(cf.x + cf.y, 3.0, 0.045, px) * mix(0.55, 0.0, built));
		col = over(col, INK, ink_line(plan_edge(c, f, p), lw * 1.6, px));
	} else if (p == 2) {  // road: sepia wash, thin edges
		col = over(col, vec3(0.7, 0.53, 0.32), mix(0.2, 0.7, built));
		col = over(col, vec3(0.42, 0.3, 0.18), ink_line(plan_edge(c, f, p), lw, px) * 0.9);
	} else if (p == 3) {  // field: green wash with furrow lines
		vec3 green = vec3(0.38, 0.5, 0.16);
		col = over(col, green, mix(0.15, 0.45, built));
		col = over(col, green * mix(1.0, 0.6, built), hatch(cf.x, 3.0, 0.03, px) * mix(0.4, 0.8, built));
		col = over(col, green * 0.65, ink_line(plan_edge(c, f, p), lw, px));
	} else if (p == 8) {  // pasture: grass wash with tufts, fence in ink with posts at the corners
		vec3 grass = vec3(0.45, 0.58, 0.24);
		col = over(col, grass, mix(0.18, 0.45, built));
		vec2 tuft = fract(cf * 1.5 + vec2(hash21(vec2(c)) * 0.3)) - 0.5;
		col = over(col, grass * 0.6, (1.0 - smoothstep(0.05, 0.05 + px * 2.0, length(tuft * vec2(1.0, 2.5)))) * mix(0.3, 0.7, built));
		vec3 fence_ink = vec3(0.3, 0.19, 0.1);
		float e = fence_edge(c, f);
		col = over(col, fence_ink, ink_line(e, lw * 1.5, px) * mix(0.65, 1.0, built));
		float corner = max(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		col = over(col, fence_ink, (1.0 - smoothstep(0.13, 0.13 + px * 1.5, corner)) * step(e, 0.14) * mix(0.65, 1.0, built));
	} else if (p == 5) {  // gate: stone pillars at the ends of the opening, doors across the middle
		vec3 wall_ink = vec3(0.45, 0.16, 0.1);
		bool horiz = wallish(plan_at(c + ivec2(-1, 0))) || wallish(plan_at(c + ivec2(1, 0)));
		ivec2 axis = horiz ? ivec2(1, 0) : ivec2(0, 1);
		float a = horiz ? f.x : f.y;
		float across = horiz ? f.y : f.x;
		bool pillar = (plan_at(c - axis) != 5 && a < 0.1) || (plan_at(c + axis) != 5 && a > 0.9);  // thin: the opening is the whole square
		col = over(col, vec3(0.7, 0.53, 0.32), mix(0.15, 0.35, built));
		col = over(col, wall_ink, pillar ? mix(0.35, 0.9, built) : 0.0);
		col = over(col, INK, ink_line(abs(across - 0.5), lw * 0.7, px) * (pillar ? 0.0 : 0.7));
		col = over(col, INK, ink_line(min(across, 1.0 - across), lw * 1.2, px) * (pillar ? 1.0 : 0.35));
	} else if (p == 6 && texelFetch(building_tex, c, 0).rg != vec2(0.0)) {
		// placed towers are drawn in their real (round) shape by StructureView
	} else if (p == 6) {  // older towers without a shape: dark cross-hatched squares, thick outline
		vec3 tower_ink = vec3(0.32, 0.12, 0.08);
		col = over(col, tower_ink, mix(0.3, 0.8, built));
		col = over(col, tower_ink, max(hatch(cf.x + cf.y, 3.0, 0.04, px), hatch(cf.x - cf.y, 3.0, 0.04, px)) * 0.7);
		col = over(col, INK, ink_line(plan_edge(c, f, p), lw * 2.0, px));
	} else if (p == 9) {  // palisade: brown wash with a row of stakes, outlined
		vec3 wood_ink = vec3(0.4, 0.25, 0.1);
		col = over(col, wood_ink, mix(0.15, 0.5, built));
		vec2 stake = fract(cf * 2.0) - 0.5;
		col = over(col, wood_ink * 0.7, (1.0 - smoothstep(0.2, 0.2 + px * 3.0, length(stake))) * mix(0.5, 1.0, built));
		col = over(col, INK, ink_line(plan_edge(c, f, p), lw * 1.2, px));
	} else if (p == 10) {  // zone: light wash in its colour, dashed outline
		int b = building_at(c);
		vec3 tint = building_color(int(texelFetch(btype_tex, c, 0).r * 255.0 + 0.5) - 1);
		col = over(col, tint, mix(0.15, 0.35, built));
		col = over(col, tint * 0.6, hatch(cf.x + cf.y, 1.5, 0.02, px) * 0.35);
		float dash = step(0.45, fract((cf.x + cf.y) * 1.0));
		col = over(col, tint * 0.5, ink_line(building_edge(c, f, b), lw * 1.4, px) * dash);
	} else if (p == 7) {  // building: wash in its type's colour, ink outline of the whole building
		int b = building_at(c);
		vec3 tint = building_color(int(texelFetch(btype_tex, c, 0).r * 255.0 + 0.5) - 1);
		col = over(col, tint, mix(0.25, 0.6, built));
		col = over(col, tint * 0.6, hatch(cf.x - cf.y, 2.0, 0.03, px) * mix(0.5, 0.25, built));
		col = over(col, INK, ink_line(building_edge_open(c, f, b, door_at(c)), lw * 1.6, px));
		col = draw_door(col, f, door_at(c), vec3(0.03, 0.02, 0.012), lw, px);  // dark ink (linear light)
	}
	if (p > 0 && marked_for_demolition(c)) {  // red cross over things to tear down
		vec3 red = vec3(0.75, 0.1, 0.06);
		float cross_d = min(abs(f.x - f.y), abs(f.x + f.y - 1.0)) * 0.7071;
		col = over(col, vec3(0.97, 0.93, 0.85), ink_line(cross_d, lw * 2.8, px));  // light edge so it shows on any colour
		col = over(col, red, ink_line(cross_d, lw * 1.3, px));
	}
	if (p > 0 && highlighted(c)) {
		col = over(col, vec3(0.95, 0.65, 0.1), 0.35 + 0.15 * sin(TIME * 5.0));
	}

	// The area a workplace being placed draws its forest or rock from: light wash, dashed edge.
	if (cf.x >= area_rect.x && cf.y >= area_rect.y && cf.x < area_rect.z + 1.0 && cf.y < area_rect.w + 1.0) {
		col = over(col, hover_color.rgb, 0.08);
		float e = min(min(cf.x - area_rect.x, area_rect.z + 1.0 - cf.x), min(cf.y - area_rect.y, area_rect.w + 1.0 - cf.y));
		float dash = step(0.5, fract((cf.x + cf.y) * 0.5));
		col = over(col, hover_color.rgb, ink_line(e, px * 1.5, px) * dash);
	}

	// Brush cursor / piece preview, outlined around its whole shape.
	if (hovered(c)) {
		col = over(col, hover_color.rgb, 0.35);
		float e = 10.0;
		int door = (c == ivec2(hover_door.xy)) ? int(hover_door.z) : 0;  // the preview's doorway stays open too
		if (!hovered(c + ivec2(-1, 0)) && (door & 8) == 0) { e = min(e, f.x); }
		if (!hovered(c + ivec2(1, 0)) && (door & 2) == 0) { e = min(e, 1.0 - f.x); }
		if (!hovered(c + ivec2(0, -1)) && (door & 1) == 0) { e = min(e, f.y); }
		if (!hovered(c + ivec2(0, 1)) && (door & 4) == 0) { e = min(e, 1.0 - f.y); }
		col = over(col, hover_color.rgb, ink_line(e, px * 1.6, px));
		col = draw_door(col, f, door, hover_color.rgb * 0.55, px * 1.3, px);
	}

	ALBEDO = col.rgb;
	ALPHA = col.a * vis;
}
