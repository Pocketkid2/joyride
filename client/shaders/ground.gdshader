shader_type spatial;
// Streets, pavements and open land. All markings are worked out here, so the island
// needs no textures: UV is metres across and along the road, UV2 its class plus one
// and the distance to the nearest crossing. COLOR.a says what lies here: 1 road, 0.7
// a track, 0.5 pavement, 0.45 a bare edge of stone, 0.2 a field, 0 whatever grows; there
// UV.x is how much of it is hidden by bushes.

global uniform float night;
global uniform float wet;
#include "beams.gdshaderinc"

uniform float reach = 200.0; // as far off as there are real bushes
uniform float bushes = 1.0; // how many of them

varying vec3 where;
varying float lamp;

const float HALF_WIDE[9] = float[](0.0, 5.4, 3.3, 8.5, 5.6, 4.7, 4.3, 3.0, 13.0);

void vertex() {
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
		float half_road = HALF_WIDE[cls + 1];
		float x = UV.x;
		float ax = abs(x);
		float white = 0.0;
		float yellow = 0.0;
		float dash = smoothstep(0.0, 0.12, sin(UV.y * TAU / 12.0) - 0.1); // 12 m from one to the next
		float dots = smoothstep(0.0, 0.12, sin(UV.y * TAU / 6.0) - 0.1);
		if (cls >= 0 && UV2.y > 4.4) {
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
		} else if (cls >= 2 && cls <= 4 && UV2.y > 0.6 && UV2.y < 4.4 && ax < half_road - 0.3) {
			if (UV2.y < 3.3) { // where people cross
				float s2 = blur.x * 1.5 + 0.02;
				white = smoothstep(0.5 - s2, 0.5 + s2, abs(fract(UV.x / 1.1) - 0.5) * 2.0) * 0.9 * smoothstep(0.6, 0.7, UV2.y) * (1.0 - smoothstep(3.2, 3.3, UV2.y));
			} else if (UV2.y > 3.85 && UV2.y < 4.25) { // and where cars wait for them
				white = 0.9;
			}
			if (cls == 4) {
				white *= 0.0;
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
		float worn = (0.6 + 0.4 * noise(where.xz * 3.0)) * exp(-far * 0.0022);
		col = mix(col, vec3(0.64, 0.63, 0.58), white * 0.85 * worn);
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
	} else if (paved > 0.5) {
		col *= 0.9 + 0.13 * grain;
		if (COLOR.a > 0.48) {
			vec2 slab = abs(fract(where.xz / 1.6) - 0.5);
			float line = smoothstep(0.47, 0.5, max(slab.x, slab.y)) * exp(-far * 0.03);
			col *= 1.0 - 0.16 * line;
			col *= 0.97 + 0.05 * hash(floor(where.xz / 1.6 + 0.5)) * exp(-far * 0.02);
		}
	} else {
		// Grass, stones and earth: rougher the nearer one looks.
		float tufts = noise(where.xz * 6.3) * exp(-far * 0.035) + 0.9 * (noise(where.xz * 17.0) - 0.5) * exp(-far * 0.09);
		float broad = noise(where.xz * 0.045);
		col *= 0.85 + 0.12 * grain + 0.13 * (tufts - 0.35) + 0.12 * broad;
		col = mix(col, col * vec3(1.08, 1.0, 0.86), smoothstep(0.35, 0.8, noise(where.xz * 0.021 + 4.0)) * 0.5);
		if (UV.x > 0.01) {
			// Dark brush with pale earth in between. Near by there are bushes enough that one
			// can touch, and the ground shows what lies under them.
			float close = (1.0 - smoothstep(reach * 0.55, reach, far)) * bushes;
			float bumps = noise(where.xz * 0.31) * 0.55 + noise(where.xz * 0.12 + 3.0) * 0.45;
			float melt = clamp(1.3 - fwidth(where.x + where.z) * 0.16, 0.0, 1.0);
			float cover = mix(UV.x, UV.x * 0.45, close);
			float shrub = smoothstep(-0.07, 0.07, cover * 0.72 + 0.14 - bumps) * step(0.02, cover);
			shrub = mix(cover, shrub, melt);
			vec3 earth = mix(col * min((1.0 - 0.76 * UV.x) / (1.0 - UV.x), 1.4), vec3(0.62, 0.53, 0.37), 0.42 * UV.x);
			col = mix(earth, col * vec3(0.74, 0.79, 0.7), shrub);
		}
		// Dry grass stands in tufts, some paler and some darker than the rest.
		float dry = smoothstep(-0.03, 0.06, col.r - col.g) * exp(-far * 0.022);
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
		EMISSION += col * beams(where, normalize(mat3(INV_VIEW_MATRIX) * NORMAL)) * (1.0 - 0.3 * wet * road);
	}
}
