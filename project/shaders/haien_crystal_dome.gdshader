shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float sunset_factor : hint_range(0.0, 1.0) = 0.0;
uniform vec4 day_tint : source_color = vec4(0.62, 0.86, 0.94, 0.10);
uniform vec4 night_tint : source_color = vec4(0.32, 0.62, 0.88, 0.18);
uniform vec4 rim_gold : source_color = vec4(0.94, 0.80, 0.52, 1.0);

void fragment() {
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.0);
	float grid_u = smoothstep(0.962, 0.994, abs(sin(UV.x * 20.0)));
	float grid_v = smoothstep(0.962, 0.994, abs(sin(UV.y * 16.0)));
	float lattice = max(grid_u, grid_v);
	float shimmer = 0.5 + 0.5 * sin(UV.x * 10.0 + UV.y * 8.0 + TIME * 0.7);
	vec3 glass_c = mix(day_tint.rgb, night_tint.rgb, night_factor);
	glass_c = mix(glass_c, vec3(0.84, 0.76, 0.68), sunset_factor * 0.22);
	vec3 rib_c = mix(vec3(0.86, 0.90, 0.92), rim_gold.rgb, clamp(sunset_factor * 0.55 + night_factor * 0.65, 0.0, 1.0));
	ALBEDO = mix(glass_c, rib_c, clamp(lattice * 0.80 + fresnel * 0.18, 0.0, 1.0));
	float base_a = mix(day_tint.a, night_tint.a, night_factor);
	ALPHA = clamp(base_a + fresnel * 0.09 + lattice * 0.18, 0.05, 0.34);
	ROUGHNESS = 0.14;
	METALLIC = 0.0;
	SPECULAR = 0.44;
	float night_rib = lattice * (0.30 + 0.15 * shimmer) + fresnel * 0.08;
	EMISSION = mix(vec3(0.38, 0.72, 0.92), rim_gold.rgb, 0.45) * night_rib * night_factor;
}
