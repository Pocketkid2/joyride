shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled, fog_disabled;
// Rings and walls of light where something begins or goes on. UV.x is how far up a wall it
// is, from 0 at its foot to 1 where it ends in nothing; what has 0 everywhere is even.
// Whoever stands in one looks through it.
instance uniform vec4 colour : source_color = vec4(1.0);

void fragment() {
	ALBEDO = colour.rgb * COLOR.rgb;
	float up = UV.x;
	float a = pow(1.0 - up, 1.7);
	a *= 0.82 + 0.18 * smoothstep(0.35, 0.65, abs(fract(up * 2.0 - TIME * 0.35) * 2.0 - 1.0));
	a += 0.5 * smoothstep(0.045, 0.0, up) * step(0.0001, UV.y); // its foot is brighter
	ALPHA = clamp(colour.a * a * COLOR.a, 0.0, 1.0) * (0.35 + 0.65 * smoothstep(1.0, 7.0, length(VERTEX)));
}
