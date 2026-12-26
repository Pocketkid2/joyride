shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;
// The glare round a lamp one looks into: a quad that always faces the camera.

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	seen *= 1.0 - 0.35 / max(length(seen), 1.0); // in front of the lamp it belongs to
	POSITION = PROJECTION_MATRIX * vec4(seen + vec3(VERTEX.xy * size, 0.0), 1.0);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float glare = pow(max(1.0 - d, 0.0), 3.0) + smoothstep(0.24, 0.1, d) * 0.9;
	ALBEDO = COLOR.rgb * glare * COLOR.a;
}
