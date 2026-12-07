shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D cap_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform bool use_cap_tex = false;
uniform int cap_axis_mode = 0; // 0 = none, 1 = Y caps (logs/bamboo/azalea), 2 = X/Z caps

uniform float space_mode = 1.0; // 0 = world_box, 1 = scaled_local (MODEL_MATRIX axis lengths), 2 = mesh_uv
uniform float block_scale = 1.0;

uniform vec3 tint_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 cap_tint_color : source_color = vec3(1.0, 1.0, 1.0);
uniform bool use_cap_tint = false;

uniform float use_alpha_core = 1.0;
uniform float alpha_core_thresh = 0.38;
uniform vec3 core_tint : source_color = vec3(0.38, 0.44, 0.36);
uniform float core_darken = 0.52;

uniform float vcol_strength = 1.0;
uniform int vcol_mode = 0; // 0 = grayscale PNG direct COLOR.rgb * vcol_gain multiply, 1 = pre-colored PNG luma-preserving modulation
uniform float vcol_gain = 1.15;
uniform float vcol_hue_keep = 0.22;

uniform float roughness_val = 0.86;
uniform float specular_val = 0.18;
uniform float block_variation = 0.05;
uniform float crown_lift = 0.18;
uniform float albedo_saturation = 1.06;
uniform float albedo_gain = 1.04;

uniform float emission_base = 0.0;
uniform float emission_night_boost = 0.0;
uniform vec3 emission_color : source_color = vec3(1.0, 0.82, 0.55);

uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;

varying vec3 pos_space;
varying vec3 norm_space;
varying vec3 world_n;
varying vec3 v_axis_scale;
varying vec3 v_col_raw;
varying float v_space_mode;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	vec3 world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_axis_scale = vec3(
		length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz),
		length(MODEL_MATRIX[2].xyz)
	);
	v_space_mode = space_mode;
	if (space_mode < 0.5) {
		pos_space = world_p;
		norm_space = world_n;
	} else {
		vec3 safe_scale = max(v_axis_scale, vec3(0.0001));
		pos_space = VERTEX * v_axis_scale;
		norm_space = normalize(NORMAL / safe_scale);
	}
	v_col_raw = COLOR.rgb;
}

