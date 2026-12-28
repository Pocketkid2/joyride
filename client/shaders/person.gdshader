shader_type spatial;
// A whole person in one mesh and one call. They are not bent by joints that somebody
// turns, but by where hands and feet are to be: hips, knees, shoulders and elbows follow
// from that. Walking is worked out here from a few numbers, so a foot on the ground
// stays where it is; whatever else people do, BodyMoves says where hands and feet go.
//
// UV: which limb, and how much of its lower half a corner is. UV2: what it is made of,
// and how much of the hand or foot it is. COLOR: see BodyKit.

instance uniform vec3 skin : source_color, instance_index(0) = vec3(0.7, 0.5, 0.4);
instance uniform vec3 coat : source_color, instance_index(1) = vec3(0.3);
instance uniform vec3 legs : source_color, instance_index(2) = vec3(0.15);
instance uniform vec3 hair : source_color, instance_index(3) = vec3(0.1);
instance uniform vec4 gait : instance_index(4); // strides so far, metres of one (0 stands), 0 walking .. 1 running, something in hand
instance uniform vec4 pose : instance_index(5); // fallen (below 0 on the face), swimming, looking up, legs turned away from the chest
// If the first of those is 3, nobody holds this body up, see Ragdoll. Then hips are where
// the whole mesh is, turn_l and turn_r say how chest and head are turned, and the last
// number of each hand and foot which way its elbow or knee points.
// If it is 2, they sit in a car with something in hand: the other three are then how far the
// head is turned to the left and looks up, and where the knees point.
instance uniform vec4 hand_l : instance_index(6); // where the wrist is, and how much that counts
instance uniform vec4 hand_r : instance_index(7);
instance uniform vec4 foot_l : instance_index(8); // where the ankle is, and how much that counts
instance uniform vec4 foot_r : instance_index(9);
instance uniform vec4 hips : instance_index(10); // how far they are moved, and turned
instance uniform vec4 chest : instance_index(11); // leans forward, turned to the left, to the side, nods
instance uniform vec4 more : instance_index(12); // how the ground rises ahead, how far each fist is closed, a number of their own
// How each whole hand is turned, as a quaternion, or nothing if it only goes on from the
// arm. Where such a hand is goes by the chest, and not by the ground: see GunHold.
instance uniform vec4 turn_l : instance_index(13);
instance uniform vec4 turn_r : instance_index(14);
instance uniform vec4 gun : instance_index(15); // how far the magazine is from its place, and how far back the bolt

#include "lamps.gdshaderinc"
#include "beams.gdshaderinc"

const float THIGH = 0.44;
const float SHIN = 0.40;
const float UPPER = 0.285;
const float FORE = 0.26;
const vec3 HIP = vec3(0.092, 0.93, 0.0);
const vec3 SHOULDER = vec3(0.185, 1.44, 0.0);
const vec3 PELVIS = vec3(0.0, 0.96, 0.0);
const vec3 WAIST = vec3(0.0, 1.05, 0.0);
const vec3 NECK = vec3(0.0, 1.50, 0.0);

varying vec3 tint;
varying vec3 spot; // where on the body, as it stands upright
varying vec3 kind;
varying flat int stuff;
varying flat int limb;

mat3 about_x(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
}

mat3 about_y(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c));
}

mat3 about_z(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat3(vec3(c, s, 0.0), vec3(-s, c, 0.0), vec3(0.0, 0.0, 1.0));
}

mat3 turned_by(vec4 q) {
	vec3 a = q.xyz * 2.0;
	vec3 b = q.xyz * a;
	vec3 c = vec3(q.x * a.y, q.x * a.z, q.y * a.z);
	vec3 w = q.w * a;
	return mat3(vec3(1.0 - b.y - b.z, c.x + w.z, c.y - w.y), vec3(c.x - w.z, 1.0 - b.x - b.z, c.z + w.x), vec3(c.y + w.y, c.z - w.x, 1.0 - b.x - b.y));
}

