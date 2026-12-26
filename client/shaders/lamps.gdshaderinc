// The light of the street lamps on whatever stands under them, taken from the picture of
// the island, which knows how much of it falls where.

global uniform float night;
uniform sampler2D picture : source_color, filter_linear, repeat_disable;

// `up` is how high the place is above the ground.
vec3 lamplight(vec3 at, vec3 out_of, float up) {
	float much = 1.0 - textureLod(picture, at.xz / 10240.0 + 0.5, 0.0).a;
	return vec3(1.0, 0.68, 0.36) * much * night * (0.5 + 0.9 * max(out_of.y, 0.0)) * (1.0 - smoothstep(5.0, 9.0, up));
}
