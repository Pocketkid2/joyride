shader_type spatial;
// Trees and street lamps, many of each in one call. UV.x is 1 on what glows at night.
// UV.y is 1 on leaves, 0.8 on the wood under them, about 0.3 on bushes and 0 on what
// stands still.

#include "lamps.gdshaderinc"
#include "beams.gdshaderinc"
#include "leaves.gdshaderinc"

varying vec3 on; // where on the tree

void vertex() {
	on = mat3(MODEL_MATRIX) * VERTEX;
	if (UV.x < 0.5 && UV.y > 0.0) { // trees move a little, trunks and crowns as one
		vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		VERTEX.x += sin(TIME * 1.3 + at.x) * 0.03 * VERTEX.y * min(UV.y * 1.25, 1.0);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	if ((UV.y > 0.9 || abs(UV.y - 0.32) < 0.1) && UV.x < 0.5) {
		ALBEDO *= mix(1.0, leafy(on * 7.0, length(VERTEX)), 0.7);
	}
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	EMISSION = vec3(1.0, 0.72, 0.4) * UV.x * night * 3.5;
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 looks = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	if (night > 0.01) {
		EMISSION += ALBEDO * lamplight(at, looks, on.y);
	}
	if (beam.x > 0.5) {
		EMISSION += beams(at, looks, ALBEDO);
	}
}
