shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, ambient_light_disabled;   // its reflection is worked out below

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform vec3 shallow_color : source_color = vec3(0.27, 0.31, 0.21);
uniform vec3 deep_color : source_color = vec3(0.055, 0.125, 0.125);
uniform vec3 foam_color : source_color = vec3(0.84, 0.90, 0.87);
uniform vec3 sky_horizon : source_color = vec3(0.82, 0.88, 0.84);
uniform vec3 sky_top : source_color = vec3(0.28, 0.54, 0.76);
uniform float wind_chop : hint_range(0.0, 2.0) = 0.35;
uniform vec2 wind_dir = vec2(0.8, 0.6);

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Fast dual-layer procedural ripple height & analytical XZ derivatives (zero texture fetches)
vec3 wave_sample(vec2 p, float t, float chop) {
	float h = 0.0;
	vec2 g = vec2(0.0);

	vec2 d1 = vec2(0.82, 0.57);
	float ph1 = dot(p, d1) * 0.55 + t * 1.15;
	float a1 = 0.055 * (0.7 + chop * 0.7);
	h += sin(ph1) * a1;
	g += d1 * cos(ph1) * a1 * 0.55;

	vec2 d2 = vec2(-0.46, 0.89);
	float ph2 = dot(p, d2) * 0.92 - t * 1.48;
	float a2 = 0.038 * (0.7 + chop * 0.8);
	h += sin(ph2) * a2;
	g += d2 * cos(ph2) * a2 * 0.92;

	vec2 d3 = vec2(0.34, -0.94);
	float ph3 = dot(p, d3) * 2.15 + t * 2.35;
	float a3 = 0.020 * (0.65 + chop * 0.9);
	h += sin(ph3) * a3;
	g += d3 * cos(ph3) * a3 * 2.15;

	vec2 d4 = vec2(-0.91, -0.41);
	float ph4 = dot(p, d4) * 3.85 - t * 3.10;
	float a4 = 0.011 * (0.6 + chop);
	h += sin(ph4) * a4;
	g += d4 * cos(ph4) * a4 * 3.85;

	return vec3(h, g.x, g.y);
}

