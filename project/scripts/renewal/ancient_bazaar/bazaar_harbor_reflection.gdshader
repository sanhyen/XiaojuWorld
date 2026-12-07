shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// 内港水面分离倒影着色器 V6.2：使用柔和 Alpha 混合，在黄昏与星夜深蓝水面上呈现暖金/海日朱水波倒影
// 白天 intensity = 0.0 完全不可见；酒楼与千帆之间严格保留深蓝暗水带

uniform vec4 primary_col : source_color = vec4(0.98, 0.64, 0.24, 1.0);
uniform vec4 accent_col : source_color = vec4(0.82, 0.24, 0.14, 1.0);
uniform float intensity : hint_range(0.0, 2.0) = 0.0;
uniform float has_sun_accent : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	if (intensity <= 0.005) {
		discard;
	}
	vec2 uv = UV;
	float w1 = sin(uv.y * 54.0 + TIME * 1.9 + sin(uv.x * 14.0 + TIME * 0.8) * 1.5);
	float w2 = sin(uv.y * 105.0 - TIME * 1.5 + uv.x * 22.0);
	float ripple = smoothstep(-0.08, 0.62, w1 * 0.65 + w2 * 0.35);

	float fx = sin(clamp(uv.x, 0.0, 1.0) * 3.14159);
	float fy = pow(1.0 - clamp(uv.y, 0.0, 1.0), 0.68) * smoothstep(0.0, 0.07, uv.y);
	float cols = 0.58 + 0.42 * pow(abs(sin(uv.x * 3.14159 * 3.0)), 1.3);

	vec3 col = primary_col.rgb;
	if (has_sun_accent > 0.5) {
		float sun_d = length((uv - vec2(0.50, 0.40)) * vec2(2.4, 1.7));
		float sun_m = 1.0 - smoothstep(0.24, 0.58, sun_d);
		col = mix(col, accent_col.rgb, sun_m * 0.85);
	}

	float alpha = ripple * fx * fy * cols * clamp(intensity, 0.0, 1.2) * 0.72;
	if (alpha < 0.03) {
		discard;
	}
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.82);
}
