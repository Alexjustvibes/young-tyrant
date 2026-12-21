shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float wind_strength : hint_range(0.0, 2.5) = 0.38;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.42;
uniform vec3 sun_tint : source_color = vec3(0.76, 0.92, 0.40);
uniform float translucency : hint_range(0.0, 1.0) = 0.36;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying float v_height;

void vertex() {
	float h_mask = clamp(VERTEX.y, 0.0, 1.0);
	v_height = h_mask;

	vec3 world_origin = MODEL_MATRIX[3].xyz;
	float phase = world_origin.x * 0.37 + world_origin.z * 0.29;
	float gust = sin(TIME * (1.35 + wind_strength * 0.95) + phase) * 0.65
		+ sin(TIME * (3.1 + wind_strength * 1.9) + phase * 2.1 + VERTEX.x * 3.5) * 0.35;

	vec3 wdir = normalize(vec3(wind_dir.x, 0.0, wind_dir.y));
	vec3 ax = MODEL_MATRIX[0].xyz;
	vec3 az = MODEL_MATRIX[2].xyz;
	float lx = length(ax);
	float lz = length(az);
	vec2 ldir = vec2(
		lx > 0.0001 ? dot(wdir, ax / lx) : 1.0,
		lz > 0.0001 ? dot(wdir, az / lz) : 0.0
	);

	float bend = (gust * 0.72 + 0.28 * wind_strength) * h_mask * h_mask * (0.04 + 0.14 * wind_strength);
	VERTEX.x += ldir.x * bend;
	VERTEX.z += ldir.y * bend;
	VERTEX.y -= clamp(abs(bend) * 0.32, 0.0, 0.16);
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;

	// Grounding root AO + gentle sunlit tip lift
	float root_ao = mix(0.66, 1.10, v_height);
	vec3 col = tex.rgb * COLOR.rgb * root_ao;
	col *= mix(1.0, 0.80, wetness);

	ALBEDO = col;
	ROUGHNESS = mix(0.84, 0.34, wetness);
	SPECULAR = mix(0.28, 0.55, wetness);
	BACKLIGHT = sun_tint * col * translucency * (0.35 + 0.65 * v_height);
}
