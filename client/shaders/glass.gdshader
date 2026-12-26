shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// The windows of a car near by, and of a building one can go into. UV is metres from the middle of a window, UV2.x its
// number, UV2.y how wide and how high it is. A broken one keeps a few splinters in its
// frame.

global uniform float night;
instance uniform vec4 state : instance_index(3); // burnt, health, headlights, broken windows

varying flat int pane;
varying flat vec2 half_size;

void vertex() {
	pane = int(UV2.x + 0.5);
	float whole = floor(UV2.y); // half its width in centimetres, and behind the point an eighth of its height in metres
	half_size = vec2(whole * 0.01, (UV2.y - whole) * 4.0);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

void fragment() {
	float flat_on = pow(1.0 - abs(dot(normalize(VIEW), NORMAL)), 2.0);
	vec3 sky = mix(vec3(0.42, 0.53, 0.6), vec3(0.02, 0.03, 0.045), night);
	float a = 0.2 + 0.55 * flat_on;
	if ((int(state.w + 0.5) >> pane) % 2 == 1) {
		vec2 edge = half_size - abs(UV);
		float near_edge = min(edge.x, edge.y);
		float along = edge.x < edge.y ? UV.y : UV.x;
		float tooth = abs(fract(along * 9.0 + hash(vec2(float(pane), 1.0))) - 0.5) * 2.0;
		if (near_edge > 0.015 + 0.075 * tooth * hash(vec2(floor(along * 9.0), float(pane)))) {
			discard;
		}
		a = 0.55;
	}
	ALBEDO = vec3(0.02, 0.028, 0.03);
	ROUGHNESS = 0.06;
	SPECULAR = 0.5;
	EMISSION = sky * (0.1 + flat_on * 0.8) * (1.0 - state.x);
	ALPHA = a;
}
