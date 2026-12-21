shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.85;

varying vec3 world_pos;
varying vec3 world_norm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

vec3 srgb_to_linear(vec3 c) {
	c = clamp(c, 0.0, 1.0);
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 base = srgb_to_linear(COLOR.rgb);
	float dist = length(CAMERA_POSITION_WORLD - world_pos);
	float micro_fade = 1.0 - smoothstep(4.0, 14.0, dist);
	float mid_fade = 1.0 - smoothstep(26.0, 95.0, dist);

	vec2 p = world_pos.xz;
	// Rotated octaves eliminate axis-aligned grid artifacts while staying fast on integrated GPUs
	const mat2 ROT1 = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	const mat2 ROT2 = mat2(vec2(-0.54, 0.84), vec2(-0.84, -0.54));
	float n_macro = vnoise(p * 0.17);
	float n_mid = vnoise(ROT1 * p * 0.92 + vec2(17.3, 9.1));
	float n_micro = micro_fade > 0.01 ? vnoise(ROT2 * p * 5.2 + vec2(3.7, 21.4)) : 0.5;

	float slope = clamp(1.0 - world_norm.y, 0.0, 1.0);
	float shade = 1.0
		+ (n_macro - 0.5) * 0.15
		+ (n_mid - 0.5) * 0.12 * mid_fade
		+ (n_micro - 0.5) * 0.16 * micro_fade;

	vec3 col = base * shade;

	// Subtle mossy micro-patches on flatter earth, rocky grit on steeper banks
	vec3 moss_tint = vec3(0.11, 0.17, 0.06);
	float moss_mask = smoothstep(0.54, 0.80, n_macro * 0.62 + n_mid * 0.38) * (1.0 - smoothstep(0.15, 0.45, slope)) * smoothstep(0.35, 1.8, world_pos.y);
	col = mix(col, mix(col, moss_tint, 0.30), moss_mask * detail_strength);

	vec3 rock_tint = vec3(0.17, 0.15, 0.12) * (0.88 + 0.24 * n_mid);
	col = mix(col, rock_tint, smoothstep(0.28, 0.62, slope) * 0.55);

	// Fast 2-tap close-range micro-normal perturbation (crisp at hatchling eye height)
	if (micro_fade > 0.02 && detail_strength > 0.01) {
		float eps = 0.09;
		vec2 pm = ROT2 * p * 5.2 + vec2(3.7, 21.4);
		float hx = vnoise(pm + vec2(eps * 5.2, 0.0));
		float hz = vnoise(pm + vec2(0.0, eps * 5.2));
		vec2 grad = vec2(hx - n_micro, hz - n_micro) / eps;
		float bump = 0.09 * micro_fade * detail_strength;
		vec3 perturbed = normalize(world_norm + vec3(-grad.x * bump, 0.0, -grad.y * bump));
		NORMAL = normalize((VIEW_MATRIX * vec4(perturbed, 0.0)).xyz);
	}

	// Shoreline moisture band (y < 0.38) + rainfall wetness sheen
	float shore_wet = 1.0 - smoothstep(0.02, 0.38, world_pos.y);
	float rain_wet = wetness * 0.85 * smoothstep(-0.1, 0.35, world_norm.y) * (0.74 + 0.26 * n_macro);
	float wet = clamp(max(shore_wet, rain_wet), 0.0, 1.0);

	col *= mix(1.0, 0.56, wet);

	ALBEDO = col;
	ROUGHNESS = mix(0.93 - n_micro * 0.06 * micro_fade, 0.22 + (1.0 - n_mid) * 0.12, wet);
	SPECULAR = mix(0.32, 0.68, wet);
	METALLIC = 0.0;
}
