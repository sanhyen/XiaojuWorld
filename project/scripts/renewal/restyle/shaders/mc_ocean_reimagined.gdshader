shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D water_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D water_flow_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D coral_tex : source_color, filter_nearest_mipmap, repeat_enable;

uniform vec3 horizon_tone : source_color = vec3(0.71, 0.83, 0.90);
uniform float island_window = 0.0;
uniform int shore_count = 0;
uniform vec2 shore_points[24];
uniform sampler2D river_mask : filter_linear, repeat_disable, hint_default_black;
uniform float is_continuity = 0.0;

uniform float wave_normal_strength = 0.14;
uniform float fresnel_strength = 0.58;
uniform float sky_reflection = 0.42;
uniform vec3 sun_dir = vec3(0.45, 0.55, -0.70);

uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;

varying vec3 v_wpos;

float sd_shore(vec2 p) {
	if (shore_count < 2) {
		return 120.0;
	}
	float best_sq = 1e8;
	int lim = min(shore_count, 24);
	for (int i = 0; i < lim - 1; i++) {
		vec2 a = shore_points[i];
		vec2 b = shore_points[i + 1];
		vec2 ab = b - a;
		float d2 = dot(ab, ab);
		if (d2 < 0.0001) {
			continue;
		}
		float t = clamp(dot(p - a, ab) / d2, 0.0, 1.0);
		vec2 delta = p - (a + ab * t);
		best_sq = min(best_sq, dot(delta, delta));
	}
	return sqrt(best_sq);
}

float ocean_hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float ocean_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = ocean_hash21(i);
	float b = ocean_hash21(i + vec2(1.0, 0.0));
	float c = ocean_hash21(i + vec2(0.0, 1.0));
	float d = ocean_hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// 6-octave domain-warped procedural wave normal gradient (ported from coastal_water_enhanced)
