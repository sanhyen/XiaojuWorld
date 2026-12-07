shader_type sky;

uniform sampler2D sun_tex : source_color, filter_nearest;
uniform sampler2D moon_tex : source_color, filter_nearest;
uniform sampler2D cloud_tex : source_color, filter_nearest, repeat_enable;

uniform float cloud_cover = 0.44;
uniform float radiance_decode = 1.0;

uniform vec3 top_color : source_color = vec3(0.24, 0.56, 0.88);
uniform vec3 horizon_color : source_color = vec3(0.68, 0.85, 0.96);
uniform vec3 cloud_color : source_color = vec3(0.98, 0.99, 1.00);

uniform vec3 sun_dir = vec3(0.45, 0.55, -0.70);
uniform float noon_factor = 1.0;
uniform float sunset_factor = 0.0;
uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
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

float cloud_fbm4(vec2 p) {
	const mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.07 + vec2(13.7, 7.9);
		a *= 0.48;
	}
	return v;
}

float cloud_fbm2(vec2 p) {
	const mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	float v = 0.56 * vnoise(p);
	p = rot * p * 2.04 + vec2(9.2, 4.1);
	v += 0.44 * vnoise(p);
	return v;
}

// Ray distance to spherical cloud shell around curved world (eliminates horizon singularity)
float ray_shell_dist(float dy, float earth_r, float alt) {
	float b = earth_r * max(dy, 0.0);
	return sqrt(b * b + 2.0 * earth_r * alt + alt * alt) - b;
}

float cumulus_density(vec2 p, vec2 drift, float cov) {
	vec2 q = p * 0.34 + drift;
	float warp_x = vnoise(q * 0.65 + vec2(4.2, 1.7)) - 0.5;
	float warp_z = vnoise(q * 0.65 + vec2(9.1, 6.3)) - 0.5;
	float base = cloud_fbm4(q + vec2(warp_x, warp_z) * 0.58);
	float detail = vnoise(q * 3.4 - drift * 1.4) * 0.15;
	float d = base + detail - 0.04;
	float thr = mix(0.57, 0.29, cov);
	return clamp(smoothstep(thr, thr + 0.23, d), 0.0, 1.0);
}

vec3 sky_horizon_linear() {
	vec3 day_hor = vec3(0.420, 0.680, 0.880);
	vec3 sun_hor = vec3(0.950, 0.420, 0.160);
	vec3 night_hor = vec3(0.018, 0.036, 0.090);
	vec3 rain_hor = mix(vec3(0.320, 0.375, 0.440), vec3(0.028, 0.036, 0.056), night_factor);

	vec3 hor = mix(day_hor, sun_hor, sunset_factor);
	hor = mix(hor, night_hor, night_factor);
	hor = mix(hor, rain_hor, rain_factor * 0.86);
	return mix(hor, horizon_color, 0.38);
}

vec3 compute_sky_gradient(vec3 d) {
	vec3 day_top = vec3(0.042, 0.215, 0.660);
	vec3 day_mid = vec3(0.145, 0.425, 0.800);
	vec3 day_hor = sky_horizon_linear();

	vec3 sun_top = vec3(0.055, 0.095, 0.320);
	vec3 sun_mid = vec3(0.480, 0.260, 0.360);
	vec3 sun_hor = vec3(0.950, 0.420, 0.160);

	vec3 night_top = vec3(0.006, 0.014, 0.048);
	vec3 night_mid = vec3(0.012, 0.025, 0.072);
	vec3 night_hor = vec3(0.018, 0.036, 0.090);

	vec3 rain_top = mix(vec3(0.165, 0.210, 0.265), vec3(0.015, 0.020, 0.036), night_factor);
	vec3 rain_hor = mix(vec3(0.320, 0.375, 0.440), vec3(0.028, 0.036, 0.056), night_factor);

	vec3 top = mix(day_top, sun_top, sunset_factor);
	vec3 mid = mix(day_mid, sun_mid, sunset_factor);
	vec3 hor = mix(day_hor, sun_hor, sunset_factor);
	top = mix(top, night_top, night_factor);
	mid = mix(mid, night_mid, night_factor);
	hor = mix(hor, night_hor, night_factor);
	top = mix(top, rain_top, rain_factor * 0.86);
	mid = mix(mid, mix(rain_top, rain_hor, 0.45), rain_factor * 0.86);
	hor = mix(hor, rain_hor, rain_factor * 0.86);

	float up = clamp(d.y, 0.0, 1.0);
	float arch_t = smoothstep(0.0, 0.48, up);
	float zenith_t = smoothstep(0.32, 0.92, up);
	vec3 col = mix(hor, mid, pow(arch_t, mix(0.78, 0.92, sunset_factor)));
	col = mix(col, top, zenith_t);

	// Dual-lobe Mie sun corona + subtle crepuscular rays near horizon
	vec3 sd = normalize(sun_dir);
	float sdot = max(dot(d, sd), 0.0);
	float clear_sun = (1.0 - night_factor * 0.95) * (1.0 - rain_factor * 0.86);
	float broad_mie = pow(sdot, mix(6.0, 3.8, sunset_factor)) * mix(0.16, 0.48, sunset_factor);
	float tight_mie = pow(sdot, mix(48.0, 28.0, sunset_factor)) * mix(0.24, 0.46, sunset_factor);
	float corona = pow(sdot, 180.0) * mix(0.45, 0.72, sunset_factor);
	float hor_boost = mix(0.68, 1.40, pow(1.0 - up, 2.1));
	vec3 mie_col = mix(vec3(1.0, 0.94, 0.80), vec3(1.0, 0.50, 0.20), sunset_factor);
	col += mie_col * (broad_mie * hor_boost + tight_mie + corona) * clear_sun;

	// Below-horizon water-bounced sky radiance for crisp reflections
	if (d.y < 0.0) {
		float below = smoothstep(0.0, 0.48, -d.y);
		col = mix(hor, hor * mix(0.56, 0.42, night_factor), below);
	}
	return col;
}

