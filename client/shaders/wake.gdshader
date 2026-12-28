shader_type spatial;
render_mode depth_draw_never, shadows_disabled, skip_vertex_transform;
// The white water behind a boat. UV.x goes from one side to the other, -1 to 1; UV2.x is how
// old it is, 0 to 1, and UV2.y how fast the boat went.

global uniform float night;
varying vec2 where;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	where = at.xz;
	// A little closer to the eye than it is: far off the sea would shine through it.
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz * 0.997;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float lumps(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f *= f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float u = abs(UV.x);
	float old = clamp(UV2.x, 0.0, 1.0);
	float fresh = 1.0 - old;
	float churn = smoothstep(0.62, 0.1, u * (1.0 + old * 0.6)) * pow(fresh, 1.2);
	float arms = smoothstep(0.55, 0.88, u) * smoothstep(1.0, 0.9, u) * fresh * fresh * 0.9;
	float rough = lumps(where * 1.9) * 0.45 + lumps(where * 4.7) * 0.35 + lumps(where * 10.0) * 0.2;
	float foam = smoothstep(0.30, 1.0, (churn + arms) * (0.25 + 1.35 * rough));
	ALBEDO = vec3(0.86, 0.92, 0.93) * (1.0 - 0.55 * night);
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	ALPHA = foam * UV2.y * 0.85;
}
