shader_type spatial;
// What lies about on a public beach, many of each in one call. The alpha of a corner says how much of
// it takes the color of its cloth, and UV.x whether that is the second color there: white, or the first
// one again, as INSTANCE_CUSTOM.w says.

#include "lamps.gdshaderinc"
#include "beams.gdshaderinc"

varying vec3 dyed;
varying float up;

void vertex() {
	dyed = COLOR.rgb * mix(vec3(1.0), mix(INSTANCE_CUSTOM.rgb, vec3(0.93), UV.x * INSTANCE_CUSTOM.w), COLOR.a);
	up = (mat3(MODEL_MATRIX) * VERTEX).y;
}

void fragment() {
	ALBEDO = dyed;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 looks = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	EMISSION = vec3(0.0);
	if (night > 0.01) {
		EMISSION += ALBEDO * lamplight(at, looks, up);
	}
	if (beam.x > 0.5) {
		EMISSION += beams(at, looks, ALBEDO);
	}
}
