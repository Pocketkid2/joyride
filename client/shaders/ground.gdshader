shader_type spatial;
// Streets, pavements and grass. All markings are worked out here, so the city
// needs no textures: UV is metres across and along the street, UV2 half its width
// and the distance to the nearest crossing.

global uniform float night;
global uniform float wet;
global uniform vec4 beam; // the headlights of one's own car: where, and which way times how bright

varying vec3 where;
varying float lamp;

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
	float paved = step(0.4, COLOR.a) * (1.0 - road);
	float far = length(where - CAMERA_POSITION_WORLD);
	float grain = noise(where.xz * 0.9) * 0.6 + noise(where.xz * 0.13) * 0.8;
	col *= 0.78 + 0.3 * grain;
	float puddle = 0.0;
	if (road > 0.5) {
		float soft = 0.02 + fwidth(UV.x) * 0.8;
		float half_road = UV2.x;
		float x = abs(UV.x);
		float mark = 0.0;
		if (half_road > 0.1 && UV2.y > 4.4) {
			float dash = smoothstep(0.0, 0.1, sin(UV.y * 1.05) - 0.1);
			if (half_road > 7.0) {
				mark = max(band(x, 0.14, 0.06, soft), band(x, 3.6, 0.07, soft) * dash);
				mark = max(mark, band(x, half_road - 0.35, 0.06, soft));
			} else {
				mark = max(band(x, 0.0, 0.07, soft) * dash, band(x, 3.35, 0.05, soft) * 0.6);
			}
		} else if (half_road > 0.1 && UV2.y > 0.7 && UV2.y < 3.4 && x < half_road - 0.3) {
			mark = smoothstep(0.35 - soft, 0.35 + soft, abs(fract(UV.x / 1.1) - 0.5) * 2.0) * 0.9;
		}
		mark *= 0.55 + 0.45 * noise(where.xz * 3.0);
		col = mix(col, vec3(0.62, 0.61, 0.55), mark * 0.8 * exp(-far * 0.004));
		puddle = smoothstep(0.52, 0.72, noise(where.xz * 0.21 + 7.0)) * wet;
	} else if (paved > 0.5) {
		vec2 slab = abs(fract(where.xz / 1.6) - 0.5);
		float line = smoothstep(0.47, 0.5, max(slab.x, slab.y)) * exp(-far * 0.03);
		col *= 1.0 - 0.28 * line;
	}
	col *= 1.0 - 0.38 * wet * (road + paved);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, mix(0.42, 0.08, puddle), wet * (road + paved));
	SPECULAR = 0.3 + 0.3 * wet;
	EMISSION = col * vec3(1.0, 0.68, 0.36) * lamp * night * (2.1 + 1.4 * wet * road);
	float bright = length(beam.zw);
	if (bright > 0.01) {
		vec2 dir = beam.zw / bright;
		vec2 to = where.xz - beam.xy;
		float ahead = dot(to, dir);
		float side = abs(to.x * dir.y - to.y * dir.x) / (1.3 + max(ahead, 0.0) * 0.3);
		EMISSION += col * vec3(1.0, 0.93, 0.78) * bright * smoothstep(0.0, 5.0, ahead) * exp(-max(ahead, 0.0) * 0.05) * (1.0 - smoothstep(0.35, 1.0, side));
	}
}
