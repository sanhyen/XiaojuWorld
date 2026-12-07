shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform bool use_local_space = true;
uniform float space_mode = 0.0; // 0 = mesh VERTEX, 1 = scaled_local, 2 = world triplanar
uniform float block_scale = 1.0;

uniform vec3 tint_color : source_color = vec3(1.0, 1.0, 1.0);
uniform float alpha_val = 0.28;
uniform float roughness_val = 0.12;
uniform float specular_val = 0.58;
uniform float vcol_strength = 0.0;

uniform float emission_base = 0.0;
uniform float emission_night_boost = 0.0;
uniform vec3 emission_color : source_color = vec3(1.0, 0.80, 0.48);

uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;

varying vec3 pos_space;
varying vec3 norm_space;
varying vec3 v_col;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec2 box_uv(vec3 p, vec3 n) {
	vec3 an = abs(n);
	if (an.y >= an.x && an.y >= an.z) {
		return p.xz;
	} else if (an.x >= an.z) {
		return vec2(p.z, -p.y);
	} else {
		return vec2(p.x, -p.y);
	}
}

void vertex() {
	vec3 world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vec3 axis_scale = vec3(
		length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz),
		length(MODEL_MATRIX[2].xyz)
	);
	float eff_space = (!use_local_space && space_mode < 0.5) ? 2.0 : space_mode;
	if (eff_space > 1.5) {
		pos_space = world_p;
		norm_space = world_n;
	} else if (eff_space > 0.5) {
		vec3 safe_scale = max(axis_scale, vec3(0.0001));
		pos_space = VERTEX * axis_scale;
		norm_space = normalize(NORMAL / safe_scale);
	} else {
		pos_space = VERTEX;
		norm_space = normalize(NORMAL);
	}
	v_col = OUTPUT_IS_SRGB ? COLOR.rgb : to_linear(COLOR.rgb);
}

void fragment() {
	vec3 n = normalize(norm_space);
	vec2 raw_uv = box_uv(pos_space * block_scale, n);
	vec4 tex = texture(albedo_tex, raw_uv);

	// Crisp frame/glint pixels vs transparent/semi-transparent center pane
	float frame_w = smoothstep(0.46, 0.62, tex.a);

	vec3 tint = tint_color;
	if (vcol_strength > 0.001) {
		tint *= mix(vec3(1.0), v_col, clamp(vcol_strength, 0.0, 1.0));
	}

	vec3 glass_rgb = mix(tex.rgb * tint, max(tex.rgb, vec3(0.76, 0.88, 0.96)) * tint, frame_w * 0.45);

	vec3 sky_day = vec3(0.60, 0.84, 0.98);
	vec3 sky_sun = vec3(0.94, 0.56, 0.34);
	vec3 sky_ngt = vec3(0.08, 0.14, 0.26);
	vec3 sky_col = mix(sky_day, sky_sun, sunset_factor);
	sky_col = mix(sky_col, sky_ngt, night_factor);
	sky_col = mix(sky_col, vec3(0.36, 0.42, 0.50), rain_factor * 0.72);

	float ndv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 3.0) * 0.36;

	vec3 col = mix(glass_rgb, sky_col, fres * (1.0 - frame_w * 0.65));
	col *= mix(1.0, 0.48, night_factor * (1.0 - frame_w * 0.30));
	col *= mix(1.0, 0.82, rain_factor);

	float base_a = clamp(alpha_val, 0.12, 0.48);
	float edge_a = clamp(max(base_a + 0.14, base_a * 1.45), 0.12, 0.48);
	ALPHA = clamp(mix(base_a, edge_a, frame_w) + fres * 0.12, 0.12, 0.48);

	ALBEDO = col;
	ROUGHNESS = mix(mix(roughness_val, 0.24, frame_w), 0.06, rain_factor);
	METALLIC = 0.0;
	SPECULAR = mix(specular_val, 0.78, rain_factor);

	float e_lvl = emission_base + emission_night_boost * max(night_factor, max(rain_factor * 0.40, sunset_factor * 0.25));
	if (e_lvl > 0.001) {
		EMISSION = emission_color * pow(e_lvl, 2.25) * (1.0 - frame_w * 0.55);
	}
}
