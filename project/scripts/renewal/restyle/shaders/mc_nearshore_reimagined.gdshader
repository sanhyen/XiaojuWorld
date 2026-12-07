shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D water_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D coral_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D coral2_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_nearest_mipmap, repeat_enable;

uniform float is_reef = 0.0;
uniform vec4 reef_ellipse = vec4(232.5, 452.5, 77.5, 47.5);
uniform vec3 horizon_tone : source_color = vec3(0.60, 0.80, 0.94);
uniform vec3 sun_dir = vec3(0.45, 0.55, -0.70);
uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;

varying vec3 v_wpos;
varying vec3 v_col;
varying float v_alpha;
varying vec2 v_uv;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_col = OUTPUT_IS_SRGB ? COLOR.rgb : to_linear(COLOR.rgb);
	v_alpha = COLOR.a;
	v_uv = UV;
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float rnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

vec2 compute_nearshore_wave_gradient(vec2 xz, float t, float lod_a) {
	vec2 wp = xz * 0.06;
	vec2 warp = vec2(sin(wp.x * 1.1 + wp.y * 0.8 + t * 0.4), cos(wp.x * 0.8 - wp.y * 1.2 - t * 0.35));
	vec2 q = xz + warp * 0.85;
	vec2 d0 = vec2(0.86, 0.51);
	vec2 d1 = vec2(-0.62, 0.78);
	vec2 d2 = vec2(0.34, -0.94);
	vec2 g = d0 * cos(dot(q, d0) * 0.65 + t * 1.3) * 0.36
	       + d1 * cos(dot(q, d1) * 1.15 - t * 1.7) * 0.28
	       + d2 * cos(dot(q, d2) * 2.35 + t * 2.2) * 0.18 * (1.0 + rain_factor * 0.4);
	return g * lod_a;
}

