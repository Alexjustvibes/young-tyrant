shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// The ground: five painted layers, mixed by what kind of country it is and by which stands higher where they meet.
uniform sampler2D litter : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D green : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.85;
uniform float dapple_strength : hint_range(0.0, 1.0) = 0.32;

varying vec3 world_pos;
varying vec3 world_norm;
varying vec4 kinds;      // litter, green, mud, sand; stone is what is left

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	kinds = CUSTOM0;
}

// One layer. Far off a second, larger and turned copy hides the repeats.
vec4 layer(sampler2D t, vec2 p, float size, vec2 dx, vec2 dy, float far) {
	vec4 a = textureGrad(t, p / size, dx / size, dy / size);
	if (far > 0.0) {
		const mat2 R = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
		float k = 1.0 / (size * 4.3);
		a = mix(a, textureGrad(t, R * p * k + 0.37, R * dx * k, R * dy * k), far);
	}
	return a;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 dx = dFdx(p), dy = dFdy(p);
	float dist = length(CAMERA_POSITION_WORLD - world_pos);
	float big = vnoise(p * 0.11);
	float mid = vnoise(p * 0.63 + 7.0);
	float ragged = (vnoise(p * 1.9) - 0.5) * 0.30 + (mid - 0.5) * 0.45;

	float steep = smoothstep(0.24, 0.52, 1.0 - world_norm.y + ragged * 0.12);
	vec4 w = max(kinds + kinds * (1.0 - kinds) * ragged * vec4(3.0, -3.0, 2.0, -2.0), 0.0);
	// patches: moss creeps over litter, bare earth shows through green
	float patchy = smoothstep(0.50, 0.78, big * 0.6 + mid * 0.4);
	float t = w.x * patchy * 0.75;
	w.x -= t; w.y += t;
	t = w.y * smoothstep(0.62, 0.80, 1.0 - big * 0.55 - mid * 0.35) * 0.55 * (1.0 - kinds.x);
	w.y -= t; w.x += t;
	// the water's edge is mud
	float shore = 1.0 - smoothstep(0.10, 0.62, world_pos.y + ragged * 0.35);
	w = mix(w, vec4(0.0, 0.0, 1.0 - kinds.w, kinds.w), shore);
	float s5 = max(0.0, 1.0 - dot(w, vec4(1.0))) + steep;
	w *= 1.0 - steep;

	float far = smoothstep(5.0, 26.0, dist) * 0.62;
	vec4 cs[5];
	float ws[5] = { w.x, w.y, w.z, w.w, s5 };
	cs[0] = w.x > 0.02 ? layer(litter, p, 2.4, dx, dy, far) : vec4(0.0);
	cs[1] = w.y > 0.02 ? layer(green, p + 0.5, 2.1, dx, dy, far) : vec4(0.0);
	cs[2] = w.z > 0.02 ? layer(mud, p, 3.4, dx, dy, far) : vec4(0.0);
	cs[3] = w.w > 0.02 ? layer(sand, p, 3.0, dx, dy, far) : vec4(0.0);
	cs[4] = s5 > 0.02 ? layer(stone, steep > 0.5 ? world_pos.xy * 0.7 + p * 0.5 : p, 4.2, dx, dy, far) : vec4(0.0);
	float top = 0.0;
	for (int i = 0; i < 5; i++) if (ws[i] > 0.02) top = max(top, ws[i] + cs[i].a * 0.55);
	vec4 sum = vec4(0.0);
	float all = 0.0;
	for (int i = 0; i < 5; i++) if (ws[i] > 0.02) {
		float k = max(0.0, ws[i] + cs[i].a * 0.55 - top + 0.22);
		sum += cs[i] * k;
		all += k;
	}
	sum /= max(all, 0.001);
	vec3 col = sum.rgb * COLOR.rgb * (0.86 + 0.16 * big + 0.14 * mid);

	float near = (1.0 - smoothstep(6.0, 15.0, dist)) * detail_strength;
	if (near > 0.01) {                                    // the height, turned into slopes
		float h = sum.a * 0.030 * near;
		vec3 vx = dFdx(VERTEX), vy = dFdy(VERTEX);
		vec3 r1 = cross(vy, NORMAL), r2 = cross(NORMAL, vx);
		float det = dot(vx, r1);
		vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
		NORMAL = normalize(max(abs(det), 1e-7) * NORMAL - g);
	}

	float damp = 1.0 - smoothstep(0.02, 0.42, world_pos.y + ragged * 0.12);
	float rain = wetness * 0.85 * (0.74 + 0.26 * big);
	float wet = clamp(max(damp, rain), 0.0, 1.0);
	float pool = wet * smoothstep(0.55, 0.28, sum.a) * 0.78;     // it lies in the low places
	// Subtle dappled conifer canopy light pools on forested / fern floor
	float canopy_mask = clamp(kinds.x + kinds.y * 0.65, 0.0, 1.0) * (1.0 - steep);
	float dap_n = vnoise(p * 0.34 + vec2(TIME * 0.045, TIME * 0.028)) * 0.62 + vnoise(p * 0.92 - vec2(TIME * 0.06, -TIME * 0.04)) * 0.38;
	float dap = mix(1.0 - 0.30 * dapple_strength, 1.0 + 0.14 * dapple_strength, smoothstep(0.36, 0.72, dap_n));
	col *= mix(1.0, dap, canopy_mask * (1.0 - wet * 0.65));
	ALBEDO = col * mix(1.0, 0.50, wet);
	ROUGHNESS = mix(0.92, mix(0.40, 0.10, pool), wet);
	SPECULAR = mix(0.24, 0.62, wet);
}
