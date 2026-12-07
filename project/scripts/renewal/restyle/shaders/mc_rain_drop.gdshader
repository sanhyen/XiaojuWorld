shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never;

uniform sampler2D rain_tex : source_color, filter_nearest, repeat_enable;
uniform float night_factor = 0.0;

void fragment() {
	vec2 uv = vec2(fract(UV.x * 18.0 + UV.y * 0.15), fract(UV.y * 2.8 - TIME * 3.2));
	vec4 r = texture(rain_tex, uv);
	float alpha = r.a * 0.40;
	if (alpha < 0.06) {
		discard;
	}
	vec3 day_c = vec3(0.78, 0.86, 0.94);
	vec3 night_c = vec3(0.30, 0.38, 0.56);
	ALBEDO = mix(day_c, night_c, night_factor);
	ALPHA = alpha;
}
