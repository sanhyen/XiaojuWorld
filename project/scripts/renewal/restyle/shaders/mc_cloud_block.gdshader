shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform sampler2D cloud_tex : source_color, filter_nearest, repeat_enable;
uniform float density = 0.75;
uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wp.xz * 0.0065 + vec2(TIME * 0.0016, -TIME * 0.0006);
	float c = texture(cloud_tex, uv).a;
	float dist = length(UV - vec2(0.5));
	float radial = 1.0 - smoothstep(0.08, 0.48, dist);
	// Softly textured wispy gorge sea-cloud mist (zero jagged white cutouts clipping into green slopes!)
	float alpha = mix(0.28, 0.72, c) * radial * density * 0.44;
	if (alpha < 0.01) {
		discard;
	}
	vec3 day_c = vec3(0.90, 0.95, 1.0);
	vec3 night_c = vec3(0.09, 0.14, 0.24);
	vec3 rain_c = vec3(0.36, 0.41, 0.48);
	vec3 col = mix(day_c, night_c, night_factor);
	col = mix(col, rain_c, rain_factor * 0.82);

	ALBEDO = col;
	EMISSION = col * mix(0.45, 0.22, night_factor);
	ALPHA = clamp(alpha, 0.0, 0.62);
	ROUGHNESS = 0.96;
}
