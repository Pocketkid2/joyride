shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, shadows_disabled, fog_disabled;
// The light that the headlamps of a car without a beam of its own throw on the road before
// it. It has to look like what beams.gdshaderinc does there, because one turns into the
// other. COLOR holds how much higher the road is at three places ahead, and how bright the
// light is; INSTANCE_CUSTOM where the car was, seen from where it is, when its row in
// light_walls was worked out: to the right, ahead, turned by how much, and which row.

#include "walls.gdshaderinc"

varying vec2 at;
varying vec2 since;
varying flat float row;
varying flat float much;

void vertex() {
	int n = int(UV.x + 0.5);
	VERTEX.y += 0.14 + (n == 0 ? 0.0 : (n == 1 ? COLOR.r : (n == 2 ? COLOR.g : COLOR.b))) + 0.004 * -VERTEX.z;
	at = vec2(VERTEX.x, -VERTEX.z);
	vec2 off = at - INSTANCE_CUSTOM.xy;
	float c = cos(INSTANCE_CUSTOM.z);
	float s = sin(INSTANCE_CUSTOM.z);
	since = vec2(off.x * c - off.y * s, off.x * s + off.y * c);
	row = INSTANCE_CUSTOM.w;
	much = COLOR.a;
}

void fragment() {
	float ahead = at.y;
	float side = at.x / (0.95 + ahead * 0.52);
	float sum = 1.87 * (1.0 - smoothstep(0.25, 1.0, abs(side))) * past_walls(row, since);
	sum *= smoothstep(0.0, 1.5, ahead) * (exp(-ahead * 0.023) + 0.7 * exp(-ahead * 0.13)) * (1.0 - smoothstep(45.0, 70.0, ahead));
	sum /= 1.0 + 0.3 * sum;
	ALBEDO = vec3(0.39, 0.36, 0.295) * sum * much;
}
