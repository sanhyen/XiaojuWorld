shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// 千帆灯廊曲面绢帆着色器 V6.2（严控发光防止过曝成白墙，突出海日朱 #AA4937 与深色竹肋层次）

uniform vec4 silk_color : source_color = vec4(0.910, 0.835, 0.655, 1.0);     // 素绢 #E8D7AB
uniform vec4 seam_color : source_color = vec4(0.580, 0.360, 0.230, 1.0);     // 浅赭缝边 #A36949
uniform vec4 rib_color : source_color = vec4(0.280, 0.180, 0.120, 1.0);      // 烟栗竹肋
uniform vec4 sun_color : source_color = vec4(0.680, 0.195, 0.125, 1.0);      // 海日朱 #AA4937 (深浓防泛白)
uniform vec4 glow_tint : source_color = vec4(0.98, 0.72, 0.36, 1.0);
uniform float has_sun : hint_range(0.0, 1.0) = 0.0;
uniform float glow_factor : hint_range(0.0, 2.0) = 0.0;
uniform float show_wave : hint_range(-0.5, 1.5) = -0.5;
uniform float sway_amp : hint_range(0.0, 0.20) = 0.14;
uniform float sway_phase = 0.0;
uniform float rib_count = 4.0;

void vertex() {
	float flex = smoothstep(0.05, 1.0, UV.y);
	float wave = sin(TIME * 1.45 + sway_phase + UV.x * 2.2 + UV.y * 1.8);
	VERTEX.z += wave * sway_amp * flex;
	VERTEX.y -= abs(wave) * (sway_amp * 0.35) * flex;
}

void fragment() {
	vec2 uv = UV;
	float weave = 0.95 + 0.05 * sin(uv.x * 90.0) * sin(uv.y * 90.0);
	float thickness = 0.76 + 0.24 * sin(uv.x * 3.14159) * sin(uv.y * 3.14159);

	// Pronounced horizontal bamboo ribs (竹肋) & vertical overlapping silk seams (叠缝)
	float rib_mask = smoothstep(0.080, 0.025, abs(fract(uv.y * rib_count + 0.5) - 0.5));
	float hem_mask = max(smoothstep(0.045, 0.012, uv.y), smoothstep(0.955, 0.988, uv.y));
	float side_hem = max(smoothstep(0.050, 0.014, uv.x), smoothstep(0.950, 0.986, uv.x));
	float vert_seam = smoothstep(0.032, 0.010, abs(fract(uv.x * 3.0) - 0.5));

	vec3 col = silk_color.rgb * weave * mix(0.84, 1.02, thickness);
	float seam_m = clamp(max(hem_mask, max(side_hem, vert_seam * 0.75)), 0.0, 1.0);
	col = mix(col, seam_color.rgb, seam_m * 0.75);

	// Bold Vermilion Sea-Sun disk on Hero Main Sail (unmistakable in day, dusk & night!)
	float sun_mask = 0.0;
	if (has_sun > 0.5) {
		vec2 d = (uv - vec2(0.5, 0.42)) * vec2(1.0, 1.18);
		float r = length(d);
		sun_mask = 1.0 - smoothstep(0.245, 0.270, r);
		col = mix(col, sun_color.rgb, sun_mask * 0.96);
	}

	// Bamboo ribs stay dark across both silk and sun for authentic craft depth!
	col = mix(col, rib_color.rgb, rib_mask * 0.88);

	ALBEDO = col;
	METALLIC = 0.0;
	ROUGHNESS = 0.88;

	// Restrained warm backlit translucency (never clips to white wall; preserves red sea-sun & dark ribs!)
	if (glow_factor > 0.001) {
		float trans = mix(0.62, 1.08, thickness) * (1.0 - rib_mask * 0.82) * (1.0 - seam_m * 0.45);
		float band = 0.0;
		if (show_wave > -0.2 && show_wave < 1.3) {
			band = exp(-pow((1.0 - uv.y - show_wave) * 4.5, 2.0)) * 0.65;
		}
		vec3 silk_emit = glow_tint.rgb * col * 0.74;
		vec3 sun_emit = vec3(0.86, 0.19, 0.10) * 0.96;
		vec3 base_emit = mix(silk_emit, sun_emit, sun_mask * (1.0 - rib_mask * 0.8));
		EMISSION = base_emit * glow_factor * trans * (1.0 + band);
	} else {
		EMISSION = vec3(0.0);
	}
}