vec3 sample_celestial_disc(vec3 d, vec3 dir, float half_size, sampler2D tex, float glow_mult) {
	vec3 n = normalize(dir);
	float ddot = dot(d, n);
	if (ddot <= 0.1) {
		return vec3(0.0);
	}
	vec3 ref_v = abs(n.y) > 0.94 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 u_ax = normalize(cross(ref_v, n));
	vec3 v_ax = cross(n, u_ax);
	vec2 p = vec2(dot(d, u_ax), -dot(d, v_ax)) / max(ddot, 0.2);
	vec2 uv = p / (half_size * 2.0) + 0.5;
	if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
		return texture(tex, uv).rgb * glow_mult;
	}
	return vec3(0.0);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 sd = normalize(sun_dir);
	vec3 hor_col = sky_horizon_linear();
	vec3 col = compute_sky_gradient(d);

	if (AT_CUBEMAP_PASS) {
		// Lightweight radiance cubemap pass for fast, accurate Sky IBL ambient & water reflections.
		if (d.y > 0.02) {
			vec3 light_hint = mix(vec3(0.88, 0.93, 0.99), vec3(0.96, 0.58, 0.36), sunset_factor);
			light_hint = mix(light_hint, vec3(0.07, 0.11, 0.20), night_factor);
			light_hint = mix(light_hint, hor_col, rain_factor * 0.78);
			float avg_c = mix(0.18, 0.42, rain_factor) * smoothstep(0.02, 0.25, d.y);
			col = mix(col, light_hint, avg_c * 0.45);
		}
		float sun_ibl = pow(max(dot(d, sd), 0.0), 36.0) * 0.65 * (1.0 - night_factor * 0.92) * (1.0 - rain_factor * 0.85);
		col += mix(vec3(1.0, 0.94, 0.82), vec3(1.0, 0.56, 0.24), sunset_factor) * sun_ibl;
	} else {
		// Full-resolution screen pass: crisp twinkling stars, Milky Way, northern aurora, drifting cirrus + cumulus clouds!
		float clear_sky = 1.0 - rain_factor * 0.90;

		// 1. Crisp stars + Milky Way nebula band + subtle Northern Aurora ribbons
		float star_vis = max(night_factor, sunset_factor * 0.28) * clear_sky;
		if (star_vis > 0.01 && d.y > 0.012) {
			// Milky Way diagonal glowing band
			float mw_proj = dot(d, normalize(vec3(0.62, 0.42, -0.66)));
			float mw_band = exp(-mw_proj * mw_proj * 14.0) * smoothstep(0.05, 0.28, d.y);
			float mw_dust = cloud_fbm2(vec2(dot(d, vec3(-0.6, 0.7, 0.38)) * 4.5, dot(d, vec3(0.4, 0.2, 0.89)) * 4.5));
			col += vec3(0.075, 0.115, 0.215) * mw_band * (0.45 + 0.75 * mw_dust) * night_factor * clear_sky;

			// Multi-scale crisp twinkling stars
			vec2 sc = d.xz / (d.y + 0.42);
			vec2 cell1 = floor(sc * 460.0);
			float r1 = hash21(cell1);
			float r2 = hash21(cell1 + vec2(37.1, 91.7));
			if (r1 > 0.990) {
				float twinkle = 0.58 + 0.42 * sin(TIME * (1.8 + r2 * 3.4) + r1 * 180.0);
				float bright = smoothstep(0.990, 1.0, r1) * twinkle * smoothstep(0.012, 0.14, d.y);
				vec3 star_tint = mix(vec3(0.74, 0.86, 1.0), vec3(1.0, 0.92, 0.78), r2);
				col += star_tint * bright * star_vis * 1.45;
			}
			vec2 cell2 = floor(sc * 220.0 + vec2(17.3, 53.9));
			float br1 = hash21(cell2);
			float br2 = hash21(cell2 + vec2(11.4, 71.2));
			if (br1 > 0.9965) {
				float tw2 = 0.70 + 0.30 * sin(TIME * 2.2 + br2 * 40.0);
				col += mix(vec3(0.80, 0.92, 1.0), vec3(1.0, 0.88, 0.72), br2) * smoothstep(0.9965, 1.0, br1) * tw2 * smoothstep(0.03, 0.18, d.y) * star_vis * 2.1;
			}

			// Gentle northern emerald-violet aurora ribbons (d.y > 0.14, north azimuth)
			float north_w = smoothstep(0.28, -0.35, d.z) * smoothstep(0.14, 0.30, d.y) * (1.0 - smoothstep(0.62, 0.90, d.y));
			if (north_w > 0.01 && night_factor > 0.05) {
				vec2 auv = d.xz / max(d.y + 0.18, 0.25);
				float wave_a = sin(auv.x * 3.4 + TIME * 0.16 + cloud_fbm2(auv * 1.4 + vec2(TIME * 0.03, 0.0)) * 3.2);
				float curtain = exp(-wave_a * wave_a * 4.5) * (0.55 + 0.45 * vnoise(auv * 2.6 - vec2(0.0, TIME * 0.08)));
				float vert_grad = smoothstep(0.14, 0.34, d.y);
				vec3 aur_col = mix(vec3(0.14, 0.82, 0.56), vec3(0.46, 0.26, 0.86), smoothstep(0.24, 0.58, d.y));
				col += aur_col * curtain * north_w * vert_grad * night_factor * clear_sky * 0.26;
			}
		}

		// 2. Crisp MC Sun & Moon behind clouds
		vec3 md = normalize(-sd + vec3(0.08, 0.55, 0.12));
		float sun_vis = (1.0 - night_factor * 0.95) * (1.0 - rain_factor * 0.86);
		float moon_vis = clamp(night_factor * 1.15, 0.0, 1.0) * (1.0 - rain_factor * 0.84);

		if (sd.y > -0.25 && sun_vis > 0.01) {
			vec3 s_col = sample_celestial_disc(d, sd, 0.105, sun_tex, 1.55) * sun_vis * smoothstep(-0.18, 0.05, sd.y);
			s_col *= mix(vec3(1.0, 0.97, 0.90), vec3(1.0, 0.62, 0.34), sunset_factor);
			col += s_col;
		}
		if (md.y > -0.15 && moon_vis > 0.01) {
			vec3 m_col = sample_celestial_disc(d, md, 0.078, moon_tex, 1.28) * moon_vis * smoothstep(-0.12, 0.08, md.y);
			col += m_col * vec3(0.86, 0.93, 1.08);
		}

		// Subtle crepuscular sunbeam glow fanning across sky above horizon
		if (d.y > 0.002 && clear_sky > 0.05) {
			float sun_cos = max(dot(d, sd), 0.0);
			if (sun_cos > 0.25) {
				vec3 tangent_ax = cross(vec3(0.0, 1.0, 0.0), sd);
				tangent_ax = length(tangent_ax) > 0.001 ? normalize(tangent_ax) : vec3(1.0, 0.0, 0.0);
				float ray_ang = atan(d.y - sd.y, dot(d - sd, tangent_ax));
				float shafts = 0.5 + 0.5 * sin(ray_ang * 11.0 + TIME * 0.08);
				col += mix(vec3(1.0, 0.92, 0.76), vec3(1.0, 0.56, 0.24), sunset_factor) * pow(sun_cos, 7.0) * shafts * 0.055 * (1.0 - night_factor) * clear_sky;
			}
		}

		// 3. Multi-altitude gently drifting clouds (high silk cirrus + crisp sunlit cumulus)
		if (d.y > 0.001) {
			float earth_r = 56.0;
			vec2 wind_base = vec2(2.9 + TIME * 0.011, 5.1 + TIME * 0.0065);

			// 3a. High-altitude silk cirrus veil (alt = 3.2)
			float t_cir = ray_shell_dist(d.y, earth_r, 3.2);
			vec2 p_cir = d.xz * t_cir;
			vec2 cir_uv = vec2(p_cir.x * 0.22, p_cir.y * 0.38) + wind_base * 0.55;
			float cir_w = vnoise(cir_uv * 0.72 + vec2(2.3, 5.1));
			float cir_n = cloud_fbm2(cir_uv + vec2(cir_w * 0.88, -cir_w * 0.45));
			float cir_cov = smoothstep(0.45, 0.78, cir_n) * mix(0.32, 0.14, rain_factor);
			float cir_haze = exp(-max(t_cir - 3.2, 0.0) * 0.09) * smoothstep(0.002, 0.045, d.y);

			vec3 cir_col = mix(vec3(0.92, 0.95, 1.00), vec3(0.98, 0.62, 0.38), sunset_factor);
			cir_col = mix(cir_col, vec3(0.09, 0.14, 0.25), night_factor);
			cir_col = mix(cir_col, hor_col * 1.04, rain_factor * 0.65);
			col = mix(col, cir_col, clamp(cir_cov * cir_haze, 0.0, 0.46));

			// 3b. Main sunlit cumulus layer (alt = 1.35)
			float t_cum = ray_shell_dist(d.y, earth_r, 1.35);
			vec2 p_cum = d.xz * t_cum;
			float eff_cov = clamp(mix(cloud_cover, 0.86, rain_factor), 0.18, 0.92);
			float dens = cumulus_density(p_cum * 1.65, wind_base, eff_cov);

			if (dens > 0.005) {
				vec2 light_dir_xz = normalize(sd.xz + vec2(0.001, 0.001));
				float sun_elev = clamp(sd.y * 0.6 + 0.4, 0.15, 1.0);
				float occ1 = cumulus_density(p_cum * 1.65 + light_dir_xz * (0.42 / sun_elev), wind_base, eff_cov);
				float occ2 = cumulus_density(p_cum * 1.65 + light_dir_xz * (1.05 / sun_elev), wind_base, eff_cov);
				float sun_trans = exp(-(occ1 * 1.55 + occ2 * 0.95) * mix(1.0, 1.35, rain_factor));
				float rim_light = smoothstep(0.02, 0.34, dens) * (1.0 - smoothstep(0.34, 0.90, dens));
				float forward_silver = pow(max(dot(d, sd), 0.0), 6.0) * (0.48 + 0.52 * rim_light) * (1.0 - night_factor * 0.92) * (1.0 - rain_factor * 0.85);

				vec3 lit_c = mix(vec3(0.99, 0.99, 1.00), vec3(1.00, 0.68, 0.40), sunset_factor);
				lit_c = mix(lit_c, vec3(0.11, 0.17, 0.28), night_factor);
				lit_c = mix(lit_c, mix(vec3(0.33, 0.37, 0.43), vec3(0.04, 0.05, 0.08), night_factor), rain_factor * 0.85);

				vec3 belly_c = mix(vec3(0.56, 0.68, 0.84), vec3(0.46, 0.30, 0.42), sunset_factor);
				belly_c = mix(belly_c, vec3(0.036, 0.058, 0.120), night_factor);
				belly_c = mix(belly_c, lit_c * 0.68, rain_factor * 0.85);

				float shade_mix = clamp(sun_trans * 0.90 + rim_light * 0.26, 0.0, 1.0);
				vec3 c_rgb = mix(belly_c, lit_c, shade_mix);
				c_rgb += mix(vec3(1.0, 0.96, 0.88), vec3(1.0, 0.64, 0.30), sunset_factor) * forward_silver * 0.48;

				float ray_excess = max(t_cum - 1.35, 0.0);
				float aerial_haze = 1.0 - exp(-ray_excess * mix(0.12, 0.32, rain_factor));
				vec3 hor_scatter = mix(hor_col, hor_col * 1.12, pow(max(dot(d, sd), 0.0), 4.0) * sunset_factor * 0.5);
				c_rgb = mix(c_rgb, hor_scatter, clamp(aerial_haze * 0.76, 0.0, 0.86));

				float hor_fade = smoothstep(0.001, 0.045, d.y) * exp(-ray_excess * 0.085);
				float c_alpha = dens * hor_fade * mix(0.86, 0.94, rain_factor);
				col = mix(col, c_rgb, clamp(c_alpha, 0.0, 0.96));
			}
		}
	}

	COLOR = col * radiance_decode;
}
