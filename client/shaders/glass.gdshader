shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// The windows of a car near by, and of a building one can go into. UV is metres from the middle of a window, UV2.x its
// number, UV2.y how wide and how high it is. A broken one keeps a few splinters in its
// frame. What is number 20 is the clear cover of a lamp, which stays whole.

#include "mirror.gdshaderinc"
#include "lid.gdshaderinc"
global uniform float night;
instance uniform vec4 state : instance_index(3); // burnt, health, headlights, broken windows
instance uniform vec4 doors : instance_index(6); // as for the car
instance uniform float tint : instance_index(7); // how dark they are, of a car from a mod shop
instance uniform float lid : instance_index(8);

varying flat int pane;
varying flat vec2 half_size;

void vertex() {
	pane = int(UV2.x + 0.5);
	float whole = floor(UV2.y); // half its width in centimetres, and behind the point an eighth of its height in metres
	half_size = vec2(whole * 0.01, (UV2.y - whole) * 4.0);
	if (CUSTOM0.x > 10.5) {
		wing(int(CUSTOM0.x + 0.5), CUSTOM0.yz, doors, VERTEX, NORMAL);
	} else if (CUSTOM0.x > 5.5) {
		lift(int(CUSTOM0.x + 0.5), CUSTOM0.yz, lid, VERTEX, NORMAL);
	} else if (CUSTOM0.x > 0.5) { // in a door: which one, and its hinge
		float a = doors[int(CUSTOM0.x + 0.5) - 1] * 1.15 * sign(CUSTOM0.y);
		float c = cos(a);
		float s = sin(a);
		vec2 off = VERTEX.xz - CUSTOM0.yz;
		VERTEX.xz = CUSTOM0.yz + vec2(off.x * c + off.y * s, off.y * c - off.x * s);
		NORMAL.xz = vec2(NORMAL.x * c + NORMAL.z * s, NORMAL.z * c - NORMAL.x * s);
	}
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

void fragment() {
	float flat_on = pow(1.0 - abs(dot(normalize(VIEW), NORMAL)), 2.0);
	vec3 eye = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	vec3 looks = normalize(mat3(INV_VIEW_MATRIX) * NORMAL) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 sky = around(reflect(-eye, looks));
	float a = pane == 20 ? 0.04 + 0.5 * flat_on : 0.2 + 0.55 * flat_on;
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
	// The one in front stays lighter, or nobody could drive at night.
	float dark = pane == 20 ? 0.0 : tint * (pane == 0 ? 0.65 : 1.0);
	a = mix(a, 0.99, dark);
	ALBEDO = vec3(0.02, 0.028, 0.03) * (1.0 - dark * 0.7);
	ROUGHNESS = 0.06;
	SPECULAR = 0.5;
	EMISSION = sky * (0.1 + flat_on * 0.8) * (1.0 - state.x);
	ALPHA = a;
}
