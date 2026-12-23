// SphereX Stylized Water: shared code for water.gdshader, water_lite.gdshader,
// water_river.gdshader and water_river_lite.gdshader. MIT license.
//
// Defines set by the including shader:
//   LITE      no screen or depth texture reads (Mobile low end, GL Compatibility, Web).
//             Water depth comes from a baked depth map (WaterBody.bake_depth_map()).
//   FLOW_MAP  ripples, foam and caustics follow a flow map in UV space (rivers).
//   FAR       (with LITE) cheapest variant for distant chunks / far LOD: one ripple sample,
//             shore foam only, no caustics, no moving foam lines, no crest foam.
//
// The wave maths in gerstner() is mirrored in scripts/water_body.gd (WaterBody.sample_wave)
// so floating objects sit exactly on the surface. Change both together.

group_uniforms waves;
#ifdef PAPER
// Medieval World: the planning table's paper look (global paper_mix: 0 = 3D, 1 = paper).
global uniform float paper_mix;
#endif
uniform bool flat_shading = true;              // faceted low-poly look; off = smooth
uniform float wave_scale : hint_range(0.0, 3.0) = 1.0;
uniform float wave_speed : hint_range(0.0, 4.0) = 1.0;
// Each wave: (direction x, direction z, steepness 0..1, wavelength in metres).
uniform vec4 wave_a = vec4(1.0, 0.35, 0.22, 14.0);
uniform vec4 wave_b = vec4(-0.4, 1.0, 0.18, 9.0);
uniform vec4 wave_c = vec4(0.7, -0.8, 0.12, 5.5);
uniform vec4 wave_d = vec4(-0.9, -0.3, 0.08, 3.2);
// Set by WaterBody every frame. Without the script the engine TIME is used.
uniform bool use_script_time = false;
uniform float wave_time = 0.0;

