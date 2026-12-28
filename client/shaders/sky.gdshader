shader_type sky;

uniform vec3 top : source_color;
uniform vec3 low : source_color;
uniform vec3 sun_colour : source_color;
uniform vec3 sun_dir;
uniform float cloudy = 0.4;
uniform float dark = 0.0;
uniform bool clouds = true;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void sky() {
	float up = max(EYEDIR.y, 0.0);
	// The haze of the horizon ends gently: from high up one sees where the sky meets it.
	vec3 col = mix(low, top, sqrt(up) * up / (up + 0.03));
	float s = max(dot(EYEDIR, sun_dir), 0.0);
	col += sun_colour * (pow(s, 900.0) * 6.0 * (1.0 - cloudy) + pow(s, 9.0) * 0.28);
	if (clouds && EYEDIR.y > 0.02) {
		vec2 p = EYEDIR.xz / (EYEDIR.y + 0.12) * 1.4 + TIME * 0.006;
		float n = noise(p) * 0.55 + noise(p * 2.3) * 0.3 + noise(p * 5.1) * 0.15;
		float cover = smoothstep(0.72 - cloudy * 0.6, 0.95 - cloudy * 0.35, n) * smoothstep(0.02, 0.25, EYEDIR.y);
		col = mix(col, mix(low * 1.05, top, 0.25) + sun_colour * 0.12, cover * 0.8);
		vec2 g = floor(EYEDIR.xz / (EYEDIR.y + 0.3) * 150.0);
		col += vec3(0.8, 0.85, 1.0) * step(0.9965, hash(g)) * dark * dark * dark * (1.0 - cover) * hash(g + 3.0) * 0.8;
	}
	COLOR = col;
}
