shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

uniform vec3 shallow_color : source_color = vec3(0.15, 0.37, 0.33);
uniform vec3 deep_color : source_color = vec3(0.05, 0.16, 0.22);
uniform vec3 foam_color : source_color = vec3(0.84, 0.90, 0.87);
uniform vec3 sky_horizon : source_color = vec3(0.82, 0.88, 0.84);
uniform vec3 sky_top : source_color = vec3(0.28, 0.54, 0.76);
uniform float wind_chop : hint_range(0.0, 2.0) = 0.35;
uniform vec2 wind_dir = vec2(0.8, 0.6);

varying vec3 world_pos;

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
	vec2 grad = (w1.yz + w2.yz * 0.65) * (0.65 + 0.35 * detail_fade);

	vec3 world_norm = normalize(vec3(-grad.x * 2.2, 1.0, -grad.y * 2.2));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_norm, 0.0)).xyz);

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
	float fresnel = pow(1.0 - ndv, 4.0);
	vec3 refl_col = mix(sky_top, sky_horizon, clamp(0.45 + fresnel * 0.55, 0.0, 1.0));
	vec3 water_col = mix(base_col, refl_col, clamp(fresnel * 0.72, 0.0, 0.85));

	// Organic lacy shoreline foam
	float wave_crest = clamp((w1.x + w2.x) * 8.5 + 0.5, 0.0, 1.0);
	float shore_band = 1.0 - smoothstep(0.02, 0.34 + wave_crest * 0.14, vert_depth);
	float foam = smoothstep(0.32, 0.72, shore_band + wave_crest * 0.28) * (1.0 - smoothstep(0.35, 0.55, vert_depth));
	foam *= (1.0 - smoothstep(85.0, 175.0, dist));

	ALBEDO = mix(water_col, foam_color, foam * 0.85);
	ROUGHNESS = mix(0.05 + wind_chop * 0.07, 0.68, foam);
	SPECULAR = mix(0.88, 0.25, foam);
	METALLIC = 0.06;
	EMISSION = refl_col * fresnel * 0.09;
	ALPHA = clamp(mix(0.44, 0.94, depth_t) + fresnel * 0.26 + foam * 0.52, 0.0, 0.97);
}
