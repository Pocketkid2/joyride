shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled;
instance uniform vec4 colour : source_color = vec4(1.0);

void fragment() {
	ALBEDO = colour.rgb;
	ALPHA = colour.a;
}
