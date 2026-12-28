shader_type canvas_item;
// What lies under the small map on a boat and in a plane. On a boat it is a chart: land in
// sand, water the paler the deeper it is, with a line round every depth. In a plane it is
// dark, and red where the ground, or a tower on it, is as high as one flies.

uniform bool afloat;
uniform sampler2D land : filter_linear; // metres above the sea, a dot for every 16 m
uniform sampler2D tops : filter_linear; // the same with all that stands on it, for every 32 m
uniform vec3 sea;
uniform float height; // of the plane
uniform float room; // metres under it that should be free, 0 on the ground

void fragment() {
	bool beyond = min(UV.x, UV.y) < 0.0 || max(UV.x, UV.y) > 1.0;
	vec3 seen = beyond ? sea : texture(TEXTURE, UV).rgb;
	float high = beyond ? -28.0 : texture(land, (UV * 640.0 + 0.5) / 641.0).r;
	float water = smoothstep(0.06, 0.12, seen.b - seen.r); // nothing else on the picture is blue
	vec3 col;
	if (afloat) {
		float deep = -1.4 - high;
		vec3 wet = mix(vec3(0.33, 0.62, 0.77), vec3(0.50, 0.75, 0.86), smoothstep(1.5, 3.0, deep));
		wet = mix(wet, vec3(0.69, 0.86, 0.92), smoothstep(5.0, 9.0, deep));
		float dot_size = max(fwidth(deep), 0.0001);
		for (int k = 0; k < 4; k++) {
			float line = abs(deep - vec4(2.0, 5.0, 10.0, 18.0)[k]);
			wet = mix(wet, vec3(0.24, 0.47, 0.62), 0.55 * (1.0 - smoothstep(0.4, 1.3, line / dot_size)));
		}
		vec3 dry = mix(vec3(0.80, 0.71, 0.48), seen * 1.15, 0.22);
		col = mix(dry, wet, water);
	} else {
		float grey = dot(seen, vec3(0.3, 0.6, 0.1));
		col = mix(mix(vec3(grey), seen, 0.45) * vec3(0.52, 0.56, 0.50), vec3(0.035, 0.105, 0.17), water);
		float top = beyond ? -1.4 : max(high, texture(tops, UV).r);
		float over = height - top;
		if (room > 0.0 && over < room) {
			vec3 warns = over < room * 0.3 ? vec3(0.80, 0.15, 0.10) : vec3(0.85, 0.60, 0.10);
			col = mix(col, warns * (0.55 + 0.6 * grey), 0.78);
		}
	}
	COLOR = vec4(col, 1.0);
}
