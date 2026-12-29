shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// What stands off from somebody's hair by itself, and their lashes: see person.gdshaderinc.

#include "person.gdshaderinc"
uniform sampler2DArray wisps : source_color, repeat_disable, filter_linear_mipmap_anisotropic;

void fragment() {
	vec4 seen = texture(wisps, sheet);
	ALBEDO = seen.rgb * hair * 2.0;
	ALPHA = seen.a;
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
	if (!FRONT_FACING) { // it has the light of the hair under it on both sides
		NORMAL = -NORMAL;
	}
	vec3 place = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 looks = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	if (night > 0.01) {
		EMISSION += ALBEDO * lamplight(place, looks, 0.0);
	}
	if (beam.x > 0.5) {
		EMISSION += beams(place, looks, ALBEDO);
	}
}
