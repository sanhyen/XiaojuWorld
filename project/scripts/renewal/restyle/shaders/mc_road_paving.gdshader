shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://scripts/renewal/restyle/shaders/cape_paving.gdshaderinc"

uniform sampler2D road_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D curb_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D gravel_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform vec3 tint_color : source_color = vec3(0.86, 0.89, 0.92);
uniform float tile_scale = 1.0;
uniform float road_kind = 0.0; // 0 = main bluestone avenue, 1 = commercial patterned brick, 2 = mountain-sea gravel/stone trail
uniform float is_gravel = 0.0;
uniform float brick_w = 1.32;
uniform float brick_h = 0.72;
uniform float seam_strength = 0.42;
uniform float z_bias = 0.005;

uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;
uniform vec3 sun_dir = vec3(0.45, 0.55, -0.70);

varying vec2 v_uv;
varying vec2 v_metric;
varying float v_lat;
varying float v_slope;
varying float v_wet;
varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec3 v_wtan;
varying vec3 v_wbin;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm3(vec2 p) {
	const mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	float v = 0.0;
	float a = 0.54;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.13 + vec2(11.4, 5.8);
		a *= 0.46;
	}
	return v;
}

// Voronoi returning: x = distance to center, y = distance to border, z = cell hash
vec3 voronoi_cell(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	vec2 mr = vec2(0.0);
	vec2 mg = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md) {
				md = d;
				mr = r;
				mg = g;
			}
		}
	}
	float md2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			vec2 r = g + o - f;
			if (dot(mr - r, mr - r) > 1e-5) {
				md2 = min(md2, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return vec3(sqrt(md), md2, hash21(n + mg));
}

// Analytical rectangular block bevel & mortar profile in metric UV2 space.
// Returns: x = stone height [0..1], y = mortar mask [0..1], z = dh/du, w = dh/dv
vec4 eval_brick_profile(vec2 uv_m, float bw, float bh, float stagger, float bevel_w, float mortar_w, out vec2 cell_id) {
	float row = floor(uv_m.y / bh);
	float off = mod(row, 2.0) * stagger * bw;
	vec2 scaled = vec2((uv_m.x + off) / bw, uv_m.y / bh);
	cell_id = floor(scaled);
	vec2 f = fract(scaled);
	float dx = min(f.x, 1.0 - f.x) * bw;
	float dy = min(f.y, 1.0 - f.y) * bh;
	float d_edge = min(dx, dy);

	float aa = clamp(max(fwidth(uv_m.x), fwidth(uv_m.y)) * 1.15, 0.002, 0.04);
	float aa_fade = 1.0 - smoothstep(0.05, 0.24, aa);
	float mortar = (1.0 - smoothstep(mortar_w - aa, mortar_w + aa, d_edge)) * aa_fade;

	float t_b = clamp((d_edge - mortar_w) / max(0.004, bevel_w), 0.0, 1.0);
	float h = t_b * t_b * (3.0 - 2.0 * t_b);
	float dh_de = (t_b > 0.001 && t_b < 0.999) ? (6.0 * t_b * (1.0 - t_b) / max(0.004, bevel_w)) : 0.0;

	float sx = (f.x < 0.5) ? 1.0 : -1.0;
	float sy = (f.y < 0.5) ? 1.0 : -1.0;
	float corner_w = smoothstep(-0.015, 0.015, dy - dx);
	float dh_du = mix(0.0, sx * dh_de, corner_w) * aa_fade;
	float dh_dv = mix(sy * dh_de, 0.0, corner_w) * aa_fade;
	return vec4(h, mortar, dh_du, dh_dv);
}

// Interlocking 2x2 basketweave brick pattern for commercial streets
vec4 eval_basketweave(vec2 uv_m, float unit_sz, float bevel_w, float mortar_w, out vec2 brick_id) {
	vec2 macro_scaled = uv_m / (unit_sz * 2.0);
	vec2 macro_id = floor(macro_scaled);
	vec2 mf = fract(macro_scaled);
	float qx = step(0.5, mf.x);
	float qy = step(0.5, mf.y);
	float quad_horz = abs(qx - qy) < 0.5 ? 1.0 : 0.0;
	vec2 q_local = fract(mf * 2.0) * unit_sz;
	vec2 sub_uv = (quad_horz > 0.5) ? vec2(q_local.x, q_local.y * 2.0) : vec2(q_local.y, q_local.x * 2.0);
	vec2 sub_cell = floor(sub_uv / unit_sz);
	vec2 f = fract(sub_uv / unit_sz);
	brick_id = macro_id * 4.0 + vec2(qx * 2.0 + sub_cell.x, qy * 2.0 + sub_cell.y);

	float dx = min(f.x, 1.0 - f.x) * unit_sz;
	float dy = min(f.y, 1.0 - f.y) * (unit_sz * 0.5);
	float d_edge = min(dx, dy);

	float aa = clamp(max(fwidth(uv_m.x), fwidth(uv_m.y)) * 1.15, 0.002, 0.04);
	float aa_fade = 1.0 - smoothstep(0.045, 0.22, aa);
	float mortar = (1.0 - smoothstep(mortar_w - aa, mortar_w + aa, d_edge)) * aa_fade;

	float t_b = clamp((d_edge - mortar_w) / max(0.004, bevel_w), 0.0, 1.0);
	float h = t_b * t_b * (3.0 - 2.0 * t_b);
	float dh_de = (t_b > 0.001 && t_b < 0.999) ? (6.0 * t_b * (1.0 - t_b) / max(0.004, bevel_w)) : 0.0;

	float sx = (f.x < 0.5) ? 1.0 : -1.0;
	float sy = (f.y < 0.5) ? 1.0 : -1.0;
	float corner_w = smoothstep(-0.012, 0.012, dy - dx);
	float d_sub_u = mix(0.0, sx * dh_de, corner_w);
	float d_sub_v = mix(sy * dh_de, 0.0, corner_w);
	float dh_du = (quad_horz > 0.5) ? d_sub_u : d_sub_v;
	float dh_dv = (quad_horz > 0.5) ? d_sub_v : d_sub_u;
	return vec4(h, mortar, dh_du * aa_fade, dh_dv * aa_fade);
}

void vertex() {
	v_uv = UV;
	v_metric = UV2;
	v_lat = UV.y * 2.0 - 1.0;
	// Keep road deck flush with physics Support within <= 0.012m while keeping buried skirt anchored
	float deck_mask = 1.0 - smoothstep(1.0, 1.35, abs(v_lat));
	v_slope = 1.0 - clamp(NORMAL.y, 0.0, 1.0);
	float slope_bias = clamp(v_slope * 0.004, 0.0, 0.003);
	VERTEX.y += clamp(z_bias + slope_bias, 0.0, 0.012) * deck_mask;
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_NORMAL_MATRIX * NORMAL));
	v_wtan = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
	v_wbin = normalize((MODEL_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	v_wet = COLOR.a;
}

void fragment() {
	vec3 n_base = FRONT_FACING ? normalize(v_wnrm) : -normalize(v_wnrm);
	vec3 u_dir = v_wtan - n_base * dot(v_wtan, n_base);
	float u_len = length(u_dir);
	u_dir = (u_len > 1e-4) ? (u_dir / u_len) : normalize(cross(n_base, abs(n_base.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)));
	vec3 v_dir = v_wbin - n_base * dot(v_wbin, n_base);
	float v_len = length(v_dir);
	v_dir = (v_len > 1e-4) ? (v_dir / v_len) : normalize(cross(n_base, u_dir));

	float abs_lat = abs(v_lat);
	float skirt_shade = smoothstep(1.0, 1.45, abs_lat);
	float slope_shade = smoothstep(0.03, 0.55, v_slope) * 0.10;
	float is_trail = (road_kind > 1.5 || is_gravel > 0.5) ? 1.0 : 0.0;
	float is_comm = (road_kind > 0.5 && road_kind < 1.5 && is_gravel < 0.5) ? 1.0 : 0.0;

	// Macro world-space variation + micro stone mineral grain (faded smoothly by screen derivative)
	float macro_n = fbm3(v_wpos.xz * 0.16);
	float detail_fade = 1.0 - smoothstep(0.02, 0.14, max(fwidth(v_metric.x), fwidth(v_metric.y)));
	float grain_u1 = fbm3(v_metric * 18.0);
	float grain_u2 = fbm3((v_metric + vec2(0.014, 0.0)) * 18.0);
	float grain_v2 = fbm3((v_metric + vec2(0.0, 0.014)) * 18.0);
	float grain_du = ((grain_u2 - grain_u1) / 0.014) * 0.045 * detail_fade;
	float grain_dv = ((grain_v2 - grain_u1) / 0.014) * 0.045 * detail_fade;

	// Texture modulation (linear mipmapped, blended subtly so zero 16px pixelation)
	vec3 tex_main_s = texture(road_tex, v_metric * 0.42 * tile_scale).rgb;
	vec3 tex_curb_s = texture(curb_tex, v_metric * 0.48).rgb;
	vec3 tex_grav_s = texture(gravel_tex, v_wpos.xz * 0.65).rgb;
	vec3 tex_grass_s = texture(grass_tex, v_wpos.xz * 0.45).rgb;
	vec3 tex_dirt_s = texture(dirt_tex, v_wpos.xz * 0.55).rgb;

	float tex_luma_main = dot(tex_main_s, vec3(0.299, 0.587, 0.114));
	float tex_luma_curb = dot(tex_curb_s, vec3(0.299, 0.587, 0.114));

	// --- Road Class 0: Main Bluestone Slab Avenue ---
	vec2 cid0;
	vec4 prof0 = eval_brick_profile(v_metric, max(0.4, brick_w), max(0.3, brick_h), 0.5, 0.030, 0.018, cid0);
	float block_rnd0 = hash21(cid0);
	vec3 stone_cool = mix(vec3(0.42, 0.46, 0.50), vec3(0.56, 0.58, 0.59), block_rnd0);
	stone_cool = mix(stone_cool, vec3(0.49, 0.50, 0.47), (macro_n - 0.5) * 0.35 + 0.15);
	stone_cool *= mix(0.90, 1.12, tex_luma_main) * (0.93 + 0.14 * grain_u1);
	vec3 mortar_col0 = vec3(0.17, 0.18, 0.19);
	vec3 col0 = mix(stone_cool, mortar_col0, prof0.y * clamp(seam_strength * 2.1, 0.0, 0.92));
	// Bevel edge micro highlight / AO
	col0 *= mix(0.82, 1.04, prof0.x);

	// --- Road Class 1: Commercial Street Warm Patterned Brick ---
	vec2 cid1;
	vec4 prof1_bw = eval_basketweave(v_metric, max(0.36, brick_w * 0.5), 0.022, 0.016, cid1);
	// Soldier-course border trim along inner curb edge [0.76, 0.86]
	vec2 cid1_b;
	vec4 prof1_border = eval_brick_profile(v_metric, 0.32, 0.52, 0.0, 0.022, 0.016, cid1_b);
	float border_mask = smoothstep(0.75, 0.78, abs_lat) * (1.0 - smoothstep(0.845, 0.865, abs_lat));
	vec4 prof1 = mix(prof1_bw, prof1_border, border_mask);
	float rnd1 = mix(hash21(cid1), hash21(cid1_b), border_mask);
	vec3 warm_brick = mix(vec3(0.71, 0.41, 0.27), vec3(0.78, 0.56, 0.37), rnd1);
	warm_brick = mix(warm_brick, vec3(0.58, 0.49, 0.41), border_mask * 0.42);
	warm_brick *= mix(0.91, 1.11, tex_luma_main) * (0.92 + 0.16 * grain_u1);
	vec3 mortar_col1 = vec3(0.24, 0.20, 0.17);
	vec3 col1 = mix(warm_brick, mortar_col1, prof1.y * clamp(seam_strength * 2.0, 0.0, 0.92));
	col1 *= mix(0.80, 1.05, prof1.x);

	// --- Road Class 2: Mountain-Sea Gravel & Stepping-Stone Trail ---
	vec2 trail_warp = vec2(vnoise(v_metric * 0.9), vnoise(v_metric * 0.9 + vec2(4.7, 9.2))) * 0.22;
	vec3 step_v = voronoi_cell((v_metric + trail_warp) * 1.18);
	vec3 peb_v = voronoi_cell(v_metric * 7.5);
	float is_flagstone = step(0.56, step_v.z) * (1.0 - smoothstep(0.50, 0.72, abs_lat));
	float flag_mask = is_flagstone * smoothstep(0.03, 0.09, step_v.y);
	float peb_bump = (1.0 - smoothstep(0.06, 0.44, peb_v.x)) * (0.55 + 0.45 * peb_v.z);
	vec3 earth_base = mix(vec3(0.42, 0.36, 0.28), vec3(0.54, 0.48, 0.39), tex_grav_s.r) * (0.88 + 0.24 * macro_n);
	vec3 peb_col = mix(vec3(0.46, 0.44, 0.40), vec3(0.62, 0.59, 0.53), peb_v.z) * (0.88 + 0.20 * peb_bump);
	vec3 flag_col = mix(vec3(0.50, 0.51, 0.49), vec3(0.60, 0.58, 0.52), step_v.z) * (0.93 + 0.12 * grain_u1);
	vec3 col2 = mix(earth_base, peb_col, 0.55 * peb_bump);
	col2 = mix(col2, flag_col, flag_mask);
	float grav_h0 = vnoise(v_metric * 11.5) * 0.65 + vnoise(v_metric * 23.0) * 0.35;
	float grav_hu = vnoise((v_metric + vec2(0.025, 0.0)) * 11.5) * 0.65 + vnoise((v_metric + vec2(0.025, 0.0)) * 23.0) * 0.35;
	float grav_hv = vnoise((v_metric + vec2(0.0, 0.025)) * 11.5) * 0.65 + vnoise((v_metric + vec2(0.0, 0.025)) * 23.0) * 0.35;
	float peb_du = clamp(((grav_hu - grav_h0) / 0.025) * 0.075, -0.24, 0.24);
	float peb_dv = clamp(((grav_hv - grav_h0) / 0.025) * 0.075, -0.24, 0.24);
	float flag_b0 = smoothstep(0.03, 0.11, step_v.y);
	float flag_bu = smoothstep(0.03, 0.11, voronoi_cell((v_metric + trail_warp + vec2(0.025, 0.0)) * 1.18).y);
	float flag_bv = smoothstep(0.03, 0.11, voronoi_cell((v_metric + trail_warp + vec2(0.0, 0.025)) * 1.18).y);
	float flag_du = clamp(((flag_bu - flag_b0) / 0.025) * 0.10, -0.26, 0.26);
	float flag_dv = clamp(((flag_bv - flag_b0) / 0.025) * 0.10, -0.26, 0.26);
	float dh_du_2 = mix(peb_du, flag_du, flag_mask) * detail_fade;
	float dh_dv_2 = mix(peb_dv, flag_dv, flag_mask) * detail_fade;

	// Combine 3 classes cleanly
	vec4 active_prof = mix(prof0, prof1, is_comm);
	vec3 active_col = mix(col0, col1, is_comm) * tint_color;
	active_col = mix(active_col, col2 * tint_color, is_trail);
	float mortar_mask = mix(active_prof.y, 0.15 * (1.0 - peb_bump), is_trail);
	float dh_du = mix(active_prof.z * 0.095, dh_du_2, is_trail) + grain_du * (1.0 - mortar_mask * 0.7);
	float dh_dv = mix(active_prof.w * 0.095, dh_dv_2, is_trail) + grain_dv * (1.0 - mortar_mask * 0.7);

	// --- Cape Paving Override (preserves masonry normals, mortar AO & puddles) ---
	if (abs_lat <= 1.0 && within_cape(v_wpos.xz) && is_trail < 0.5) {
		vec3 cape_c = cape_paving_color(v_wpos.xz);
		active_col = mix(cape_c * (0.94 + 0.12 * grain_u1), mortar_col0, mortar_mask * 0.78);
	}

	// --- Center-Lane Foot-Traffic Wear (polished stone tops, untouched mortar) ---
	float wear_noise = 0.70 + 0.30 * vnoise(v_metric * vec2(0.35, 1.15));
	float center_wear = (1.0 - smoothstep(0.0, 0.58, abs_lat)) * wear_noise * (1.0 - mortar_mask) * (1.0 - is_trail * 0.65);
	active_col *= (1.0 + center_wear * 0.05);

	// --- Dressed-Stone Curbs (kind 0 & 1 at |v_lat| in [0.855, 1.02]) ---
	float curb_zone = smoothstep(0.845, 0.875, abs_lat) * (1.0 - smoothstep(1.005, 1.06, abs_lat)) * (1.0 - is_trail);
	vec2 curb_cid;
	vec4 curb_prof = eval_brick_profile(vec2(v_metric.x, abs_lat), 0.92, 0.22, 0.0, 0.025, 0.015, curb_cid);
	vec3 curb_stone = mix(vec3(0.58, 0.60, 0.62), vec3(0.68, 0.68, 0.66), hash21(curb_cid)) * mix(0.90, 1.12, tex_luma_curb);
	curb_stone *= mix(0.84, 1.05, curb_prof.x);
	float gutter_seam = exp(-pow((abs_lat - 0.86) / 0.018, 2.0)) * (1.0 - is_trail);
	active_col = mix(active_col, curb_stone, curb_zone);
	active_col *= (1.0 - gutter_seam * 0.38);
	dh_du = mix(dh_du, curb_prof.z * 0.09, curb_zone);
	dh_dv = mix(dh_dv, sign(v_lat) * (smoothstep(0.85, 0.91, abs_lat) - smoothstep(0.94, 1.00, abs_lat)) * 0.22, curb_zone);
	mortar_mask = max(mortar_mask * (1.0 - curb_zone), curb_prof.y * curb_zone);

	// --- Grass-Seam Edge Blending & Embankment Skirt Shading ---
	float edge_jitter = (fbm3(v_wpos.xz * 1.45) - 0.5) * 0.09;
	float grass_start = mix(0.955, 0.64, is_trail);
	float grass_blend = smoothstep(grass_start + edge_jitter, mix(1.05, 0.98, is_trail) + edge_jitter, abs_lat) * (1.0 - smoothstep(1.18, 1.42, abs_lat));
	float grass_luma = dot(tex_grass_s, vec3(0.299, 0.587, 0.114));
	vec3 meadow_col = mix(vec3(0.20, 0.46, 0.16), vec3(0.38, 0.62, 0.22), macro_n) * mix(0.78, 1.24, grass_luma);
	vec3 dirt_col = tex_dirt_s * vec3(0.62, 0.52, 0.40);
	vec3 verge_col = mix(dirt_col, meadow_col, smoothstep(0.28, 0.65, grass_luma + macro_n * 0.35));
	// Keep embankment skirt below grass rim as stone retaining earth
	vec3 skirt_col = mix(vec3(0.32, 0.31, 0.29), tex_grav_s * vec3(0.55, 0.52, 0.47), 0.55);
	active_col = mix(active_col, verge_col, grass_blend * 0.85);
	active_col = mix(active_col, skirt_col, smoothstep(1.08, 1.38, abs_lat)) * (1.0 - slope_shade);

	// --- Roughness & Specular ---
	float base_rough = mix(0.76, 0.88, is_trail);
	base_rough = mix(base_rough, 0.95, mortar_mask * 0.85);
	base_rough = mix(base_rough, 0.72, curb_zone * 0.6);
	base_rough -= center_wear * 0.22;
	base_rough = mix(base_rough, 0.92, max(grass_blend, skirt_shade));
	float base_spec = mix(0.42, 0.24, is_trail);
	base_spec = mix(base_spec, 0.12, mortar_mask);
	base_spec += center_wear * 0.14;

	// --- Rain Wetness & Organic FBM Puddles ---
	float puddle_field = fbm3(v_wpos.xz * 0.26 + vec2(fbm3(v_wpos.xz * 0.11) * 1.4)) + mortar_mask * 0.10 - center_wear * 0.05;
	float flat_mask = 1.0 - smoothstep(0.05, 0.22, v_slope);
	float puddle = smoothstep(0.52, 0.68, puddle_field) * rain_factor * flat_mask * (1.0 - skirt_shade) * (1.0 - grass_blend * 0.7);
	float river_damp = (1.0 - smoothstep(0.0, 0.35, v_wet)) * 0.28;
	float wet_amt = clamp(max(rain_factor * 0.88, river_damp), 0.0, 1.0);

	active_col *= mix(1.0, 0.68, wet_amt);
	active_col = mix(active_col, active_col * 0.76, puddle);
	float final_rough = mix(base_rough, 0.34, wet_amt * (1.0 - mortar_mask * 0.45));
	final_rough = mix(final_rough, 0.04, puddle);
	float final_spec = mix(base_spec, 0.60, wet_amt);
	final_spec = mix(final_spec, 0.88, puddle);

	// --- Analytical Perturbed Normal (flattened in puddles with subtle rain ripples) ---
	float ripple = sin(length(fract(v_wpos.xz * 0.55) - 0.5) * 34.0 - TIME * 7.5) * 0.022 * puddle * detail_fade;
	float bump_att = (1.0 - puddle * 0.97) * (1.0 - skirt_shade * 0.6);
	vec3 final_wn = normalize(n_base - u_dir * (clamp(dh_du, -0.35, 0.35) * bump_att + ripple) - v_dir * (clamp(dh_dv, -0.35, 0.35) * bump_att + ripple));
	if (final_wn.y < 0.28) {
		final_wn = normalize(vec3(final_wn.x, 0.28, final_wn.z));
	}

	ALBEDO = active_col;
	NORMAL = normalize((VIEW_MATRIX * vec4(final_wn, 0.0)).xyz);
	ROUGHNESS = clamp(final_rough, 0.03, 0.98);
	SPECULAR = clamp(final_spec, 0.05, 0.92);
	METALLIC = 0.0;
}
