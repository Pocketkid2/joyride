shader_type spatial;
render_mode cull_disabled;
// The cloth of a parachute and its lines. UV.x is 1 on cloth, UV.y how far back it is: there
// it flaps the most.
instance uniform float flaps = 1.0;

#include "beams.gdshaderinc"

void vertex() {
	if (UV.x > 0.5) {
		float wave = sin(TIME * 17.0 + VERTEX.x * 3.1 + VERTEX.z * 2.0) + 0.6 * sin(TIME * 29.0 - VERTEX.x * 5.3);
		VERTEX.y += wave * 0.018 * flaps * (0.25 + UV.y * UV.y);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	if (UV.x > 0.5) {
		BACKLIGHT = COLOR.rgb * 0.45; // the sun shines through it
	}
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 looks = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	if (beam.x > 0.5) {
		EMISSION += beams(at, looks, ALBEDO);
	}
}
