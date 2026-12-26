// The headlights of the cars near by. They are worked out here and not by lamps of the
// engine: that way they fall on everything alike, cost the same however much stands
// about, and an old graphics card can be asked for fewer.

const int BEAMS = 8;

global uniform vec4 beam; // x: how many there are, y: how much one sees of them
uniform vec4 beam_at[BEAMS]; // where one begins, and how wide it is there
uniform vec4 beam_to[BEAMS]; // which way it goes, and how bright it is

// How much light falls on a place whose surface looks that way, both in the world.
vec3 beams(vec3 at, vec3 out_of) {
	float sum = 0.0;
	int many = int(beam.x + 0.5);
	for (int i = 0; i < many; i++) {
		vec3 to = at - beam_at[i].xyz;
		vec3 dir = beam_to[i].xyz;
		float ahead = dot(to, dir);
		if (ahead < 0.05 || ahead > 75.0) {
			continue;
		}
		float side = abs(dot(to, normalize(vec3(-dir.z, 0.0, dir.x)))) / (beam_at[i].w + ahead * 0.4);
		// Dipped: most of it stays below the lamps, and a little gets further up.
		float high = to.y - dir.y * ahead;
		float above = 1.0 - smoothstep(0.02 * ahead, 0.1 + 0.07 * ahead, high) * 0.86;
		above *= 1.0 - smoothstep(0.1 * ahead, 0.4 + 0.34 * ahead, high);
		float facing = max(-dot(normalize(to), out_of), 0.0);
		facing = max(facing, 0.5 * max(out_of.y, 0.0)); // rough ground gives back light that only grazes it
		sum += beam_to[i].w * facing * above * smoothstep(0.0, 3.0, ahead) * (1.0 - smoothstep(0.3, 1.0, side)) * (exp(-ahead * 0.034) + 0.7 * exp(-ahead * 0.16)) * (1.0 - smoothstep(55.0, 75.0, ahead));
	}
	return vec3(1.0, 0.93, 0.78) * sum * beam.y;
}
