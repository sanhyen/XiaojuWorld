shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

#include "res://scripts/renewal/restyle/shaders/cape_paving.gdshaderinc"

uniform sampler2D tex_grass_top : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_grass_side : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_sand : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_stone : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_andesite : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_cobble : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_stone_bricks : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_deepslate : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_gravel : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_coral : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_wood : source_color, filter_nearest_mipmap, repeat_enable;

uniform float far_mode = 0.0;
uniform float retaining_mode = 0.0;
uniform float use_vertex_masks = 1.0;
uniform float sky_island_mode = 0.0;
uniform float tex_scale = 1.0;
uniform float sea_sand_y = -0.35;
uniform bool clip_spawn_ribbon = false;
uniform bool is_legacy_paving = false;
uniform vec4 station_cut = vec4(0.0);
uniform float station_cut_east_z = 0.0;
uniform vec4 trench_cut = vec4(0.0);
uniform vec4 portico_cut = vec4(0.0);
uniform vec4 coral_bay_cut = vec4(0.0);

uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;

varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec3 v_col;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec2 box_uv(vec3 p, vec3 n, float sc) {
	vec3 an = abs(n);
	if (an.y >= an.x && an.y >= an.z) {
		return p.xz * sc;
	}
	if (an.x >= an.z) {
		return vec2(p.z, -p.y) * sc;
	}
	return vec2(p.x, -p.y) * sc;
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_NORMAL_MATRIX * NORMAL));
	v_col = OUTPUT_IS_SRGB ? COLOR.rgb : to_linear(COLOR.rgb);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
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

// Smooth 3-octave multi-scale FBM eliminating single-octave repetition and square dirt patches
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

vec3 rock_layer(vec2 uv, vec3 wpos, float org_macro, float org_mid) {
	float strata_wave = sin(wpos.y * 0.44 + org_macro * 2.4) * 0.5 + 0.5;
	if (wpos.y < 1.8) {
		return texture(tex_cobble, uv).rgb * vec3(0.68, 0.69, 0.70);
	} else if (strata_wave > 0.76 && wpos.y > 24.0) {
		return texture(tex_deepslate, uv).rgb * vec3(0.74, 0.76, 0.79);
	} else if (strata_wave < 0.36 + (org_mid - 0.5) * 0.16) {
		return texture(tex_andesite, uv).rgb * vec3(0.70, 0.71, 0.72);
	}
	return texture(tex_stone, uv).rgb * vec3(0.70, 0.71, 0.72);
}

