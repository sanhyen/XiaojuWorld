shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D water_flow_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D water_still_tex : source_color, filter_nearest_mipmap, repeat_enable;

uniform vec3 horizon_tone : source_color = vec3(0.68, 0.85, 0.96);
uniform vec3 sun_dir = vec3(0.45, 0.55, -0.70);
uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;

varying vec3 v_wpos;
varying float v_flow_u;
varying float v_edge_a;
varying float v_depth_n;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 river_wave_gradient(vec2 xz, float t, float lod_a) {
	vec2 wp = xz * 0.09;
	vec2 warp = vec2(sin(wp.x * 1.3 + wp.y * 0.9 + t * 0.8), cos(wp.x * 0.9 - wp.y * 1.4 - t * 0.7));
	vec2 q = xz + warp * 0.45;
	vec2 d0 = vec2(0.82, 0.57);
	vec2 d1 = vec2(-0.54, 0.84);
	vec2 d2 = vec2(0.28, -0.96);
	vec2 g = d0 * cos(dot(q, d0) * 1.4 + t * 2.1) * 0.24
	       + d1 * cos(dot(q, d1) * 2.3 - t * 2.6) * 0.18
	       + d2 * cos(dot(q, d2) * 3.8 + t * 3.1) * 0.11 * (1.0 + rain_factor * 0.6);
	return g * lod_a;
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_flow_u = UV.x;
	v_edge_a = COLOR.a;
	v_depth_n = COLOR.r;
}

void fragment() {
	float lod_atten = clamp(1.0 - length(fwidth(v_wpos.xz)) * 0.45, 0.0, 1.0);
	float flow_frame = floor(mod(TIME * 10.0, 32.0));
	vec2 f_uv = vec2(fract(v_wpos.x * 0.62), (fract(v_wpos.z * 0.62 - TIME * 0.45) + flow_frame) / 32.0);
	float f_lum = texture(water_flow_tex, f_uv).r;

	float still_frame = floor(mod(TIME * 6.0, 32.0));
	vec2 s_uv = vec2(fract(v_wpos.x * 0.48 + 0.37), (fract(v_wpos.z * 0.48 + TIME * 0.08) + still_frame) / 32.0);
	float s_lum = texture(water_still_tex, s_uv).r;

	float tex_lum = mix(0.60, mix(f_lum, s_lum, 0.45), lod_atten);

	// Luminous crystal emerald-turquoise shallow stream absorption
	vec3 shallow_col = vec3(0.068, 0.390, 0.420);
	vec3 deep_col = vec3(0.026, 0.175, 0.280);
	vec3 water_col = mix(shallow_col, deep_col, clamp(v_depth_n, 0.0, 1.0));
	water_col = mix(water_col, vec3(0.048, 0.135, 0.165), rain_factor * 0.45);
	water_col *= mix(0.86, 1.12, tex_lum);

	water_col = mix(water_col, water_col * vec3(0.76, 0.80, 0.88), sunset_factor * 0.25);
	water_col = mix(water_col, water_col * vec3(0.28, 0.38, 0.54), night_factor * 0.76);

	// Bank foam ribbon + raindrop ripple rings
	float foam = (1.0 - smoothstep(0.08, 0.45, v_edge_a)) * smoothstep(0.48, 0.75, tex_lum) * lod_atten;
	if (rain_factor > 0.05) {
		vec2 cell = floor(v_wpos.xz * 2.1);
		vec2 loc = fract(v_wpos.xz * 2.1) - 0.5;
		float phase = fract(TIME * 1.45 + hash21(cell));
		float d = length(loc);
		float r_ring = smoothstep(0.04, 0.0, abs(d - phase * 0.45)) * (1.0 - phase) * rain_factor * lod_atten;
		foam = max(foam, r_ring * 0.65);
	}

	// Wave normal & non-ALBEDO PBR Fresnel reflection (keeps riverbed cobbles crisp without washing ALBEDO)
	vec2 wg = river_wave_gradient(v_wpos.xz, TIME, lod_atten);
	vec3 wn = normalize(vec3(-wg.x * 0.10, 1.0, -wg.y * 0.10));
	vec3 view_wn = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float ndv = clamp(dot(view_wn, VIEW), 0.0, 1.0);
	float fres = clamp(pow(1.0 - ndv, 5.0) * 0.48, 0.0, 0.48);

	vec3 foam_col = mix(vec3(0.76, 0.82, 0.85), vec3(0.82, 0.62, 0.48), sunset_factor * 0.40) * mix(1.0, 0.35, night_factor);
	vec3 final_col = mix(water_col, foam_col, clamp(foam * 0.62, 0.0, 0.62));

	float base_alpha = mix(0.08, 0.34, smoothstep(0.0, 1.0, v_depth_n)) * clamp(v_edge_a, 0.0, 1.0);
	float alpha = clamp(base_alpha + foam * 0.22 + fres * 0.06, 0.05, 0.44);

	vec3 refl_tint = mix(horizon_tone * 0.74, vec3(0.88, 0.56, 0.36), sunset_factor * 0.45);
	refl_tint = mix(refl_tint, vec3(0.045, 0.075, 0.145), night_factor * 0.82);

	vec3 wview = normalize(CAMERA_POSITION_WORLD - v_wpos);
	vec3 half_v = normalize(normalize(sun_dir) + wview);
	float spec_lobe = pow(max(dot(wn, half_v), 0.0), mix(140.0, 78.0, sunset_factor));
	vec3 glint_col = mix(vec3(1.0, 0.96, 0.84), vec3(1.0, 0.62, 0.24), sunset_factor);
	glint_col = mix(glint_col, vec3(0.76, 0.88, 1.0), night_factor);
	vec3 river_glint = glint_col * spec_lobe * mix(1.05, 1.35, sunset_factor) * (1.0 - night_factor * 0.65) * (1.0 - rain_factor * 0.85) * (1.0 - foam * 0.8);

	ALBEDO = final_col;
	EMISSION = refl_tint * fres * 0.28 * (1.0 - foam * 0.8) + river_glint;
	ALPHA = alpha;
	NORMAL = view_wn;
	ROUGHNESS = mix(mix(0.08, 0.03, clamp(fres * 1.4, 0.0, 1.0)), 0.26, foam);
	SPECULAR = mix(0.42, 0.76, fres) * mix(1.0, 0.25, night_factor);
	METALLIC = clamp(fres * 0.26, 0.0, 0.26) * (1.0 - foam * 0.8);
}
