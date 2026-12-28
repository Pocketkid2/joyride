shader_type spatial;

global uniform float night;
global uniform float wet;
uniform sampler2D ripples : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 where;

void vertex() {
	where = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The land ends exactly where the water begins, see TileBuilder. So the sea may lie a little
	// further off than it is, in the same place in the picture: then no beach goes under in what
	// the depth of the picture is too coarse for.
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(seen * 1.004, 1.0);
}

void fragment() {
	vec2 p = where.xz;
	float t = TIME;
	// Three sizes of the same ripples, each turned another way and drifting on its own, so that
	// it nowhere looks like tiles. Far away the picture of them is as flat as the sea is there.
	vec2 slope = (texture(ripples, p / 170.0 + t * vec2(0.006, 0.004)).xy - 0.5) * 0.22;
	slope += (texture(ripples, vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8) / 47.0 - t * vec2(0.011, 0.017)).xy - 0.5) * 0.26;
	slope += (texture(ripples, vec2(p.x * 0.28 + p.y * 0.96, p.y * 0.28 - p.x * 0.96) / 11.0 + t * vec2(0.05, -0.03)).xy - 0.5) * 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(slope.x, 1.0, slope.y)), 0.0)).xyz);
	ALBEDO = mix(vec3(0.05, 0.20, 0.27), vec3(0.07, 0.12, 0.14), wet) * (1.0 - 0.5 * night);
	ROUGHNESS = 0.16 + 0.2 * wet;
	SPECULAR = 0.7;
	float edge = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 4.0);
	EMISSION = mix(vec3(0.42, 0.52, 0.55), vec3(0.12, 0.15, 0.22), night) * (edge * 0.75 + 0.10 + 0.11 * night) + vec3(0.12, 0.16, 0.17) * (slope.x + slope.y) * (1.0 - 0.8 * night);
}
