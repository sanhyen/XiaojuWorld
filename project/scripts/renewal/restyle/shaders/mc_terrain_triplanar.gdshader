shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D grass_top_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D grass_side_overlay_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D coarse_dirt_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D gravel_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D stone_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D andesite_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D cobble_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D deepslate_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D ore_coal_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D ore_iron_tex : source_color, filter_nearest_mipmap, repeat_enable;

uniform vec3 biome_grass_tint : source_color = vec3(0.46, 0.74, 0.30);
uniform float block_scale = 1.0;
uniform float rain_factor = 0.0;
uniform float night_factor = 0.0;
uniform bool use_vertex_masks = true;
uniform float sea_sand_y = 1.3;

varying vec3 wp;
varying vec3 wn;
varying vec4 vcol;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

vec2 box_uv(vec3 p, vec3 n) {
	vec3 an = abs(n);
	if (an.y >= an.x && an.y >= an.z) {
		return p.xz;
	} else if (an.x >= an.z) {
		return vec2(p.z, -p.y);
	} else {
		return vec2(p.x, -p.y);
	}
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vcol = COLOR;
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 bp = wp * block_scale;
	vec2 uv = box_uv(bp, n);

	// Snap integer cell carefully slightly inside face to prevent z-plane boundary flicker
	vec3 cell = floor(bp - n * 0.04);
	float r_cell = hash31(cell);
	float r_block = hash31(cell + vec3(19.3, 7.1, 41.7));

	bool is_top = n.y > 0.68;
	bool is_bottom = n.y < -0.68;

	// Vertex masks from Blender derive build: R=grass_top, G=grass_side_rim, B=sand_or_bed, A=dirt_belt
	float m_grass = use_vertex_masks ? vcol.r : (is_top && wp.y > sea_sand_y + 1.0 ? 1.0 : 0.0);
	float m_rim = use_vertex_masks ? vcol.g : 0.0;
	float m_sand = use_vertex_masks ? vcol.b : (wp.y <= sea_sand_y ? 1.0 : 0.0);
	float m_dirt = use_vertex_masks ? vcol.a : 0.0;

	vec3 col = texture(stone_tex, uv).rgb;

	if (is_bottom) {
		col = mix(texture(stone_tex, uv).rgb, texture(andesite_tex, uv).rgb, step(0.55, r_cell));
	} else if (m_sand > 0.55) {
		col = texture(sand_tex, uv).rgb * (0.96 + 0.08 * r_block);
	} else if (is_top && m_grass > 0.45) {
		vec3 g_gray = texture(grass_top_tex, uv).rgb;
		col = g_gray * biome_grass_tint * (0.94 + 0.12 * r_block);
	} else if (!is_top && m_rim > 0.45) {
		vec3 dirt_base = texture(dirt_tex, uv).rgb;
		vec2 rim_uv = vec2(uv.x, clamp(UV.y * 1.25, 0.0, 0.99));
		vec4 over = texture(grass_side_overlay_tex, rim_uv);
		vec3 over_tinted = over.rgb * biome_grass_tint * (0.95 + 0.10 * r_block);
		col = mix(dirt_base, over_tinted, step(0.4, over.a));
	} else if (m_dirt > 0.45) {
		col = mix(texture(dirt_tex, uv).rgb, texture(coarse_dirt_tex, uv).rgb, step(0.76, r_cell));
	} else {
		// Natural rock cliff strata: crisp stone + andesite + gentle cobble seams + basal deepslate + <2% ores
		float low_bias = clamp((8.0 - wp.y) / 10.0, 0.0, 1.0);
		float band = hash31(vec3(floor(wp.y * 0.4), floor(wp.x * 0.12), floor(wp.z * 0.12)));
		if (low_bias > 0.45 && band < 0.35) {
			col = texture(deepslate_tex, uv).rgb;
		} else if (r_cell < 0.012 && wp.y > 6.0) {
			col = texture(ore_coal_tex, uv).rgb;
		} else if (r_cell >= 0.012 && r_cell < 0.020 && wp.y > 6.0) {
			col = texture(ore_iron_tex, uv).rgb;
		} else if (band > 0.72 || r_cell < 0.24) {
			col = texture(andesite_tex, uv).rgb * (0.96 + 0.08 * r_block);
		} else if (r_cell < 0.32) {
			// Soften cobblestone mortar contrast slightly so distant cliffs stay readable
			col = mix(texture(stone_tex, uv).rgb, texture(cobble_tex, uv).rgb, 0.55);
		} else {
			col = texture(stone_tex, uv).rgb * (0.95 + 0.10 * r_block);
		}
	}

	// Complementary rain wetness sheen
	float wet_puddle = is_top ? smoothstep(0.45, 0.78, r_block) : 0.3;
	col *= mix(1.0, 0.74, rain_factor);
	ALBEDO = col;
	ROUGHNESS = mix(is_top ? 0.92 : 0.88, mix(0.36, 0.14, wet_puddle), rain_factor);
	SPECULAR = mix(0.14, 0.58, rain_factor);
	METALLIC = 0.0;
}
