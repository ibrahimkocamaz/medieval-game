// The 2D map (Ibrahim 24 Dec: the game is top-down 2D, drawn in code, no assets): one quad over
// the whole territory, drawn in metres (x east, y south). Everything that lives on squares is drawn
// here from the small per-square textures main.gd keeps up to date: ground with hill shading,
// forest canopies, water with shore foam, roads and bridges, fields through the seasons,
// pastures and fences, walls, gates, palisades, zones, building sites, and the shadows of walls
// and buildings. Things with a shape (roofs, towers, the keep, zone props, people, animals) are
// drawn on top by WorldView, PeopleView and PastureView.
// paper_mix (0 land .. 1 planning table) blends to the planning table: the same land washed onto
// squared paper, with every plan in ink, the brush and the piece preview.
shader_type canvas_item;

#include "res://shaders/common.gdshaderinc"

global uniform float paper_mix;
global uniform vec2 season_look;  // x = autumn colours, y = snow
uniform float year_phase = 0.0;  // 0..4: spring, summer, autumn, winter (set by MapView)
uniform sampler2D struct_tex : filter_nearest, repeat_disable;
uniform sampler2D building_tex : filter_nearest, repeat_disable;  // building id, 2 bytes
uniform sampler2D btype_tex : filter_nearest, repeat_disable;  // building look + 1
uniform sampler2D hover_tex : filter_nearest, repeat_disable;
uniform sampler2D ground_type_tex : filter_nearest, repeat_disable;  // Territory.Ground per square
uniform sampler2D ground_mask_tex : filter_linear, repeat_disable;  // r water, g forest, b rock (smooth edges)
uniform sampler2D height_tex : filter_linear, repeat_disable;  // corner heights, (map_cells + 1)^2
uniform sampler2D deposit_tex : filter_nearest, repeat_disable;  // 1 iron, 2 clay
uniform sampler2D look_palette : filter_nearest, repeat_disable;
uniform sampler2D roof_palette : filter_nearest, repeat_disable;  // land colour per building look
uniform sampler2D fertility_tex : filter_nearest, repeat_disable;
uniform bool show_fertility = false;
uniform sampler2D door_tex : filter_nearest, repeat_disable;  // 1 N, 2 E, 4 S, 8 W
uniform vec3 hover_door = vec3(-1.0, -1.0, 0.0);
uniform vec4 area_rect = vec4(-10.0, -10.0, -11.0, -11.0);
uniform vec4 hover_color : source_color = vec4(0.3, 0.2, 0.1, 1.0);

varying vec2 wpos;

const vec3 INK = vec3(0.22, 0.17, 0.12);
const vec3 PAPER = vec3(0.94, 0.9, 0.81);

// --- data ------------------------------------------------------------------------------
bool inside_map(ivec2 c) { return c.x >= 0 && c.y >= 0 && c.x < int(map_cells) && c.y < int(map_cells); }
int ground_at(ivec2 c) { return inside_map(c) ? int(texelFetch(ground_type_tex, c, 0).r * 255.0 + 0.5) : 0; }
int struct_at(ivec2 c) { return inside_map(c) ? int(texelFetch(struct_tex, c, 0).r * 255.0 + 0.5) : 0; }
int look_at(ivec2 c) { return int(texelFetch(btype_tex, c, 0).r * 255.0 + 0.5) - 1; }
int door_at(ivec2 c) { return int(texelFetch(door_tex, c, 0).r * 255.0 + 0.5); }
vec3 building_color(int type) { return texelFetch(look_palette, ivec2(clamp(type, 0, 63), 0), 0).rgb; }
bool wallish(int p) { return p == 1 || p == 5 || p == 6 || p == 9; }
bool built_at(ivec2 c) { return progress_at(c) > 0.999; }

int building_at(ivec2 c) {
	if (!inside_map(c) || (plan_at(c) != 7 && plan_at(c) != 10)) { return 0; }
	vec2 rg = texelFetch(building_tex, c, 0).rg;
	return int(rg.r * 255.0 + 0.5) + int(rg.g * 255.0 + 0.5) * 256;
}

float building_edge_open(ivec2 c, vec2 f, int b, int door) {
	float d = 10.0;
	if (building_at(c + ivec2(-1, 0)) != b && (door & 8) == 0) { d = min(d, f.x); }
	if (building_at(c + ivec2(1, 0)) != b && (door & 2) == 0) { d = min(d, 1.0 - f.x); }
	if (building_at(c + ivec2(0, -1)) != b && (door & 1) == 0) { d = min(d, f.y); }
	if (building_at(c + ivec2(0, 1)) != b && (door & 4) == 0) { d = min(d, 1.0 - f.y); }
	return d;
}