// Two bones that reach from `from` for `to` and give way towards `pole`. `sign_` is 1 for
// a knee, which goes forward, and -1 for an elbow, which goes back.
void reach(vec3 from, inout vec3 to, vec3 pole, float l1, float l2, float sign_, out mat3 one, out mat3 two, out vec3 mid) {
	vec3 d = to - from;
	float far = clamp(length(d), 0.16, (l1 + l2) * 0.997);
	d = normalize(d);
	to = from + d * far;
	float c = (l1 * l1 + far * far - l2 * l2) / (2.0 * l1 * far);
	vec3 o = normalize(pole - d * dot(pole, d));
	mid = from + (d * c + o * sqrt(max(1.0 - c * c, 0.0))) * l1;
	vec3 x = cross(d, o) * sign_;
	vec3 y = (from - mid) / l1;
	one = mat3(x, y, cross(x, y));
	y = (mid - to) / l2;
	two = mat3(x, y, cross(x, y));
}

// Which way a joint points, said as an angle about the line from `a` to `b`.
vec3 pole_of(vec3 a, vec4 b, vec3 begins) {
	vec3 d = normalize(b.xyz - a);
	vec3 u = normalize(begins - d * dot(begins, d));
	return u * cos(b.w) + cross(d, u) * sin(b.w);
}

// Where an ankle is, `u` of the way through a stride: how far ahead, how high, and how
// far the toes point up. The foot comes down on its heel, lies flat and goes back as fast
// as the body goes ahead, rolls off over its ball and swings forward.
vec3 tread(float u, float stride, float run) {
	float down = mix(0.62, 0.36, run);
	float span = stride * down;
	float ahead = span * mix(0.47, 0.33, run); // running, the body is ahead of its feet
	float strike = mix(0.32, 0.08, run) * min(stride, 1.0);
	float push = mix(0.85, 0.75, run) * min(stride, 1.0);
	float s0 = sin(strike);
	float c0 = cos(strike);
	float s1 = sin(push);
	float c1 = cos(push);
	if (u < down) {
		float t = u / down;
		float flat_at = ahead - span * t;
		float up = strike * (1.0 - smoothstep(0.0, 0.22, t));
		float off = push * smoothstep(0.5, 1.0, t) * smoothstep(0.5, 1.0, t);
		if (off <= 0.0) {
			return vec3(flat_at - 0.055 + 0.055 * cos(up) - 0.09 * sin(up), 0.055 * sin(up) + 0.09 * cos(up), up);
		}
		return vec3(flat_at + 0.125 - 0.125 * cos(off) + 0.09 * sin(off), 0.125 * sin(off) + 0.09 * cos(off), -off);
	}
	float t = (u - down) / (1.0 - down);
	vec2 from = vec2(ahead - span + 0.125 - 0.125 * c1 + 0.09 * s1, 0.125 * s1 + 0.09 * c1);
	vec2 to = vec2(ahead - 0.055 + 0.055 * c0 - 0.09 * s0, 0.055 * s0 + 0.09 * c0);
	float lift = mix(0.055, 0.17 + 0.075 * stride, run) * min(stride * 1.4, 1.0);
	vec2 at = mix(from, to, vec2(smoothstep(-0.12, 1.04, t), t));
	at.y += lift * sin(PI * pow(t, 0.75));
	return vec3(at, mix(-push * mix(1.0, 1.25, run * sin(PI * min(t * 1.4, 1.0))), strike, smoothstep(0.1, mix(0.75, 1.0, run), t)));
}

