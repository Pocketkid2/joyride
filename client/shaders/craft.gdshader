shader_type spatial;
// Boats: a whole one in one mesh and one call. UV.x says what a face belongs to, UV2 the
// place on deck about which an outboard engine or a rudder turns.

#include "lamps.gdshaderinc"
#include "beams.gdshaderinc"
instance uniform vec3 paint : source_color, instance_index(0) = vec3(0.8);
instance uniform vec4 drive : instance_index(1); // 0, steering, power, how far the sails are out to the side
instance uniform vec4 state : instance_index(3); // burnt, health, lights, 0

varying flat int part;

void vertex() {
	part = int(UV.x + 0.5);
	if (part == 5) {
		float a = drive.y * 0.55;
		float c = cos(a);
		float s = sin(a);
		vec2 off = VERTEX.xz - UV2;
		VERTEX.xz = UV2 + vec2(off.x * c + off.y * s, off.y * c - off.x * s);
		NORMAL.xz = vec2(NORMAL.x * c + NORMAL.z * s, NORMAL.z * c - NORMAL.x * s);
	} else if (part == 6) { // filled by the wind, more in the middle than at its edges
		VERTEX.x += UV.y * drive.w;
	}
}

void fragment() {
	vec3 col = COLOR.rgb;
	vec3 shine = vec3(0.0);
	float rough = 0.55;
	float flat_on = 1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0);
	if (part == 1) {
		col *= paint;
		rough = 0.25;
		shine = vec3(0.3, 0.36, 0.4) * pow(flat_on, 3.0) * 0.4 * (1.0 - 0.95 * night);
	} else if (part == 2) {
		rough = 0.08;
		shine = vec3(0.3, 0.38, 0.43) * (0.08 + pow(flat_on, 2.0) * 0.6) * (1.0 - 0.95 * night);
	} else if (part == 3) {
		shine = vec3(1.0, 0.05, 0.03) * (0.05 + 3.0 * state.z);
	} else if (part == 4) {
		shine = vec3(0.04, 1.0, 0.25) * (0.05 + 2.4 * state.z);
	} else if (part == 7) {
		shine = vec3(1.0, 0.95, 0.85) * (0.1 + 3.0 * state.z);
	} else if (part == 6) {
		rough = 0.9;
		shine = col * 0.16 * (1.0 - 0.95 * night); // light comes through it
	} else if (part == 8) {
		rough = 0.95;
	}
	float soot = clamp(state.x + (1.0 - state.y) * 0.35, 0.0, 1.0);
	ALBEDO = mix(col, vec3(0.018), soot * 0.92);
	ROUGHNESS = mix(rough, 0.95, soot);
	METALLIC = part == 1 ? 0.1 : 0.0;
	SPECULAR = 0.5;
	EMISSION = shine * (1.0 - state.x);
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 looks = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	if (night > 0.01) {
		EMISSION += ALBEDO * lamplight(at, looks, 0.0);
	}
	if (beam.x > 0.5) {
		EMISSION += beams(at, looks, ALBEDO);
	}
}
