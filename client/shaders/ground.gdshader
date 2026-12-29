shader_type spatial;
// Streets, pavements and open land. All markings are worked out here, so the island
// needs no textures: UV is metres across and along the road, UV2 its class plus one, and a
// quarter more on the way to the crossing at its end, and the distance to the nearest
// crossing; without a class it is the middle of one. COLOR.a says what lies here: 1 road, 0.7
// a track, 0.5 pavement, 0.45 a bare edge of stone, 0.2 a field, 0 whatever grows; there
// UV.x is how much of it is hidden by bushes. Class 8 is the freeway together with a ramp
// beside it: UV.x counts from the freeway's middle, and UV2.y is how far off the ramp's is.
// Airfields are pavement with UV2.x of 20 to 22: runway, taxiway and apron. Lines on them have
// 9 to 12, yellow, white, red and the black of tires, with UV metres across them and half of
// how wide they are, and UV2.y says which of the three they lie on.
// On a sidewalk UV2.x is 1, or 2 where a strip of grass runs along its kerb, and then COLOR is
// that of the grass; UV2.y is how wide it is, and UV is metres from the kerb and the number of
// slabs along it. What has 13 there is a hole in the pavement round the foot of a tree.

global uniform float night;
global uniform float wet;
#include "beams.gdshaderinc"

uniform float reach = 200.0; // as far off as there are real bushes
uniform float bushes = 1.0; // how many of them

varying vec3 where;
varying float lamp;

const float HALF_WIDE[9] = float[](0.0, 5.4, 3.3, 8.5, 5.6, 4.7, 4.3, 3.0, 13.0);