void vertex() {
	limb = int(UV.x + 0.5);
	stuff = int(UV2.x + 0.5);
	kind = COLOR.rgb;
	spot = VERTEX;
	tint = stuff == 0 ? skin : stuff == 1 ? coat : stuff == 2 ? legs : stuff == 3 ? hair : COLOR.rgb;
	vec3 p = VERTEX;
	vec3 n = NORMAL;

	float stride = gait.y;
	float run = gait.z;
	float moving = smoothstep(0.0, 0.45, stride);
	float beat = gait.x * TAU;
	float held = gait.w;
	bool limp = pose.x > 2.5;
	bool sits = !limp && pose.x > 1.5;
	float fallen = limp || sits ? 0.0 : abs(pose.x);
	float swims = sits ? 0.0 : pose.y;
	float busy = limp ? 1.0 : max(foot_l.w, foot_r.w); // something else than walking
	moving *= 1.0 - busy;
	float still = 1.0 - max(moving, busy);
	float breath = limp ? 0.0 : sin(TIME * 1.7 + more.w * 40.0);
	float sway = sin(TIME * 0.45 + more.w * 90.0) * still;

	// The hips go up and down, from one foot to the other, and turn with the legs.
	vec3 at_hips = PELVIS + hips.xyz;
	at_hips.y += moving * mix(-0.034 - 0.018 * cos(2.0 * beat - 0.5), -0.075 - 0.034 * cos(2.0 * beat - 2.26), run) - still * 0.012;
	at_hips.x += -sin(beat) * 0.02 * moving * (1.0 - 0.5 * run) + sway * 0.018;
	at_hips.y -= fallen * (1.0 - fallen) * 1.5;
	float turned = hips.w + pose.w * 0.75 * moving - cos(beat) * mix(0.07, 0.14, run) * moving;
	float lean = chest.x + moving * mix(0.02, 0.20 + 0.035 * stride, run);
	mat3 low = about_y(turned) * about_x(-lean * 0.45) * about_z(sin(beat) * 0.045 * moving - sway * 0.03);
	// With both hands on something the shoulders hardly swing.
	float steady = dot(turn_l, turn_l) * hand_l.w;
	mat3 high = about_y(chest.y + cos(beat) * mix(0.045, 0.20, run) * moving * (1.0 - steady)) * about_x(-lean) * about_z(chest.z + sway * 0.02 * (1.0 - steady));
	if (limp) {
		low = mat3(1.0);
		high = turned_by(turn_l);
	}
	vec3 at_waist = at_hips + low * (WAIST - PELVIS);

	if (limb == 4 || limb == 5) {
		float side = limb == 4 ? -1.0 : 1.0;
		vec4 set = limb == 4 ? foot_l : foot_r;
		vec3 step_ = tread(fract(gait.x + (limb == 4 ? 0.0 : 0.5)), stride, run);
		mat3 way = about_y(pose.w);
		vec3 ankle = mix(vec3(side * 0.105, 0.09, side * 0.025), way * vec3(side * mix(0.062, 0.035, run), step_.y + step_.x * more.x, -step_.x), moving);
		ankle = mix(ankle, set.xyz, set.w);
		float toes = step_.z * moving + atan(more.x) * moving;
		float out_ = pose.w * moving - side * mix(0.16, 0.05, moving);
		// Swimming, the legs beat up and down.
		ankle = mix(ankle, vec3(side * 0.08, 0.14, side * 0.16 * sin(beat * 2.0) + 0.05), swims);
		toes = mix(toes, -1.1, swims);
		// Lying there, one knee is drawn up.
		ankle = mix(ankle, vec3(side * 0.16, limb == 5 ? 0.24 : 0.10, limb == 5 ? -0.12 : 0.0), fallen);
		toes = mix(toes, -0.5, fallen);
		out_ = mix(out_, -side * 0.5, fallen);
		vec3 from = at_hips + low * (vec3(side * HIP.x, HIP.y, 0.0) - PELVIS);
		vec3 pole = about_y(sits ? pose.w : out_ * 0.8) * vec3(side * 0.06, 0.12, -1.0);
		if (sits) {
			out_ = pose.w;
		}
		if (limp) {
			ankle = set.xyz;
			pole = pole_of(from, set, vec3(0.0, 0.0, -1.0));
		}
		mat3 one;
		mat3 two;
		vec3 mid;
		reach(from, ankle, pole, THIGH, SHIN, 1.0, one, two, mid);
		mat3 three = limp ? two * about_x(-0.55) : about_y(out_) * about_x(toes);
		vec3 rest = vec3(side * HIP.x, 0.0, 0.0);
		vec3 a = one * (p - rest - vec3(0.0, 0.93, 0.0)) + from;
		vec3 b = two * (p - rest - vec3(0.0, 0.49, 0.0)) + mid;
		vec3 c = three * (p - rest - vec3(0.0, 0.09, 0.0)) + ankle;
		// The front of a bent knee stays round.
		a = mix(mix(a, b, UV.y), c, UV2.y);
		vec3 na = mix(mix(one * n, two * n, UV.y), three * n, UV2.y);
		p = a;
		n = na;
	} else if (limb == 2 || limb == 3 || limb >= 6) {
		bool left = limb == 2 || limb == 7;
		float side = left ? -1.0 : 1.0;
		vec3 from = at_waist + high * (vec3(side * SHOULDER.x, SHOULDER.y, 0.0) - WAIST);
		// Arms swing against the legs. Walking, they hang and go along a little, more to the
		// front than to the back; running, they pump with bent elbows.
		float s = cos(beat) * side;
		float swing = 0.09 + moving * (0.03 + 0.15 * s * min(stride, 1.5));
		vec3 loose = vec3(side * (0.045 + 0.01 * breath * still), -cos(swing) * (0.522 - 0.014 * (s + 1.0) * moving), -sin(swing) * 0.52);
		vec3 pumps = mix(vec3(side * 0.055, -0.33, 0.13), vec3(-side * 0.055, -0.10, -0.32), s * 0.5 + 0.5);
		vec3 wrist = from + high * mix(loose, pumps, run * moving);
		vec3 pole = high * vec3(side * 0.45, -0.25, 0.85);
		vec4 set = left ? hand_l : hand_r;
		vec4 turn = left ? turn_l : turn_r;
		float whole = limp ? 0.0 : step(0.25, dot(turn, turn));
		wrist = mix(wrist, mix(set.xyz, at_waist + high * (set.xyz - WAIST), whole), set.w);
		pole = mix(pole, mix(vec3(side * 0.55, -0.75, 0.35), high * vec3(side * 0.62, -0.85, 0.18), whole), set.w);
		// Crawl: one arm after the other round and round.
		float round_ = beat * 1.0 + (limb == 2 ? 0.0 : PI);
		wrist = mix(wrist, from + vec3(side * 0.10, cos(round_) * 0.5, -sin(round_) * 0.42), swims);
		pole = mix(pole, vec3(side, 0.0, 0.3), swims);
		wrist = mix(wrist, from + vec3(side * (limb == 2 ? 0.42 : 0.30), limb == 2 ? 0.10 : -0.36, 0.05), fallen);
		if (limp) {
			wrist = set.xyz;
			pole = pole_of(from, set, vec3(0.0, 0.0, 1.0));
		}
		mat3 one;
		mat3 two;
		vec3 mid;
		reach(from, wrist, pole, UPPER, FORE, -1.0, one, two, mid);
		vec3 rest = vec3(side * SHOULDER.x, 0.0, 0.0);
		mat3 palm = two;
		if (whole * set.w > 0.0) {
			mat3 as_said = high * turned_by(turn);
			palm[1] = normalize(mix(two[1], as_said[1], set.w));
			palm[2] = mix(two[2], as_said[2], set.w);
			palm[0] = normalize(cross(palm[1], palm[2]));
			palm[2] = cross(palm[0], palm[1]);
		}
		if (limb >= 6) {
			// What is in the fist goes with it. Parts of it move: the magazine wherever the
			// other hand takes it, the bolt straight back.
			int part = int(UV.y + 0.5);
			p += part == 1 ? gun.xyz : part == 2 ? vec3(0.0, cos(COLOR.a), sin(COLOR.a)) * gun.w : vec3(0.0);
			bool shown = held > 0.5 && (part != 1 || gun.y > -5.0);
			p = shown ? wrist + palm * p : at_hips;
			n = palm * n;
			COLOR.a = 1.0;
		} else {
			// Fingers curl towards the palm, first at the knuckles.
			float fist = clamp(max(mix(0.28, 0.42, run * moving), limb == 2 ? more.y : more.z), 0.0, 1.0) * min(UV2.y * 3.0, 1.0);
			if (UV2.y > 0.0) {
				mat3 curl = about_z(-side * fist * 1.45 * smoothstep(0.0, 0.5, UV2.y));
				mat3 tip = about_z(-side * fist * 1.7 * smoothstep(0.4, 1.0, UV2.y));
				vec3 joint = vec3(side * SHOULDER.x, 0.765, p.z);
				p = joint + tip * (p - joint);
				joint.y = 0.80;
				p = joint + curl * (p - joint);
				n = curl * (tip * n);
			}
			vec3 a = one * (p - rest - vec3(0.0, 1.44, 0.0)) + from;
			vec3 b = two * (p - rest - vec3(0.0, 1.155, 0.0)) + mid;
			vec3 c = palm * (p - rest - vec3(0.0, 0.895, 0.0)) + wrist;
			float end = 1.0 - smoothstep(0.880, 0.925, spot.y);
			p = mix(mix(a, b, UV.y), c, end);
			n = mix(mix(one * n, two * n, UV.y), palm * n, end);
		}
	} else {
		float up = limb == 1 ? 1.0 : smoothstep(0.97, 1.24, p.y);
		// Breathing.
		p.z *= 1.0 + 0.018 * breath * smoothstep(1.05, 1.3, p.y) * (1.0 - smoothstep(1.38, 1.46, p.y));
		vec3 neck = at_waist + high * (NECK - WAIST);
		vec3 a = at_hips + low * (p - PELVIS);
		vec3 b = at_waist + high * (p - WAIST);
		vec3 q = mix(a, b, up);
		vec3 m = mix(low * n, high * n, up);
		if (limb == 1) {
			// The head looks where they look and does not go along with the shoulders.
			mat3 look = about_y(chest.y * 0.35 + sway * 0.25) * about_x(pose.z * 0.55 * (1.0 - swims) - chest.x * 0.35 - chest.w + swims * 0.5) * about_z(chest.z * 0.4);
			if (limp) {
				look = turned_by(turn_r);
			} else if (sits) {
				look = about_y(pose.y) * about_x(pose.z) * about_z(chest.z * 0.5);
			}
			q = mix(q, neck + look * (p - NECK), UV.y);
			m = mix(m, look * n, UV.y);
		}
		p = q;
		n = m;
	}
	// Swimming one lies flat in the water.
	if (swims > 0.0 && !limp) {
		mat3 lies = about_x(-1.36 * swims);
		p = PELVIS + lies * (p - PELVIS);
		n = lies * n;
	}
	// Falling: the knees give way, then over onto the back or the face.
	if (fallen > 0.0) {
		mat3 over = about_x(1.5 * smoothstep(0.12, 1.0, fallen) * sign(pose.x));
		p = over * p;
		p.y += 0.12 * smoothstep(0.3, 1.0, fallen);
		n = over * n;
	}
	VERTEX = p;
	NORMAL = normalize(n);
}

