shader_type spatial;
// A whole person in one mesh and one call; the walk is worked out here from a few
// numbers. UV.x says which limb, UV.y whether it is the lower half of it, UV2.x
// what it is made of.

instance uniform vec3 skin : source_color = vec3(0.7, 0.5, 0.4);
instance uniform vec3 coat : source_color = vec3(0.3);
instance uniform vec3 legs : source_color = vec3(0.15);
instance uniform vec3 hair : source_color = vec3(0.1);
instance uniform vec4 gait; // phase, 0 standing .. 1 walking .. 2 running, aiming, weapon
instance uniform vec4 pose; // fallen, swimming, looking up, punch
#include "lamps.gdshaderinc"
#include "beams.gdshaderinc"

varying vec3 tint;

vec2 turn(vec2 p, float a) { // y and z about the x axis; more is further forward
	return vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a));
}

void joint(inout vec3 p, inout vec3 n, float y, float a) {
	p.yz = turn(p.yz - vec2(y, 0.0), a) + vec2(y, 0.0);
	n.yz = turn(n.yz, a);
}

void vertex() {
	int limb = int(UV.x + 0.5);
	int stuff = int(UV2.x + 0.5);
	tint = stuff == 0 ? skin : stuff == 1 ? coat : stuff == 2 ? legs : stuff == 3 ? hair : COLOR.rgb;
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	float walk = min(gait.y, 1.0);
	float run = clamp(gait.y - 1.0, 0.0, 1.0);
	bool left = limb == 2 || limb == 4;
	float s = sin(gait.x) * (left ? 1.0 : -1.0);
	float k = cos(gait.x) * (left ? 1.0 : -1.0);
	if (limb == 4 || limb == 5) {
		float thigh = s * mix(0.42, 0.85, run) * walk + run * 0.2;
		float knee = max(k, 0.0) * mix(0.75, 1.7, run) * walk + run * 0.25;
		thigh = mix(thigh, s * 0.4, pose.y);
		if (UV.y > 0.5) joint(p, n, 0.49, -knee);
		joint(p, n, 0.93, thigh);
	} else if (limb == 2 || limb == 3 || limb == 6) {
		float up = -s * mix(0.4, 0.8, run) * walk;
		float elbow = 0.18 + run * 1.35;
		float hold = gait.w > 0.5 ? 1.0 : 0.0;
		// Both hands on a long gun, one on a pistol.
		float aims = gait.z * ((limb != 2 || gait.w > 1.5) ? 1.0 : 0.0);
		float carry = hold * (1.0 - gait.z) * (gait.w > 1.5 ? 1.0 : (limb == 2 ? 0.0 : 0.6));
		up = mix(up, 0.35, carry);
		elbow = mix(elbow, 1.25, carry);
		up = mix(up, 1.5 + pose.z, aims);
		elbow = mix(elbow, 0.05, aims);
		if (limb != 2) {
			up = mix(up, 1.55, pose.w);
			elbow = mix(elbow, 0.0, pose.w);
		}
		up = mix(up, 1.9 + s * 1.1, pose.y);
		if (UV.y > 0.5) joint(p, n, 1.17, elbow);
		joint(p, n, 1.43, up);
		if (aims > 0.5 && gait.w > 1.5) p.x *= limb == 2 ? 0.25 : 0.7;
		if (limb == 6 && gait.w < 0.5) p = vec3(0.0, 1.2, 0.0);
	} else if (limb == 1) {
		joint(p, n, 1.5, pose.z * 0.6);
	}
	float lean = run * 0.2 + pose.y * 1.25;
	joint(p, n, 0.93, -lean);
	p.y += abs(cos(gait.x)) * 0.05 * walk;
	// Falling: over backwards, onto the ground.
	joint(p, n, 0.1, pose.x * 1.5);
	p.y += pose.x * 0.06;
	VERTEX = p;
	NORMAL = n;
}

void fragment() {
	ALBEDO = tint * mix(0.8, 1.0, COLOR.a);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 looks = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	if (night > 0.01) {
		EMISSION += ALBEDO * lamplight(at, looks, 0.0);
	}
	if (beam.x > 0.5) {
		EMISSION += beams(at, looks, ALBEDO);
	}
}
