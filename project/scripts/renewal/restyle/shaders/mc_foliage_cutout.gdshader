shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D leaf_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 biome_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float alpha_scissor = 0.42;
uniform float sway_strength = 0.035;
uniform float rain_factor = 0.0;
uniform float night_factor = 0.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w1 = sin(TIME * 1.45 + wp.x * 0.9 + wp.z * 0.7);
	float w2 = cos(TIME * 1.10 + wp.y * 1.3 - wp.x * 0.6);
	VERTEX.x += (w1 * 0.7 + w2 * 0.3) * sway_strength;
	VERTEX.z += (w2 * 0.6 - w1 * 0.4) * sway_strength;
}

void fragment() {
	vec4 tex = texture(leaf_tex, UV);
	if (tex.a < alpha_scissor) {
		discard;
	}
	vec3 col = tex.rgb * biome_tint;
	col *= mix(1.0, 0.80, rain_factor);
	ALBEDO = col;
	ROUGHNESS = mix(0.84, 0.36, rain_factor);
	SPECULAR = mix(0.10, 0.38, rain_factor);
	// Complementary foliage subsurface translucency
	BACKLIGHT = col * 0.48 * (1.0 - night_factor * 0.75);
}