void fragment() {
	vec3 n = normalize(norm_space);
	vec3 bp = pos_space * block_scale;

	// Compute position and UV derivatives BEFORE axis branching to eliminate
	// octant-seam mipmap jumps on curved SphereMesh and CylinderMesh canopies.
	vec3 dpdx = dFdx(bp);
	vec3 dpdy = dFdy(bp);
	vec2 mesh_uv_scaled = UV * block_scale;
	vec2 d_muv_dx = dFdx(mesh_uv_scaled);
	vec2 d_muv_dy = dFdy(mesh_uv_scaled);

	vec2 raw_uv;
	vec2 duv_dx;
	vec2 duv_dy;
	vec3 an = abs(n);
	if (v_space_mode > 1.5) {
		raw_uv = mesh_uv_scaled;
		duv_dx = d_muv_dx;
		duv_dy = d_muv_dy;
	} else if (an.y >= an.x && an.y >= an.z) {
		raw_uv = bp.xz;
		duv_dx = dpdx.xz;
		duv_dy = dpdy.xz;
	} else if (an.x >= an.z) {
		raw_uv = vec2(bp.z, -bp.y);
		duv_dx = vec2(dpdx.z, -dpdx.y);
		duv_dy = vec2(dpdy.z, -dpdy.y);
	} else {
		raw_uv = vec2(bp.x, -bp.y);
		duv_dx = vec2(dpdx.x, -dpdx.y);
		duv_dy = vec2(dpdy.x, -dpdy.y);
	}

	bool cap_zone = false;
	if ((use_cap_tex || use_cap_tint) && cap_axis_mode > 0) {
		if (cap_axis_mode == 1) {
			cap_zone = an.y > 0.72;
		} else {
			cap_zone = an.x > 0.72 || an.z > 0.72;
		}
	}
	bool is_cap = use_cap_tex && cap_zone;

	vec4 tex = is_cap
		? textureGrad(cap_tex, raw_uv, duv_dx, duv_dy)
		: textureGrad(albedo_tex, raw_uv, duv_dx, duv_dy);

	vec3 active_tint = (cap_zone && use_cap_tint) ? cap_tint_color : tint_color;

	// Vertex color modulation:
	// vcol_mode == 0: grayscale MC leaf template -> direct COLOR.rgb * vcol_gain (normalized for ~0.27 linear mid-gray template)
	// vcol_mode == 1: pre-colored MC texture (cherry_leaves, azalea, bamboo, logs) -> luma-preserving modulation
	vec3 vcol_mod = vec3(1.0);
	if (vcol_strength > 0.001) {
		vec3 vc = clamp(v_col_raw, vec3(0.02), vec3(1.0));
		vec3 mode_col;
		if (vcol_mode == 0) {
			mode_col = vc * (1.94 * vcol_gain);
		} else {
			float luma = dot(vc, vec3(0.299, 0.587, 0.114));
			float luma_lift = mix(0.84, 1.18, clamp((luma - 0.18) / 0.68, 0.0, 1.0)) * vcol_gain;
			vec3 norm_hue = clamp(vc / max(luma, 0.08), vec3(0.68), vec3(1.32));
			mode_col = mix(vec3(1.0), norm_hue, clamp(vcol_hue_keep, 0.0, 1.0)) * luma_lift;
		}
		vcol_mod = mix(vec3(1.0), mode_col, clamp(vcol_strength, 0.0, 1.0));
	}

	vec3 cell = floor(bp - n * 0.03);
	float h = hash31(cell);
	float texel_h = fract(sin(dot(floor(raw_uv * 16.0), vec2(12.9898, 78.233))) * 43758.5453);

	vec3 outer_col = tex.rgb * active_tint * vcol_mod;
	vec3 col = outer_col;

	// Opaque-core leaf compositing (zero discard -> 100% Early-Z preserved)
	if (use_alpha_core > 0.5 && !is_cap) {
		float leaf_mask = smoothstep(alpha_core_thresh - 0.05, alpha_core_thresh + 0.05, tex.a);
		vec3 base_canopy = (vcol_mode == 0)
			? (active_tint * vcol_mod * 0.28 * core_tint * 1.88)
			: (core_tint * active_tint * vcol_mod);
		vec3 inner_col = base_canopy * core_darken * (0.86 + 0.28 * texel_h);
		col = mix(inner_col, outer_col, leaf_mask);
	}

	// Per-block variation + upward crown ambient lift
	col *= (1.0 + (h - 0.5) * block_variation * 2.0);
	float up_f = clamp(world_n.y * 0.5 + 0.5, 0.0, 1.0);
	col *= mix(1.0 - crown_lift * 0.65, 1.0 + crown_lift * 0.55, up_f);

	// Calibrated vibrant saturation & soft highlight shoulder (glows sunlit green/sakura without washout)
	float c_luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(c_luma), col, clamp(albedo_saturation, 0.0, 1.5)) * albedo_gain;
	col = col / (1.0 + max(col - vec3(0.68), vec3(0.0)) * 0.34);

	// Sunset warmth & rain leaf sheen/darkening
	col = mix(col, col * vec3(1.10, 0.96, 0.86), sunset_factor * 0.30);
	col *= mix(1.0, 0.78, rain_factor);

	ALBEDO = col;
	ROUGHNESS = mix(roughness_val, max(0.22, roughness_val * 0.42), rain_factor);
	METALLIC = 0.0;
	SPECULAR = mix(specular_val, max(specular_val, 0.48), rain_factor);
	BACKLIGHT = col * vec3(1.12, 1.06, 0.74) * 0.34 * (1.0 - night_factor * 0.80);

	float e_lvl = emission_base + emission_night_boost * max(night_factor, max(rain_factor * 0.35, sunset_factor * 0.20));
	if (e_lvl > 0.001) {
		EMISSION = emission_color * col * pow(e_lvl, 2.0);
	}
}
