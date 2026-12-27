// Where houses stand in the way of headlights, see light_walls.gd: a row for each car, and
// in it 1 divided by how far ahead the first wall is, from left to right.

uniform sampler2D light_walls : filter_nearest, repeat_disable;

// How much of the light gets to a place that lies so far to the right of the lamps and so
// far ahead of them, as they were when the row was worked out.
float past_walls(float row, vec2 to) {
	float u = clamp((to.x / max(to.y, 0.5) / 0.66 * 0.5 + 0.5) * 32.0 - 0.5, 0.0, 30.999);
	int i = int(u);
	int r = int(row + 0.5);
	float near = mix(texelFetch(light_walls, ivec2(i, r), 0).r, texelFetch(light_walls, ivec2(i + 1, r), 0).r, u - float(i));
	return 1.0 - smoothstep(0.7, 1.6, to.y - 1.0 / near);
}
