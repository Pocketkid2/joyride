shader_type spatial;
// Walls with windows that light up at night. UV is metres along the wall and up
// from the street; UV2.x says what kind of building it is, UV2.y which one.

global uniform float night;
global uniform float wet;

varying vec2 look;

void vertex() {
	look = UV2;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 col = COLOR.rgb;
	vec3 shine = vec3(0.0);
	float rough = 0.9;
	int style = int(look.x + 0.5);
	float id = look.y;
	float up = UV.y;
	vec2 blur = fwidth(UV) + 0.0001;
	if (style == 1 || style == 2 || style == 4) {
		vec2 size = style == 1 ? vec2(2.7, 3.3) : (style == 2 ? vec2(3.2, 3.6) : vec2(3.1, 2.9));
		vec2 frame = style == 1 ? vec2(0.27, 0.24) : (style == 2 ? vec2(0.07, 0.17) : vec2(0.3, 0.27));
		vec2 q = UV / size;
		vec2 room = floor(q);
		vec2 f = fract(q);
		bool shop = style != 4 && up < 4.0;
		if (shop) {
			room = vec2(floor(UV.x / 5.6), -1.0);
			f = vec2(fract(UV.x / 5.6), up / 4.0);
			frame = vec2(0.06, 0.13);
			size = vec2(5.6, 4.0);
		}
		vec2 soft = blur / size;
		vec2 in_x = smoothstep(frame - soft, frame + soft, f) * (1.0 - smoothstep(1.0 - frame - soft, 1.0 - frame + soft, f));
		float win = in_x.x * in_x.y;
		// Far away the windows become one tone instead of flicker.
		float melt = clamp(max(soft.x, soft.y) * 1.8 - 0.35, 0.0, 1.0);
		win = mix(win, style == 2 ? 0.55 : 0.24, melt);
		float who = hash(room + id * 17.0);
		vec3 glass = mix(vec3(0.075, 0.11, 0.13), vec3(0.16, 0.22, 0.25), hash(room.yx + id));
		float on = step(1.0 - (shop ? 0.75 : (style == 2 ? 0.34 : 0.42)), who);
		on = mix(on, 0.36, melt);
		vec3 warm = mix(vec3(1.0, 0.62, 0.28), vec3(0.75, 0.88, 1.0), step(0.78, hash(room + id * 3.0)));
		col = mix(col, glass, win);
		rough = mix(rough, 0.18, win);
		shine = warm * win * on * night * (shop ? 0.95 : 0.62) * (0.72 + 0.4 * hash(room + id)) * mix(0.55 + 0.6 * f.y, 0.85, melt);
		if (shop) {
			// A lit board over some of the shop windows.
			float board = step(0.55, hash(vec2(room.x, id * 5.0))) * smoothstep(0.86, 0.87, f.y) * (1.0 - smoothstep(0.98, 0.99, f.y)) * in_x.x * (1.0 - melt);
			vec3 neon = 0.5 + 0.5 * cos(6.283 * (hash(vec2(room.x + 3.0, id)) + vec3(0.02, 0.36, 0.62)));
			col = mix(col, neon * 0.5, board);
			shine += neon * board * (0.12 + 1.5 * night);
		} else if (style == 1) {
			col *= 1.0 - 0.18 * smoothstep(0.06, 0.0, f.y) * (1.0 - melt);
		}
	} else if (style == 3 || style == 5) {
		float ribs = 0.5 + 0.5 * sin(UV.x * (style == 3 ? 9.0 : 21.0));
		float melt = clamp(blur.x * 3.0, 0.0, 1.0);
		col *= 0.86 + 0.2 * mix(ribs, 0.5, melt);
		rough = 0.6;
	} else if (style == 6) { // a lamp that is always lit
		shine = col * (0.4 + 3.0 * night);
	}
	// The street lights the foot of every wall.
	shine += col * vec3(1.0, 0.68, 0.36) * exp(-max(up, 0.0) * 0.22) * night * 0.5 * step(0.5, look.x);
	ALBEDO = col * (1.0 - 0.18 * wet);
	ROUGHNESS = rough;
	SPECULAR = 0.35;
	EMISSION = shine;
}
