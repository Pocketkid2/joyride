shader_type spatial;
// Planes and helicopters: a whole one in one mesh and one call. UV.x says what a face belongs
// to, and UV.y whether it has the paint of this one. UV2 is the place about which something
// turns: a wheel that folds away, a flap, a rudder, a propeller.

#include "lamps.gdshaderinc"
#include "beams.gdshaderinc"
instance uniform vec3 paint : source_color, instance_index(0) = vec3(0.8);
instance uniform vec4 drive : instance_index(1); // how far the propeller is round, steering, how fast it turns from 0 to 1, how far the wheels are folded away
instance uniform vec4 stick : instance_index(2); // to the right, back, rudder, how far the flaps are down
instance uniform vec4 state : instance_index(3); // burnt, health, lights, 0

varying flat int part;
varying flat float tinted;

const float FAST = 0.45; // from this speed on one sees a disc and no blades, see canopy.gdshader

vec2 turned(vec2 p, vec2 about, float a) {
	float c = cos(a);
	float s = sin(a);
	p -= about;
	return about + vec2(p.x * c - p.y * s, p.y * c + p.x * s);
}

void vertex() {
	part = int(UV.x + 0.5);
	tinted = UV.y;
	if (part == 5 || part == 11) { // a propeller: round its shaft, which points ahead
		VERTEX.xy = turned(VERTEX.xy, UV2, drive.x);
		NORMAL.xy = turned(NORMAL.xy, vec2(0.0), drive.x);
		if (part == 5 && drive.z > FAST) {
			VERTEX.xy = UV2;
		}
	} else if (part == 6 || part == 12) { // the rotor
		VERTEX.xz = turned(VERTEX.xz, UV2, drive.x);
		NORMAL.xz = turned(NORMAL.xz, vec2(0.0), drive.x);
		if (part == 6 && drive.z > FAST) {
			VERTEX.xz = UV2;
		}
	} else if (part == 7 || part == 13) { // the one at its tail
		VERTEX.yz = turned(VERTEX.yz, UV2, drive.x * 4.3);
		NORMAL.yz = turned(NORMAL.yz, vec2(0.0), drive.x * 4.3);
		if (part == 7 && drive.z > FAST) {
			VERTEX.yz = UV2;
		}
	} else if (part >= 14 && part <= 16) { // ailerons, flaps, elevators
		float a = part == 14 ? stick.x * sign(VERTEX.x) * -0.38 : part == 15 ? stick.w * 0.6 : stick.y * -0.42;
		VERTEX.zy = turned(VERTEX.zy, UV2.yx, -a);
		NORMAL.zy = turned(NORMAL.zy, vec2(0.0), -a);
	} else if (part == 17 || part == 20) { // the rudder, and a nose wheel that steers
		float a = stick.z * (part == 17 ? -0.42 : 0.5);
		VERTEX.xz = turned(VERTEX.xz, UV2, a);
		NORMAL.xz = turned(NORMAL.xz, vec2(0.0), a);
	} else if (part == 18) { // wheels that fold away
		float a = drive.w * (UV.y > 0.5 ? -1.5 : 1.5); // forward or back
		tinted = 0.0;
		VERTEX.zy = turned(VERTEX.zy, UV2.yx, a);
		NORMAL.zy = turned(NORMAL.zy, vec2(0.0), a);
		float gone = smoothstep(0.75, 1.0, drive.w);
		VERTEX.zy = mix(VERTEX.zy, UV2.yx, gone);
		VERTEX.x *= 1.0 - gone;
	}
}

void fragment() {
	vec3 col = COLOR.rgb;
	if (tinted > 0.5) {
		col *= paint;
	}
	vec3 shine = vec3(0.0);
	float rough = 0.6;
	float metal = 0.0;
	float flat_on = 1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0);
	float day = 1.0 - 0.95 * night;
	if (part == 1 || part >= 14 && part <= 17) {
		rough = 0.28;
		metal = 0.05;
		shine = vec3(0.3, 0.36, 0.4) * pow(flat_on, 3.0) * 0.35 * day;
	} else if (part == 2) {
		rough = 0.08;
		shine = vec3(0.3, 0.38, 0.43) * (0.08 + pow(flat_on, 2.0) * 0.6) * day;
	} else if (part == 3) {
		shine = vec3(1.0, 0.05, 0.03) * (0.05 + 3.0 * state.z);
	} else if (part == 4) {
		shine = vec3(0.04, 1.0, 0.25) * (0.05 + 2.4 * state.z);
	} else if (part == 8) {
		shine = vec3(1.0, 0.95, 0.85) * (0.1 + 3.0 * state.z);
	} else if (part == 9) {
		rough = 0.95;
	} else if (part == 10) { // bare metal
		rough = 0.3;
		metal = 0.35;
		shine = vec3(0.42, 0.48, 0.52) * pow(flat_on, 2.0) * 0.5 * day;
	} else if (part == 19) { // flashes while the engine runs
		float beat = fract(TIME * 0.85);
		shine = vec3(1.0, 0.06, 0.03) * (0.05 + (drive.z > 0.02 && beat < 0.13 ? 6.0 : 0.0));
	}
	float soot = clamp(state.x + (1.0 - state.y) * 0.35, 0.0, 1.0);
	ALBEDO = mix(col, vec3(0.018), soot * 0.92);
	ROUGHNESS = mix(rough, 0.95, soot);
	METALLIC = metal;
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