vec2 compute_wave_gradient(vec2 xz, float t, float w_fade, float fine_atten) {
	vec2 wp = xz * 0.045;
	vec2 warp = vec2(
		sin(wp.x * 1.13 + wp.y * 0.77 + t * 0.35),
		cos(wp.x * 0.83 - wp.y * 1.21 - t * 0.29)
	) * 3.8 + vec2(
		sin(xz.x * 0.14 - xz.y * 0.19 + t * 0.45),
		cos(xz.x * 0.17 + xz.y * 0.13 - t * 0.39)
	) * 2.2;
	vec2 q = xz + warp;

	vec2 d0 = vec2(0.86, 0.51);
	vec2 d1 = vec2(-0.62, 0.78);
	vec2 d2 = vec2(0.34, -0.94);
	vec2 d3 = vec2(-0.91, -0.41);
	vec2 d4 = vec2(0.17, 0.985);
	vec2 d5 = vec2(0.73, -0.68);

	float p0 = dot(q, d0) * 0.28 + t * 0.95;
	float p1 = dot(q, d1) * 0.49 - t * 1.25;
	float p2 = dot(q, d2) * 0.91 + t * 1.65;
	float p3 = dot(q, d3) * 1.63 - t * 2.05;
	float p4 = dot(q, d4) * 3.10 + t * 2.55;
	float p5 = dot(q, d5) * 5.20 - t * 2.95;

	float rain_chop = 1.0 + rain_factor * 0.45;
	vec2 g = vec2(0.0);
	g += d0 * cos(p0) * (0.28 * 0.90) * w_fade;
	g += d1 * cos(p1) * (0.49 * 0.62) * w_fade;
	g += d2 * cos(p2) * (0.91 * 0.42) * w_fade;
	g += d3 * cos(p3) * (1.63 * 0.24) * w_fade * rain_chop;
	g += d4 * cos(p4) * (3.10 * 0.11) * fine_atten * rain_chop;
	g += d5 * cos(p5) * (5.20 * 0.05) * fine_atten * rain_chop;
	return g;
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 rm_uv = (v_wpos.xz - vec2(-640.0, -720.0)) / vec2(1280.0, 1440.0);
	if (all(greaterThanEqual(rm_uv, vec2(0.0))) && all(lessThanEqual(rm_uv, vec2(1.0))) && texture(river_mask, rm_uv).r > 0.5) {
		discard;
	}

	vec3 cam_vec = CAMERA_POSITION_WORLD - v_wpos;
	float dist = length(cam_vec);
	vec3 view_dir = cam_vec / max(dist, 0.001);
	float view_up = abs(view_dir.y);

	// Engine depth fog handles 96..880m cleanly; gentle far-horizon blend dissolves beyond ~780m
	float horizon_fade = smoothstep(780.0, 2100.0, dist);
	float grazing = pow(1.0 - clamp(view_up, 0.0, 1.0), 4.0) * smoothstep(320.0, 920.0, dist);
	float horizon_haze = clamp(max(horizon_fade, grazing * 0.78), 0.0, 1.0);
	float far_sky_alpha = 1.0 - smoothstep(1050.0, 2250.0, dist);

	vec3 ht = horizon_tone;

	if (horizon_haze > 0.94) {
		ALBEDO = ht * 0.55;
		EMISSION = ht * 0.45;
		ALPHA = clamp(far_sky_alpha, 0.0, 1.0);
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		ROUGHNESS = 0.88;
		SPECULAR = 0.0;
		METALLIC = 0.0;
	} else {
		float lod_atten = clamp(1.0 - length(fwidth(v_wpos.xz)) * 0.42, 0.0, 1.0);
		float frame = floor(mod(TIME * 7.0, 32.0));
		float f_lum = 0.65;
		if (lod_atten > 0.05) {
			vec2 uv1 = vec2(fract(v_wpos.x * 0.36 + TIME * 0.03), (fract(v_wpos.z * 0.36 - TIME * 0.02) + frame) / 32.0);
			f_lum = texture(water_tex, uv1).r;
		}
		float tex_lum = mix(0.64, f_lum, lod_atten);

		// Smooth coral lagoon + mainland shore distance
		float shore_d = 90.0;
		float coast_fade = 0.0;
		if (island_window > 0.5 && dist < 380.0 && v_wpos.z > 280.0 && v_wpos.z < 520.0) {
			shore_d = sd_shore(v_wpos.xz);
			coast_fade = smoothstep(280.0, 315.0, v_wpos.z) * (1.0 - smoothstep(465.0, 520.0, v_wpos.z)) * (1.0 - smoothstep(310.0, 380.0, dist));
		}
		float reef_r = length((v_wpos.xz - vec2(225.0, 450.0)) / vec2(86.0, 62.0));
		float lagoon_w = (island_window > 0.5) ? (1.0 - smoothstep(0.45, 1.05, reef_r)) : 0.0;

		float eff_shore_d = mix(90.0, shore_d, coast_fade);
		float shore_t = smoothstep(2.0, 42.0, eff_shore_d);

		// Crystal luminous turquoise shallows -> deep sapphire ocean absorption (linear space)
		vec3 shallow_col = vec3(0.050, 0.390, 0.435);
		vec3 deep_col = vec3(0.012, 0.120, 0.290);
		vec3 rain_water = vec3(0.036, 0.115, 0.168);
		vec3 water_col = mix(shallow_col, deep_col, min(shore_t, 1.0 - lagoon_w * 0.78));
		water_col = mix(water_col, rain_water, rain_factor * 0.52);
		water_col *= mix(0.88, 1.12, tex_lum);

		// Animated sunlit underwater caustics in coastal shallows & coral lagoon
		float caust_mask = max(1.0 - smoothstep(4.0, 48.0, eff_shore_d), lagoon_w * 0.85) * lod_atten * (1.0 - night_factor * 0.82) * (1.0 - rain_factor * 0.75);
		if (caust_mask > 0.01) {
			float c1 = sin(v_wpos.x * 1.15 + v_wpos.z * 0.85 + TIME * 1.65) * cos(v_wpos.z * 1.25 - v_wpos.x * 0.75 - TIME * 1.35);
			float c2 = sin(v_wpos.x * 2.15 - v_wpos.z * 1.45 - TIME * 2.10) * 0.5 + 0.5;
			float caust = pow(clamp(c1 * 0.5 + 0.5, 0.0, 1.0), 3.0) * c2;
			water_col += vec3(0.09, 0.24, 0.22) * caust * caust_mask * 0.55;
		}

		// Domain-warped wave normal attenuated by distance to prevent far aliasing
		float wav_atten = (1.0 - smoothstep(70.0, 310.0, dist)) * (1.0 - is_continuity * 0.25);
		float fine_atten = clamp(1.0 - dist / 155.0, 0.0, 1.0) * lod_atten;
		vec2 wg = vec2(0.0);
		if (wav_atten > 0.0 || fine_atten > 0.0) {
			wg = compute_wave_gradient(v_wpos.xz, TIME * 0.85, wav_atten, fine_atten);
		}
		float eff_wave_str = wave_normal_strength * mix(0.88, 1.28, shore_t);
		vec3 wn = normalize(vec3(-wg.x * eff_wave_str, 1.0, -wg.y * eff_wave_str));
		vec3 view_wn = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

		// Crisp frothy shoreline surf foam
		float foam_band = (1.0 - smoothstep(0.0, 4.8, eff_shore_d)) * smoothstep(0.46, 0.76, tex_lum) * lod_atten * coast_fade;
		vec3 foam_col = mix(vec3(0.86, 0.94, 0.96), ht, 0.22);

		// Non-ALBEDO PBR Fresnel reflection + organic twinkling sun-glitter sparkles (zero regular striping)
		float ndv = clamp(dot(view_wn, VIEW), 0.0, 1.0);
		float fres = clamp(pow(1.0 - ndv, 4.8) * fresnel_strength * 0.95, 0.0, 0.66);

		vec3 sd = normalize(sun_dir);
		vec3 half_v = normalize(sd + view_dir);
		float n1 = ocean_vnoise(v_wpos.xz * 0.48 + vec2(TIME * 0.35, -TIME * 0.28) + wg * 1.8);
		float n2 = ocean_vnoise(vec2(v_wpos.x * 1.15 - v_wpos.z * 0.85, v_wpos.x * 0.85 + v_wpos.z * 1.15) * 1.05 + vec2(-TIME * 0.48, TIME * 0.42));
		vec3 glint_n = normalize(vec3(
			wn.x + (n1 - 0.5) * 0.36 + (n2 - 0.5) * 0.22,
			wn.y,
			wn.z + (n2 - 0.5) * 0.36 - (n1 - 0.5) * 0.22
		));
		float glint_broad = pow(max(dot(glint_n, half_v), 0.0), mix(52.0, 32.0, sunset_factor));
		float glint_sharp = pow(max(dot(glint_n, half_v), 0.0), mix(210.0, 110.0, sunset_factor));
		float spark_cell = ocean_vnoise(v_wpos.xz * 1.65 + vec2(TIME * 0.72, -TIME * 0.61) + wg * 2.4);
		float spark = smoothstep(0.62, 0.90, mix(tex_lum, spark_cell, 0.65));
		vec3 glint_col = mix(vec3(1.0, 0.96, 0.86), vec3(1.0, 0.62, 0.26), sunset_factor);
		glint_col = mix(glint_col, vec3(0.76, 0.88, 1.0), night_factor);
		float glint_gain = mix(1.05, 1.38, sunset_factor) * (1.0 - night_factor * 0.65) * (1.0 - rain_factor * 0.85);
		vec3 sun_glitter = glint_col * (glint_broad * 0.24 + glint_sharp * (0.45 + 1.15 * spark)) * glint_gain * (1.0 - foam_band * 0.85) * (1.0 - horizon_haze * 0.80);

		water_col = mix(water_col, water_col * vec3(0.76, 0.78, 0.88), sunset_factor * 0.22);
		water_col = mix(water_col, water_col * vec3(0.28, 0.36, 0.54), night_factor * 0.72);
		water_col = mix(water_col, foam_col * mix(1.0, 0.36, night_factor), clamp(foam_band * 0.76, 0.0, 0.76));

		float base_alpha = (island_window > 0.5)
			? mix(0.66, 0.92, shore_t) * (1.0 - lagoon_w * 0.42)
			: mix(0.86, 0.97, shore_t);
		base_alpha = clamp(base_alpha + foam_band * 0.22 + fres * 0.08, 0.54, 0.98);
		float final_alpha = mix(base_alpha, far_sky_alpha, horizon_haze);

		vec3 refl_tint = mix(ht * 0.82, vec3(0.98, 0.58, 0.34), sunset_factor * 0.42);
		refl_tint = mix(refl_tint, vec3(0.045, 0.075, 0.145), night_factor * 0.80);

		ALBEDO = mix(water_col, ht * 0.68, horizon_haze * 0.65);
		EMISSION = refl_tint * fres * sky_reflection * 0.38 * (1.0 - foam_band * 0.85) * (1.0 - horizon_haze * 0.75) + sun_glitter + ht * horizon_haze * 0.24;
		ALPHA = clamp(final_alpha, 0.0, 1.0);
		NORMAL = mix(view_wn, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, horizon_haze * 0.85);
		ROUGHNESS = mix(mix(0.22, 0.13, clamp(fres * 1.4, 0.0, 1.0)) + foam_band * 0.32, 0.88, horizon_haze);
		SPECULAR = mix(mix(0.50, 0.86, clamp(fres * 1.2, 0.0, 1.0)), 0.0, horizon_haze);
		METALLIC = clamp(fres * 0.42 * sky_reflection, 0.0, 0.36) * (1.0 - foam_band * 0.85) * (1.0 - horizon_haze);
	}
}
