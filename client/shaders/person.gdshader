shader_type spatial;
// Somebody, see person.gdshaderinc.

#include "person.gdshaderinc"

void fragment() {
	vec4 there = looks_of(stuff, sheet, tint, skin.rgb, skin.a, hair);
	vec3 col = there.rgb;
	if (stuff == 4) {
		col *= mix(0.8, 1.0, COLOR.a);
	}
	ALBEDO = col;
	ROUGHNESS = there.a;
	SPECULAR = 0.25;
	vec3 place = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 looks = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	if (night > 0.01) {
		EMISSION += ALBEDO * lamplight(place, looks, 0.0);
	}
	if (beam.x > 0.5) {
		EMISSION += beams(place, looks, ALBEDO);
	}
}
