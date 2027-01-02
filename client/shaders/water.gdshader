shader_type spatial;

global uniform float night;
global uniform float wet;
uniform sampler2D ripples : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D coast : hint_default_black, filter_linear, repeat_disable; // how far it is to the land, see Shoreline.waves
varying vec3 where;

// Metres to the edge of the water. Between the 641 x 641 dots of the picture a curve, not a line.
float to_land(vec2 p) {
	vec2 at = (p + 5120.0) / 16.0;
	vec2 i = floor(at);
	vec2 f = at - i;
	f = f * f * (3.0 - 2.0 * f) * 0.35 + f * 0.65;
	return 63.5 - texture(coast, (i + f + 0.5) / 641.0).r * 127.5;
}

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
	vec3 col = vec3(0.05, 0.20, 0.27);
	float foam = 0.0;
	float off = to_land(p);
	if (off < 62.0) {
		// Over sand it is light, and right at the edge one sees that.
		float far = length(where - CAMERA_POSITION_WORLD);
		col = mix(vec3(0.15, 0.36, 0.36), col, smoothstep(6.0, 58.0, off));
		col = mix(vec3(0.42, 0.40, 0.30), col, 0.25 + 0.75 * smoothstep(0.5, 11.0, off));
		col = mix(col, vec3(0.07, 0.17, 0.17), smoothstep(-2.0, -12.0, off)); // where a river comes in
		// Waves come in, rise where it gets shallow and break, each a little earlier here and later
		// there. Behind each it stays white for a while.
		float swell = texture(ripples, p / 190.0).x + 0.5 * texture(ripples, p / 61.0 + 0.3).y; // 0.75 or so
		float turn = (off + (swell - 0.75) * 20.0) / 17.0 + t * 0.14;
		float one = fract(turn);
		float luck = fract(sin(floor(turn) * 12.9898) * 43758.5453);
		float lace = texture(ripples, p / 5.3 + vec2(t * 0.02, 0.0)).x + 0.6 * texture(ripples, p / 1.9 - t * 0.03).y; // about 0.8
		float soft = clamp(far / 900.0, 0.0, 1.0);
		float breaks = smoothstep(36.0 + 14.0 * luck, 16.0 + 12.0 * luck, off) * smoothstep(0.0, 3.0, off);
		float crest = smoothstep(0.0, 0.05, one) * (1.0 - smoothstep(0.08 + 0.06 * luck, 0.2 + 0.1 * luck, one));
		float trail = (1.0 - smoothstep(0.1, 0.85, one)) * smoothstep(0.86, 1.0 + 0.1 * soft, lace);
		foam = breaks * max(crest * mix(smoothstep(0.55, 0.85, lace + 0.15), 0.8, soft), trail * 0.75);
		// And it runs up the beach and back.
		float reach = 1.5 + 1.1 * sin(t * 0.9 + (swell - 0.75) * 30.0);
		foam = max(foam, smoothstep(reach + 1.4, reach, off) * mix(smoothstep(0.62, 0.95, lace + 0.12), 0.7, soft)) * smoothstep(-7.0, -2.0, off);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * foam);
		foam *= 1.0 - 0.35 * soft;
	}
	col = mix(col, vec3(0.07, 0.12, 0.14), wet * 0.8);
	ALBEDO = mix(col, vec3(0.8, 0.83, 0.82), foam) * (1.0 - 0.5 * night);
	ROUGHNESS = mix(0.16 + 0.2 * wet, 0.85, foam);
	SPECULAR = 0.7 * (1.0 - foam);
	float edge = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 4.0) * (1.0 - 0.8 * foam);
	EMISSION = mix(vec3(0.42, 0.52, 0.55), vec3(0.12, 0.15, 0.22), night) * (edge * 0.75 + 0.10 + 0.11 * night) + vec3(0.12, 0.16, 0.17) * (slope.x + slope.y) * (1.0 - 0.8 * night);
}