void fragment() {
	// Ensure double-sided authored normal never turns pitch black on CW faces
	vec3 authored_vn = normalize((VIEW_MATRIX * vec4(v_wnrm, 0.0)).xyz);
	if (dot(NORMAL, authored_vn) < 0.0) {
		NORMAL = -NORMAL;
	}
	vec3 wn = normalize(v_wnrm);
	vec3 fdx = dFdx(v_wpos);
	vec3 fdy = dFdy(v_wpos);
	vec3 gcross = cross(fdy, fdx);
	float geo_top = (length(gcross) > 1e-6) ? clamp(abs(normalize(gcross).y), 0.0, 1.0) : clamp(wn.y, 0.0, 1.0);
	float topness = clamp(wn.y, 0.0, 1.0);
	float eff_top = min(topness, geo_top);
	if (clip_spawn_ribbon && geo_top > 0.68 && v_wpos.y > 3.43 && v_wpos.y < 3.95) {
		vec2 p = v_wpos.xz;
		// Original ribbon strips immediately east of the wooden canal bridge and under bridge sill.
		if (p.x >= 278.55 && p.x <= 280.60 && p.y >= 248.45 && p.y <= 255.40) {
			discard;
		}
	}
	// Retire the old ground-level ribbon in the surveyed cape junction.
	if (is_legacy_paving && v_wpos.y > 0.5 && v_wpos.y < 5.8 && within_cape(v_wpos.xz)) {
		discard;
	}
	if (inside_pool_paving_cut(v_wpos)) {
		discard;
	}
	if (v_wpos.y > 2.0 && v_wpos.y < 3.95 && v_wpos.x > station_cut.x && v_wpos.x < station_cut.y) {
		float t = (v_wpos.x - station_cut.x) / (station_cut.y - station_cut.x);
		float outer_z = mix(station_cut.w, station_cut_east_z, t);
		if (v_wpos.z > station_cut.z && v_wpos.z < outer_z) {
			discard;
		}
	}
	if (v_wpos.y > 2.0 && v_wpos.y < 3.95 && portico_cut.y > portico_cut.x) {
		if (v_wpos.x > portico_cut.x && v_wpos.x < portico_cut.y && v_wpos.z > portico_cut.z && v_wpos.z < portico_cut.w) {
			discard;
		}
	}
	if (v_wpos.y > -1.0 && v_wpos.y < 3.95 && trench_cut.y > trench_cut.x) {
		if (v_wpos.x > trench_cut.x && v_wpos.x < trench_cut.y && v_wpos.z > trench_cut.z && v_wpos.z < trench_cut.w) {
			discard;
		}
	}
	if (coral_bay_cut.z > 0.0 && v_wpos.y > -2.65) {
		if (length((v_wpos.xz - coral_bay_cut.xy) / coral_bay_cut.zw) < 1.0) {
			discard;
		}
	}
	vec3 cliff_n = (length(gcross) > 1e-6 && geo_top < 0.62) ? normalize(gcross) : wn;
	vec2 uv = box_uv(v_wpos, cliff_n, tex_scale);

	// Multi-scale FBM fields (macro ~32m, mid ~7m, detail ~2.5m) with gentle domain warp
	vec2 warp = vec2(vnoise(v_wpos.xz * 0.045) - 0.5, vnoise(v_wpos.xz * 0.045 + vec2(7.3, 2.9)) - 0.5) * 4.2;
	float org_macro = fbm3((v_wpos.xz + warp) * 0.032);
	float org_mid = fbm3((v_wpos.xz + warp * 0.45) * 0.13);
	float org = mix(org_macro, org_mid, 0.48);

	// Lush sunlit coastal meadow grass + warm golden sand
	vec3 grass_low = vec3(0.20, 0.46, 0.16);
	vec3 grass_high = vec3(0.38, 0.62, 0.22);
	vec3 dirt_tint = vec3(0.62, 0.52, 0.40);
	vec3 sand_tint = vec3(0.84, 0.77, 0.60);
	float meadow_wave = 0.96 + 0.08 * sin(v_wpos.x * 0.14 + v_wpos.z * 0.10 - TIME * 1.05);

	vec3 albedo = vec3(0.45);
	float rough = 0.88;

	if (sky_island_mode > 1.5 && sky_island_mode < 2.5) {
		// M6 Sky Island lush grass cap
		vec3 g_samp = texture(tex_grass_top, v_wpos.xz * tex_scale).rgb;
		vec3 g_tint = mix(grass_low, grass_high, clamp(org * 0.85 + 0.1, 0.0, 1.0));
		albedo = g_samp * g_tint * meadow_wave;
		rough = 0.90;
	} else if (sky_island_mode > 0.5 && sky_island_mode < 1.5) {
		// M6 Sky Island rock cone & floating boulders
		vec3 g_samp = texture(tex_grass_top, v_wpos.xz * tex_scale).rgb;
		vec3 g_col = g_samp * mix(grass_low, grass_high, org) * meadow_wave;
		float strata = fract(v_wpos.y * 0.11 + org * 0.25);
		vec3 r_samp = (strata > 0.68) ? texture(tex_andesite, uv).rgb : (strata < 0.22 ? texture(tex_deepslate, uv).rgb : texture(tex_stone, uv).rgb);
		vec3 r_col = r_samp * mix(vec3(0.62, 0.64, 0.66), vec3(0.72, 0.74, 0.76), clamp((v_wpos.y - 60.0) / 35.0, 0.0, 1.0));
		float moss_ledge = smoothstep(0.22, 0.42, wn.y) * smoothstep(0.60, 0.85, fract(v_wpos.y * 0.18 + org * 0.4)) * 0.55;
		float top_w = clamp(smoothstep(0.42, 0.64, wn.y) + moss_ledge * 0.5, 0.0, 1.0);
		albedo = mix(r_col, g_col, top_w);
		rough = 0.92;
	} else if (far_mode > 0.5) {
		// Fast LOD terrain for FarStrata_* & DistantIsland130_*
		bool is_distant_island = (abs(v_wpos.x) > 580.0 || v_wpos.z > 760.0 || (abs(v_col.g - v_col.b) < 0.045 && v_wpos.y > 2.0));
		if (is_distant_island) {
			float st_band = sin(v_wpos.y * 0.28 + org * 2.2);
			vec3 r_col = (st_band > 0.25 ? texture(tex_andesite, uv).rgb : texture(tex_stone, uv).rgb) * vec3(0.65, 0.67, 0.69);
			if (v_wpos.y < 1.2 && eff_top > 0.25) {
				albedo = texture(tex_sand, uv).rgb * sand_tint;
			} else {
				vec3 g_samp = texture(tex_grass_top, v_wpos.xz * tex_scale).rgb;
				vec3 g_col = g_samp * mix(grass_low, grass_high, org);
				float grass_w = smoothstep(0.08, 0.34, eff_top) * smoothstep(0.8, 2.2, v_wpos.y);
				albedo = mix(r_col, g_col, clamp(max(grass_w, smoothstep(8.0, 22.0, v_wpos.y) * 0.65), 0.0, 1.0));
			}
		} else {
			bool sand_far = (v_wpos.y < sea_sand_y) || (v_col.r > v_col.g + 0.025 && v_col.b < v_col.r - 0.05 && v_wpos.y < 2.2);
			if (sand_far && eff_top > 0.28) {
				albedo = texture(tex_sand, uv).rgb * sand_tint * mix(0.92, 1.06, org);
			} else {
				vec3 g_samp = texture(tex_grass_top, v_wpos.xz * tex_scale).rgb;
				vec3 vc_tint = clamp(v_col * vec3(0.84, 1.06, 0.72), vec3(0.20, 0.38, 0.15), vec3(0.48, 0.68, 0.30));
				vec3 g_tint = mix(mix(grass_low, grass_high, org), vc_tint, 0.34);
				vec3 g_col = g_samp * g_tint * meadow_wave;
				vec3 rock_col = (org > 0.55 ? texture(tex_andesite, uv).rgb : texture(tex_stone, uv).rgb) * vec3(0.68, 0.69, 0.70);
				float g_w = max(smoothstep(0.28, 0.56, eff_top), smoothstep(0.24, 0.42, eff_top) * smoothstep(3.5, 6.0, v_wpos.y));
				albedo = mix(rock_col, g_col, clamp(g_w, 0.0, 1.0));
			}
		}
		rough = 0.92;
	} else if (retaining_mode > 0.5) {
		albedo = texture(tex_stone_bricks, uv).rgb * vec3(0.78, 0.77, 0.74);
		rough = 0.90;
	} else if (sky_island_mode > 2.5) {
		// Restyled path_paving_079 (ContinuousRibbon130 & Cell path ground/bridges/aprons)
		float wood_hint = v_col.r - v_col.b;
		bool is_m1_bridge = (v_wpos.x > 255.0 && v_wpos.x < 275.5 && v_wpos.z > 245.5 && v_wpos.z < 257.5 && v_wpos.y > 3.2);
		bool is_m1_town_street = (v_wpos.z > 195.0 && v_wpos.x > 220.0 && v_wpos.x < 292.0 && v_wpos.y > 2.2);
		bool is_m1_wall = (v_wpos.z > 180.0 && v_wpos.x > 220.0);
		if (is_m1_wall && eff_top < 0.56) {
			albedo = texture(tex_stone_bricks, box_uv(v_wpos, cliff_n, 1.0)).rgb * vec3(0.78, 0.76, 0.73);
			rough = 0.91;
		} else if (eff_top > 0.85 && is_m1_bridge) {
			albedo = texture(tex_wood, v_wpos.xz * 1.15).rgb * vec3(0.84, 0.79, 0.71);
			rough = 0.82;
		} else if (is_m1_town_street && wood_hint > 0.06) {
			vec3 sb = texture(tex_stone_bricks, v_wpos.xz * tex_scale).rgb;
			vec3 an = texture(tex_andesite, v_wpos.xz * tex_scale).rgb;
			albedo = mix(sb, an, smoothstep(0.35, 0.72, org)) * vec3(0.76, 0.75, 0.72);
			rough = 0.88;
		} else if (v_wpos.y < 1.8 && v_wpos.z > 220.0 && v_wpos.x > 276.0) {
			albedo = texture(tex_sand, v_wpos.xz * 0.95).rgb * sand_tint * mix(0.90, 1.06, org);
			rough = 0.88;
		} else {
			// Continuous FBM-driven hillside grass/clover/earth/rock without square vertex-color thresholds
			vec2 top_uv = v_wpos.xz * tex_scale;
			vec2 side_uv = box_uv(v_wpos, cliff_n, tex_scale);
			vec3 g_samp = mix(texture(tex_grass_top, side_uv).rgb, texture(tex_grass_top, top_uv).rgb, smoothstep(0.35, 0.68, eff_top));
			vec3 g_col = g_samp * mix(grass_low, grass_high, org) * meadow_wave;

			// Soft organic FBM earth/clover modulation (replaces hard v_col.g > v_col.r square mask!)
			vec3 d_samp = mix(texture(tex_dirt, side_uv).rgb, texture(tex_dirt, top_uv).rgb, smoothstep(0.35, 0.68, eff_top));
			float green_bias = smoothstep(-0.02, 0.08, v_col.g - v_col.r);
			float earth_noise = smoothstep(0.46, 0.78, org_mid + (org_macro - 0.5) * 0.35);
			float dirt_w = earth_noise * (1.0 - green_bias * 0.72) * 0.24;
			g_col = mix(g_col, d_samp * dirt_tint, dirt_w);

			vec3 rock_c = mix(texture(tex_andesite, side_uv).rgb, texture(tex_dirt, side_uv).rgb, 0.28) * vec3(0.64, 0.65, 0.64);
			albedo = mix(rock_c, g_col, smoothstep(0.24, 0.60, eff_top));
			rough = 0.90;
		}
	} else {
		// Primary Mainland TerrainPartition110_* / TerrainStrata_*
		bool is_sand = (v_wpos.y < sea_sand_y) ||
			(use_vertex_masks > 0.5 && eff_top > 0.32 && v_wpos.y < 3.2 &&
			 (v_col.r - v_col.b) > 0.12 && v_col.r > 0.40 && v_col.g > 0.35);

		if (is_sand && (eff_top > 0.20 || v_wpos.y < 0.25)) {
			vec3 s_col = texture(tex_sand, v_wpos.xz * tex_scale).rgb * sand_tint;
			if (eff_top < 0.38 && v_wpos.y > -0.35) {
				vec3 cliff_s = texture(tex_stone_bricks, uv).rgb * vec3(0.78, 0.74, 0.66);
				s_col = mix(cliff_s, s_col, smoothstep(0.16, 0.38, eff_top));
			}
			albedo = s_col * mix(0.90, 1.06, org);
			rough = 0.87;
		} else {
			// Unified continuous cliff -> dirt crust -> grass top (eliminates discontinuity at eff_top=0.62)
			vec3 g_samp = texture(tex_grass_top, v_wpos.xz * tex_scale).rgb;
			vec3 base_g = mix(grass_low, grass_high, org);
			if (use_vertex_masks > 0.5) {
				vec3 tint_from_vc = clamp(v_col * vec3(0.84, 1.06, 0.72), vec3(0.20, 0.38, 0.15), vec3(0.48, 0.68, 0.30));
				base_g = mix(base_g, tint_from_vc, 0.32);
			}
			vec3 grass_c = g_samp * base_g * meadow_wave;
			// Soft organic moss/clover/loam patch inside large grass expanses
			float loam_w = smoothstep(0.62, 0.84, org_mid) * 0.14;
			vec3 dirt_c = texture(tex_dirt, v_wpos.xz * tex_scale).rgb * dirt_tint;
			grass_c = mix(grass_c, dirt_c, loam_w);

			vec3 rock = rock_layer(uv, v_wpos, org_macro, org_mid);
			float lip = smoothstep(0.64, 0.92, fract(v_wpos.y / 0.8));
			if (v_wpos.y > 2.0 && eff_top < 0.52 && lip > 0.05) {
				vec3 dirt_lip = texture(tex_dirt, uv).rgb * dirt_tint;
				float ov_a = texture(tex_grass_side, uv).a;
				vec3 rim_col = mix(dirt_lip, g_samp * mix(grass_low, grass_high, 0.5), ov_a * smoothstep(0.74, 0.94, fract(v_wpos.y / 0.8)));
				rock = mix(rock, rim_col, lip * 0.85 * (1.0 - smoothstep(0.40, 0.52, eff_top)));
			}

			// Smooth slope transition jittered gently by multi-scale FBM so edges look organic
			float slope_j = eff_top + (org_mid - 0.5) * 0.08;
			float turf_w = smoothstep(0.42, 0.68, slope_j);
			// Narrow soft soil shoulder along steep cliff rim (0.50..0.64) instead of abrupt jump
			float shoulder_w = smoothstep(0.44, 0.56, slope_j) * (1.0 - smoothstep(0.58, 0.72, slope_j)) * 0.35;
			albedo = mix(rock, grass_c, turf_w);
			albedo = mix(albedo, dirt_c, shoulder_w);
			rough = mix(0.92, 0.90, turf_w);
		}
	}

	// Subtle rain wetness darkening without white blotches
	albedo *= mix(1.0, 0.78, rain_factor);
	rough = mix(rough, 0.44, rain_factor);

	if (far_mode < 0.5 && sky_island_mode < 0.5 && geo_top > 0.30 && has_cape_paving(v_wpos)) {
		albedo = cape_paving_color(v_wpos.xz);
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = mix(0.14, 0.36, rain_factor);
}
