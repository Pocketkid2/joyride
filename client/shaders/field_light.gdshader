shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;
// The lights of an airfield: quads that always face the camera, and that one sees from miles
// away because they never get smaller than a few dots of the picture. INSTANCE_CUSTOM is the
// kind, see Island.L_WHITE and those after it, and a number of its own.

global uniform float night;

varying flat vec3 tint;

const vec3 COLOURS[5] = vec3[](vec3(1.0, 0.92, 0.74), vec3(0.16, 0.3, 1.0), vec3(0.12, 1.0, 0.42), vec3(1.0, 0.12, 0.07), vec3(1.0, 0.62, 0.18));

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float far = length(seen);
	float dot_size = far * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // of one pixel, in metres there; some renderers draw upside down
	int kind = int(INSTANCE_CUSTOM.x + 0.5);
	float on = smoothstep(0.12, 0.45, night);
	float size = 0.5;
	if (kind == 5) { // the beacon turns: white, green, white, green
		float turn = TIME * 1.5;
		float beat = pow(max(sin(turn), 0.0), 24.0);
		tint = mix(COLOURS[2], vec3(1.0), step(0.5, fract(turn / 12.5663))) * beat * 2.5;
		size = 1.3;
	} else if (kind == 7) { // white from above and red from below, each at an angle of its own
		float angle = degrees(asin(clamp((CAMERA_POSITION_WORLD.y - at.y) / max(far, 1.0), -1.0, 1.0)));
		tint = mix(COLOURS[3], vec3(1.0, 0.96, 0.9), smoothstep(-0.03, 0.03, angle - 3.5 + 0.333 * INSTANCE_CUSTOM.y)) * 1.6;
		on = max(on, 0.55);
		size = 0.45;
	} else {
		tint = COLOURS[min(kind, 4)] * 2.2;
	}
	float least = dot_size * (kind == 5 ? 6.0 : 3.6);
	tint *= on * exp(-far / 9000.0) * mix(1.0, 0.8, smoothstep(size, size * 8.0, least));
	size = max(size, least);
	// As large as before but a little nearer, or the ground swallows half of it and, from far
	// away, all of it.
	float nearer = 1.0 - max(0.03, 0.5 / max(far, 1.0));
	POSITION = on > 0.01 ? PROJECTION_MATRIX * vec4((seen + vec3(VERTEX.xy * size * 2.0, 0.0)) * nearer, 1.0) : vec4(0.0, 0.0, 2.0, 1.0);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = tint * (pow(max(1.0 - d, 0.0), 2.6) * 0.8 + smoothstep(0.42, 0.16, d));
}
