shader_type spatial;
render_mode cull_disabled;
// Bushes and tufts of grass, many of each in one call. UV.y is 1 on what is covered with
// little leaves, less on a blade that is one itself. UV.x is 1 on a blossom, whose
// colour is one of eight: the alpha of the instance says which. The green is that of the
// instance. UV2.x is one more than the number of the picture on a card with real leaves,
// see PlantKit. Where they end they shrink into the ground, so that none ever pops up.

#include "lamps.gdshaderinc"
#include "beams.gdshaderinc"
#include "leaves.gdshaderinc"

uniform vec2 eye;
uniform float reach = 200.0;
uniform sampler2DArray pictures : filter_linear_mipmap, repeat_enable;

const vec3 BLOSSOM[8] = vec3[](vec3(0.62, 0.05, 0.27), vec3(0.72, 0.3, 0.38), vec3(0.78, 0.76, 0.7), vec3(0.55, 0.04, 0.04), vec3(0.3, 0.2, 0.5), vec3(0.72, 0.5, 0.05), vec3(0.75, 0.27, 0.04), vec3(0.5, 0.06, 0.03));

varying flat vec3 bloom;
varying vec3 on; // where on the bush

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float off = distance(at.xz, eye);
	on = mat3(MODEL_MATRIX) * VERTEX;
	VERTEX *= 1.0 - smoothstep(reach * 0.8, reach, off);
	VERTEX.x += sin(TIME * 1.6 + at.x) * 0.035 * VERTEX.y;
	bloom = BLOSSOM[int(clamp(COLOR.a * 8.0, 0.0, 7.0))];
}

void fragment() {
	vec3 col = COLOR.rgb;
	if (UV2.x > 0.5) {
		vec4 seen = texture(pictures, vec3(UV, floor(UV2.x - 0.5)));
		if (seen.a < 0.5 || abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), VIEW)) < 0.15) {
			discard;
		}
		col *= dot(seen.rgb, vec3(0.9, 1.8, 0.3)); // only how light they are
	} else if (UV.y > 0.9) {
		col *= leafy(on * 11.0, length(VERTEX));
	}
	if (UV2.x < 0.5) {
		col = mix(col, bloom, UV.x);
	}
	ALBEDO = col;
	if (!FRONT_FACING) { // a blade is lit the same from both sides
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 looks = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	if (night > 0.01) {
		EMISSION += ALBEDO * lamplight(at, looks, on.y);
	}
	if (beam.x > 0.5) {
		EMISSION += beams(at, looks, ALBEDO);
	}
}