void fragment() {
	float t = TIME;
	vec2 drift = wind_dir * t * (0.18 + wind_chop * 0.25);
	vec3 w1 = wave_sample(world_pos.xz + drift, t, wind_chop);
	vec3 w2 = wave_sample(world_pos.xz * 1.65 - drift * 0.75 + vec2(17.3, -9.1), t * 1.18, wind_chop);

	float dist = length(CAMERA_POSITION_WORLD - world_pos);
	float detail_fade = 1.0 - smoothstep(45.0, 220.0, dist);
	// the breeze touches it in patches: glassy here, ruffled there
	float ruffle = mix(0.18, 1.0, smoothstep(0.35, 0.75, vnoise(world_pos.xz * 0.085 + drift * 0.12) + (wind_chop - 0.5) * 0.35));
	vec2 grad = (w1.yz * 0.45 + w2.yz * 0.65) * ruffle * detail_fade;
	grad += (vec2(vnoise(world_pos.xz * 2.7 + drift * 2.0), vnoise(world_pos.zx * 2.7 - drift * 2.0 + 9.0)) - 0.5) * 0.07 * ruffle * detail_fade;

	vec3 world_norm = normalize(vec3(-grad.x * 1.15, 1.0, -grad.y * 1.15));
	if (!FRONT_FACING) {
		world_norm = -world_norm;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(world_norm, 0.0)).xyz);

	// Looking UP through the waterline from underneath (when submerged/drowning)
	if (!FRONT_FACING) {
		float ndv_u = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float shimmer = clamp((w1.x + w2.x) * 6.0 + 0.5, 0.0, 1.0);
		vec3 under_col = mix(deep_color * 1.2, sky_horizon * vec3(0.55, 0.80, 0.78), 0.35 + 0.45 * pow(ndv_u, 1.5));
		ALBEDO = under_col;
		ROUGHNESS = 0.14;
		SPECULAR = 0.25;
		EMISSION = sky_horizon * vec3(0.28, 0.44, 0.42) * (0.45 + 0.45 * ndv_u + 0.20 * shimmer);
		ALPHA = clamp(0.62 + 0.24 * (1.0 - ndv_u), 0.55, 0.88);
	} else {
		// True vertical depth from scene depth buffer (Godot 4 Forward+ reverse-Z safe with fallback)
		float depth_raw = texture(depth_tex, SCREEN_UV).r;
		float vert_depth = 2.6;
		if (depth_raw > 0.00001 && depth_raw < 0.99999) {
			vec4 clip = vec4(SCREEN_UV * 2.0 - 1.0, depth_raw, 1.0);
			vec4 vpos = INV_PROJECTION_MATRIX * clip;
			float safe_w = abs(vpos.w) < 0.00001 ? 0.00001 : vpos.w;
			vpos.xyz /= safe_w;
			vec3 floor_world = (INV_VIEW_MATRIX * vec4(vpos.xyz, 1.0)).xyz;
			vert_depth = max(0.0, world_pos.y - floor_world.y);
		}

		float depth_t = 1.0 - exp(-vert_depth * 0.72);
		vec3 base_col = mix(shallow_color, deep_color, depth_t);

		// Fresnel sky/horizon reflection
		float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fresnel = 0.03 + 0.97 * pow(1.0 - ndv, 3.6);
		vec3 refl_col = mix(sky_top, sky_horizon, clamp(0.15 + fresnel * 0.75, 0.0, 1.0));
		// what stands on the far bank lies upside down in it
		vec3 ray = reflect(normalize(world_pos - CAMERA_POSITION_WORLD), world_norm);
		float way = atan(ray.z, ray.x);
		float bank = 0.17 + 0.20 * vnoise(vec2(way * 9.0, 3.0)) + 0.09 * vnoise(vec2(way * 31.0, 8.0));
		float trees = (1.0 - smoothstep(bank * 0.72, bank * 1.15, ray.y)) * (1.0 - smoothstep(1.6, 3.2, vert_depth));
		refl_col = mix(refl_col, sky_horizon * vec3(0.30, 0.36, 0.24), trees * 0.9);

		// Organic lacy shoreline foam
		float wave_crest = clamp((w1.x + w2.x) * 8.5 + 0.5, 0.0, 1.0);
		// broken, drifting scum at the very edge, not a white line
		float lace = sin(world_pos.x * 5.1 + sin(world_pos.z * 3.7 + t * 0.5) * 1.6) * sin(world_pos.z * 4.3 + sin(world_pos.x * 2.9 - t * 0.4) * 1.9);
		float shore_band = 1.0 - smoothstep(0.0, 0.07 + wave_crest * 0.07, vert_depth);
		float foam = shore_band * smoothstep(0.05, 0.75, lace * 0.5 + 0.35 + wave_crest * 0.25) * (0.10 + 0.55 * smoothstep(0.5, 1.3, wind_chop));
		foam *= (1.0 - smoothstep(85.0, 175.0, dist));

		ALBEDO = mix(base_col * (1.0 - fresnel), foam_color, foam * 0.7);
		ROUGHNESS = mix(0.05 + wind_chop * 0.07, 0.68, foam);
		SPECULAR = mix(0.30, 0.20, foam);
		EMISSION = (refl_col * fresnel * 0.80 + base_col * sky_horizon * 0.35) * (1.0 - foam);
		ALPHA = clamp(mix(0.52, 0.97, depth_t) + fresnel * 0.26 + foam * 0.4, 0.0, 0.98) * smoothstep(0.0, 0.10, vert_depth + (vnoise(world_pos.xz * 3.1) - 0.5) * 0.05);
	}
}
