shader_type spatial;
render_mode cull_disabled, blend_mix;

uniform sampler2D petal_tex : source_color, filter_nearest, repeat_enable;
uniform vec3 tint_color : source_color = vec3(0.86, 0.71, 0.76);
uniform float uv_scale = 0.5;
uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;
uniform float emission_night_boost = 0.18;

varying float petal_fade;
varying float v_seed;

void vertex() {
	float progress = fract(TIME * 0.065 + INSTANCE_CUSTOM.r);
	VERTEX.y -= progress * 6.0;
	VERTEX.x += 0.5 * sin(TIME * 0.8 + INSTANCE_CUSTOM.r * 30.0);
	VERTEX.z += 0.25 * cos(TIME * 0.6 + INSTANCE_CUSTOM.r * 20.0);
	petal_fade = smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.88, 1.0, progress));
	v_seed = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec2 p_uv = UV * uv_scale + vec2(v_seed * 3.7, v_seed * 6.1);
	vec4 tex = texture(petal_tex, p_uv);
	float mask = step(0.32, tex.a);
	vec3 blossom_rgb = mix(tint_color, tex.rgb * vec3(0.92, 0.86, 0.90), mask * 0.82);
	float p_luma = dot(blossom_rgb, vec3(0.2126, 0.7152, 0.0722));
	blossom_rgb = mix(vec3(p_luma), blossom_rgb, 0.82) * 0.94;
	blossom_rgb = mix(blossom_rgb, blossom_rgb * vec3(1.05, 0.92, 0.86), sunset_factor * 0.28);
	blossom_rgb *= mix(1.0, 0.82, rain_factor);
	ALBEDO = blossom_rgb;
	ALPHA = mix(0.68, 0.90, mask) * petal_fade;
	ROUGHNESS = mix(0.82, 0.45, rain_factor);
	float e_lvl = emission_night_boost * max(night_factor, sunset_factor * 0.25);
	if (e_lvl > 0.001) {
		EMISSION = blossom_rgb * e_lvl;
	}
}