// The side of a pasture with a fence: towards anything that isn't the same pasture or its own barn.
// Pasture squares keep their barn's id in building_tex, so pastures of different barns get a fence between them.
int owner_at(ivec2 c) {
	if (!inside_map(c)) { return -1; }
	vec2 rg = texelFetch(building_tex, c, 0).rg;
	return int(rg.r * 255.0 + 0.5) + int(rg.g * 255.0 + 0.5) * 256;
}

bool fenced_from(ivec2 n, int own) {
	int p = plan_at(n);
	if (p == 8) { return owner_at(n) != own; }
	if (p == 7 && look_at(n) == 11) { return false; }  // no fence against a barn wall
	return true;
}

float fence_edge(ivec2 c, vec2 f) {
	float d = 10.0;
	int own = owner_at(c);
	if (fenced_from(c + ivec2(-1, 0), own)) { d = min(d, f.x); }
	if (fenced_from(c + ivec2(1, 0), own)) { d = min(d, 1.0 - f.x); }
	if (fenced_from(c + ivec2(0, -1), own)) { d = min(d, f.y); }
	if (fenced_from(c + ivec2(0, 1), own)) { d = min(d, 1.0 - f.y); }
	return d;
}

bool hovered(ivec2 c) { return inside_map(c) && texelFetch(hover_tex, c, 0).r > 0.5; }

vec4 over(vec4 base, vec3 c, float a) {
	a = clamp(a, 0.0, 1.0);
	return vec4(mix(base.rgb, c, a), base.a + a * (1.0 - base.a));
}
vec3 mixc(vec3 a, vec3 b, float t) { return mix(a, b, clamp(t, 0.0, 1.0)); }

float ink_line(float d, float width, float px) { return 1.0 - smoothstep(width, width + px * 1.5, d); }
float hatch(float v, float freq, float width, float px) { return ink_line(abs(fract(v * freq + 0.5) - 0.5) / freq, width, px); }
float disc(vec2 p, float r, float px) { return 1.0 - smoothstep(r - px, r + px, length(p)); }

