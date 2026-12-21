shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec2 wind_vec = vec2(0.8, 0.4);
uniform vec3 rain_color : source_color = vec3(0.76, 0.84, 0.89);

varying float v_fade;

void vertex() {
	// Each MultiMesh instance has identity basis and a seed position in MODEL_MATRIX[3].xyz
	vec3 inst_pos = MODEL_MATRIX[3].xyz;
	float seed = fract(sin(dot(inst_pos.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float fall_speed = 22.0 + seed * 10.0;

	vec3 p = inst_pos;
	p.y -= TIME * fall_speed;
	p.xz += wind_vec * (TIME * 5.5);

	vec3 box = vec3(32.0, 18.0, 32.0);
	vec3 rel = mod(p - CAMERA_POSITION_WORLD + box * 0.5, box) - box * 0.5;
	vec3 world_base = CAMERA_POSITION_WORLD + rel;

	vec3 to_cam = CAMERA_POSITION_WORLD - world_base;
	float hdist = length(to_cam.xz);
	vec3 side = hdist > 0.001 ? normalize(vec3(-to_cam.z, 0.0, to_cam.x)) : vec3(1.0, 0.0, 0.0);
	vec3 streak_up = normalize(vec3(-wind_vec.x * 0.26, 1.0, -wind_vec.y * 0.26));

	float len_scale = 0.75 + 0.55 * rain_intensity + seed * 0.35;
	vec3 world_v = world_base + side * VERTEX.x + streak_up * (VERTEX.y * len_scale);

	// Since MODEL_MATRIX is pure translation by inst_pos, subtracting inst_pos puts world_v into local space
	VERTEX = world_v - inst_pos;

	float dist = length(to_cam);
	v_fade = smoothstep(0.65, 2.2, dist) * (1.0 - smoothstep(10.0, 16.0, hdist));
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	// Brighter leading tip (bottom, UV.y=1), softly tapering tail upward (UV.y=0)
	float along = smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.82, UV.y);
	ALBEDO = rain_color;
	ALPHA = clamp(across * along * rain_intensity * 0.52 * v_fade, 0.0, 0.72);
}
