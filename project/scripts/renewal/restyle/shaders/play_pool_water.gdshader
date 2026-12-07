shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, specular_schlick_ggx;

uniform vec3 shallow_color : source_color = vec3(0.25, 0.68, 0.67);
uniform vec3 reflection_color : source_color = vec3(0.62, 0.78, 0.85);

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 xz = world_xz;
	float t = TIME;
	float a = dot(xz, vec2(3.0, 1.7)) - t * 2.2;
	float b = dot(xz, vec2(-2.2, 4.6)) + t * 2.65;
	float c = dot(xz, vec2(5.7, -2.0)) - t * 3.3;
	vec2 slope = cos(a) * vec2(0.070, 0.040)
		+ cos(b) * vec2(-0.035, 0.072)
		+ cos(c) * vec2(0.037, -0.013);
	vec3 normal_world = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize(mat3(VIEW_MATRIX) * normal_world);

	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	float wavelet = sin(a + 0.7 * sin(b)) + 0.55 * sin(c - 0.5 * sin(a));
	float highlight = smoothstep(0.72, 1.50, wavelet);
	ALBEDO = mix(shallow_color * (0.91 + 0.08 * wavelet), reflection_color, fresnel * 0.82);
	ALPHA = mix(0.53, 0.80, fresnel) + 0.035 * highlight;
	ROUGHNESS = 0.27 + 0.10 * (1.0 - highlight);
	SPECULAR = 0.38;
}
