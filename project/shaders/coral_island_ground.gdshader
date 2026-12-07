shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform sampler2D sand_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform bool use_textures = false;

varying vec3 world_point;
varying vec3 world_norm;

float field(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 d = vec4(dot(cell, vec2(127.1, 311.7)));
	d += vec4(0.0, 127.1, 311.7, 438.8);
	vec4 h = fract(sin(d) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_point.xz;
	vec2 uv_tile = p * 0.42;
	float broad = field(p * 0.11);
	float mid_noise = field(p * 0.55);
	float grain = field(p * 4.2);
	float h = world_point.y;
	float slope = clamp(1.0 - abs(world_norm.y), 0.0, 1.0);

	// Shore & elevation zones (SEA_Y = -2.40):
	// wet_reef (-3.6..-2.05) -> wet/dry coral sand (-2.05..0.55) -> coastal grass (0.45..2.2)
	float above_reef = smoothstep(-2.65, -2.02, h);
	float dry_sand = smoothstep(-2.22, -1.75, h);
	float grass_h = smoothstep(0.62, 1.12, h + (broad - 0.50) * 0.42 - slope * 0.90);

	vec3 reef_col = mix(vec3(0.24, 0.42, 0.39), vec3(0.38, 0.50, 0.40), broad);
	vec3 sand_wet = mix(vec3(0.73, 0.64, 0.46), vec3(0.84, 0.76, 0.57), mid_noise);
	vec3 sand_dry = mix(vec3(0.94, 0.87, 0.69), vec3(0.99, 0.93, 0.78), broad * 0.7 + mid_noise * 0.3);
	vec3 lawn_col = mix(vec3(0.24, 0.46, 0.19), vec3(0.41, 0.58, 0.25), broad * 0.75 + mid_noise * 0.25);

	if (use_textures) {
		vec3 st = texture(sand_tex, uv_tile).rgb;
		vec3 gt = texture(grass_tex, uv_tile).rgb;
		sand_wet *= mix(vec3(0.90), st * 1.15, 0.52);
		sand_dry *= mix(vec3(0.92), st * 1.16, 0.55);
		lawn_col *= mix(vec3(0.88), gt * 1.24, 0.55);
	}

	vec3 base_sand = mix(sand_wet, sand_dry, dry_sand);
	vec3 shore_col = mix(reef_col, base_sand, above_reef);
	// Soft pebble/rock accent on steep coastal rocky headlands
	vec3 rock_accent = mix(vec3(0.48, 0.47, 0.43), vec3(0.62, 0.58, 0.51), mid_noise);
	float rock_w = smoothstep(0.20, 0.45, slope) * smoothstep(-2.25, -1.10, h);
	vec3 ground_col = mix(shore_col, lawn_col, grass_h);
	ground_col = mix(ground_col, rock_accent, rock_w * 0.55);

	ALBEDO = ground_col * mix(0.94, 1.05, grain);
	ROUGHNESS = mix(mix(0.72, 0.86, dry_sand), 0.93, grass_h);
	SPECULAR = mix(0.26, 0.16, grass_h);
}
