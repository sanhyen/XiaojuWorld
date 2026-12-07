shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;

uniform sampler2D flow_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 water_tint : source_color = vec3(0.42, 0.82, 0.88);
uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fidx = floor(mod(TIME * 12.0, 32.0));
	float u_raw = wp.x * 0.7 + wp.z * 0.7;
	float v_raw = -wp.y * 0.65 - TIME * 1.45;
	vec2 suv = vec2(fract(u_raw * 0.5), (fract(v_raw) + fidx) / 32.0);
	vec3 f_lum = texture(flow_tex, suv).rgb;

	float edge = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x);
	float froth = smoothstep(0.65, 0.92, f_lum.r);
	vec3 col = mix(f_lum * water_tint, vec3(0.86, 0.94, 0.98), froth * 0.55);
	col *= mix(1.0, 0.52, night_factor) * mix(1.0, 0.85, rain_factor);

	ALBEDO = col;
	ALPHA = clamp(mix(0.62, 0.88, froth) * (0.72 + 0.28 * edge), 0.50, 0.90);
	ROUGHNESS = 0.14;
	SPECULAR = 0.55;
}
