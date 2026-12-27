shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_back;
// Smoke, fire and tracers. UV.x is 1 on a ball of smoke, which has no edge one could see:
// the less of it one looks through, the thinner it is.
instance uniform vec4 colour : source_color = vec4(1.0);

varying vec3 on;

void vertex() {
	on = VERTEX;
}

void fragment() {
	ALBEDO = colour.rgb;
	ALPHA = colour.a;
	if (UV.x > 0.5) {
		vec3 n = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * on);
		float thick = clamp(dot(n, VIEW), 0.0, 1.0);
		float lumps = 0.86 + 0.14 * sin(on.x * 5.0 + sin(on.y * 4.0) * 2.0) * sin(on.z * 6.0 + on.y * 3.0);
		ALPHA *= smoothstep(0.22, 0.95, thick * lumps);
		ALBEDO *= 0.90 + 0.10 * n.y;
	}
}