group_uniforms colour;
uniform vec4 shallow_color : source_color = vec4(0.18, 0.86, 0.82, 1.0);
uniform vec4 deep_color : source_color = vec4(0.02, 0.22, 0.45, 1.0);
uniform float depth_fade : hint_range(0.1, 40.0) = 6.0;      // metres to reach deep colour
uniform float clarity : hint_range(0.0, 1.0) = 0.85;          // how much of the bottom shows
uniform float shallow_tint : hint_range(0.0, 1.0) = 0.6;      // how strongly the bottom is tinted by the shallow colour
uniform float absorption : hint_range(0.0, 2.0) = 0.25;       // Beer's law per metre of water
uniform vec4 rim_color : source_color = vec4(0.75, 0.95, 1.0, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.35;
uniform float rim_power : hint_range(0.5, 10.0) = 4.0;

group_uniforms surface;
uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float ripple_strength : hint_range(0.0, 1.5) = 0.35;
uniform float ripple_scale : hint_range(0.005, 1.0) = 0.06;
uniform vec2 ripple_drift = vec2(0.03, 0.02);
uniform float roughness : hint_range(0.0, 1.0) = 0.06;
uniform float specular_strength : hint_range(0.0, 8.0) = 2.0;
uniform float specular_power : hint_range(8.0, 2048.0) = 380.0;
uniform float glint_sharpness : hint_range(0.0, 1.0) = 0.45;   // 0 = soft highlight, 1 = toon glints
uniform float diffuse_wrap : hint_range(0.0, 1.0) = 0.5;
uniform float reflection : hint_range(0.0, 1.0) = 0.3;      // sky reflection strength (fresnel)

group_uniforms foam;
uniform vec4 foam_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float foam_distance : hint_range(0.0, 6.0) = 1.4;     // shore foam width in metres of depth
uniform float foam_cutoff : hint_range(0.0, 1.0) = 0.55;
uniform float foam_noise_scale : hint_range(0.05, 4.0) = 0.9;
uniform float foam_bands : hint_range(0.0, 6.0) = 2.0;        // moving lines toward the shore
uniform float foam_band_speed : hint_range(0.0, 3.0) = 0.6;
uniform float crest_foam : hint_range(0.0, 1.0) = 0.25;       // white caps on wave tops
uniform float foam_glow : hint_range(0.0, 8.0) = 0.0;         // emissive foam (night, toxic)
uniform float edge_softness : hint_range(0.0, 1.0) = 0.12;    // soft fade where water meets ground

group_uniforms underwater;
uniform float refraction_strength : hint_range(0.0, 0.2) = 0.04;
uniform vec4 caustic_color : source_color = vec4(1.0, 1.0, 0.92, 1.0);
uniform float caustic_strength : hint_range(0.0, 4.0) = 1.2;
uniform float caustic_scale : hint_range(0.05, 3.0) = 0.45;
uniform float caustic_speed : hint_range(0.0, 3.0) = 0.6;
uniform float caustic_depth_fade : hint_range(0.1, 20.0) = 4.0;

#ifdef LITE
group_uniforms baked_depth;
// Water depth (metres below the rest level) baked by WaterBody.bake_depth_map().
uniform sampler2D depth_map : filter_linear, repeat_disable;
uniform vec4 depth_map_rect = vec4(-64.0, -64.0, 128.0, 128.0);  // x, z, size x, size z
uniform float depth_map_range = 16.0;
uniform float water_level = 0.0;
uniform float shallow_alpha : hint_range(0.0, 1.0) = 0.45;
// Read the depth from the mesh vertex colour (red = depth / depth_map_range) instead of the map.
// Use it for sloped meshes such as rivers, where one flat depth map does not fit.
uniform bool depth_from_color = false;
#else
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
#endif

#ifdef FLOW_MAP
group_uniforms flow;
// RG = flow direction in UV space (0.5 = still), B = speed multiplier.
uniform sampler2D flow_map : filter_linear, repeat_enable, hint_default_white;
uniform vec2 flow_default = vec2(0.0, 1.0);    // used where the flow map is white (no map)
uniform float flow_speed : hint_range(0.0, 4.0) = 0.8;
uniform float flow_uv_scale : hint_range(0.05, 4.0) = 0.25;   // ripple tiling in UV units
#endif

varying vec3 v_world;
varying vec3 v_wave_normal;
varying float v_crest;
varying float v_vdepth;

// ---------------------------------------------------------------- noise helpers
float wh_hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 wh_hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float wh_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(wh_hash12(i), wh_hash12(i + vec2(1.0, 0.0)), u.x),
			mix(wh_hash12(i + vec2(0.0, 1.0)), wh_hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Animated Voronoi: returns F2 - F1 (small on the cell borders).
float wh_voronoi_edge(vec2 p, float t) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = wh_hash22(n + g);
			o = 0.5 + 0.5 * sin(t + 6.2831 * o);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return sqrt(f2) - sqrt(f1);
}

float wh_caustics(vec2 p, float t) {
	float a = wh_voronoi_edge(p, t);
	float b = wh_voronoi_edge(p * 1.37 + vec2(3.1, 7.7), -t * 0.8 + 1.7);
	float la = 1.0 - smoothstep(0.0, 0.16, a);
	float lb = 1.0 - smoothstep(0.0, 0.2, b);
	return la * 0.65 + lb * 0.45 + la * lb * 0.9;
}

// ---------------------------------------------------------------- waves
float wh_time() {
	return (use_script_time ? wave_time : TIME) * wave_speed;
}

// Adds one Gerstner wave. pos = world xz. Accumulates displacement and normal partials.
void gerstner(vec4 w, vec2 pos, float t, inout vec3 disp, inout vec3 tangent, inout vec3 binormal) {
	float steep = w.z;
	float wl = max(w.w, 0.01);
	vec2 d = normalize(w.xy + vec2(1e-5, 0.0));
	float k = 6.28318 / wl;
	float c = sqrt(9.8 / k);
	float f = k * (dot(d, pos) - c * t);
	float a = steep / k * wave_scale;
	float s = sin(f);
	float co = cos(f);
	float sk = steep * wave_scale;
	disp += vec3(d.x * a * co, a * s, d.y * a * co);
	tangent += vec3(-d.x * d.x * sk * s, d.x * sk * co, -d.x * d.y * sk * s);
	binormal += vec3(-d.x * d.y * sk * s, d.y * sk * co, -d.y * d.y * sk * s);
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = wh_time();
	vec3 disp = vec3(0.0);
	vec3 tangent = vec3(1.0, 0.0, 0.0);
	vec3 binormal = vec3(0.0, 0.0, 1.0);
	gerstner(wave_a, world.xz, t, disp, tangent, binormal);
	gerstner(wave_b, world.xz, t, disp, tangent, binormal);
	gerstner(wave_c, world.xz, t, disp, tangent, binormal);
	gerstner(wave_d, world.xz, t, disp, tangent, binormal);
#ifdef PAPER
	disp *= 1.0 - paper_mix;  // the paper is flat
#endif
	VERTEX += (inverse(MODEL_MATRIX) * vec4(disp, 0.0)).xyz;
	v_world = world + disp;
	v_wave_normal = normalize(cross(binormal, tangent));
	float amp = max(0.001, (wave_a.z / (6.28318 / wave_a.w) + wave_b.z / (6.28318 / wave_b.w)) * wave_scale);
	v_crest = clamp(disp.y / amp, -1.0, 1.0);
	v_vdepth = COLOR.r;
}

// ---------------------------------------------------------------- fragment
vec3 wh_ripple_normal(vec2 world_xz, vec2 uv, float t) {
#ifdef FLOW_MAP
	vec4 fm = texture(flow_map, uv);
	vec2 flow = (fm.r > 0.99 && fm.g > 0.99) ? flow_default : (fm.rg * 2.0 - 1.0);
	float spd = flow_speed * ((fm.r > 0.99 && fm.g > 0.99) ? 1.0 : max(fm.b, 0.05) * 2.0);
	float ft = t * 0.25;
	float ph0 = fract(ft);
	float ph1 = fract(ft + 0.5);
	float wgt = abs(ph0 - 0.5) * 2.0;
	vec2 suv = uv / flow_uv_scale;
	vec3 n0 = texture(ripple_normal, suv - flow * spd * ph0).xyz;
	vec3 n1 = texture(ripple_normal, suv - flow * spd * ph1 + 0.37).xyz;
	vec3 n = mix(n0, n1, wgt);
	vec3 m = texture(ripple_normal, suv * 0.43 - flow * spd * ph0 * 0.6 + 0.11).xyz;
	n = mix(n, m, 0.35);
#else
	vec2 p = world_xz * ripple_scale;
	vec3 n0 = texture(ripple_normal, p + ripple_drift * t).xyz;
#ifdef FAR
	vec3 n = n0;
#else
	vec3 n1 = texture(ripple_normal, p * 0.57 - ripple_drift.yx * t * 0.8 + 0.31).xyz;
	vec3 n = (n0 + n1) * 0.5;
#endif
#endif
	n = n * 2.0 - 1.0;
	return normalize(vec3(n.x, n.z, n.y)); // texture space (x, y up-in-z) -> world (x, y up)
}

void fragment() {
	float t = wh_time();
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world);

	// Surface normal: faceted (derivatives) or smooth (analytic Gerstner), plus ripples.
	vec3 n_world;
	if (flat_shading) {
		n_world = normalize(cross(dFdy(v_world), dFdx(v_world)));
		if (n_world.y < 0.0) {
			n_world = -n_world;
		}
	} else {
		n_world = normalize(v_wave_normal);
	}
	vec3 rip = wh_ripple_normal(v_world.xz, UV, t);
	float rip_k = ripple_strength * (flat_shading ? 0.75 : 1.0);
	n_world = normalize(n_world + vec3(rip.x, 0.0, rip.z) * rip_k);
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	float fres = pow(1.0 - clamp(dot(n_world, view_dir), 0.0, 1.0), rim_power);

	// ---- how deep is the water under this pixel
	float depth;         // vertical metres from the surface to the bottom
	float thickness;     // metres the view ray travels through water
	vec3 bottom_world;
	vec3 refracted = vec3(0.0);
	float soft = 1.0;
#ifdef LITE
	vec2 duv = (v_world.xz - depth_map_rect.xy) / depth_map_rect.zw;
	float baked = texture(depth_map, duv).r * depth_map_range;
	if (duv.x < 0.0 || duv.y < 0.0 || duv.x > 1.0 || duv.y > 1.0) {
		baked = depth_map_range;
	}
	depth = max(baked + (v_world.y - water_level), 0.0);
	if (depth_from_color) {
		depth = v_vdepth * depth_map_range;
	}
	thickness = depth / max(abs(view_dir.y), 0.25);
	bottom_world = vec3(v_world.x, v_world.y - depth, v_world.z);
#else
	vec2 suv = SCREEN_UV;
	float raw = texture(depth_tex, suv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(suv, raw) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw);
#endif
	vec4 vpos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vpos.xyz /= vpos.w;
	vec3 bw = (INV_VIEW_MATRIX * vec4(vpos.xyz, 1.0)).xyz;
	float d0 = max(v_world.y - bw.y, 0.0);

	// Refraction: shift the lookup by the surface normal, but never pick up pixels in front of the water.
	vec2 offs = vec2(rip.x, rip.z) * refraction_strength * clamp(d0, 0.0, 1.0) * 2.0
			+ (n_world.xz) * refraction_strength * 0.5 * clamp(d0, 0.0, 1.0);
	vec2 ruv = clamp(suv + offs, vec2(0.001), vec2(0.999));
	float rraw = texture(depth_tex, ruv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 rndc = vec3(ruv, rraw) * 2.0 - 1.0;
#else
	vec3 rndc = vec3(ruv * 2.0 - 1.0, rraw);
#endif
	vec4 rpos = INV_PROJECTION_MATRIX * vec4(rndc, 1.0);
	rpos.xyz /= rpos.w;
	if (rpos.z > VERTEX.z) {
		// the shifted pixel is in front of the water surface: use the straight one
		ruv = suv;
		rpos = vpos;
	}
	bottom_world = (INV_VIEW_MATRIX * vec4(rpos.xyz, 1.0)).xyz;
	depth = max(v_world.y - bottom_world.y, 0.0);
	thickness = length(rpos.xyz - VERTEX);
	refracted = textureLod(screen_tex, ruv, 0.0).rgb;
	soft = smoothstep(0.0, max(edge_softness, 0.001), d0);
#endif

	// ---- body colour: shallow to deep, Beer's law for what shows through
	float deep_k = 1.0 - exp(-depth / depth_fade);
	vec3 body = mix(shallow_color.rgb, deep_color.rgb, deep_k);
	float trans = exp(-absorption * thickness) * clarity;

	// ---- caustics on the bottom (in the bottom's world position)
	vec2 cp = bottom_world.xz * caustic_scale;
#ifdef FLOW_MAP
	cp = mix(cp, UV / flow_uv_scale * 2.0, 0.5);
#endif
#ifdef FAR
	float caus = 0.0;
#else
	float caus = wh_caustics(cp + vec2(rip.x, rip.z) * 0.15, t * caustic_speed);
	caus *= exp(-depth / caustic_depth_fade) * caustic_strength;
#endif

	// ---- foam: shore band + moving lines + wave crests
	float shore = 1.0 - clamp(depth / max(foam_distance, 0.001), 0.0, 1.0);
#ifdef FLOW_MAP
	vec2 fp = UV / flow_uv_scale * foam_noise_scale * 2.0 + vec2(0.0, -t * flow_speed * 0.6);
#else
	vec2 fp = v_world.xz * foam_noise_scale + vec2(t * 0.11, -t * 0.07);
#endif
#ifdef FAR
	float fn = wh_noise(fp);
#else
	float fn = wh_noise(fp) * 0.6 + wh_noise(fp * 2.3 + 5.0) * 0.4;
#endif
	float foam = smoothstep(foam_cutoff - 0.04, foam_cutoff + 0.04, shore + (fn - 0.5) * 0.8) * 0.92;
	float band = sin((shore * foam_bands - t * foam_band_speed) * 6.28318) * 0.5 + 0.5;
	float bands = smoothstep(0.82, 0.9, band + (fn - 0.5) * 0.25) * smoothstep(0.0, 0.5, shore)
			* step(0.5, foam_bands);
	float crest = smoothstep(0.62, 0.92, v_crest + (wh_noise(fp * 3.1 + 2.0) - 0.5) * 0.45) * crest_foam;
#ifdef FAR
	bands = 0.0;
	crest = 0.0;
#endif
	foam = clamp(max(max(foam, bands * 0.9), crest), 0.0, 1.0);

	// ---- compose. Lit part goes to ALBEDO, what shows through goes to EMISSION.
#ifdef LITE
	vec3 under = body * (0.55 + caus * caustic_color.rgb);
	ALBEDO = mix(mix(body, under, trans), foam_color.rgb, foam);
	float a = mix(shallow_alpha, 1.0, max(deep_k, 1.0 - trans * 0.9));
	a = max(a, foam);
	a = mix(a, 1.0, fres * 0.6);
	a *= smoothstep(0.0, max(edge_softness, 0.001), depth) * 0.85 + 0.15 * step(0.001, depth);
	ALPHA = clamp(a, 0.0, 1.0);
	EMISSION = rim_color.rgb * fres * rim_strength + foam_color.rgb * foam * foam_glow * 0.2
			+ caustic_color.rgb * caus * trans * 0.25;
#else
	vec3 seen = refracted * mix(vec3(1.0), shallow_color.rgb * 1.25, shallow_tint) + caustic_color.rgb * caus * refracted;
	vec3 lit = body * (1.0 - trans);
	ALBEDO = mix(lit, foam_color.rgb, foam);
	vec3 emis = seen * trans * (1.0 - foam) + rim_color.rgb * fres * rim_strength
			+ foam_color.rgb * foam * foam_glow * 0.2;
	// soft edge: fade the whole surface into the background where the water is paper thin
	ALBEDO *= soft;
	EMISSION = mix(textureLod(screen_tex, SCREEN_UV, 0.0).rgb, emis, soft);
#endif
	ROUGHNESS = mix(roughness, 0.9, foam);
	SPECULAR = reflection * (1.0 - foam);
	METALLIC = 0.0;
#ifdef PAPER
	// Pale blue paper with ink ripple lines (as Medieval World's own water shader did).
	vec3 paper = vec3(0.74, 0.83, 0.86);
	float pr = v_world.z * 0.6 + sin(v_world.x * 0.12) * 0.8;
	float ripple = 1.0 - clamp(abs(fract(pr + 0.5) - 0.5) / max(fwidth(pr), 1e-4) - 0.5, 0.0, 1.0);
	paper = mix(paper, vec3(0.35, 0.45, 0.55), ripple * 0.35 * step(0.55, fract(v_world.x * 0.05 + floor(pr) * 0.37)));
	ALBEDO = mix(ALBEDO, paper * 0.3, paper_mix);
	EMISSION = mix(EMISSION, paper * 0.72, paper_mix);
	ROUGHNESS = mix(ROUGHNESS, 1.0, paper_mix);
	SPECULAR *= 1.0 - paper_mix;
#endif
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrap = clamp((ndl + diffuse_wrap) / (1.0 + diffuse_wrap), 0.0, 1.0);
	DIFFUSE_LIGHT += wrap * ATTENUATION * LIGHT_COLOR / 3.14159;
	vec3 h = normalize(VIEW + LIGHT);
	float s = pow(max(dot(NORMAL, h), 0.0), specular_power);
	float toon = smoothstep(0.35, 0.45, s);
	s = mix(s, toon, glint_sharpness) * step(0.0, ndl);
	SPECULAR_LIGHT += s * specular_strength * ATTENUATION * LIGHT_COLOR * (1.0 - ROUGHNESS);
}
