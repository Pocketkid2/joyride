shader_type spatial;
// Everything that was built. UV is metres along a wall and up from its floor, UV2.y
// a number that is different for every building. UV2.x says two things at once: what a
// face is made of (0 to 15) and, times 16, what windows it has. COLOR.a is the colour
// of the window frames, from dark to white.

global uniform float night;
global uniform float wet;
#include "beams.gdshaderinc"

uniform float real_leaves = 0.0; // see leaves.gdshaderinc
uniform sampler2D leaf_picture : filter_linear_mipmap_anisotropic, repeat_enable;

varying flat int stuff;
varying flat int glazing;
varying flat float id;

// Windows by kind: how wide and high the square is that one stands in, and how much of
// it on each side is wall.
const vec2 CELL[14] = vec2[](vec2(3.0), vec2(3.1, 2.9), vec2(3.6, 2.9), vec2(2.7, 3.4), vec2(1.6, 3.6), vec2(6.0, 3.6), vec2(2.7, 3.4), vec2(3.2, 3.4), vec2(6.0, 3.4), vec2(4.2, 3.4), vec2(4.0, 4.4), vec2(2.0, 3.1), vec2(4.0, 3.0), vec2(2.4, 3.6));
const vec4 INSET[14] = vec4[](vec4(0.5), vec4(0.3, 0.3, 0.7, 0.8), vec4(0.06, 0.1, 0.94, 0.9), vec4(0.26, 0.24, 0.74, 0.8), vec4(0.04, 0.05, 0.96, 0.95), vec4(0.01, 0.3, 0.99, 0.82), vec4(0.24, 0.24, 0.76, 0.8), vec4(0.05, 0.22, 0.95, 0.86), vec4(0.04, 0.34, 0.96, 0.92), vec4(0.2, 0.04, 0.8, 0.74), vec4(0.04, 0.1, 0.96, 0.72), vec4(0.24, 0.2, 0.76, 0.86), vec4(0.12, 0.62, 0.88, 0.88), vec4(0.2, 0.02, 0.8, 0.98));

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// What packets, tins and bottles in a store look like.
const vec3 PACKS[8] = {vec3(0.62, 0.6, 0.54), vec3(0.5, 0.09, 0.07), vec3(0.08, 0.13, 0.32), vec3(0.62, 0.42, 0.08), vec3(0.1, 0.27, 0.13), vec3(0.3, 0.17, 0.09), vec3(0.55, 0.3, 0.2), vec3(0.2, 0.36, 0.44)};

void vertex() {
	int both = int(UV2.x + 0.5);
	stuff = both % 16;
	glazing = both / 16;
	// Exactly one of the numbers HouseKit gives out, however the mesh was packed: the
	// windows that are lit depend on every bit of it.
	id = round((UV2.y - 0.02) * 1050.0) / 1050.0 + 0.02;
}

// A line every `each` metres, `wide` metres thick, that fades instead of flickering.
float lines(float x, float each, float wide, float soft) {
	float d = abs(fract(x / each) - 0.5) * each;
	return smoothstep(each * 0.5 - wide - soft, each * 0.5 - wide + soft, d) * clamp(1.4 - soft * 5.0 / each, 0.0, 1.0);
}

