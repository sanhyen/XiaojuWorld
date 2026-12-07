shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, specular_schlick_ggx;

uniform sampler2D water_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 water_tint : source_color = vec3(0.16, 0.40, 0.45);
uniform vec3 sky_reflect_day : source_color = vec3(0.58, 0.72, 0.82);
uniform vec3 sky_reflect_night : source_color = vec3(0.05, 0.09, 0.18);
uniform float water_alpha = 0.56;
uniform float block_scale = 1.0;
uniform vec3 sun_dir = vec3(0.45, 0.55, -0.70);
uniform float night_factor = 0.0;
uniform float sunset_factor = 0.0;
uniform float rain_factor = 0.0;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	VERTEX.y += (sin(wp.x * 1.6 + TIME * 1.3) + cos(wp.z * 2.1 - TIME * 1.0)) * 0.014;
}

void fragment() {
	vec2 uv_p = wp.xz * block_scale;
	float fidx = floor(mod(TIME * 9.0, 32.0));
	vec2 scroll = vec2(TIME * 0.04, TIME * 0.025);
	vec2 suv = vec2(fract(uv_p.x + scroll.x), (fract(uv_p.y + scroll.y) + fidx) / 32.0);
	vec3 w_lum = texture(water_tex, suv).rgb;

	// Calm shallow teal-slate water absorption so pool beds read clearly without bright cyan neon cast
	vec3 col = w_lum * water_tint * mix(0.88, 0.36, night_factor);
	col = mix(col, col * vec3(0.76, 0.80, 0.86), rain_factor * 0.45);

	// Dual-scale normal ripple breaks up grazing sunset mirror glare cleanly
	float rx = cos(wp.x * 3.1 + TIME * 2.1) * 0.072 + cos((wp.x + wp.z) * 5.7 - TIME * 2.6) * 0.040;
	float rz = sin(wp.z * 3.4 - TIME * 1.9) * 0.072 + sin((wp.z - wp.x) * 6.1 + TIME * 2.4) * 0.040;
	if (rain_factor > 0.05) {
		rx += sin(wp.x * 14.0 + TIME * 11.0) * 0.028 * rain_factor;
		rz += cos(wp.z * 14.0 - TIME * 12.0) * 0.028 * rain_factor;
	}
	vec3 ripple_wn = normalize(vec3(wn.x + rx, wn.y, wn.z + rz));
	vec3 view_wn = normalize((VIEW_MATRIX * vec4(ripple_wn, 0.0)).xyz);
	NORMAL = view_wn;

	float ndv = clamp(dot(view_wn, VIEW), 0.0, 1.0);
	float fres = clamp(pow(1.0 - ndv, 4.5) * 0.52, 0.0, 0.48);

	vec3 sky_col = mix(sky_reflect_day, vec3(0.72, 0.42, 0.32), sunset_factor);
	sky_col = mix(sky_col, sky_reflect_night, night_factor);
	sky_col = mix(sky_col, vec3(0.28, 0.33, 0.39), rain_factor * 0.78);

	vec3 wview = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 half_v = normalize(normalize(sun_dir) + wview);
	float spec_lobe = pow(max(dot(ripple_wn, half_v), 0.0), mix(140.0, 80.0, sunset_factor));
	vec3 glint_col = mix(vec3(1.0, 0.96, 0.84), vec3(1.0, 0.62, 0.24), sunset_factor);
	glint_col = mix(glint_col, vec3(0.76, 0.88, 1.0), night_factor);
	vec3 glint = glint_col * spec_lobe * mix(1.05, 1.35, sunset_factor) * (1.0 - night_factor * 0.65) * (1.0 - rain_factor * 0.85);

	ALBEDO = col;
	EMISSION = sky_col * fres * 0.28 * (1.0 - night_factor * 0.65) + glint;
	ALPHA = clamp(water_alpha + fres * 0.14, 0.36, 0.66);
	ROUGHNESS = mix(0.14, 0.04, fres);
	SPECULAR = mix(0.36, 0.72, fres);
	METALLIC = clamp(fres * 0.24, 0.0, 0.24);
}
