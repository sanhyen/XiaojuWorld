shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D cap_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform bool use_cap_tex = false;
uniform int cap_axis_mode = 0; // 0 = Y caps (pillars), 1 = legacy Batch 1 mode, 2 = X/Z horizontal log beam end caps, 3 = roof top/sides vs underside soffit split
uniform bool use_local_space = true;
uniform float space_mode = 0.0; // 0 = mesh VERTEX, 1 = scaled_local (VERTEX * MODEL_MATRIX axis lengths), 2 = world triplanar
uniform float block_scale = 1.0;

uniform vec3 tint_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 cap_tint_color : source_color = vec3(1.0, 1.0, 1.0);
uniform bool use_cap_tint = false;
uniform float metallic_val = 0.0;
uniform float roughness_val = 0.85;
uniform float specular_val = 0.25;

uniform float anim_frames = 1.0;
uniform float anim_fps = 2.0;

uniform float emission_base = 0.0;
uniform float emission_night_boost = 0.0;
uniform vec3 emission_color : source_color = vec3(1.0, 0.76, 0.40);

uniform bool plaster_damp = false;
uniform float damp_mode = 1.0; // 0 = off, 1 = S2 world Y (when plaster_damp=true), 2 = local base Y damp
uniform float block_variation = 0.04;
uniform float vcol_strength = 0.0;
uniform float albedo_saturation = 0.86;
uniform float albedo_gain = 0.95;
uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;

varying vec3 pos_space;
varying vec3 norm_space;
varying vec3 world_p;
varying vec3 world_n;
varying vec3 v_axis_scale;
varying vec3 v_col;
varying float v_space_mode;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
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
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_axis_scale = vec3(
		length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz),
		length(MODEL_MATRIX[2].xyz)
	);
	float eff_space = (!use_local_space && space_mode < 0.5) ? 2.0 : space_mode;
	v_space_mode = eff_space;
	if (eff_space > 1.5) {
		pos_space = world_p;
		norm_space = world_n;
	} else if (eff_space > 0.5) {
		vec3 safe_scale = max(v_axis_scale, vec3(0.0001));
		pos_space = VERTEX * v_axis_scale;
		norm_space = normalize(NORMAL / safe_scale);
	} else {
		pos_space = VERTEX;
		norm_space = normalize(NORMAL);
	}
	v_col = OUTPUT_IS_SRGB ? COLOR.rgb : to_linear(COLOR.rgb);
}

