shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// One mesh of streaks that is wrapped round the camera, so rain is a single call.

uniform float strength = 1.0;
varying float fade;

void vertex() {
	vec3 seed = vec3(UV2.x, COLOR.r, UV2.y) * vec3(26.0, 16.0, 26.0);
	vec3 fall = vec3(1.2, -21.0 - COLOR.g * 5.0, 0.6) * TIME;
	vec3 p = mod(seed + fall - CAMERA_POSITION_WORLD, vec3(26.0, 16.0, 26.0)) - vec3(13.0, 8.0, 13.0);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), p + vec3(0.001)));
	fade = step(COLOR.b, strength) * smoothstep(1.0, 3.5, length(p));
	VERTEX = CAMERA_POSITION_WORLD + p + side * (UV.x - 0.5) * 0.018 + vec3(-0.03, 0.55, -0.015) * UV.y;
}

void fragment() {
	ALBEDO = vec3(0.65, 0.75, 0.8);
	ALPHA = 0.22 * fade;
}
