// The headlights of cars. They are worked out here and not by lamps of the engine: that
// way they fall on everything alike, cost the same however much stands about, and an old
// graphics card can be asked for fewer.

#include "walls.gdshaderinc"

const int BEAMS = 16;

#ifndef BEAM
#define BEAM
global uniform vec4 beam; // x: how many there are, y: how much one sees of them, z, w: for mirror.gdshaderinc
#endif
uniform vec4 beam_at[BEAMS]; // where one begins; how wide it is there, and 4 times its row in light_walls
uniform vec4 beam_to[BEAMS]; // which way it goes, and how bright it is
uniform vec4 beam_from[BEAMS]; // where it was and pointed, on the ground, when that row was worked out

// What a surface of a colour throws back of the light that falls on it at a place, both
// that and the way it looks in the world. Even black tar and dark leaves throw back a
// little.
vec3 beams(vec3 at, vec3 out_of, vec3 col) {
	float sum = 0.0;
	int many = int(beam.x + 0.5);
	for (int i = 0; i < many; i++) {
		vec3 to = at - beam_at[i].xyz;
		vec3 dir = beam_to[i].xyz;
		float ahead = dot(to, dir);
		if (ahead < 0.03 || ahead > 95.0) {
			continue;
		}
		float row = floor(beam_at[i].w * 0.25);
		float side = dot(to.xz, normalize(vec2(-dir.z, dir.x))) / (beam_at[i].w - row * 4.0 + ahead * 0.52);
		if (abs(side) > 1.0) {
			continue;
		}
		// Dipped: the most goes to the road, but the crown of a tree still gets its share.
		float up = (to.y - dir.y * ahead) / (ahead + 0.4);
		float aim = mix(1.0, 0.5, smoothstep(0.0, 0.12, up)) * (1.0 - smoothstep(0.3, 0.85, up)) * (1.0 - 0.75 * smoothstep(0.3, 1.1, -up));
		aim *= 1.0 - smoothstep(0.25, 1.0, abs(side));
		// Behind a wall it is dark.
		vec2 since = at.xz - beam_from[i].xy;
		aim *= past_walls(row, vec2(dot(since, vec2(-beam_from[i].w, beam_from[i].z)), dot(since, beam_from[i].zw)));
		// Rough things give back light that only grazes them, and a road does so the more.
		float facing = max(0.88 * -dot(to / max(length(to), 0.01), out_of) + 0.12, 0.55 * max(out_of.y, 0.0));
		sum += beam_to[i].w * max(facing, 0.0) * aim * smoothstep(0.0, 1.5, ahead) * (exp(-ahead * 0.023) + 0.7 * exp(-ahead * 0.13)) * (1.0 - smoothstep(60.0, 95.0, ahead));
	}
	sum /= 1.0 + 0.3 * sum; // close to the lamps it must not all turn white
	return (col + 0.03) * vec3(1.0, 0.93, 0.78) * sum * beam.y;
}
