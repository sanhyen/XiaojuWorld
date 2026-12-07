shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D tex_gravel : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_sand : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_mossy : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_grass_top : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D tex_stone : source_color, filter_nearest_mipmap, repeat_enable;

uniform float tex_scale = 1.0;
uniform float night_factor = 0.0;
uniform float rain_factor = 0.0;
uniform float sunset_factor = 0.0;

varying vec3 v_wpos;
varying vec3 v_wnrm;
varying float v_depth;
varying float v_bank;

vec2 box_uv(vec3 p, vec3 n, float sc) {
	vec3 an = abs(n);
	if (an.y >= an.x && an.y >= an.z) {
		return p.xz * sc;
	}
	if (an.x >= an.z) {
		return vec2(p.z, -p.y) * sc;
	}
	return vec2(p.x, -p.y) * sc;
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// ShallowRiverBed uses CW indices -> base vertex normals point inward; start inverted
	v_wnrm = -normalize((MODEL_NORMAL_MATRIX * NORMAL));
	// ShallowRivers stores COLOR.r = depth ratio, COLOR.g = normalized bank distance [0..1]
	v_depth = clamp(COLOR.r, 0.0, 1.0);
	v_bank = clamp(COLOR.g, 0.0, 1.0);
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	// Guarantee front-half-space normal on all CW/CCW riverbed & steep bank triangles
	if (dot(NORMAL, VIEW) < 0.0) {
		NORMAL = -NORMAL;
	}
	if (length(NORMAL) < 0.001) {
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	} else {
		NORMAL = normalize(NORMAL);
	}

	vec3 wn = normalize(v_wnrm);
	if (wn.y < -0.25) {
		wn = -wn;
	}
	vec2 uv = box_uv(v_wpos, wn, tex_scale);
	// Organic multi-octave noise (zero periodic polka dots!)
	float org = vnoise(v_wpos.xz * 0.22) * 0.65 + vnoise(v_wpos.xz * 0.55) * 0.35;
	float topness = clamp(wn.y, 0.0, 1.0);

	vec3 col;
	float wet = clamp(v_depth * 2.5 + (1.0 - smoothstep(0.05, 0.24, v_bank)), 0.0, 1.0);

	if (v_depth > 0.04 || v_bank < 0.14) {
		// Submerged riverbed: crisp gravel + sandbars + organic mossy river cobbles
		vec3 grav = texture(tex_gravel, uv).rgb * vec3(0.92, 0.90, 0.85);
		vec3 snd = texture(tex_sand, uv).rgb * vec3(0.96, 0.90, 0.74);
		col = mix(grav, snd, smoothstep(0.02, 0.14, v_bank) * 0.55 + org * 0.25);
		if (org > 0.66) {
			vec3 msy = texture(tex_mossy, uv).rgb * vec3(0.84, 0.90, 0.80);
			col = mix(col, msy, smoothstep(0.66, 0.86, org) * 0.72);
		}
		// Rich wet contrast under clear crystal river water
		col *= mix(0.86, 0.76, wet);
	} else if (v_bank < 0.34) {
		// Natural narrow water-edge sand -> damp earth -> grass transition
		vec3 snd = texture(tex_sand, uv).rgb * vec3(0.96, 0.90, 0.76);
		vec3 drt = texture(tex_dirt, uv).rgb * vec3(0.94, 0.86, 0.74);
		float d_t = smoothstep(0.14, 0.32, v_bank);
		col = mix(snd, drt, d_t);
		if (topness > 0.36 && v_bank > 0.20) {
			vec3 grs = texture(tex_grass_top, v_wpos.xz * tex_scale).rgb * vec3(0.41, 0.68, 0.29) * 1.42;
			col = mix(col, grs, smoothstep(0.20, 0.34, v_bank) * (0.55 + 0.40 * org));
		}
	} else {
		// Upper bank & slopes: lush green grass matching mainland, natural rock/earth on sheer cliffs
		if (topness > 0.26) {
			vec3 grs = texture(tex_grass_top, v_wpos.xz * tex_scale).rgb * vec3(0.41, 0.68, 0.29) * 1.44;
			vec3 drt = texture(tex_dirt, uv).rgb * vec3(0.94, 0.86, 0.74);
			col = mix(drt, grs, smoothstep(0.26, 0.45, topness));
		} else {
			vec3 stn = texture(tex_stone, uv).rgb * vec3(0.88, 0.89, 0.90);
			vec3 drt = texture(tex_dirt, uv).rgb * vec3(0.94, 0.86, 0.74);
			col = mix(stn, drt, smoothstep(0.14, 0.26, topness) * 0.55 + org * 0.20);
		}
	}

	float damp = max(wet, rain_factor);
	ALBEDO = col * mix(1.0, 0.84, rain_factor * 0.5);
	ROUGHNESS = mix(0.90, 0.52, damp * 0.65);
	SPECULAR = 0.0;
}
