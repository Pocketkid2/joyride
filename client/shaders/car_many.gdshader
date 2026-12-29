shader_type spatial;
// The cars parked in the distance, all those of a street in one mesh. UV is where a corner is on
// the pictures of the cars from afar, or less than nothing for what is only dark; UV2 is where its
// car stands, and the colour its paint. The server only knows of the ones close to a player; where it
// has put a real one, this one makes room.

uniform vec2 me_at = vec2(99999.0);
uniform sampler2D afar : source_color, repeat_disable, filter_linear_mipmap;

void vertex() {
	if (distance(UV2, me_at) < 158.0) {
		VERTEX = vec3(UV2.x, -400.0, UV2.y);
	}
}

void fragment() {
	vec4 seen = texture(afar, UV);
	bool dark = UV.x < -0.5;
	ALBEDO = dark ? COLOR.rgb : seen.rgb * mix(vec3(1.0), COLOR.rgb, seen.a);
	ROUGHNESS = dark ? 0.9 : 0.35;
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
