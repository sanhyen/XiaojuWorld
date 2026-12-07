uniform sampler2D cape_coverage : filter_nearest, repeat_disable;
uniform sampler2D cape_stone : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 cape_rect = vec4(0.0);
uniform vec2 cape_height = vec2(-4.0, 24.0);
uniform vec4 pool_cut = vec4(0.0);
uniform float pool_water_y = 0.0;

bool inside_pool_paving_cut(vec3 position) {
	return pool_cut.z > 0.0 && position.y > pool_water_y - 0.40 && position.y < pool_water_y + 2.0
		&& all(lessThan(abs(position.xz - pool_cut.xy), pool_cut.zw));
}

bool within_cape(vec2 position) {
	return cape_rect.z > 0.0 && all(greaterThanEqual(position, cape_rect.xy))
		&& all(lessThan(position, cape_rect.xy + cape_rect.zw));
}

bool has_cape_paving(vec3 position) {
	if (!within_cape(position.xz)) {
		return false;
	}
	vec4 sample_info = texture(cape_coverage, (position.xz - cape_rect.xy) / cape_rect.zw);
	float road_y = cape_height.x + cape_height.y * sample_info.r;
	return sample_info.a > 0.5 && abs(position.y - road_y) < 1.15;
}

vec3 cape_paving_color(vec2 position) {
	return texture(cape_stone, position * 0.92).rgb * vec3(0.75, 0.77, 0.78);
}
