shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Antialiasing of the finished picture: wherever light and dark meet, it looks along that
// edge for both of its ends, and mixes in as much of the other side as the step between
// two rows of pixels would cover there. It knows nothing of shapes, so it also softens what
// MSAA leaves alone, as leaves and wires, and it costs the same however much there is to see.
// Godot has such a pass, but not for the renderer that runs on old graphics cards.

uniform sampler2D picture : hint_screen_texture, repeat_disable, filter_linear;

const float LEAST = 0.035; // how much brighter one side has to be, and as a share of its light
const float SHARE = 0.11;
const float SINGLE = 0.6; // how much a pixel that stands alone is softened

float bright(vec2 at) {
	return dot(textureLod(picture, at, 0.0).rgb, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 at = SCREEN_UV;
	vec3 here = textureLod(picture, at, 0.0).rgb;
	float m = dot(here, vec3(0.299, 0.587, 0.114));
	float n = bright(at + vec2(0.0, -px.y));
	float s = bright(at + vec2(0.0, px.y));
	float w = bright(at + vec2(-px.x, 0.0));
	float e = bright(at + vec2(px.x, 0.0));
	float most = max(m, max(max(n, s), max(w, e)));
	float range = most - min(m, min(min(n, s), min(w, e)));
	if (range < max(LEAST, most * SHARE)) {
		COLOR = vec4(here, 1.0);
	} else {
		float nw = bright(at - px);
		float ne = bright(at + vec2(px.x, -px.y));
		float sw = bright(at + vec2(-px.x, px.y));
		float se = bright(at + px);
		// Does it run across the picture, or up and down?
		float across = abs(nw + sw - 2.0 * w) + 2.0 * abs(n + s - 2.0 * m) + abs(ne + se - 2.0 * e);
		float upright = abs(nw + ne - 2.0 * n) + 2.0 * abs(w + e - 2.0 * m) + abs(sw + se - 2.0 * s);
		bool flat_edge = across >= upright;
		float one = flat_edge ? n : w;
		float two = flat_edge ? s : e;
		float step_out = flat_edge ? px.y : px.x;
		float rise_one = abs(one - m);
		float rise_two = abs(two - m);
		float rise = max(rise_one, rise_two) * 0.25;
		float between = (rise_one >= rise_two ? one : two) * 0.5 + m * 0.5;
		if (rise_one >= rise_two) {
			step_out = -step_out;
		}
		// Along the line between the two rows, both ways, to where it ends.
		vec2 on = at + (flat_edge ? vec2(0.0, step_out * 0.5) : vec2(step_out * 0.5, 0.0));
		vec2 along = flat_edge ? vec2(px.x, 0.0) : vec2(0.0, px.y);
		vec2 back = on;
		vec2 ahead = on;
		float end_back = 0.0;
		float end_ahead = 0.0;
		bool done_back = false;
		bool done_ahead = false;
		float stride = 1.0;
		for (int k = 0; k < 10; k++) {
			if (!done_back) {
				back -= along * stride;
				end_back = bright(back) - between;
				done_back = abs(end_back) >= rise;
			}
			if (!done_ahead) {
				ahead += along * stride;
				end_ahead = bright(ahead) - between;
				done_ahead = abs(end_ahead) >= rise;
			}
			if (done_back && done_ahead) {
				break;
			}
			stride = k < 4 ? 1.0 : (k < 7 ? 2.0 : 4.0);
		}
		float far_back = flat_edge ? at.x - back.x : at.y - back.y;
		float far_ahead = flat_edge ? ahead.x - at.x : ahead.y - at.y;
		bool nearer_back = far_back < far_ahead;
		float nearest = min(far_back, far_ahead);
		// Only if the nearer end goes over to the other side of it does the step lie here.
		bool turns = ((nearer_back ? end_back : end_ahead) < 0.0) != (m - between < 0.0);
		float off = turns ? 0.5 - nearest / (far_back + far_ahead) : 0.0;
		// And single bright or dark pixels.
		float around = (2.0 * (n + s + w + e) + nw + ne + sw + se) / 12.0;
		float alone = smoothstep(0.0, 1.0, clamp(abs(around - m) / range, 0.0, 1.0));
		off = max(off, alone * alone * SINGLE);
		vec2 to = at + (flat_edge ? vec2(0.0, off * step_out) : vec2(off * step_out, 0.0));
		COLOR = vec4(textureLod(picture, to, 0.0).rgb, 1.0);
	}
}
