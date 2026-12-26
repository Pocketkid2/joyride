shader_type spatial;
// Trees and street lamps, many of each in one call. UV.x is 1 on what glows at night.

global uniform float night;
#include "beams.gdshaderinc"

void vertex() {
	if (UV.x < 0.5 && UV.y > 0.0) { // leaves move a little
		vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		VERTEX.x += sin(TIME * 1.3 + at.x) * 0.03 * VERTEX.y * UV.y;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	EMISSION = vec3(1.0, 0.72, 0.4) * UV.x * night * 3.5;
	if (beam.x > 0.5) {
		EMISSION += ALBEDO * beams((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize(mat3(INV_VIEW_MATRIX) * NORMAL));
	}
}
