shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, shadows_disabled;
// The light that the headlamps of a car further off throw on the road before it.

void fragment() {
	float ahead = 1.0 - UV.y;
	float side = abs(UV.x - 0.5) * 2.0 / (0.25 + 0.75 * ahead);
	ALBEDO = COLOR.rgb * COLOR.a * (1.0 - smoothstep(0.2, 1.0, side)) * smoothstep(0.0, 0.15, ahead) * pow(1.0 - ahead, 1.5);
}
