shader_type spatial;
render_mode cull_disabled, unshaded;
// What throws the shadow of a tree, see PlantKit. Nobody ever sees it. UV.y is how much the
// wind moves it, as in tree.gdshader.

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.3 + at.x) * 0.03 * VERTEX.y * min(UV.y * 1.25, 1.0);
}
