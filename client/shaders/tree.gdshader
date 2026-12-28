shader_type spatial;
render_mode cull_disabled;
// Trees with pictures of real leaves and bark on them, many in each call, see PlantKit.
// UV2.x is the number of the picture. UV2.y is how much the wind moves it: 1 for flat cards
// with leaves on them, 0.97 for long leaves and boughs, 0.93 for the lid on a tree further
// off and 0.9 for the rest of it, 0.8 for the wood, about 0.3 for bushes, 0 for rocks.

#include "lamps.gdshaderinc"
#include "beams.gdshaderinc"

uniform sampler2DArray pictures : source_color, filter_linear_mipmap, repeat_enable;

varying vec3 on; // where on the tree

void vertex() {
	on = mat3(MODEL_MATRIX) * VERTEX;
	if (UV2.y > 0.0) { // trunk, crown and the shadow of both as one, see prop.gdshader
		vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		VERTEX.x += sin(TIME * 1.3 + at.x) * 0.03 * VERTEX.y * min(UV2.y * 1.25, 1.0);
		if (UV2.y > 0.95) { // and every spray of leaves a little by itself
			VERTEX.y += sin(TIME * 2.3 + dot(on, vec3(1.7, 0.9, 1.3)) + at.z) * 0.003;
		}
	}
}

void fragment() {
	vec4 seen = texture(pictures, vec3(UV, floor(UV2.x + 0.5)));
	if (seen.a < 0.5 || UV2.y > 0.85 && dot(VERTEX, VERTEX) < 2.0) { // nor in front of one's nose
		discard;
	}
	float slim = UV2.y > 0.99 ? 0.17 : (abs(UV2.y - 0.93) < 0.015 ? 0.4 : 0.0);
	if (slim > 0.0 && abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), VIEW)) < slim) {
		discard; // a card seen from its edge would be a stick in the air
	}
	ALBEDO = seen.rgb * COLOR.rgb;
	// Both sides of a leaf are lit as the part of the crown it belongs to.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	if (UV2.y > 0.85) { // some light comes through leaves
		EMISSION = ALBEDO * vec3(0.16, 0.18, 0.08) * (1.0 - night);
	}
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 looks = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	if (night > 0.01) {
		EMISSION += ALBEDO * lamplight(at, looks, on.y);
	}
	if (beam.x > 0.5) {
		EMISSION += beams(at, looks, ALBEDO);
	}
}
