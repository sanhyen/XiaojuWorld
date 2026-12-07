shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_opaque;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform vec4 base_color : source_color = vec4(0.36, 0.84, 0.94, 0.72);
uniform vec4 foam_color : source_color = vec4(0.90, 0.98, 1.0, 0.92);
uniform float flow_speed = 1.65;

void fragment() {
	float t = TIME * flow_speed;
	float s1 = sin(UV.x * 26.0 + sin(UV.y * 8.0 - t * 1.3) * 1.4) * 0.5 + 0.5;
	float s2 = sin(UV.x * 48.0 - UV.y * 14.0 + t * 2.4) * 0.5 + 0.5;
	float cascade = pow(clamp(sin(UV.y * 16.0 - t * 3.1) * 0.5 + 0.5, 0.0, 1.0), 2.2);
	float edge_fade = sin(clamp(UV.x, 0.0, 1.0) * 3.14159265);
	float foam = clamp(s1 * 0.42 + s2 * 0.28 + cascade * 0.45, 0.0, 1.0);
	float crest = smoothstep(0.0, 0.14, UV.y) * smoothstep(1.0, 0.85, UV.y);
	vec3 col = mix(base_color.rgb, foam_color.rgb, foam * 0.72);
	vec3 night_glow = mix(vec3(0.22, 0.72, 0.90), vec3(0.70, 0.96, 1.0), foam);
	ALBEDO = mix(col, night_glow, night_factor * 0.35);
	ALPHA = clamp((base_color.a + foam * 0.20) * (0.45 + 0.55 * edge_fade) * (0.35 + 0.65 * crest), 0.18, 0.92);
	ROUGHNESS = 0.14;
	SPECULAR = 0.65;
	EMISSION = mix(vec3(0.08, 0.24, 0.30), night_glow * 0.75, night_factor) * (0.35 + 0.65 * foam);
}
