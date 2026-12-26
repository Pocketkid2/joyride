shader_type spatial;
// The cars parked in the distance, all those of a street in one mesh. UV.x says what a
// face belongs to, UV2 where its car stands. The server only knows of the ones close
// to a player; where it has put a real one, this one makes room.

uniform vec2 me_at = vec2(99999.0);
varying flat int part;

void vertex() {
	part = int(UV.x + 0.5);
	if (distance(UV2, me_at) < 158.0) {
		VERTEX = vec3(UV2.x, -400.0, UV2.y);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = part == 1 ? 0.28 : (part == 2 ? 0.1 : 0.8);
	METALLIC = part == 1 ? 0.2 : 0.0;
	SPECULAR = 0.5;
}