void fragment() {
	float lod_atten = clamp(1.0 - length(fwidth(v_wpos.xz)) * 0.45, 0.0, 1.0);

	if (is_reef > 0.5) {
		if (v_alpha < 0.04) {
			discard;
		}
		vec2 cell = floor(v_wpos.xz);
		float d_ell = length((v_wpos.xz - reef_ellipse.xy) / max(reef_ellipse.zw, vec2(1.0)));
		float cluster_n = rnoise(v_wpos.xz * 0.14) * 0.62 + rnoise(v_wpos.xz * 0.34) * 0.38;
		float block_sel = hash21(cell);

		vec2 cuv = v_wpos.xz * 1.0;
		vec3 brain_c = texture(coral_tex, cuv).rgb;
		vec3 tube_c = texture(coral2_tex, cuv).rgb;
		vec3 sand_c = texture(sand_tex, cuv).rgb * vec3(0.68, 0.64, 0.50);

		// Luminous coastal lagoon turquoise blending with crisp sunlit coral
		vec3 lagoon_tint = vec3(0.062, 0.425, 0.465);
		vec3 coral_pink = mix(brain_c * vec3(0.96, 0.62, 0.72), lagoon_tint, 0.32);
		vec3 coral_teal = mix(tube_c * vec3(0.56, 0.86, 0.88), lagoon_tint, 0.30);
		vec3 coral_sub = mix(coral_pink, coral_teal, smoothstep(0.32, 0.68, block_sel));
		vec3 sand_sub = mix(sand_c * 1.15, lagoon_tint, 0.40);

		float submerge = smoothstep(0.45, 0.90, v_alpha);
		float coral_mask = smoothstep(0.42, 0.66, cluster_n) * submerge * (1.0 - smoothstep(0.66, 0.92, d_ell));
		vec3 reef_col = mix(sand_sub, coral_sub, coral_mask);

		float caust = pow(clamp(sin(v_wpos.x * 1.45 + TIME * 1.35) * cos(v_wpos.z * 1.45 - TIME * 1.05) * 0.5 + 0.5, 0.0, 1.0), 2.5) * 0.16 * lod_atten;
		reef_col = reef_col * (1.0 + caust);
		reef_col *= mix(1.0, 0.36, night_factor * 0.85);
		reef_col *= mix(1.0, 0.80, rain_factor * 0.6);

		ALBEDO = reef_col;
		ALPHA = clamp(mix(0.24, 0.76, coral_mask) * submerge * (1.0 - smoothstep(0.68, 0.92, d_ell)), 0.0, 0.78);
		ROUGHNESS = 0.72;
		SPECULAR = 0.16;
	} else {
		if (v_alpha < 0.02) {
			discard;
		}
		float along_u = v_uv.x;
		float off_v = v_uv.y;
		float wet_mask = smoothstep(0.32, 0.88, v_alpha) * smoothstep(0.0, 0.08, off_v);

		float frame = floor(mod(TIME * 7.0, 32.0));
		vec2 wuv = vec2(fract(v_wpos.x * 0.42 + TIME * 0.04), (fract(v_wpos.z * 0.42 - TIME * 0.03) + frame) / 32.0);
		float w_lum = mix(0.64, texture(water_tex, wuv).r, lod_atten);

		float swash_n = rnoise(vec2(along_u * 0.85, off_v * 2.4));
		float wave_crest = 0.5 + 0.5 * sin(off_v * 24.0 - TIME * 1.9 + swash_n * 3.0);
		float foam = smoothstep(0.56, 0.90, wave_crest) * smoothstep(0.02, 0.09, off_v) * (1.0 - smoothstep(0.16, 0.44, off_v)) * mix(0.58, 1.0, w_lum) * lod_atten;

		vec3 shallow_col = vec3(0.050, 0.390, 0.435);
		vec3 deep_col = vec3(0.012, 0.120, 0.290);
		vec3 surf_col = mix(shallow_col, deep_col, smoothstep(0.0, 0.75, off_v)) * mix(0.90, 1.12, w_lum);
		surf_col = mix(surf_col, vec3(0.042, 0.125, 0.175), rain_factor * 0.48);
		vec3 foam_col = mix(vec3(0.86, 0.94, 0.96), vec3(0.92, 0.68, 0.50), sunset_factor * 0.45);
		vec3 col = mix(surf_col, foam_col, clamp(foam * 0.76, 0.0, 0.76));
		col *= mix(1.0, 0.32, night_factor * 0.84);

		// Perturbed wave normal & non-ALBEDO PBR Fresnel reflection + organic sunlit glitter
		vec2 wg = compute_nearshore_wave_gradient(v_wpos.xz, TIME, lod_atten);
		vec3 wn = normalize(vec3(-wg.x * 0.12, 1.0, -wg.y * 0.12));
		vec3 view_wn = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		float ndv = clamp(dot(view_wn, VIEW), 0.0, 1.0);
		float fres = clamp(pow(1.0 - ndv, 4.8) * 0.56, 0.0, 0.56);

		vec3 wview = normalize(CAMERA_POSITION_WORLD - v_wpos);
		vec3 half_v = normalize(normalize(sun_dir) + wview);
		float rn1 = rnoise(v_wpos.xz * 0.52 + vec2(TIME * 0.35, -TIME * 0.28) + wg * 1.4);
		float rn2 = rnoise(vec2(v_wpos.x * 1.15 - v_wpos.z * 0.85, v_wpos.x * 0.85 + v_wpos.z * 1.15) * 1.05 + vec2(-TIME * 0.44, TIME * 0.39));
		vec3 glint_n = normalize(vec3(wn.x + (rn1 - 0.5) * 0.34, wn.y, wn.z + (rn2 - 0.5) * 0.34));
		float spec_broad = pow(max(dot(glint_n, half_v), 0.0), mix(52.0, 32.0, sunset_factor));
		float spec_sharp = pow(max(dot(glint_n, half_v), 0.0), mix(190.0, 98.0, sunset_factor));
		float r_spark = smoothstep(0.60, 0.90, mix(w_lum, rnoise(v_wpos.xz * 1.6 + vec2(TIME * 0.65, -TIME * 0.55)), 0.6));
		vec3 glint_col = mix(vec3(1.0, 0.96, 0.86), vec3(1.0, 0.62, 0.26), sunset_factor);
		glint_col = mix(glint_col, vec3(0.76, 0.88, 1.0), night_factor);
		vec3 sun_glint = glint_col * (spec_broad * 0.22 + spec_sharp * (0.45 + 1.05 * r_spark)) * mix(1.05, 1.38, sunset_factor) * (1.0 - night_factor * 0.65) * (1.0 - rain_factor * 0.85) * (1.0 - foam * 0.82);

		float edge_fade = 1.0 - smoothstep(0.55, 1.0, off_v);
		float alpha = clamp((foam * 0.72 + (1.0 - off_v) * 0.30) * wet_mask * edge_fade, 0.0, 0.76);
		vec3 refl_tint = mix(horizon_tone * 0.76, vec3(0.045, 0.075, 0.145), night_factor * 0.82);

		ALBEDO = col;
		EMISSION = refl_tint * fres * 0.30 * (1.0 - foam * 0.8) + sun_glint;
		ALPHA = alpha;
		NORMAL = view_wn;
		ROUGHNESS = mix(mix(0.10, 0.04, clamp(fres * 1.4, 0.0, 1.0)), 0.42, foam);
		SPECULAR = mix(0.44, 0.78, fres);
		METALLIC = clamp(fres * 0.28, 0.0, 0.28) * (1.0 - foam * 0.8);
	}
}
