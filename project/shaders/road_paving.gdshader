shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 base_col : source_color = vec3(0.46, 0.44, 0.40);
uniform vec3 curb_col : source_color = vec3(0.52, 0.54, 0.56);
uniform vec3 foam_col : source_color = vec3(0.86, 0.90, 0.88);
uniform float is_gravel = 0.0;
uniform float brick_w = 1.56;
uniform float brick_h = 0.78;
uniform float seam_strength = 0.36;
uniform float wet_strength = 0.0;

varying vec2 v_uv;
varying vec2 v_metric;
varying vec2 v_ground;
varying float v_wet;
varying vec3 v_wnrm;
varying vec3 v_wtan;
varying vec3 v_wbin;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float stone_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_uv = UV;
	v_metric = UV2;
	v_ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	v_wet = COLOR.a;
	v_wnrm = normalize((MODEL_NORMAL_MATRIX * NORMAL));
	v_wtan = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
	v_wbin = normalize((MODEL_MATRIX * vec4(BINORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n_base = FRONT_FACING ? normalize(v_wnrm) : -normalize(v_wnrm);
	vec3 u_dir = v_wtan - n_base * dot(v_wtan, n_base);
	float u_len = length(u_dir);
	u_dir = (u_len > 1e-4) ? (u_dir / u_len) : normalize(cross(n_base, abs(n_base.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)));
	vec3 v_dir = v_wbin - n_base * dot(v_wbin, n_base);
	float v_len = length(v_dir);
	v_dir = (v_len > 1e-4) ? (v_dir / v_len) : normalize(cross(n_base, u_dir));

	float lat = v_uv.y * 2.0 - 1.0;
	float al = abs(lat);
	float mottling = stone_noise(v_ground * 0.39) - 0.5;
	float detail_fade = 1.0 - smoothstep(0.04, 0.24, length(fwidth(v_ground)));
	float grain = (stone_noise(v_ground * 15.0) - 0.5) * detail_fade;

	vec3 col = base_col * (1.0 + mottling * 0.13 + grain * 0.11);
	float rough = 0.88;
	float spec = 0.26;
	float dh_du = 0.0;
	float dh_dv = 0.0;

	if (is_gravel > 0.5) {
		float shoulder = smoothstep(0.72, 1.0, al);
		col = mix(col, col * vec3(0.84, 0.88, 0.78), shoulder * 0.60);
		float peb_a = stone_noise(v_metric * 6.5);
		float peb_u = stone_noise((v_metric + vec2(0.02, 0.0)) * 6.5);
		float peb_v = stone_noise((v_metric + vec2(0.0, 0.02)) * 6.5);
		dh_du = ((peb_u - peb_a) / 0.02) * 0.04 * detail_fade;
		dh_dv = ((peb_v - peb_a) / 0.02) * 0.04 * detail_fade;
		rough = 0.90;
		spec = 0.22;
	} else {
		float bw = max(0.35, brick_w);
		float bh = max(0.28, brick_h);
		float row = floor(v_metric.y / bh);
		float offset = mod(row, 2.0) * 0.5;
		vec2 cell = vec2((v_metric.x + offset * bw) / bw, v_metric.y / bh);
		vec2 f = fract(cell);
		float dx = min(f.x, 1.0 - f.x) * bw;
		float dy = min(f.y, 1.0 - f.y) * bh;
		float d_edge = min(dx, dy);
		float aa = clamp(length(fwidth(v_metric)), 0.004, 0.08);
		float aa_fade = 1.0 - smoothstep(0.035, 0.23, aa);
		float mortar = (1.0 - smoothstep(0.016, 0.024 + aa, d_edge)) * aa_fade;
		float t_b = clamp((d_edge - 0.018) / 0.028, 0.0, 1.0);
		float bevel = t_b * t_b * (3.0 - 2.0 * t_b);
		float dh_de = (t_b > 0.001 && t_b < 0.999) ? (6.0 * t_b * (1.0 - t_b) / 0.028) : 0.0;
		float sx = (f.x < 0.5) ? 1.0 : -1.0;
		float sy = (f.y < 0.5) ? 1.0 : -1.0;
		float cw = smoothstep(-0.015, 0.015, dy - dx);
		dh_du = mix(0.0, sx * dh_de, cw) * 0.08 * aa_fade;
		dh_dv = mix(sy * dh_de, 0.0, cw) * 0.08 * aa_fade;

		float tint = hash21(floor(cell));
		col = base_col * (0.94 + tint * 0.12 + mottling * 0.08 + grain * 0.06);
		col *= mix(0.84, 1.03, bevel);
		col *= 1.0 - mortar * clamp(seam_strength * 1.8, 0.0, 0.85);

		float curb = smoothstep(0.84, 0.91, al);
		col = mix(col, curb_col * (0.94 + tint * 0.10), curb * 0.45);
		float worn = (1.0 - smoothstep(0.0, 0.50, al)) * (1.0 - mortar);
		col *= 1.0 + worn * 0.04;
		rough = clamp(mix(0.78, 0.94, mortar) - worn * 0.18, 0.45, 0.96);
		spec = mix(0.38, 0.14, mortar) + worn * 0.10;
	}

	float wet = (1.0 - smoothstep(0.0, 1.0, v_wet)) * wet_strength;
	col *= mix(1.0, 0.78, wet);
	rough = mix(rough, 0.36, wet);
	spec = mix(spec, 0.62, wet);

	vec3 final_wn = normalize(n_base - u_dir * dh_du - v_dir * dh_dv);
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(final_wn, 0.0)).xyz);
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = 0.0;
}
