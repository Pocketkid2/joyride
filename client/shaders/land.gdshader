shader_type spatial;
// The land far away, coloured by the picture of the whole island.

global uniform float night;
global uniform float wet;
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
varying vec3 where;

void vertex() {
	where = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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

void fragment() {
	vec4 seen = texture(picture, where.xz / 10240.0 + 0.5);
	vec3 col = seen.rgb * (0.96 + 0.05 * noise(where.xz * 0.045));
	ALBEDO = col * (1.0 - 0.09 * wet);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	// As much light under every lamp as on the ground near by, see ground.gdshader: a street
	// must not go dark from some distance on while the bridge beside it stays lit.
	EMISSION = col * vec3(1.0, 0.68, 0.36) * (1.0 - seen.a) * night * (3.2 + 1.6 * wet);
}
