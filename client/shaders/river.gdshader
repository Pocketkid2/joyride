shader_type spatial;
render_mode depth_draw_never, cull_disabled;
// Rivers and brooks: clear water over stones, which runs the faster the steeper it goes, and
// is white where it falls. UV is how far across it is, -1 to 1, and metres down the river; UV2
// how wide it is from its middle and how steeply it falls. COLOR.a fades it in where it begins.

global uniform float night;
global uniform float wet;
uniform sampler2D ripples : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 where;

void vertex() {
	// It lies thinly on its bed: a little nearer, but in the same place in the picture.
	VERTEX = mix(VERTEX, (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz, 0.0015);
	where = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 slope_at(vec2 at, float gone) {
	vec2 s = (texture(ripples, (at - vec2(0.0, gone)) / vec2(5.0, 9.0)).xy - 0.5);
	return s + (texture(ripples, (at.yx * vec2(1.0, -1.0) - vec2(gone * 1.2, 0.0)) / vec2(3.7, 2.3) + 0.37).xy - 0.5) * 0.8;
}

void fragment() {
	float wide = UV2.x;
	float falls = UV2.y;
	vec2 at = vec2(UV.x * wide, UV.y);
	float speed = 0.5 + 0.12 * wide + 7.0 * min(falls, 0.3);
	// Two pictures of it that take turns, for each can only be pulled along for a while.
	float a = fract(TIME * 0.4);
	float b = fract(TIME * 0.4 + 0.5);
	vec2 sa = slope_at(at, (a - 0.5) * speed * 2.5);
	vec2 sb = slope_at(at + vec2(1.7, 4.3), (b - 0.5) * speed * 2.5);
	vec2 slope = mix(sa, sb, abs(a * 2.0 - 1.0));
	float far = length(where - CAMERA_POSITION_WORLD);
	float rough = (0.35 + 1.6 * smoothstep(0.01, 0.2, falls)) / (1.0 + far * 0.01);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(slope.x * rough, 1.0, slope.y * rough)), 0.0)).xyz);
	float streaks = texture(ripples, vec2(at.x / 2.1, at.y / 13.0) - vec2(0.0, TIME * 0.11 * (1.0 + 2.0 * min(falls, 0.3)))).x;
	float much = smoothstep(0.015, 0.22, falls);
	float foam = smoothstep(0.62 - 0.22 * much, 0.72 - 0.16 * much, streaks + slope.x * 0.25) * (0.12 + 0.88 * much);
	float in_ = (1.0 - abs(UV.x)) * wide; // metres from its edge
	float deep = clamp(in_ / 2.6, 0.0, 1.0);
	vec3 col = mix(vec3(0.2, 0.2, 0.13), vec3(0.06, 0.13, 0.12), deep);
	col = mix(col, vec3(0.1, 0.11, 0.1), wet * 0.5);
	col = mix(col, vec3(0.78, 0.82, 0.82), foam) * (1.0 - 0.6 * night);
	ALBEDO = col;
	ROUGHNESS = mix(0.14, 0.7, foam);
	SPECULAR = 0.6 * (1.0 - foam);
	float edge = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 4.0);
	EMISSION = (mix(vec3(0.42, 0.52, 0.55), vec3(0.12, 0.15, 0.22), night) * (edge * 0.75 + 0.09 + 0.08 * night) + vec3(0.1, 0.13, 0.14) * (slope.x + slope.y) * (1.0 - 0.8 * night)) * (1.0 - foam);
	float soft = clamp(in_ / (0.12 + 0.05 * wide + fwidth(at.x)), 0.0, 1.0);
	ALPHA = COLOR.a * soft * mix(mix(0.4, 0.84, deep) + 0.3 * edge, 0.9, foam);
}
