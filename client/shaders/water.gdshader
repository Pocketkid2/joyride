shader_type spatial;

global uniform float night;
global uniform float wet;
varying vec3 where;

void vertex() {
	where = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = where.xz;
	float t = TIME;
	float far = length(where - CAMERA_POSITION_WORLD);
	vec2 slope = vec2(cos(p.x * 0.31 + p.y * 0.17 + t * 0.9), cos(p.y * 0.27 - p.x * 0.11 + t * 0.7)) * 0.05;
	slope += vec2(cos(p.x * 1.3 - p.y * 0.8 + t * 1.9), cos(p.y * 1.5 + p.x * 0.6 - t * 1.6)) * 0.06 * exp(-far * 0.012);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(slope.x, 1.0, slope.y)), 0.0)).xyz);
	ALBEDO = mix(vec3(0.045, 0.15, 0.165), vec3(0.07, 0.11, 0.12), wet) * (1.0 - 0.5 * night);
	ROUGHNESS = 0.16 + 0.2 * wet;
	SPECULAR = 0.7;
	float edge = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 4.0);
	EMISSION = mix(vec3(0.42, 0.52, 0.55), vec3(0.045, 0.06, 0.08), night) * (edge * 0.7 + 0.03) + vec3(0.12, 0.16, 0.17) * (slope.x + slope.y) * (1.0 - 0.8 * night);
}