float ink(float d, float soft) {
	return 1.0 - smoothstep(-soft, soft, d);
}

void fragment() {
	vec3 col = tint;
	float shade = COLOR.a;
	float soft = max(length(fwidth(spot.xy)), 0.0006);
	float near = 1.0 - smoothstep(0.004, 0.012, soft); // from far off it is all one
	float rough = 0.85;
	float x = abs(spot.x);
	if (stuff == 0 && limb == 1 && kind.b > 0.5) { // the face
		if (spot.z < -0.02) {
			vec2 eye = vec2(x - 0.0315, spot.y - 1.6610 - (x - 0.0315) * 0.06);
			float lid = length(eye / vec2(0.0148, 0.0064));
			vec3 ball = mix(vec3(0.74, 0.73, 0.70), hair * 0.35 + vec3(0.03, 0.035, 0.03), ink(length(eye) - 0.0062, soft));
			ball = mix(ball, vec3(0.01), ink(length(eye) - 0.0029, soft));
			col = mix(col, col * 0.62, ink((length(eye / vec2(1.25, 1.0)) - 0.0135) * 0.6, soft + 0.005) * 0.55);
			col = mix(col, ball * smoothstep(0.012, -0.002, eye.y), ink((lid - 1.0) * 0.008, soft));
			// Lashes and brows.
			col = mix(col, vec3(0.03, 0.02, 0.02), ink(abs(lid - 1.0) * 0.008 - 0.0009, soft) * step(-0.001, eye.y) * 0.85 * near);
			float arch = 1.6815 + 0.0045 * sin(clamp((x - 0.012) / 0.040, 0.0, 1.0) * PI * 0.85);
			col = mix(col, hair * 0.55 + vec3(0.02), ink(max(abs(spot.y - arch) - 0.0030, abs(x - 0.032) - 0.0185), soft) * 0.85);
			// The mouth, and a shadow under the nose and the lip.
			float bow = 1.5975 - 0.0022 * cos(x * 130.0) + x * x * 1.5;
			vec2 lips = vec2(x / 0.0245, (spot.y - bow) / (0.0072 * sqrt(max(1.0 - x * x / 0.0006, 0.02))));
			col = mix(col, col * vec3(0.80, 0.50, 0.48), ink((length(lips) - 1.0) * 0.007, soft) * 0.8);
			col = mix(col, col * 0.35, ink(max(abs(spot.y - bow) - 0.0009, x - 0.0225), soft) * near * 0.8);
			col *= 1.0 - 0.30 * exp(-pow(length(vec2(x / 0.013, (spot.y - 1.609) / 0.005)), 2.0));
			col *= 1.0 - 0.16 * exp(-pow(length(vec2(x / 0.018, (spot.y - 1.584) / 0.006)), 2.0));
			col = mix(col, col * vec3(1.10, 0.86, 0.82), 0.5 * exp(-pow(length(vec2((x - 0.045) / 0.018, (spot.y - 1.628) / 0.016)), 2.0)));
		}
		if (kind.g > 0.5) { // a beard
			float edge = 1.612 + 0.05 * smoothstep(0.03, 0.068, x) - 0.035 * smoothstep(0.012, 0.0, x - 0.026) * step(1.588, spot.y) * step(spot.y, 1.604);
			col = mix(col, hair * 0.8, ink(spot.y - edge, 0.004 + soft) * 0.72 * step(spot.z, 0.05) * (1.0 - ink(length(vec2(x / 0.022, (spot.y - 1.5975) / 0.0085)) - 1.0, 0.15)));
		}
		shade *= mix(1.0, 0.72, smoothstep(1.575, 1.545, spot.y));
	} else if (stuff == 1) { // what they wear above
		int garb = int(kind.r * 8.0 + 0.5);
		bool front = spot.z < 0.0 && limb == 0;
		// Cloth hangs in folds, more so where it is bent.
		float at_waist = exp(-pow((spot.y - 1.03) / 0.07, 2.0));
		float fold = sin(spot.y * 95.0 + sin(spot.x * 31.0 + spot.z * 23.0) * 2.2) * (limb == 0 ? at_waist : exp(-pow((spot.y - 1.17) / 0.07, 2.0)));
		shade *= 1.0 + 0.09 * fold * near;
		if (limb == 0) {
			shade *= 1.0 - 0.16 * smoothstep(0.13, 0.17, x) * smoothstep(1.42, 1.2, spot.y); // under the arms
		}
		if (kind.g > 0.9) {
			col *= garb == 4 ? 0.85 : 0.88;
		}
		if (front && kind.g < 0.9) {
			if (garb == 0) { // a jacket: open at the top, with a zip
				float gap = 0.010 + max(spot.y - 1.28, 0.0) * 0.28;
				col = mix(col, vec3(0.62, 0.62, 0.60), ink(x - gap, soft) * step(1.28, spot.y));
				col = mix(col, vec3(0.08), ink(abs(x - (spot.y > 1.28 ? gap : 0.0)) - 0.0030, soft) * 0.7);
				col *= 1.0 - 0.45 * near * ink(max(abs(spot.x * sign(spot.x) - 0.105 - (spot.y - 1.03) * 0.35) - 0.003, abs(spot.y - 1.03) - 0.06), soft);
			} else if (garb == 1) { // a round neck
				col = mix(col, col * 0.7, ink(abs(length(vec2(x, spot.y - 1.515)) - 0.075) - 0.003, soft) * 0.8);
			} else if (garb == 2) { // buttons and a pocket
				col = mix(col, col * 0.72, ink(abs(x - 0.014) - 0.0012, soft) * near);
				float b = abs(fract(spot.y / 0.085) - 0.5) * 0.085;
				col = mix(col, vec3(0.82, 0.80, 0.75), ink(length(vec2(x, 0.0425 - b)) - 0.0050, soft));
				col = mix(col, col * 0.75, near * ink(abs(max(abs(spot.x + 0.08) - 0.036, abs(spot.y - 1.30) - 0.042)) - 0.0014, soft));
			} else if (garb == 3) { // a pouch and two strings
				col = mix(col, col * 0.72, near * ink(abs(max(x - 0.115 + max(spot.y - 1.04, 0.0) * 0.6, abs(spot.y - 1.035) - 0.075)) - 0.002, soft));
				col = mix(col, vec3(0.85), ink(max(abs(x - 0.026) - 0.0026, abs(spot.y - 1.36) - 0.07), soft));
			} else if (garb == 4) { // shirt and tie under a suit
				float gap = (spot.y - 1.17) * 0.27;
				float in_it = ink(x - gap, soft) * step(1.17, spot.y);
				vec3 tie = mix(vec3(0.33, 0.05, 0.06), vec3(0.05, 0.10, 0.24), step(0.5, fract(more.w * 7.0)));
				vec3 under = mix(vec3(0.86, 0.87, 0.88), tie, ink(x - 0.010 - (1.46 - spot.y) * 0.045, soft));
				col = mix(col, under, in_it);
				col = mix(col, col * 0.6, ink(abs(x - gap - 0.030 * smoothstep(1.17, 1.30, spot.y)) - 0.0018, soft) * step(1.17, spot.y) * (1.0 - in_it) * near);
				col = mix(col, vec3(0.06), ink(length(vec2(spot.x - 0.012, spot.y - 1.12)) - 0.006, soft));
				col = mix(col, col * 0.6, ink(x - 0.0016, soft) * step(spot.y, 1.17) * near);
			} else if (garb == 6) { // a wide neck
				col = mix(col, col * 0.7, ink(abs(length(vec2(x, spot.y - 1.505)) - 0.098) - 0.003, soft) * 0.8);
			} else if (garb == 7) { // a T-shirt; the apron comes below
				col = mix(col, col * 0.7, ink(abs(length(vec2(x, spot.y - 1.515)) - 0.075) - 0.003, soft) * 0.8);
			} else { // a uniform: buttons, a dark tie, pockets
				col = mix(col, vec3(0.02, 0.025, 0.04), ink(x - 0.013 - (1.46 - spot.y) * 0.03, soft) * step(1.14, spot.y));
				col = mix(col, col * 0.65, near * ink(abs(max(abs(x - 0.078) - 0.036, abs(spot.y - 1.29) - 0.042)) - 0.0016, soft));
			}
		}
		if (garb == 7 && limb == 0) { // white over whatever is dark, and the other way round
			vec3 apron = dot(coat, vec3(0.33)) > 0.6 ? vec3(0.085, 0.088, 0.10) : vec3(0.80, 0.79, 0.76);
			float bib = ink(max(x - 0.108 - smoothstep(1.20, 1.04, spot.y) * 0.07, spot.y - 1.33), soft) * step(spot.z, -0.02);
			bib = max(bib, ink(max(abs(x - 0.092 + max(spot.y - 1.33, 0.0) * 0.22) - 0.011, 1.32 - spot.y), soft));
			bib = max(bib, ink(abs(spot.y - 1.045) - 0.012, soft));
			if (kind.g > 0.2) {
				bib = 1.0;
				shade *= 1.0 - 0.35 * near * ink(abs(max(x - 0.085, abs(spot.y - 0.885) - 0.055)) - 0.0014, soft) * step(spot.z, -0.05);
			}
			col = mix(col, apron, bib);
		}
		if (garb == 5 && limb > 1) { // patches on the sleeves
			col = mix(col, vec3(0.75, 0.62, 0.25), ink(max(abs(spot.z) - 0.028, abs(spot.y - 1.385) - 0.032), soft) * step(0.215, x));
			col = mix(col, vec3(0.10, 0.14, 0.26), ink(max(abs(spot.z) - 0.021, abs(spot.y - 1.385) - 0.025), soft) * step(0.215, x));
		}
	} else if (stuff == 2) { // trousers: folds at the knee and above the shoe, a seam, pockets
		float fold = sin(spot.y * 110.0 + sin(spot.z * 40.0) * 2.0) * (exp(-pow((spot.y - 0.47) / 0.05, 2.0)) * step(0.0, spot.z) + exp(-pow((spot.y - 0.13) / 0.05, 2.0)));
		shade *= 1.0 + 0.13 * fold * near;
		shade *= 1.0 - 0.25 * smoothstep(0.06, 0.0, x) * smoothstep(0.98, 0.84, spot.y);
		col = mix(col, col * 0.7, near * ink(abs(spot.z - 0.004) - 0.0016, soft) * step(0.12, x));
		if (kind.r > 0.9 && limb == 0) {
			col = mix(col, vec3(0.06, 0.05, 0.045), step(1.0, spot.y));
		}
	} else if (stuff == 3) {
		rough = 0.6;
		shade *= 0.86 + 0.14 * sin(atan(spot.x, spot.z) * 34.0 + sin(spot.y * 60.0) * 1.5) * near;
	} else if (stuff == 5) { // shoes with light soles, unless they are dark
		rough = 0.55;
		if (spot.y < 0.020 && kind.r + kind.g + kind.b > 0.45) {
			col = vec3(0.78, 0.77, 0.73);
		}
		col = mix(col, vec3(0.75), near * ink(max(abs(fract(spot.z / 0.017) - 0.5) * 0.017 - 0.002, abs(spot.x * sign(spot.x) - 0.09) - 0.017), soft) * step(-0.095, spot.z) * step(spot.z, -0.03) * step(0.05, spot.y) * 0.7);
	} else if (stuff == 4) {
		rough = 0.45;
	}
	ALBEDO = col * mix(0.8, 1.0, shade);
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 looks = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	if (night > 0.01) {
		EMISSION += ALBEDO * lamplight(at, looks, 0.0);
	}
	if (beam.x > 0.5) {
		EMISSION += beams(at, looks, ALBEDO);
	}
}
