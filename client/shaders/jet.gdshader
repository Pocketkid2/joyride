shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled;
// Cold gas that rushes out of a nozzle. UV.x goes round it, UV.y from 0 at the nozzle to 1 where it is
// gone. `how` is how much of it comes.
instance uniform float how : instance_index(0) = 1.0;

global uniform float night;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float edge = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rush = noise(vec2(UV.x * 8.0, UV.y * 7.0 - TIME * 26.0)) * 0.6 + noise(vec2(UV.x * 16.0 + 3.0, UV.y * 15.0 - TIME * 41.0)) * 0.4;
	float core = 1.0 - smoothstep(0.0, 0.35, UV.y);
	ALBEDO = mix(vec3(0.84, 0.90, 0.95), vec3(1.0), core) * (1.0 - 0.4 * night);
	ALPHA = how * smoothstep(0.08, 0.8, edge) * pow(1.0 - UV.y, 1.3) * mix(0.35 + 0.65 * rush, 1.0, core * 0.7);
}