vec2 door_shape(vec2 f, int door) {
	if (door == 0) { return vec2(10.0); }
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

vec4 draw_door(vec4 col, vec2 f, int door, vec3 ink, float lw, float px) {
	vec2 d = door_shape(f, door);
	if (d.x > 5.0) { return col; }
	col = over(col, vec3(0.97, 0.94, 0.86), ink_line(min(d.x, d.y), lw * 5.5, px) * 0.95);
	col = over(col, ink, ink_line(d.x, lw * 3.4, px));
	return col;
}

const int WELL_LOOK = 25;  // Blueprints "well" type: round, WorldView draws it and its shadow

bool roadish(int p) { return p == 2 || p == 5; }

// How many road squares follow from c in direction d (up to 3).
int road_run(ivec2 c, ivec2 d) {
	int k = 0;
	for (int i = 1; i <= 3; i++) {
		if (!roadish(plan_at(c + d * i))) { break; }
		k++;
	}
	return k;
}

// On a tower square: does a wall run into the tower from direction d and reach this square?
// Walls continue under the tower to its middle, so round towers never leave a gap at the wall.
bool wall_into_tower(ivec2 c, ivec2 d) {
	int before = 0;  // tower squares between c and the tower's edge, towards d
	ivec2 q = c + d;
	for (int i = 0; i < 4; i++) {
		if (plan_at(q) != 6) { break; }
		before++;
		q += d;
	}
	if (plan_at(q) != 1 || !built_at(q)) { return false; }
	int after = 0;  // tower squares on the other side
	ivec2 r = c - d;
	for (int i = 0; i < 4; i++) {
		if (plan_at(r) != 6) { break; }
		after++;
		r -= d;
	}
	return float(before) <= float(before + after) * 0.5;
}

// Wall stone seen from above: a walkway of flagstones between parapets with merlons on the
// open sides. `open` is the distance to the nearest open side, `along` runs along that side.
vec3 wall_top(vec2 cf, vec2 f, float open, float along, float px) {
	vec2 b = vec2(cf.x * 1.5 + step(0.5, fract(cf.y * 1.5)) * 0.5, cf.y * 1.5);
	float joint = 1.0 - smoothstep(0.0, 0.06, min(min(fract(b.x), 1.0 - fract(b.x)), min(fract(b.y), 1.0 - fract(b.y))));
	vec3 slab = mix(vec3(0.55, 0.53, 0.49), vec3(0.62, 0.6, 0.55), hash21(floor(b))) * (0.95 + 0.1 * vnoise(cf * 9.0));
	vec3 col = mix(slab, vec3(0.4, 0.39, 0.36), joint * 0.7);
	if (open < 0.24) {
		// Parapet: merlons (raised, lit from the north-west) and the gaps between them.
		float m = fract(along * 1.6);
		bool merlon = m < 0.56;
		vec3 stone = vec3(0.66, 0.64, 0.6) * (0.94 + 0.12 * hash21(floor(vec2(along * 1.6, 3.0))));
		col = merlon ? stone : vec3(0.5, 0.48, 0.45);
		float block_edge = min(m, 0.56 - m);
		col *= merlon ? (0.85 + 0.15 * smoothstep(0.0, 0.05, block_edge)) : 1.0;
		col = mix(col, vec3(0.32, 0.31, 0.29), ink_line(abs(open - 0.24), 0.012, px) * 0.8);  // edge onto the walkway
		col = mix(col, vec3(0.35, 0.34, 0.32), ink_line(open, 0.015, px) * 0.6);  // outer face
	} else {
		// The walkway is a little in shade right under the parapet.
		col *= 0.86 + 0.14 * smoothstep(0.24, 0.34, open);
	}
	return col;
}

// Packed earth road: ruts along the way, pebbles, grass creeping in at the open sides.
vec3 road_colour(vec2 cf, ivec2 c, vec2 f, vec3 grass, float px) {
	float wobble = vnoise(cf * 1.3) * 0.6 + vnoise(cf * 4.0) * 0.4;
	vec3 dirt = mix(vec3(0.55, 0.45, 0.31), vec3(0.66, 0.56, 0.4), wobble);
	int l = road_run(c, ivec2(-1, 0)), r = road_run(c, ivec2(1, 0));
	int u = road_run(c, ivec2(0, -1)), d = road_run(c, ivec2(0, 1));
	int along_x = l + r, along_y = u + d;
	// Ruts: along the longer direction, at a third and two thirds of the road's width.
	if (along_x != along_y && min(along_x, along_y) < 3) {
		bool horiz = along_x > along_y;
		float w = horiz ? float(u + d + 1) : float(l + r + 1);
		float pos = horiz ? (float(u) + f.y) / w : (float(l) + f.x) / w;
		float t = horiz ? cf.x : cf.y;
		float off = (vnoise(vec2(t * 0.8, 7.0)) - 0.5) * 0.05;
		float rut = min(abs(pos - 0.32 - off), abs(pos - 0.68 - off)) * w;
		dirt = mix(dirt, dirt * 0.72, (1.0 - smoothstep(0.05, 0.12, rut)) * 0.8);
		dirt = mix(dirt, dirt * 1.12, smoothstep(0.25, 0.0, abs(pos - 0.5)) * 0.5);  // worn crown in the middle
	}
	// Pebbles.
	vec2 g = cf * 5.0;
	vec2 cell = floor(g);
	float h = hash21(cell + 17.0);
	vec2 at = vec2(hash21(cell + 3.0), hash21(cell + 9.0)) * 0.6 + 0.2;
	float pebble = disc(fract(g) - at, 0.07 + 0.05 * h, px * 5.0) * step(0.72, h);
	dirt = mix(dirt, h > 0.86 ? dirt * 1.25 : dirt * 0.7, pebble);
	// Grass at the open edges, ragged.
	float edge = 10.0;
	if (l == 0 && !roadish(plan_at(c + ivec2(-1, 0)))) { edge = min(edge, f.x); }
	if (r == 0 && !roadish(plan_at(c + ivec2(1, 0)))) { edge = min(edge, 1.0 - f.x); }
	if (u == 0 && !roadish(plan_at(c + ivec2(0, -1)))) { edge = min(edge, f.y); }
	if (d == 0 && !roadish(plan_at(c + ivec2(0, 1)))) { edge = min(edge, 1.0 - f.y); }
	float ragged = edge + (vnoise(cf * 7.0) - 0.5) * 0.14;
	dirt = mix(dirt, grass, 1.0 - smoothstep(0.03, 0.09, ragged));
	dirt = mix(dirt, dirt * 0.85, (1.0 - smoothstep(0.09, 0.16, ragged)) * 0.6);  // trodden darker by the verge
	return dirt;
}

// A wooden bridge deck: planks across the way, beams along the sides over water.
vec3 bridge_colour(vec2 cf, ivec2 c, vec2 f, float px) {
	bool horiz = roadish(plan_at(c + ivec2(-1, 0))) || roadish(plan_at(c + ivec2(1, 0)));
	float t = horiz ? cf.x : cf.y;
	float across = horiz ? f.y : f.x;
	float plank = fract(t * 4.0);
	vec3 wood = mix(vec3(0.46, 0.33, 0.2), vec3(0.55, 0.4, 0.25), hash21(vec2(floor(t * 4.0), 1.0)));
	wood *= 1.0 - ink_line(min(plank, 1.0 - plank), 0.02, px) * 0.45;
	bool side_a = horiz ? !roadish(plan_at(c + ivec2(0, -1))) : !roadish(plan_at(c + ivec2(-1, 0)));
	bool side_b = horiz ? !roadish(plan_at(c + ivec2(0, 1))) : !roadish(plan_at(c + ivec2(1, 0)));
	float rail = min(side_a ? across : 10.0, side_b ? 1.0 - across : 10.0);
	wood = mix(wood, vec3(0.3, 0.2, 0.12), 1.0 - smoothstep(0.08, 0.09 + px, rail));
	// A post at every square along the rails.
	float post = length(vec2(fract(t) - 0.5, rail - 0.05) * vec2(1.0, 1.0));
	wood = mix(wood, vec3(0.22, 0.15, 0.09), (1.0 - smoothstep(0.07, 0.07 + px, post)) * step(rail, 0.2));
	return wood;
}

// --- the land --------------------------------------------------------------------------
float height_at_cf(vec2 cf) { return texture(height_tex, (cf + 0.5) / (map_cells + 1.0)).r; }

// Hill shading, lit from the north-west.
float hill_light(vec2 cf) {
	float e = 0.5;
	float dx = height_at_cf(cf + vec2(e, 0.0)) - height_at_cf(cf - vec2(e, 0.0));
	float dy = height_at_cf(cf + vec2(0.0, e)) - height_at_cf(cf - vec2(0.0, e));
	vec3 n = normalize(vec3(-dx, -dy, 2.0 * e * cell_size * 0.9));
	return clamp(dot(n, normalize(vec3(-0.6, -0.7, 0.9))), 0.0, 1.0);
}

vec3 grass_colour(vec2 cf) {
	float n = vnoise(cf * 0.12) * 0.6 + vnoise(cf * 0.9) * 0.4;
	vec3 g = mix(vec3(0.36, 0.52, 0.22), vec3(0.47, 0.56, 0.25), n);
	g = mix(g, g * vec3(1.3, 0.95, 0.55), season_look.x * 0.6);  // autumn: golden
	return g;
}

// One tree on square n, seen from above; returns colour (rgb) and cover (a).
vec4 tree(vec2 cf, ivec2 n, float px) {
	float h = hash21(vec2(n));
	float h2 = hash21(vec2(n) + 17.3);
	vec2 centre = vec2(n) + 0.5 + (vec2(h, h2) - 0.5) * 0.5;
	bool pine = h2 > 0.4;
	float r = (pine ? 0.62 : 0.78) * (0.8 + 0.4 * hash21(vec2(n) + 3.1));
	vec2 d = cf - centre;
	float cover;
	if (pine) {  // a star of needles: wavy edge
		float a = atan(d.y, d.x);
		float rr = r * (0.85 + 0.15 * cos(a * 7.0 + h * 6.28));
		cover = 1.0 - smoothstep(rr - px, rr + px, length(d));
	} else {  // a round, lumpy crown
		float a = atan(d.y, d.x);
		float rr = r * (0.9 + 0.1 * cos(a * 5.0 + h2 * 6.28));
		cover = 1.0 - smoothstep(rr - px, rr + px, length(d));
	}
	vec3 leaf = pine ? vec3(0.13, 0.3, 0.17) : mix(vec3(0.2, 0.42, 0.16), vec3(0.32, 0.5, 0.2), h);
	if (!pine) {
		vec3 autumn = mix(vec3(0.75, 0.35, 0.08), vec3(0.85, 0.62, 0.12), h);
		leaf = mix(leaf, autumn, season_look.x * 0.9);
		leaf = mix(leaf, vec3(0.36, 0.28, 0.2), season_look.y * 0.8);  // bare in winter
	}
	// Lit from the north-west: light on top-left, dark rim bottom-right.
	float shade = clamp(0.5 - dot(d / r, normalize(vec2(1.0, 1.0))) * 0.5, 0.0, 1.0);
	leaf *= 0.75 + 0.45 * shade;
	leaf = mix(leaf, vec3(0.9, 0.92, 0.95), season_look.y * smoothstep(0.4, 0.9, shade) * 0.8);
	return vec4(leaf, cover);
}

vec3 crop_colour(vec2 cf, ivec2 c, vec2 f, float px) {
	vec3 soil = vec3(0.42, 0.31, 0.2);
	float furrow = 0.5 + 0.5 * sin(cf.x * 6.2832 * 3.0);
	vec3 col = soil * (0.8 + 0.3 * furrow);
	float phase = year_phase;
	float row = 1.0 - smoothstep(0.25, 0.45, abs(fract(cf.x * 3.0) - 0.5));  // the crop rows
	float grow = 0.0;
	vec3 crop = vec3(0.35, 0.55, 0.2);
	if (phase < 1.0) { grow = phase * 0.5; }  // spring: sprouting
	else if (phase < 2.0) {  // summer: grown, green to gold
		grow = 0.5 + (phase - 1.0) * 0.5;
		crop = mix(crop, vec3(0.86, 0.72, 0.3), smoothstep(0.2, 1.0, phase - 1.0));
	} else if (phase < 3.0) {  // autumn: cut square by square
		grow = hash21(vec2(c) + 5.0) < (phase - 2.0) ? 0.12 : 1.0;
		crop = grow < 0.5 ? vec3(0.7, 0.6, 0.35) : vec3(0.86, 0.72, 0.3);
	}
	float speck = step(1.0 - grow, vnoise(cf * 9.0)) * row;
	col = mix(col, crop * (0.85 + 0.3 * vnoise(cf * 14.0)), clamp(row * grow * 1.4 + speck * 0.3, 0.0, 1.0));
	return col;
}

void vertex() {
	wpos = VERTEX;
}

void fragment() {
	vec2 cf = wpos / cell_size;
	float px = max(fwidth(cf.x), fwidth(cf.y));
	if (cf.x < 0.0 || cf.y < 0.0 || cf.x >= map_cells || cf.y >= map_cells) {
		// Beyond the territory: plain country, a little darker, fading to paper on the table.
		vec3 outside = grass_colour(cf) * 0.82;
		COLOR = vec4(mix(outside, PAPER * 0.85, paper_mix), 1.0);
	} else {
	ivec2 c = ivec2(floor(cf));
	vec2 f = fract(cf);
	vec2 uv = cf / map_cells;
	vec4 mask = texture(ground_mask_tex, uv);
	int ground = ground_at(c);
	int p = plan_at(c);
	float built = progress_at(c);
	float n = vnoise(cf * 0.7);

	// Ground.
	vec3 land = grass_colour(cf);
	if (ground == 4) { land = mix(vec3(0.74, 0.67, 0.47), vec3(0.8, 0.74, 0.55), n); }
	float rock = smoothstep(0.45, 0.55, mask.b);
	land = mix(land, mix(vec3(0.46, 0.45, 0.43), vec3(0.58, 0.56, 0.52), vnoise(cf * 2.3)) * (0.85 + 0.3 * hatch(cf.x * 0.7 + cf.y * 1.3 + vnoise(cf) * 2.0, 1.0, 0.05, px)), rock);
	float forest_floor = smoothstep(0.35, 0.6, mask.g);
	land = mix(land, vec3(0.23, 0.35, 0.16) * (0.85 + 0.3 * n), forest_floor);
	int deposit = int(texelFetch(deposit_tex, c, 0).r * 255.0 + 0.5);
	if (deposit == 1) {
		land = mix(land, vec3(0.55, 0.28, 0.16), 0.45 * smoothstep(0.3, 0.7, vnoise(cf * 1.7)));
		land = mix(land, vec3(0.42, 0.22, 0.14), disc(fract(cf * 1.5) - 0.5, 0.16, px * 1.5) * 0.8);
	} else if (deposit == 2) {
		land = mix(land, vec3(0.68, 0.5, 0.32), 0.4 * smoothstep(0.3, 0.7, vnoise(cf * 1.3)));
	}

	// Plans on the land.
	float shadow_from_here = 0.0;
	if (p == 2 || p == 5) {  // road (or the way through a gate): packed earth
		vec3 dirt = (ground == 2 && p == 2) ? bridge_colour(cf, c, f, px) : road_colour(cf, c, f, land, px);
		land = mixc(land, dirt, built > 0.0 ? 1.0 : 0.0);
	} else if (p == 3) {
		land = mixc(land, crop_colour(cf, c, f, px), built);
	} else if (p == 8) {
		vec3 grazed = mix(vec3(0.38, 0.54, 0.22), vec3(0.47, 0.58, 0.26), vnoise(cf * 0.5)) * (0.9 + 0.2 * vnoise(cf * 6.0));
		land = mixc(land, grazed, built);
	} else if (p == 10) {
		int look = look_at(c);
		vec3 yard = vec3(0.56, 0.47, 0.33) * (0.85 + 0.3 * vnoise(cf * 2.0));
		if (look == 32) { yard = vec3(0.4, 0.55, 0.22) * (0.9 + 0.1 * step(0.5, fract(cf.x * 0.5))); }  // archery range: mown lanes
		if (look == 33) { yard = mix(vec3(0.6, 0.57, 0.52), vec3(0.7, 0.67, 0.6), step(0.08, min(fract(cf.x * 2.0), fract(cf.y * 2.0 + step(0.5, fract(cf.x)) * 0.5)))); }  // market: cobbles
		if (look == 35) { float bed = step(0.3, fract(cf.x * 2.0)); yard = mix(vec3(0.34, 0.25, 0.16), vec3(0.3, 0.5, 0.18) * (0.8 + 0.4 * vnoise(cf * 7.0)), bed); }  // garden beds
		land = mixc(land, yard, built);
	} else if (p == 7 && look_at(c) != WELL_LOOK) {  // under a building: a trodden site (the roof is drawn on top)
		land = mixc(land, vec3(0.45, 0.39, 0.3) * (0.85 + 0.3 * n), step(0.001, built));
	}

	// Water: smooth banks, deeper in the middle, ripples, foam along the shore.
	float wet = mask.r;
	if (wet > 0.3 && p != 2) {
		float depth = smoothstep(0.5, 1.0, wet);
		vec3 water = mix(vec3(0.33, 0.6, 0.66), vec3(0.14, 0.32, 0.45), depth);
		float ripple = sin(cf.x * 1.7 + cf.y * 0.6 + TIME * 1.2) * sin(cf.y * 1.3 - TIME * 0.8);
		water *= 0.95 + 0.07 * ripple;
		water = mix(water, vec3(0.85, 0.92, 0.95), season_look.y * 0.5 * (1.0 - depth));  // ice at the edges in winter
		float shore = 1.0 - smoothstep(0.0, 0.08, abs(wet - 0.5) - 0.02);
		float foam = shore * (0.6 + 0.4 * sin(TIME * 2.0 + cf.x * 2.0 + cf.y));
		float water_cover = smoothstep(0.47, 0.53, wet);
		land = mix(land, water, water_cover);
		land = mix(land, vec3(0.93, 0.96, 0.95), foam * 0.7);
	}

	// Forest: tree crowns on forest squares (neighbouring crowns overlap).
	vec4 trees = vec4(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 nn = c + ivec2(x, y);
			if (ground_at(nn) != 1 || plan_at(nn) != 0) { continue; }
			vec4 t = tree(cf, nn, px);
			// Its shadow, to the south-east, first.
			vec4 s = tree(cf - vec2(0.35, 0.35), nn, px);
			trees = over(trees, vec3(0.08, 0.14, 0.06), s.a * 0.45 * (1.0 - trees.a));
			trees = over(trees, t.rgb, t.a);
		}
	}
	land = mix(land, trees.rgb, trees.a);

	// Walls, gates, palisades.
	if (p == 1) {
		// The open side nearest to this point decides which way the merlons run.
		float e = 10.0;
		float along = 0.0;
		if (!wallish(plan_at(c + ivec2(-1, 0))) && f.x < e) { e = f.x; along = cf.y; }
		if (!wallish(plan_at(c + ivec2(1, 0))) && 1.0 - f.x < e) { e = 1.0 - f.x; along = cf.y; }
		if (!wallish(plan_at(c + ivec2(0, -1))) && f.y < e) { e = f.y; along = cf.x; }
		if (!wallish(plan_at(c + ivec2(0, 1))) && 1.0 - f.y < e) { e = 1.0 - f.y; along = cf.x; }
		vec3 stone = wall_top(cf, f, e, along, px);
		float wall_up = clamp(built * 1.2, 0.0, 1.0);
		vec3 site = mix(land, vec3(0.6, 0.48, 0.32), 0.6) * (0.9 + 0.2 * hatch(cf.x + cf.y, 2.0, 0.04, px));  // scaffolding
		land = built > 0.999 ? stone : mix(site, stone, wall_up * 0.6);
	} else if (p == 5) {
		bool horiz = wallish(plan_at(c + ivec2(-1, 0))) || wallish(plan_at(c + ivec2(1, 0)));
		ivec2 axis = horiz ? ivec2(1, 0) : ivec2(0, 1);
		float a = horiz ? f.x : f.y;
		float across = horiz ? f.y : f.x;
		// Stone sides at both ends of the opening, the two wooden doors swung open against
		// them, and an iron portcullis across the way.
		bool end_lo = plan_at(c - axis) != 5;
		bool end_hi = plan_at(c + axis) != 5;
		float jamb = 0.26;
		float from_side = min(end_lo ? a : 10.0, end_hi ? 1.0 - a : 10.0);  // distance to a stone side
		if (built > 0.999) {
			if (from_side < jamb) {
				vec3 stone = wall_top(cf, f, 0.5, 0.0, px) * 1.04;
				stone = mix(stone, vec3(0.3, 0.29, 0.27), ink_line(abs(from_side - jamb), 0.015, px));
				land = stone;
			} else {
				float door = from_side - jamb;
				vec3 wood = vec3(0.47, 0.32, 0.18) * (0.88 + 0.16 * step(0.5, fract(across * 5.0)));
				float leaf = (1.0 - smoothstep(0.08, 0.08 + px, door)) * step(0.55, across) * step(across, 0.97);
				land = mix(land, vec3(0.0), (1.0 - smoothstep(0.08, 0.16, door)) * step(0.55, across) * 0.25);  // shade beside the door
				land = mix(land, wood, leaf);
				float bars = step(0.5, fract((horiz ? cf.x : cf.y) * 7.0));
				land = mix(land, vec3(0.22, 0.22, 0.24), ink_line(abs(across - 0.42), 0.02, px) * (0.6 + 0.4 * bars));
			}
		} else if (built > 0.0 && from_side < jamb) {
			land = mix(land, vec3(0.6, 0.48, 0.32), 0.6);  // footings going in
		}
	} else if (p == 9) {
		vec2 stake = fract(cf * 2.0) - 0.5;
		float s = disc(stake, 0.22, px * 2.0) * step(0.001, built);
		land = mix(land, vec3(0.5, 0.35, 0.2) * (0.8 + 0.4 * clamp(-stake.x - stake.y + 0.3, 0.0, 1.0)), s);
	}

	// Under a tower: walls that run into it continue to its middle (the tower is drawn on top).
	if (p == 6 && built > 0.999) {
		bool across_x = wall_into_tower(c, ivec2(-1, 0)) || wall_into_tower(c, ivec2(1, 0));
		bool across_y = wall_into_tower(c, ivec2(0, -1)) || wall_into_tower(c, ivec2(0, 1));
		if (across_x || across_y) {
			land = wall_top(cf, f, 0.5, 0.0, px);
		}
	}

	// Shadows: walls, palisades and buildings throw a shadow to the south-east (soft-edged).
	// Towers are round or D-shaped, so WorldView draws their shadow in their real shape.
	if (!(p == 1 || p == 7) || built < 0.999) {
		float shade = 0.0;
		for (int k = 0; k < 4; k++) {
			ivec2 sc = ivec2(floor(cf - vec2(0.44 + 0.07 * float(k))));
			int sp = plan_at(sc);
			if ((sp == 1 || (sp == 7 && look_at(sc) != WELL_LOOK) || sp == 9) && built_at(sc)) {
				shade += 0.25;
			}
			// A bridge throws a short shadow on the water beside it.
			if (sp == 2 && p != 2 && ground == 2 && ground_at(sc) == 2 && built_at(sc)) {
				shade += 0.12;
			}
		}
		land *= 1.0 - 0.32 * shade;
	}
	// Pasture fences.
	if (p == 8 && built > 0.0) {
		float e = fence_edge(c, f);
		land = mix(land, vec3(0.4, 0.28, 0.16), ink_line(e, 0.05, px));
		float corner = max(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
		land = mix(land, vec3(0.32, 0.21, 0.12), (1.0 - smoothstep(0.09, 0.09 + px, corner)) * step(e, 0.1));
	}
	// Plans not yet built: a light wash with a dashed string around them.
	if (p > 0 && built < 0.999 && p != 6 && p != 7) {
		float d = plan_edge(c, f, p);
		float dash = step(0.45, fract((cf.x + cf.y) * 1.5));
		land = mix(land, vec3(0.95, 0.92, 0.84), ink_line(d, 0.04, px) * dash * 0.9);
	}
	if (p > 0 && marked_for_demolition(c)) { land = mix(land, vec3(0.75, 0.15, 0.1), 0.35); }
	if (p > 0 && highlighted(c)) { land = mix(land, vec3(1.0, 0.82, 0.3), 0.35 + 0.15 * sin(TIME * 5.0)); }

	// Hills and snow.
	land *= 0.78 + 0.42 * hill_light(cf);
	float snow = season_look.y * (0.75 + 0.25 * vnoise(cf * 1.3)) * ((p == 2 || p == 5) ? 0.45 : 1.0) * (1.0 - smoothstep(0.47, 0.53, wet));
	land = mix(land, vec3(0.92, 0.93, 0.96) * (0.9 + 0.1 * hill_light(cf)), snow * 0.85);

	// --- the planning table: the land washed onto squared paper, plans in ink ---------------
	vec4 col = vec4(0.0);
	if (paper_mix > 0.001) {
		float lum = dot(land, vec3(0.299, 0.587, 0.114));
		vec3 washed = mix(PAPER, mix(vec3(lum), land, 0.7) * 1.7 * PAPER, 0.45);
		col = vec4(washed, 1.0);
		float minor_fade = 1.0 - smoothstep(0.08, 0.3, px);
		vec2 g = abs(fract(cf + 0.5) - 0.5) / px;
		col = over(col, INK, (1.0 - clamp(min(g.x, g.y) - 0.3, 0.0, 1.0)) * 0.2 * minor_fade);
		vec2 g8 = abs(fract(cf / 8.0 + 0.5) - 0.5) * 8.0 / px;
		col = over(col, INK, (1.0 - clamp(min(g8.x, g8.y) - 0.6, 0.0, 1.0)) * 0.32);
		float lw = px * 1.3;
		if (show_fertility && p == 0 && ground != 1) {
			float fert = texelFetch(fertility_tex, c, 0).r;
			col = over(col, mix(vec3(0.6, 0.42, 0.22), vec3(0.2, 0.55, 0.15), fert), 0.45);
		}
		if (struct_at(c) > 0) {
			col = over(col, vec3(0.55, 0.5, 0.45), 0.6);
		}
		if (p == 1) {
			vec3 wall_ink = vec3(0.45, 0.16, 0.1);
			col = over(col, wall_ink, mix(0.2, 0.85, built));
			col = over(col, wall_ink, hatch(cf.x + cf.y, 3.0, 0.045, px) * mix(0.55, 0.0, built));
			col = over(col, INK, ink_line(plan_edge(c, f, p), lw * 1.6, px));
		} else if (p == 2) {
			col = over(col, vec3(0.7, 0.53, 0.32), mix(0.2, 0.7, built));
			col = over(col, vec3(0.42, 0.3, 0.18), ink_line(plan_edge(c, f, p), lw, px) * 0.9);
		} else if (p == 3) {
			vec3 green = vec3(0.38, 0.5, 0.16);
			col = over(col, green, mix(0.15, 0.45, built));
			col = over(col, green * mix(1.0, 0.6, built), hatch(cf.x, 3.0, 0.03, px) * mix(0.4, 0.8, built));
			col = over(col, green * 0.65, ink_line(plan_edge(c, f, p), lw, px));
		} else if (p == 8) {
			vec3 grass = vec3(0.45, 0.58, 0.24);
			col = over(col, grass, mix(0.18, 0.45, built));
			col = over(col, vec3(0.3, 0.19, 0.1), ink_line(fence_edge(c, f), lw * 1.5, px) * mix(0.65, 1.0, built));
		} else if (p == 5) {
			bool horiz = wallish(plan_at(c + ivec2(-1, 0))) || wallish(plan_at(c + ivec2(1, 0)));
			float across = horiz ? f.y : f.x;
			col = over(col, vec3(0.7, 0.53, 0.32), mix(0.15, 0.35, built));
			col = over(col, INK, ink_line(min(across, 1.0 - across), lw * 1.2, px) * 0.6);
		} else if (p == 9) {
			vec3 wood_ink = vec3(0.4, 0.25, 0.1);
			col = over(col, wood_ink, mix(0.15, 0.5, built));
			col = over(col, INK, ink_line(plan_edge(c, f, p), lw * 1.2, px));
		} else if (p == 10) {
			int b = building_at(c);
			vec3 tint = building_color(look_at(c));
			col = over(col, tint, mix(0.15, 0.35, built));
			float dash = step(0.45, fract(cf.x + cf.y));
			col = over(col, tint * 0.5, ink_line(building_edge_open(c, f, b, 0), lw * 1.4, px) * dash);
		} else if (p == 7) {
			int b = building_at(c);
			vec3 tint = building_color(look_at(c));
			col = over(col, tint, mix(0.25, 0.6, built));
			col = over(col, tint * 0.6, hatch(cf.x - cf.y, 2.0, 0.03, px) * mix(0.5, 0.25, built));
			col = over(col, INK, ink_line(building_edge_open(c, f, b, door_at(c)), lw * 1.6, px));
			col = draw_door(col, f, door_at(c), vec3(0.03, 0.02, 0.012), lw, px);
		}
		if (p > 0 && marked_for_demolition(c)) {
			float cross_d = min(abs(f.x - f.y), abs(f.x + f.y - 1.0)) * 0.7071;
			col = over(col, vec3(0.97, 0.93, 0.85), ink_line(cross_d, lw * 2.8, px));
			col = over(col, vec3(0.75, 0.1, 0.06), ink_line(cross_d, lw * 1.3, px));
		}
		if (p > 0 && highlighted(c)) { col = over(col, vec3(0.95, 0.65, 0.1), 0.35 + 0.15 * sin(TIME * 5.0)); }
		if (cf.x >= area_rect.x && cf.y >= area_rect.y && cf.x < area_rect.z + 1.0 && cf.y < area_rect.w + 1.0) {
			col = over(col, hover_color.rgb, 0.08);
			float e = min(min(cf.x - area_rect.x, area_rect.z + 1.0 - cf.x), min(cf.y - area_rect.y, area_rect.w + 1.0 - cf.y));
			col = over(col, hover_color.rgb, ink_line(e, px * 1.5, px) * step(0.5, fract((cf.x + cf.y) * 0.5)));
		}
		if (hovered(c)) {
			col = over(col, hover_color.rgb, 0.35);
			float e = 10.0;
			int door = (c == ivec2(hover_door.xy)) ? int(hover_door.z) : 0;
			if (!hovered(c + ivec2(-1, 0)) && (door & 8) == 0) { e = min(e, f.x); }
			if (!hovered(c + ivec2(1, 0)) && (door & 2) == 0) { e = min(e, 1.0 - f.x); }
			if (!hovered(c + ivec2(0, -1)) && (door & 1) == 0) { e = min(e, f.y); }
			if (!hovered(c + ivec2(0, 1)) && (door & 4) == 0) { e = min(e, 1.0 - f.y); }
			col = over(col, hover_color.rgb, ink_line(e, px * 1.6, px));
			col = draw_door(col, f, door, hover_color.rgb * 0.55, px * 1.3, px);
		}
	}
	COLOR = vec4(mix(land, col.rgb, paper_mix), 1.0);
	}
}