void fragment() {
	vec3 col = COLOR.rgb;
	vec3 shine = vec3(0.0);
	float rough = 0.9;
	float up = UV.y;
	vec2 blur = fwidth(UV) + 0.0001;
	float fine = clamp(1.3 - max(blur.x, blur.y) * 16.0, 0.0, 1.0); // 1 close up
	if (stuff == 0 && id > 1.5 && real_leaves > 0.5) { // the leaves of a hedge
		float leaf = texture(leaf_picture, UV * vec2(0.8, -0.8)).r * 2.0;
		col *= (0.35 + 0.75 * leaf) * (0.8 + 0.12 * clamp(up, 0.0, 1.5) + 0.1 * noise(UV * 1.3));
	} else if (stuff == 0 && id > 1.5) {
		float leaf = noise(mat2(vec2(13.0, 9.0), vec2(-9.0, 13.0)) * UV);
		float twig = noise(mat2(vec2(3.0, 4.0), vec2(-4.0, 3.0)) * UV);
		col *= 0.72 + 0.26 * noise(UV * 1.3) + 0.12 * clamp(up, 0.0, 1.5) + fine * (0.75 * (leaf - 0.5) + 0.35 * (twig - 0.5));
		col = mix(col, col * vec3(1.25, 1.2, 0.8), fine * smoothstep(0.72, 0.9, leaf));
	} else if (stuff == 0) { // plaster
		col *= 0.93 + 0.1 * noise(UV * 0.9 + id * 50.0) + 0.05 * (noise(UV * 23.0) - 0.5) * fine;
	} else if (stuff == 1) { // bricks
		vec2 b = vec2(UV.x / 0.24, up / 0.075);
		b.x += 0.5 * mod(floor(b.y), 2.0);
		vec2 f = fract(b);
		float joint = max(step(0.9, f.x), step(0.82, f.y));
		col *= mix(0.97, 0.86 + 0.24 * hash(floor(b)), fine);
		col = mix(col, vec3(0.42, 0.4, 0.37), joint * 0.55 * fine);
	} else if (stuff == 2) { // boards, one above the other
		float f = fract(up / 0.19);
		col *= mix(0.97, 0.8 + 0.22 * smoothstep(0.0, 0.25, f), fine);
	} else if (stuff == 3) { // upright boards with battens
		col *= mix(0.96, 1.0 - 0.26 * lines(UV.x, 0.42, 0.03, blur.x), fine);
	} else if (stuff == 4) { // shingles on a wall
		vec2 b = vec2(UV.x / 0.17, up / 0.2);
		b.x += 0.5 * mod(floor(b.y), 2.0) + hash(vec2(floor(b.y), 3.0)) * 0.3;
		col *= mix(0.95, (0.8 + 0.3 * hash(floor(b))) * (0.75 + 0.3 * smoothstep(0.0, 0.3, fract(b.y))), fine);
	} else if (stuff == 5) { // logs
		float f = fract(up / 0.3);
		col *= mix(0.8, (0.45 + 0.65 * sin(f * 3.14159)) * (0.9 + 0.2 * noise(vec2(UV.x * 1.5, floor(up / 0.3) * 7.0))), clamp(1.4 - blur.y * 5.0, 0.0, 1.0));
	} else if (stuff == 6 || stuff == 7) { // corrugated metal
		float ribs = 0.5 + 0.5 * sin(UV.x * (stuff == 6 ? 9.0 : 21.0));
		col *= 0.84 + 0.22 * mix(ribs, 0.5, clamp(blur.x * 3.0, 0.0, 1.0));
		rough = 0.55;
	} else if (stuff == 8) { // round clay tiles
		float row = fract(up / 0.36);
		float round_ones = abs(sin(UV.x * 3.14159 / 0.24));
		vec2 one = floor(vec2(UV.x / 0.24, up / 0.36));
		col *= mix(0.9, (0.58 + 0.5 * round_ones) * (0.82 + 0.2 * row) * (0.84 + 0.3 * hash(one)), clamp(1.4 - max(blur.x, blur.y) * 5.0, 0.0, 1.0));
	} else if (stuff == 9) { // roof shingles
		vec2 b = vec2(UV.x / 0.34, up / 0.24);
		b.x += 0.5 * mod(floor(b.y), 2.0);
		col *= mix(0.94, (0.82 + 0.26 * hash(floor(b))) * (0.84 + 0.18 * smoothstep(0.0, 0.2, fract(b.y))), clamp(1.4 - max(blur.x, blur.y) * 6.0, 0.0, 1.0));
		col *= 0.92 + 0.14 * noise(UV * 0.7 + id * 9.0);
	} else if (stuff == 10) { // a lamp that is always lit
		shine = col * (0.35 + 2.6 * night);
	} else if (stuff == 11) { // glass, or water in a pool
		rough = 0.08;
	} else if (stuff == 12) { // concrete slabs
		float gap = max(lines(UV.x, 2.7, 0.02, blur.x), lines(up, 1.8, 0.02, blur.y));
		col *= (0.92 + 0.12 * noise(UV * 0.6 + id * 30.0)) * (1.0 - 0.25 * gap);
	} else if (stuff == 13) { // rough stone
		vec2 b = vec2(UV.x / 0.62, up / 0.36);
		b.x += hash(vec2(floor(b.y), 1.0)) * 0.9;
		vec2 f = abs(fract(b) - 0.5);
		col *= mix(0.92, (0.76 + 0.44 * hash(floor(b))) * (1.0 - 0.5 * smoothstep(0.4, 0.5, max(f.x, f.y))), fine);
	} else if (stuff == 14) { // planks
		vec2 b = vec2(UV.x / 0.15, up / 2.4 + hash(vec2(floor(UV.x / 0.15), 5.0)));
		col *= mix(0.95, (0.84 + 0.24 * hash(floor(b))) * (1.0 - 0.35 * step(0.92, fract(b.x))), fine);
	} else if (stuff == 15) { // a garage door
		vec2 f = abs(fract(vec2(UV.x / 0.62, up / 0.54)) - 0.5);
		col *= 1.0 - 0.2 * fine * smoothstep(0.36, 0.4, max(f.x, f.y)) - 0.12 * fine * step(0.47, f.y);
		rough = 0.6;
	}
	if (glazing >= 14) { // indoors, under lamps that are always on
		if (glazing == 15) { // goods, row above row
			vec2 g = vec2(UV.x / 0.2, up / 0.42);
			vec2 f = fract(g);
			float pick = hash(floor(vec2(g.x / 3.0, g.y)) + id * 13.0);
			float tall = 0.5 + 0.36 * pick;
			float pack = step(0.06, f.x) * step(f.x, 0.94) * step(0.1, f.y) * step(f.y, 0.1 + tall);
			vec3 wrap = PACKS[int(fract(pick * 7.3) * 7.99)] * (0.85 + 0.3 * fract(pick * 31.0));
			wrap = mix(wrap, PACKS[int(fract(pick * 17.9) * 7.99)], step(abs(f.y - 0.35), 0.1) * 0.8); // the label
			vec3 shelf = mix(vec3(0.05, 0.052, 0.055), wrap, pack);
			shelf = mix(shelf, vec3(0.55), step(f.y, 0.08));
			col = mix(mix(vec3(0.16), wrap, 0.4), shelf, fine);
		}
		if (id > 1.1) { // somebody's home, see HomeKit
			shine += col * vec3(1.0, 0.93, 0.81) * mix(id > 1.25 && id < 1.5 ? 0.74 : 0.52, id > 1.25 && id < 1.5 ? 0.62 : 0.58, night);
		} else {
			shine += col * mix(0.4, 0.62, night);
		}
	} else if (glazing > 0) {
		int g = glazing;
		vec2 size = CELL[g];
		vec4 edge = INSET[g];
		vec2 q = UV / size;
		vec2 room = floor(q);
		vec2 f = fract(q);
		bool shop = (g == 6 || g == 7) && up < 3.4 || g == 10;
		if (shop) {
			size = vec2(g == 10 ? 4.0 : 5.4, g == 10 ? 4.4 : 3.4);
			room = vec2(floor(UV.x / size.x), -1.0);
			f = vec2(fract(UV.x / size.x), up / size.y);
			edge = vec4(0.05, 0.12, 0.95, 0.76);
		}
		vec2 soft = blur / size;
		vec2 a = smoothstep(edge.xy - soft, edge.xy + soft, f) * (1.0 - smoothstep(edge.zw - soft, edge.zw + soft, f));
		float win = a.x * a.y;
		// Far away the windows become one tone instead of flicker.
		float melt = clamp(max(soft.x, soft.y) * 1.8 - 0.35, 0.0, 1.0);
		vec2 share = edge.zw - edge.xy;
		win = mix(win, share.x * share.y, melt) * step(0.0, up);
		float who = hash(room + id * 17.0);
		vec3 warm = mix(vec3(1.0, 0.62, 0.28), vec3(0.75, 0.88, 1.0), step(0.78, hash(room + id * 3.0)));
		if (g == 8) { // a car park: dark inside, lit at night
			col = mix(col, vec3(0.09, 0.095, 0.1), win);
			shine += vec3(0.9, 0.95, 0.8) * win * night * 0.2;
		} else {
			// Frames, bars and curtains, as far as one can see them.
			vec2 m = (f - edge.xy) / share; // 0 to 1 within the opening
			vec2 px = share * size;
			float frame = 0.0;
			float bars = 0.0;
			if (g == 1 || g == 11 || g == 3 || g == 6 || g == 9) {
				vec2 out_by = max(max(edge.xy - f, f - edge.zw), 0.0) * size;
				float trim = 1.0 - smoothstep(0.1, 0.1 + blur.x, max(out_by.x, out_by.y));
				frame = trim * (1.0 - win) * (1.0 - melt) * step(0.0, up);
				bars = max(step(abs(m.y - 0.5) * px.y, 0.035), g == 9 ? step(abs(m.x - 0.5) * px.x, 0.04) : (id > 0.5 ? step(abs(m.x - 0.5) * px.x, 0.022) : 0.0));
				bars = max(bars, step(min(min(m.x, 1.0 - m.x) * px.x, min(m.y, 1.0 - m.y) * px.y), 0.045));
			} else if (g == 2 || g == 7 || g == 10 || g == 5 || g == 12 || shop) {
				float each = g == 5 ? 1.5 : (g == 12 ? 1.0 : px.x * 0.5);
				bars = max(step(abs(fract(m.x * px.x / each + 0.5) - 0.5) * each, 0.035), step(min(min(m.x, 1.0 - m.x) * px.x, min(m.y, 1.0 - m.y) * px.y), 0.05));
			}
			vec3 trims = mix(vec3(0.05, 0.05, 0.052), vec3(0.78, 0.76, 0.71), COLOR.a);
			col = mix(col, trims, frame);
			bars *= win * fine;
			// Glass shows the sky at a flat angle, and a dark room straight on.
			vec3 glass = mix(vec3(0.13, 0.18, 0.21), vec3(0.22, 0.29, 0.33), hash(room.yx + id));
			float flat_on = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 2.0);
			glass += vec3(0.42, 0.55, 0.66) * (0.14 + flat_on * 0.9) * (1.0 - 0.94 * night) * (0.7 + 0.5 * f.y);
			if (g != 4 && g != 5 && !shop) { // curtains and blinds
				float drawn = hash(room + id * 7.0);
				float cloth = step(0.55, drawn) * step(abs(m.x - 0.5), 0.5) * step(0.72 - 0.4 * drawn, abs(m.x - 0.5) * 1.6);
				glass = mix(glass, vec3(0.42, 0.39, 0.34) * (1.0 - 0.9 * night), cloth * 0.7 * (1.0 - melt));
			}
			col = mix(col, mix(glass, trims, bars), win);
			rough = mix(rough, 0.14, win * (1.0 - bars));
			float on = step(1.0 - (shop ? 0.75 : (g == 4 || g == 5 ? 0.34 : 0.42)), who);
			on = mix(on, 0.36, melt);
			shine += warm * win * (1.0 - 0.8 * bars) * on * night * (shop ? 0.95 : 0.6) * (0.72 + 0.4 * hash(room + id)) * mix(0.55 + 0.6 * f.y, 2.3, melt);
			if (shop) { // goods behind the glass, and a lit board above it
				vec2 thing = floor(vec2(m.x * px.x / 0.45, m.y * px.y / 0.5));
				col = mix(col, (vec3(0.42) + 0.07 * cos(6.283 * (hash(thing + room.x * 3.0 + id) + vec3(0.0, 0.33, 0.67)))) * (0.35 + 0.65 * hash(thing + 5.0)), win * (1.0 - bars) * fine * step(m.y, 0.55) * step(0.35, hash(thing + id * 9.0)) * 0.7);
				float at = f.y;
				float board = step(0.25, hash(vec2(room.x, id * 5.0))) * smoothstep(0.8, 0.8 + soft.y, at) * (1.0 - smoothstep(0.96 - soft.y, 0.96, at)) * smoothstep(0.04, 0.05, f.x) * (1.0 - smoothstep(0.95, 0.96, f.x));
				vec3 neon = 0.5 + 0.5 * cos(6.283 * (hash(vec2(room.x + 3.0, id)) + vec3(0.02, 0.36, 0.62)));
				// Letters of a kind.
				vec2 l = vec2(f.x * size.x / 0.3, (at - 0.8) / 0.16);
				float word = step(0.25, l.y) * step(l.y, 0.78) * step(0.3, fract(l.x)) * step(0.22, hash(vec2(floor(l.x * 2.0), floor(l.y * 4.0)) + id * 3.0)) * step(abs(f.x - 0.5), 0.12 + 0.25 * hash(vec2(room.x, id)));
				vec3 plate = mix(neon * 0.42, vec3(0.82), step(0.6, hash(vec2(room.x, id * 11.0))));
				col = mix(col, mix(plate, vec3(0.9) - plate * 0.8, word * fine), board * (1.0 - melt));
				shine += plate * board * (1.0 - melt) * (0.05 + 1.1 * night);
			}
		}
	}
	// The street lights the foot of every wall.
	if (stuff != 8 && stuff != 9 && stuff != 10 && glazing < 14) {
		shine += col * vec3(1.0, 0.68, 0.36) * exp(-max(up, 0.0) * 0.22) * night * 0.42 * step(0.01, id) * step(id, 1.5);
	}
	ALBEDO = col * (1.0 - 0.08 * wet);
	ROUGHNESS = rough;
	SPECULAR = 0.35;
	EMISSION = shine;
	if (beam.x > 0.5) {
		EMISSION += beams((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize(mat3(INV_VIEW_MATRIX) * NORMAL), ALBEDO);
	}
}
