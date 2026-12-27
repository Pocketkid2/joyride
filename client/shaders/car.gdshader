shader_type spatial;
// A whole car in one mesh and one call. UV.x says what a face belongs to, UV2 the
// axle a wheel turns about.

#include "lamps.gdshaderinc"
#include "beams.gdshaderinc"
instance uniform vec3 paint : source_color, instance_index(0) = vec3(0.6);
instance uniform vec4 drive : instance_index(1); // how far the wheels have rolled, steering, brakes, siren
instance uniform vec4 sits : instance_index(2); // how far each wheel is up in its arch: front left, right, back left, right
instance uniform vec4 state : instance_index(3); // burnt, health, headlights, broken windows
instance uniform vec4 folk : instance_index(4); // what the driver wears, and which seats are taken, by the living and by the dead
instance uniform vec4 folk_skin : instance_index(5); // their skin, and a number for all else
instance uniform vec4 doors : instance_index(6); // how far each is open: front left and right, back left and right

varying flat vec3 wears;
varying flat int part;

void vertex() {
	part = int(UV.x + 0.5);
	if (part == 8) { // those who sit in it
		int seat = int(UV.y + 0.5);
		int stuff = int(UV2.x + 0.5);
		float who = fract(folk_skin.w * (1.0 + float(seat) * 1.618));
		vec3 other = 0.32 + 0.24 * cos(6.283 * (who + vec3(0.0, 0.33, 0.67)));
		wears = stuff == 0 ? mix(folk_skin.rgb, vec3(0.62, 0.42, 0.3) * (0.5 + who), seat == 0 ? 0.0 : 0.7) : (stuff == 1 ? (seat == 0 ? folk.rgb : other) : (stuff == 2 ? vec3(0.05, 0.055, 0.07) : (stuff == 3 ? vec3(0.12, 0.07, 0.04) * (0.3 + 1.6 * who) : COLOR.rgb)));
		int there = int(folk.w + 0.5) >> seat;
		if ((there >> 4) % 2 == 1) { // dead: sunk forward from the hips
			vec2 off = VERTEX.yz - vec2(COLOR.a * 2.0, UV2.y);
			float up = smoothstep(0.0, 0.28, off.x);
			float a = (seat == 0 ? 0.75 : 0.95) * up;
			float c = cos(a);
			float s = sin(a);
			VERTEX.yz = vec2(COLOR.a * 2.0, UV2.y) + vec2(off.x * c + off.y * s, off.y * c - off.x * s);
			VERTEX.x += off.x * up * 0.3 * (who - 0.5);
			NORMAL.yz = vec2(NORMAL.y * c + NORMAL.z * s, NORMAL.z * c - NORMAL.y * s);
		} else if (there % 2 == 0) {
			VERTEX = vec3(0.0, 0.3, 0.0);
		}
	}
	if (part != 8 && part != 5 && UV.y > 0.5) { // on a door, which turns about its hinge
		float a = doors[int(UV.y + 0.5) - 1] * 1.15 * sign(UV2.x);
		float c = cos(a);
		float s = sin(a);
		vec2 off = VERTEX.xz - UV2;
		VERTEX.xz = UV2 + vec2(off.x * c + off.y * s, off.y * c - off.x * s);
		NORMAL.xz = vec2(NORMAL.x * c + NORMAL.z * s, NORMAL.z * c - NORMAL.x * s);
	}
	if (part == 5) {
		vec3 axle = vec3(sign(VERTEX.x) * abs(UV.y), UV2.y, UV2.x);
		vec3 p = VERTEX - axle;
		float a = drive.x / max(UV2.y, 0.2);
		float c = cos(a);
		float s = sin(a);
		p.yz = vec2(p.y * c - p.z * s, p.y * s + p.z * c);
		NORMAL.yz = vec2(NORMAL.y * c - NORMAL.z * s, NORMAL.y * s + NORMAL.z * c);
		if (UV2.x < 0.0) {
			// The inner wheel is turned further, as in car_motor.gd.
			float t = -atan(sin(drive.y), cos(drive.y) - sin(drive.y) * axle.x / (2.0 * -axle.z));
			p.xz = vec2(p.x * cos(t) + p.z * sin(t), -p.x * sin(t) + p.z * cos(t));
			NORMAL.xz = vec2(NORMAL.x * cos(t) + NORMAL.z * sin(t), -NORMAL.x * sin(t) + NORMAL.z * cos(t));
		}
		VERTEX = p + axle;
		VERTEX.y += axle.z < 0.0 ? (axle.x < 0.0 ? sits.x : sits.y) : (axle.x < 0.0 ? sits.z : sits.w);
	}
}

void fragment() {
	vec3 col = COLOR.rgb;
	vec3 shine = vec3(0.0);
	float rough = 0.7;
	if (part == 1) {
		col *= paint;
		rough = 0.24;
		// A clear coat that shows the sky at a flat angle.
		float flat_on = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 3.0);
		shine = vec3(0.3, 0.36, 0.4) * flat_on * 0.45 * (1.0 - 0.95 * night);
	} else if (part == 2) {
		rough = 0.08;
		float flat_on = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 2.0);
		shine = vec3(0.3, 0.38, 0.43) * (0.08 + flat_on * 0.6) * (1.0 - 0.95 * night);
	} else if (part == 3) {
		shine = vec3(1.0, 0.93, 0.78) * (0.1 + state.z * (1.2 + 2.2 * night));
	} else if (part == 4) {
		shine = vec3(1.0, 0.07, 0.04) * (0.06 + 0.7 * state.z + 2.4 * drive.z);
	} else if (part == 6 || part == 7) {
		float on = step(0.5, fract(TIME * 2.6 + (part == 6 ? 0.0 : 0.5))) * drive.w;
		shine = (part == 6 ? vec3(1.0, 0.04, 0.03) : vec3(0.05, 0.16, 1.0)) * on * 6.0;
	} else if (part == 8) {
		col = wears;
		rough = 0.9;
	}
	float soot = clamp(state.x + (1.0 - state.y) * 0.45, 0.0, 1.0);
	ALBEDO = mix(col, vec3(0.018), soot * (part == 2 ? 0.4 : 0.92));
	ROUGHNESS = mix(rough, 0.95, soot);
	METALLIC = part == 1 ? 0.25 : 0.0;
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
