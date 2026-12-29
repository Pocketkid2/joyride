shader_type spatial;
// A whole car in one mesh and one call. UV.x says what a face belongs to, UV.y which door
// or seat, UV2 the axle a wheel turns about or the hinge of a door. CUSTOM0 is its place in
// the pictures and on which layer of them that is, counted from 1; what is on none has only
// its colour. Where a picture shows metal it is said how bright that is, and on the pictures
// of a whole car from afar, what there is of its paint.

#include "folk.gdshaderinc"
#include "lamps.gdshaderinc"
#include "beams.gdshaderinc"
uniform sampler2DArray sheets : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D afar : source_color, repeat_disable, filter_linear_mipmap;
instance uniform vec3 paint : source_color, instance_index(0) = vec3(0.6);
instance uniform vec4 drive : instance_index(1); // how far the wheels have rolled, steering, brakes, siren
instance uniform vec4 sits : instance_index(2); // how far each wheel is up in its arch: front left, right, back left, right
instance uniform vec4 state : instance_index(3); // burnt, health, headlights, broken windows
instance uniform vec4 folk : instance_index(4); // what the driver wears, and which seats are taken, by the living and by the dead
instance uniform vec4 folk_skin : instance_index(5); // their skin, and a number for all else
instance uniform vec4 doors : instance_index(6); // how far each is open: front left and right, back left and right

varying flat vec4 whose; // of those who sit in it: what this is made of, which face, which seat, and a number of their own
varying flat int part;
varying vec3 at_sheet;
varying vec3 spot; // where on the car

// Patches of rust and ash, from 0 to 1.
float patches(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 n = vec4(0.0, 57.0, 113.0, 170.0) + dot(i, vec3(1.0, 57.0, 113.0));
	vec4 a = fract(sin(n) * 43758.5453);
	vec4 b = fract(sin(n + 1.0) * 43758.5453);
	vec4 x = mix(a, b, f.x);
	return mix(mix(x.x, x.y, f.y), mix(x.z, x.w, f.y), f.z);
}

void vertex() {
	spot = VERTEX;
	part = int(UV.x + 0.5);
	at_sheet = CUSTOM0.xyz;
	if (part == 11) { // no two cars have the same plate: there are six in a row on their picture
		int which = int(fract(folk_skin.w * 7.31) * 36.0);
		int rows[6] = {0, 1, 3, 8, 10, 11};
		at_sheet.xy += vec2(float(which % 6) / 12.0, float(rows[which / 6]) / 24.0);
	}
	if (part == 8) { // those who sit in it
		int seat = int(UV.y + 0.5);
		float who = fract(folk_skin.w * (1.0 + float(seat) * 1.618));
		// There are the men, the same with a beard, and the women.
		float face = floor(COLOR.r * 255.0 + 0.5) + floor(who * (EACH - 0.01));
		face += COLOR.r < 0.02 && fract(who * 7.0) > 0.65 ? EACH : 0.0;
		whose = vec4(UV2.x, face, float(seat), who);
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
	float rough = 0.75;
	float metal = 0.0;
	vec4 seen = at_sheet.z > 0.5 && part != 8 ? texture(sheets, vec3(at_sheet.xy, at_sheet.z - 1.0)) : vec4(1.0);
	if (part == 8) { // the one who drives has colours of their own, the others some or other, unless all wear the same
		bool leads = whose.z < 0.5;
		int stuff = int(whose.x + 0.5);
		vec3 bare = as_light(leads ? folk_skin.rgb : mix(folk_skin.rgb, vec3(0.86, 0.62, 0.48) * (0.5 + 0.6 * whose.w), 0.7));
		vec3 coat = leads || COLOR.g > 0.5 ? folk.rgb : 0.38 + 0.24 * cos(6.283 * (whose.w + vec3(0.0, 0.33, 0.67)));
		vec4 there = looks_of(stuff, at_sheet, stuff == 1 ? as_light(coat) : stuff == 2 ? vec3(0.03, 0.04, 0.06) : as_light(COLOR.rgb), bare, whose.y, vec3(0.13, 0.065, 0.025) * (0.1 + 2.0 * whose.w * whose.w));
		col = there.rgb;
		rough = there.a;
	} else if (part == 10) {
		seen = texture(afar, at_sheet.xy);
		col *= seen.rgb * mix(vec3(1.0), paint, seen.a);
		rough = 0.35;
	} else if (at_sheet.z < -0.5) { // a wheel or a lamp from the same pictures
		vec4 own = texture(afar, at_sheet.xy);
		col *= own.rgb * mix(vec3(1.0), paint, own.a);
	} else if (at_sheet.z > 0.5) {
		col *= seen.rgb;
		metal = seen.a;
		rough = mix(0.75, 0.2, metal);
	}
	if (part == 1 || part == 9) {
		col *= part == 1 ? paint : vec3(1.0);
		rough = 0.24;
		// A clear coat that shows the sky at a flat angle.
		float flat_on = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 3.0);
		shine = vec3(0.3, 0.36, 0.4) * flat_on * 0.45 * (1.0 - 0.95 * night);
	} else if (part == 2) {
		rough = 0.08;
		float flat_on = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 2.0);
		shine = vec3(0.3, 0.38, 0.43) * (0.08 + flat_on * 0.6) * (1.0 - 0.95 * night);
	} else if (part == 3) {
		shine = vec3(1.0, 0.93, 0.78) * (0.3 + 0.7 * seen.g) * (0.06 + state.z * (1.2 + 2.2 * night));
		rough = 0.15;
	} else if (part == 4) {
		shine = vec3(1.0, 0.07, 0.04) * (0.4 + 0.6 * seen.r) * (0.04 + 0.7 * state.z + 2.4 * drive.z);
		rough = 0.15;
	} else if (part == 6 || part == 7) {
		float on = step(0.5, fract(TIME * 2.6 + (part == 6 ? 0.0 : 0.5))) * drive.w;
		vec3 tint = col / max(max(col.r, col.g), max(col.b, 0.02));
		shine = tint * tint * on * 6.0;
		rough = 0.15;
	}
	float soot = clamp(state.x + (1.0 - state.y) * 0.45, 0.0, 1.0);
	vec3 burnt = vec3(0.02);
	if (state.x > 0.5 && part != 2) { // the paint is gone: bare metal that rusts, and ash
		float rust = patches(spot * 3.1) * 0.6 + patches(spot * 9.7) * 0.4;
		burnt = mix(vec3(0.03, 0.028, 0.027), vec3(0.17, 0.075, 0.035), smoothstep(0.42, 0.75, rust));
		burnt = mix(burnt, vec3(0.2, 0.19, 0.18), smoothstep(0.62, 0.8, patches(spot * 5.3 + 7.0)) * 0.6) * (0.5 + 0.5 * COLOR.g);
	}
	ALBEDO = mix(col, burnt, soot * (part == 2 ? 0.4 : 0.94));
	ROUGHNESS = mix(rough, 0.95, soot);
	METALLIC = (part == 1 || part == 9 ? 0.25 : metal * 0.7) * (1.0 - soot);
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