void vertex() {
	if (UV2.x > 8.5 && UV2.x < 15.0) { // it lies on what is below it: a little nearer, but in the same place in the picture
		VERTEX = mix(VERTEX, (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz, 0.0015);
	}
	where = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lamp = CUSTOM0.r;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float band(float x, float at, float half_width, float soft) {
	return 1.0 - smoothstep(half_width - soft, half_width + soft, abs(x - at));
}

// What planes roll on: asphalt laid in lanes, or slabs of concrete.
vec3 tarmac(vec3 col, vec2 at, float what, float far, float grain) {
	col *= 0.9 + 0.12 * grain;
	if (what > 1.5) {
		vec2 slab = at / 5.3333;
		vec2 soft = fwidth(slab);
		vec2 off = 0.5 - abs(fract(slab) - 0.5);
		vec2 joint = (1.0 - smoothstep(vec2(0.007), 0.007 + soft, off)) * clamp(1.2 - soft * 6.0, 0.0, 1.0);
		col *= 0.975 + 0.045 * hash(floor(slab));
		col *= 1.0 - 0.26 * max(joint.x, joint.y);
		col *= 1.0 - 0.16 * smoothstep(0.62, 0.86, noise(at * 0.13 + 5.0)); // oil
	} else {
		col *= 0.955 + 0.09 * hash(vec2(floor(at.x / 4.0), 3.0));
		col *= 1.0 - 0.09 * smoothstep(0.6, 0.65, noise(floor(at * vec2(0.25, 0.061)) * 3.7)) * step(0.55, noise(at * 0.021 + 3.0));
		col *= 0.95 + 0.1 * noise(at * vec2(2.1, 0.16));
	}
	return col;
}

// Slabs of concrete between grooves that run square to the kerb, and grass in place of the
// row next to it where houses have gardens.
vec3 sidewalk(vec3 grass, vec2 uv, float strip, float wide, float far, float grain) {
	float one = wide < 2.4 ? wide : wide * 0.5;
	float out_ = uv.x;
	vec2 at = vec2(out_ / one, uv.y);
	vec2 soft = fwidth(at) + 0.0001;
	const float groove = 0.012;
	vec3 col = vec3(0.604, 0.596, 0.561) * (0.9 + 0.13 * grain);
	// Where a bend squeezes slabs to nothing there is none.
	vec2 wx = dFdx(where.xz);
	vec2 wz = dFdy(where.xz);
	float turns = wx.x * wz.y - wx.y * wz.x;
	vec2 by = vec2(dFdx(at.y), dFdy(at.y));
	float per_metre = length(vec2(by.x * wz.y - by.y * wx.y, by.y * wx.x - by.x * wz.x)) / max(abs(turns), 1e-9);
	float real = smoothstep(0.35, 0.6, per_metre * one);
	float along = abs(fract(at.y + 0.5) - 0.5);
	float line = (1.0 - smoothstep(groove / one, groove / one + soft.y, along)) * min(1.0, 2.5 * groove / one / soft.y + 0.25) * real;
	if (wide > 2.4) {
		line = max(line, (1.0 - smoothstep(groove / one, groove / one + soft.x, abs(at.x - 1.0))) * min(1.0, 2.5 * groove / one / soft.x + 0.25));
	}
	line = max(line, (1.0 - smoothstep(groove, groove + soft.x * one, abs(out_ - 0.15))) * 0.7); // the kerb is a stone of its own
	float seen = exp(-far * 0.022);
	col *= 1.0 - 0.34 * line * seen * step(0.05, out_);
	vec2 slab = vec2(min(floor(at.x), 1.0), mod(floor(at.y), 64.0));
	col *= 0.965 + 0.06 * hash(slab) * seen;
	col *= 0.97 + 0.06 * noise(where.xz * 2.7) * seen;
	if (strip > 1.5) {
		float ragged = (noise(where.xz * 7.0) - 0.5) * 0.05;
		float side = fwidth(out_) + 0.01;
		float on = smoothstep(0.15 - side, 0.15 + side, out_ + ragged) * (1.0 - smoothstep(one - side, one + side, out_ + ragged));
		float tufts = noise(where.xz * 6.3) * exp(-far * 0.035) + 0.9 * (noise(where.xz * 17.0) - 0.5) * exp(-far * 0.09);
		vec3 green = grass * (0.9 + 0.06 * grain + 0.13 * (tufts - 0.35));
		// It is trodden down along its edges.
		float worn = 1.0 - smoothstep(0.02, 0.22, min(out_ - 0.15, one - out_) - 0.12 * noise(where.xz * 1.3));
		green = mix(green, vec3(0.45, 0.375, 0.275), worn * 0.45);
		col = mix(col, green, on);
	}
	return col;
}

void fragment() {
	vec3 col = COLOR.rgb;
	float road = step(0.9, COLOR.a);
	float track = step(0.6, COLOR.a) * (1.0 - road);
	float paved = step(0.4, COLOR.a) * step(COLOR.a, 0.6);
	float far = length(where - CAMERA_POSITION_WORLD);
	float grain = noise(where.xz * 0.9) * 0.6 + noise(where.xz * 0.13) * 0.8;
	float puddle = 0.0;
	vec2 blur = fwidth(UV);
	if (road > 0.5) {
		col *= 0.9 + 0.13 * grain;
		float soft = 0.02 + blur.x * 0.8;
		int cls = int(UV2.x + 0.5) - 1;
		float half_road = HALF_WIDE[min(cls + 1, 8)];
		float x = UV.x;
		float ax = abs(x);
		float white = 0.0;
		float yellow = 0.0;
		float dash = smoothstep(0.0, 0.12, sin(UV.y * TAU / 12.0) - 0.1); // 12 m from one to the next
		float dots = smoothstep(0.0, 0.12, sin(UV.y * TAU / 6.0) - 0.1);
		if (cls == 8) {
			float off = UV2.y;
			float edge = max(4.35, off + 2.6);
			float ramp = off - 2.6; // the line to its left
			yellow = band(x, -4.35, 0.08, soft);
			white = max(band(x, 0.0, 0.07, soft) * dash, band(x, edge, 0.08, soft));
			// Short dashes between the lanes, a third of the way painted, then the gore.
			float thirds = smoothstep(0.0, 0.12, sin(UV.y * TAU / 4.0) - 0.45);
			float apart = smoothstep(7.02, 7.12, off);
			white = max(white, band(x, 4.35, 0.12, soft) * smoothstep(4.6, 5.2, off) * mix(thirds, 1.0, apart));
			white = max(white, band(x, max(ramp, 4.35), 0.12, soft) * apart);
			float mid = (4.35 + ramp) * 0.5;
			float inside = smoothstep(0.0, soft, x - 4.35) * smoothstep(0.0, soft, ramp - x) * step(5.0, ramp);
			float stripe = abs(fract((UV.y - abs(x - mid)) / 3.0) - 0.5) * 3.0;
			float soft_y = 0.02 + blur.y * 0.8;
			white = max(white, inside * (1.0 - smoothstep(0.3 - soft_y, 0.3 + soft_y, stripe)));
			float to_ramp = abs(x - off);
			float wear = band(ax, 1.05, 0.35, 0.5) + band(ax, 2.7, 0.35, 0.5) + step(3.4, x) * band(to_ramp, 0.85, 0.35, 0.5) * smoothstep(3.0, 6.0, off);
			col *= 1.0 - 0.07 * clamp(wear, 0.0, 1.0);
		} else if (cls >= 0 && UV2.y > 4.4) {
			// Tyres wear the lanes darker.
			float wear = 0.0;
			if (cls == 0) { // half of the highway
				white = max(band(x, 0.0, 0.07, soft) * dash, band(x, 4.35, 0.08, soft));
				yellow = band(x, -4.35, 0.08, soft);
				wear = band(ax, 1.05, 0.35, 0.5) + band(ax, 2.7, 0.35, 0.5);
			} else if (cls == 1) {
				white = band(x, 2.6, 0.07, soft);
				yellow = band(x, -2.6, 0.07, soft);
				wear = band(ax, 0.85, 0.35, 0.5);
			} else if (cls == 2) {
				yellow = band(ax, 0.16, 0.055, soft);
				white = max(band(ax, 3.6, 0.06, soft) * dash, band(ax, 7.2, 0.05, soft));
				wear = band(ax, 1.05, 0.3, 0.45) + band(ax, 2.75, 0.3, 0.45) + band(ax, 4.5, 0.3, 0.45) + band(ax, 6.1, 0.3, 0.45);
			} else if (cls == 3) {
				yellow = band(x, 0.0, 0.06, soft) * dots;
				white = band(ax, 3.35, 0.045, soft) * 0.7;
				wear = band(ax, 1.05, 0.3, 0.45) + band(ax, 2.6, 0.3, 0.45);
			} else if (cls == 5) {
				yellow = max(band(x, -0.13, 0.05, soft), band(x, 0.13, 0.05, soft) * dots);
				white = band(ax, 3.55, 0.06, soft);
				wear = band(ax, 1.1, 0.3, 0.45) + band(ax, 2.8, 0.3, 0.45);
			}
			col *= 1.0 - 0.07 * clamp(wear, 0.0, 1.0);
		} else if (cls >= 0) {
			float soft_y = 0.02 + blur.y * 0.8;
			// Whoever comes to the crossing keeps to the right: that is the side with the line.
			float right = fract(UV2.x + 0.1) > 0.2 ? x : -x;
			float waits = band(UV2.y, 4.05, 0.2, soft_y);
			if (cls == 2 || cls == 3) {
				// Where people cross: as many stripes as fit, the first as far from its kerb as the last.
				float wide = half_road - 0.4;
				float each = (wide * 2.0 - 0.55) / floor((wide * 2.0 - 0.55) / 1.1 + 0.5);
				float stripe = abs(fract((x + wide - 0.275) / each + 0.5) - 0.5) * each;
				white = (1.0 - smoothstep(0.275 - soft, 0.275 + soft, stripe)) * step(ax, wide + 0.1) * band(UV2.y, 1.95, 1.3, soft_y) * 0.95;
				white = max(white, waits * step(0.1, right) * step(right, half_road - 0.35) * 0.95);
			} else if (cls == 1) { // a ramp is lined up to the crossing, and at its end one waits
				float on = smoothstep(0.25, 0.35, UV2.y);
				white = max(band(x, 2.6, 0.07, soft) * on, fract(UV2.x + 0.1) > 0.2 ? waits * step(ax, 2.55) : 0.0);
				yellow = band(x, -2.6, 0.07, soft) * on;
			} else if (cls == 5) {
				white = band(ax, 3.55, 0.06, soft) * smoothstep(0.25, 0.35, UV2.y);
			}
		}
		if (cls == 7) { // a pier has planks
			vec2 b = vec2(UV.y / 0.24, UV.x / 4.0 + hash(vec2(floor(UV.y / 0.24), 2.0)));
			col = vec3(0.24, 0.2, 0.155) * (0.8 + 0.35 * hash(floor(b))) * (1.0 - 0.5 * step(0.9, fract(b.x)) * exp(-far * 0.03));
			white = 0.0;
			yellow = 0.0;
		} else {
			// Where it was mended.
			float patches = smoothstep(0.62, 0.66, noise(floor(where.xz * vec2(0.22, 0.31)) * 3.7)) * step(0.6, noise(where.xz * 0.05 + 3.0));
			col *= 1.0 - 0.045 * patches;
		}
		float worn = (0.7 + 0.3 * noise(where.xz * 3.0)) * exp(-far * 0.0022);
		col = mix(col, vec3(0.7, 0.69, 0.65), white * 0.9 * worn);
		col = mix(col, vec3(0.62, 0.4, 0.06), yellow * 0.9 * worn);
		puddle = smoothstep(0.52, 0.72, noise(where.xz * 0.21 + 7.0)) * wet;
	} else if (track > 0.5) {
		float ax = abs(UV.x);
		col *= 0.86 + 0.18 * grain;
		if (UV2.x > 0.5) {
			col = mix(col, col * vec3(0.72, 0.86, 0.6), (1.0 - smoothstep(0.2, 0.6, ax)) * 0.7 * noise(where.xz * 1.7));
			col *= 1.0 - 0.16 * band(ax, 1.15, 0.4, 0.3);
		}
		puddle = smoothstep(0.6, 0.75, noise(where.xz * 0.4)) * wet;
	} else if (paved > 0.5 && UV2.x > 29.5) {
		int kind = int(UV2.x - 29.5);
		if (kind < 2) { // a parking lot: older asphalt than that of the streets
			col *= 0.88 + 0.13 * grain + 0.06 * (noise(where.xz * 9.0) - 0.5) * exp(-far * 0.05);
			float patches = smoothstep(0.6, 0.64, noise(floor(where.xz * vec2(0.27, 0.19)) * 3.7)) * step(0.5, noise(where.xz * 0.06 + 3.0));
			col *= 1.0 - 0.07 * patches;
			if (kind == 1) { // UV is the number of the bay and how far into it
				float across = abs(fract(UV.x + 0.5) - 0.5) * 2.75;
				float soft = 0.012 + blur.x * 2.75 * 0.8;
				float line = 1.0 - smoothstep(0.05 - 0.01, 0.05 + soft, across);
				line *= smoothstep(0.0, 0.02 + blur.y, UV.y) * min(1.0, 0.1 / max(blur.x * 2.75, 0.0001) + 0.3);
				vec2 drip = vec2((fract(UV.x) - 0.5) * 2.75, UV.y - 1.4 - 1.6 * step(0.5, hash(vec2(floor(UV.x), 4.0))));
				float oil = (1.0 - smoothstep(0.1, 0.75, length(drip * vec2(1.0, 0.7)) + 0.35 * noise(where.xz * 3.0))) * hash(vec2(floor(UV.x), floor(where.z * 0.02)));
				col *= 1.0 - 0.3 * oil;
				col = mix(col, vec3(0.7, 0.69, 0.65), line * (0.55 + 0.35 * noise(where.xz * 3.0)) * exp(-far * 0.003));
			}
			puddle = smoothstep(0.55, 0.74, noise(where.xz * 0.23 + 7.0)) * wet;
		} else { // the walk before the shops, and the curb
			vec2 slab = UV / vec2(1.6, 2.2);
			vec2 soft = fwidth(slab) + 0.0001;
			vec2 gap = (1.0 - smoothstep(vec2(0.008), 0.008 + soft, 0.5 - abs(fract(slab) - 0.5))) * clamp(1.2 - soft * 4.0, 0.0, 1.0);
			col *= 0.9 + 0.13 * grain;
			col *= 1.0 - 0.28 * (kind == 2 ? max(gap.x, gap.y) : gap.x) * exp(-far * 0.022);
		}
	} else if (paved > 0.5 && UV2.x > 8.5 && (UV2.x < 12.5 || UV2.x > 15.0)) {
		bool line = UV2.x < 15.0;
		col = tarmac(col, where.xz, line ? UV2.y : UV2.x - 20.0, far, grain);
		if (line) {
			float soft = 0.015 + blur.x * 0.8;
			float on = 1.0 - smoothstep(UV.y - soft, UV.y + soft, abs(UV.x));
			on *= min(1.0, UV.y / max(blur.x * 0.5, 0.0001) + 0.35); // thinner than a pixel
			int which = int(UV2.x - 8.5);
			if (which == 3) { // where wheels came down
				on *= 0.6 * noise(where.xz * vec2(1.3, 0.07)) * smoothstep(0.25, 0.6, noise(where.xz * vec2(0.6, 0.02) + 9.0));
			}
			vec3 ink = which == 0 ? vec3(0.66, 0.44, 0.05) : (which == 1 ? vec3(0.76, 0.75, 0.72) : (which == 2 ? vec3(0.55, 0.06, 0.04) : vec3(0.035)));
			col = mix(col, ink, on * (0.72 + 0.26 * noise(where.xz * 2.6)));
		}
		puddle = smoothstep(0.6, 0.78, noise(where.xz * 0.13 + 7.0)) * wet;
	} else if (paved > 0.5) {
		if (UV2.x > 0.5 && UV2.x < 3.0) {
			col = sidewalk(col, UV, UV2.x, UV2.y, far, grain);
		} else {
			col *= 0.9 + 0.13 * grain;
			if (COLOR.a > 0.48) { // a lot: poured in one go
				col *= 0.965 + 0.07 * noise(where.xz * 1.9) * exp(-far * 0.03);
			}
		}
	} else {
		// Grass, stones and earth: rougher the nearer one looks, and of one colour from afar.
		float tufts = noise(where.xz * 6.3) * exp(-far * 0.035) + 0.9 * (noise(where.xz * 17.0) - 0.5) * exp(-far * 0.09);
		col *= 0.9 + 0.06 * grain + 0.13 * (tufts - 0.35) + 0.05 * noise(where.xz * 0.045);
		if (UV.x > 0.01) {
			// The bushes that are too far off to be drawn: a dot for each, and further off still
			// what they come to on the whole.
			float gone = 1.0 - (1.0 - smoothstep(reach * 0.72, reach, far)) * bushes;
			vec2 cell = where.xz / 4.2;
			vec2 which = floor(cell);
			vec2 off = fract(cell) - 0.5 - 0.5 * (vec2(hash(which), hash(which + 31.7)) - 0.5);
			float blur_of = fwidth(cell.x) + fwidth(cell.y);
			float dot_of = step(hash(which + 7.3), UV.x * 2.6) * (1.0 - smoothstep(0.28, 0.4 + blur_of, length(off)));
			float shrub = mix(dot_of, UV.x, clamp(blur_of * 1.6 - 0.35, 0.0, 1.0));
			col = mix(col, vec3(0.384, 0.412, 0.239), shrub * gone);
		}
		// Dry grass stands in tufts, some paler and some darker than the rest.
		float dry = 0.8 * smoothstep(-0.03, 0.06, col.r - col.g) * exp(-far * 0.022);
		if (dry > 0.02) {
			float straw = noise(where.xz * 2.3) - noise(where.xz * 3.7 + 20.0);
			float blades = noise(where.xz * vec2(11.0, 23.0)) - 0.5;
			col *= 1.0 + dry * (0.34 * straw + 0.3 * blades * exp(-far * 0.06));
		}
		if (COLOR.a > 0.1) { // rows in a field
			vec2 dir = noise(floor(where.xz * 0.004)) > 0.5 ? vec2(0.98, 0.2) : vec2(-0.2, 0.98);
			float row = dot(where.xz, dir);
			float melt = clamp(1.0 - fwidth(row) * 1.1, 0.0, 1.0);
			col *= 1.0 + 0.13 * sin(row * 3.5) * melt;
		}
		if (where.y < 1.2) { // the wet edge of a beach
			col *= mix(0.62, 1.0, smoothstep(-1.5, 0.4, where.y));
		}
	}
	col *= 1.0 - 0.17 * wet * (road + paved) - 0.08 * wet;
	ALBEDO = col;
	ROUGHNESS = mix(0.95, mix(0.42, 0.08, puddle), wet * (road + paved + track * puddle));
	SPECULAR = 0.3 + 0.3 * wet;
	EMISSION = col * vec3(1.0, 0.68, 0.36) * lamp * night * (2.8 + 1.4 * wet * road);
	if (beam.x > 0.5) {
		EMISSION += beams(where, normalize(mat3(INV_VIEW_MATRIX) * NORMAL), col) * (1.0 - 0.3 * wet * road);
	}
}
