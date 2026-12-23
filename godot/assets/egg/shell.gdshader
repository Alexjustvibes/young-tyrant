shader_type spatial;
render_mode cull_disabled;
// Eggshell: sand-coloured with dark, brown-edged blotches and fine speckles. Broken pieces use it too.
// UV and UV2.x hold the point on the egg (a direction), UV2.y the side: 0 outside, 1 inside, 2 broken edge.
uniform sampler2D inside : filter_linear_mipmap, repeat_disable;
instance uniform float seed = 0.0;
varying vec3 at;
varying float side;

float h1(vec3 p) { p = fract(p * vec3(.1031, .1030, .0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float noise(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h1(i), h1(i + vec3(1,0,0)), f.x), mix(h1(i + vec3(0,1,0)), h1(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h1(i + vec3(0,0,1)), h1(i + vec3(1,0,1)), f.x), mix(h1(i + vec3(0,1,1)), h1(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return noise(p) * .52 + noise(p * 2.07 + 3.1) * .27 + noise(p * 4.3 + 7.7) * .14 + noise(p * 8.9 + 1.3) * .07; }
// scattered spots of all sizes; the return is 1 in a spot's middle and 0 at its edge
float spots(vec3 p, float many, float size) {
	vec3 b = floor(p - .5);
	float best = 0.0;
	for (int k = 0; k < 8; k++) {
		vec3 c = b + vec3(float(k & 1), float((k >> 1) & 1), float(k >> 2));
		float r = h1(c + 5.5);
		if (r > many) continue;
		vec3 o = c + .3 + .4 * vec3(h1(c + 11.1), h1(c + 23.7), h1(c + 37.9));
		float s = size * (.35 + .65 * h1(c + 51.3));
		best = max(best, 1.0 - distance(p, o) / s);
	}
	return best;
}

void vertex() { at = vec3(UV, UV2.x); side = UV2.y; }

void fragment() {
	vec3 d = normalize(at);
	vec3 p = d + seed * vec3(3.7, 1.9, 5.3);
	float grain = noise(p * 95.0), mott = fbm(p * 3.0);
	vec3 warp = vec3(fbm(p * 5.0), fbm(p * 5.0 + 19.0), fbm(p * 5.0 + 41.0)) - .5;
	if (side < .5) {
		vec3 col = mix(vec3(.660, .500, .295), vec3(.450, .315, .170), clamp(mott * 1.5 - .25, 0.0, 1.0));
		col *= .86 + .28 * grain;
		// great blotches, ragged, with a rusty edge
		float big = spots(p * 2.5 + warp * 1.25, .46, .50) + (fbm(p * 13.0) - .5) * .75;
		float mid = spots(p * 5.5 + warp * 1.0, .20, .38) + (fbm(p * 24.0) - .5) * .55;
		float dots = spots(p * 14.0 + warp * .3, .30, .27);
		float dust = spots(p * 34.0, .30, .25);
		vec3 rust = vec3(.170, .088, .038), dark = vec3(.036, .024, .024);
		col = mix(col, rust, .60 * smoothstep(.05, .40, dust));
		col = mix(col, mix(rust, dark, .45), .85 * smoothstep(.04, .28, dots));
		col = mix(col, rust, .80 * smoothstep(.02, .13, mid));
		col = mix(col, dark * (.8 + .7 * grain), .92 * smoothstep(.16, .30, mid));
		col = mix(col, rust, .80 * smoothstep(.06, .17, big));
		col = mix(col, dark * (.8 + .9 * grain), .95 * smoothstep(.19, .31, big));
		col = mix(col, vec3(.55, .52, .46), .55 * smoothstep(.10, .5, spots(p * 25.0 + 9.0, .13, .24)));   // chalky flecks
		ALBEDO = col;
		ROUGHNESS = .50 + .14 * grain;
		SPECULAR = .42;
	} else if (side < 1.5) {
		// what is left of the membrane, drying on the shell, with the vessels still in it
		vec2 q = vec2(d.z, d.y) / sqrt(max(.02, (1.0 + d.x) * .5));
		float v = texture(inside, vec2(q.x, -q.y) / 3.46 + .5).r;
		vec3 col = mix(vec3(.62, .44, .27), vec3(.50, .27, .13), clamp(mott * 1.6 - .3, 0.0, 1.0)) * (.92 + .14 * grain);
		ALBEDO = mix(col, vec3(.30, .055, .045), v * .62);
		ROUGHNESS = .42;
	} else {
		ALBEDO = vec3(.66, .55, .40) * (.85 + .3 * grain);
		ROUGHNESS = .85;
	}
}
