shader_type spatial;
// Traffic lights. COLOR of the instance says which lamp is on: red, yellow, green.

#include "beams.gdshaderinc"

varying flat int lamp;

void vertex() {
	lamp = int(UV.x + 0.5);
}

void fragment() {
	vec3 lit = lamp == 1 ? vec3(1.0, 0.08, 0.05) * COLOR.r : lamp == 2 ? vec3(1.0, 0.6, 0.05) * COLOR.g : lamp == 3 ? vec3(0.1, 1.0, 0.55) * COLOR.b : vec3(0.0);
	ALBEDO = lamp == 0 ? vec3(0.045, 0.055, 0.058) : vec3(0.02);
	ROUGHNESS = 0.8;
	EMISSION = lit * 2.2;
	if (beam.x > 0.5) {
		EMISSION += beams((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize(mat3(INV_VIEW_MATRIX) * NORMAL), ALBEDO);
	}
}