void fragment() {
	vec3 n = normalize(norm_space);
	vec3 bp = pos_space * block_scale;
	vec2 raw_uv = box_uv(bp, n);

	bool cap_zone = false;
	if (use_cap_tex || use_cap_tint || cap_axis_mode == 2) {
		if (cap_axis_mode == 0) {
			cap_zone = abs(n.y) > 0.75;
		} else if (cap_axis_mode == 1) {
			cap_zone = abs(n.y) <= 0.35 && (abs(n.x) > 0.75 || abs(n.z) > 0.75);
		} else if (cap_axis_mode == 2) {
			if (v_axis_scale.x > max(v_axis_scale.y, v_axis_scale.z) * 1.15) {
				cap_zone = abs(n.x) > 0.75;
			} else if (v_axis_scale.z > max(v_axis_scale.x, v_axis_scale.y) * 1.15) {
				cap_zone = abs(n.z) > 0.75;
			} else if (v_axis_scale.y > max(v_axis_scale.x, v_axis_scale.z) * 1.15) {
				cap_zone = abs(n.y) > 0.75;
			} else {
				cap_zone = abs(n.x) > 0.75;
			}
		} else {
			cap_zone = n.y <= -0.35;
		}
	}
	bool is_cap = use_cap_tex && cap_zone;

	// Orient horizontal log bark lengthwise along scaled X/Z beams
	if (cap_axis_mode == 2 && !cap_zone) {
		vec3 an = abs(n);
		if (v_axis_scale.x > max(v_axis_scale.y, v_axis_scale.z) * 1.15) {
			if (an.y >= an.x && an.y >= an.z) {
				raw_uv = vec2(bp.z, bp.x);
			} else if (an.z > an.x) {
				raw_uv = vec2(-bp.y, bp.x);
			}
		} else if (v_axis_scale.z > max(v_axis_scale.x, v_axis_scale.y) * 1.15) {
			if (an.x >= an.z && an.x > an.y) {
				raw_uv = vec2(-bp.y, bp.z);
			}
		}
	}

	// Sample raw UVs directly with repeat_enable (zero fract() mipmap seams);
	// for animated vertical strips use textureGrad scaled to per-frame V derivatives.
	vec2 ddx_uv = dFdx(raw_uv);
	vec2 ddy_uv = dFdy(raw_uv);
	vec4 tex;
	if (is_cap) {
		tex = texture(cap_tex, raw_uv);
	} else if (anim_frames > 1.5) {
		float frames = max(anim_frames, 1.0);
		float fidx = floor(mod(TIME * anim_fps, frames));
		vec2 anim_uv = vec2(raw_uv.x, (clamp(fract(raw_uv.y), 0.0001, 0.9999) + fidx) / frames);
		vec2 uv_div = vec2(1.0, frames);
		tex = textureGrad(albedo_tex, anim_uv, ddx_uv / uv_div, ddy_uv / uv_div);
	} else {
		tex = texture(albedo_tex, raw_uv);
	}


	vec3 cell = floor(bp - n * 0.03);
	float h = hash31(cell);
	vec3 active_tint = (cap_zone && use_cap_tint) ? cap_tint_color : tint_color;
	vec3 col = tex.rgb * active_tint * (1.0 + (h - 0.5) * block_variation * 2.0);
	if (vcol_strength > 0.001) {
		col *= mix(vec3(1.0), v_col, clamp(vcol_strength, 0.0, 1.0));
	}

	if (damp_mode > 1.5) {
		float local_y = (v_space_mode > 0.5 && v_space_mode < 1.5) ? (pos_space.y + 0.5 * v_axis_scale.y) : pos_space.y;
		float damp = 1.0 - smoothstep(0.05, 1.35, max(0.0, local_y));
		col = mix(col, col * vec3(0.76, 0.80, 0.74), damp * 0.45);
	} else if (damp_mode > 0.5 && plaster_damp) {
		float bh = world_p.y >= 63.9 ? 64.0 : (world_p.y >= 47.9 ? 48.0 : 0.0);
		float damp = 1.0 - smoothstep(0.05, 1.35, max(0.0, world_p.y - bh));
		col = mix(col, col * vec3(0.76, 0.80, 0.74), damp * 0.45);
	}

	// Calibrated architectural desaturation (~18-25% combined with mc_tex palette rebalance)
	float c_luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(c_luma), col, clamp(albedo_saturation, 0.0, 1.5)) * albedo_gain;

	// Complementary wet darkening in rain
	col *= mix(1.0, 0.78, rain_factor);
	ALBEDO = col;

	float r_wet = max(0.14, roughness_val * 0.35);
	ROUGHNESS = mix(roughness_val, r_wet, rain_factor * (1.0 - metallic_val * 0.8));
	METALLIC = metallic_val;
	SPECULAR = mix(specular_val, max(specular_val, 0.55), rain_factor);

	// Complementary blocklight curve: pow(blocklight, 2.25)
	float e_lvl = emission_base + emission_night_boost * max(night_factor, max(rain_factor * 0.45, sunset_factor * 0.22));
	if (e_lvl > 0.001) {
		float e_curve = pow(e_lvl, 2.25);
		vec3 e_col = emission_color * tex.rgb * active_tint;
		if (vcol_strength > 0.001) {
			e_col *= mix(vec3(1.0), v_col, clamp(vcol_strength, 0.0, 1.0));
		}
		EMISSION = e_col * e_curve;
	}
}
