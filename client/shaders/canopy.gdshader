shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// What one can see through on a plane or a helicopter: its windows, and the disc that is all
// one sees of a propeller at full speed. UV.x says which, UV2 is the place on that disc.

global uniform float night;
instance uniform vec4 drive : instance_index(1); // as in air.gdshader
instance uniform vec4 state : instance_index(3);

varying flat int part;

void vertex() {
	part = int(UV.x + 0.5);
	if (part != 0 && drive.z <= 0.45) {
		VERTEX = vec3(0.0); // it is slow enough for its blades to be seen
	}
}

void fragment() {
	float flat_on = pow(1.0 - abs(dot(normalize(VIEW), NORMAL)), 2.0);
	float a;
	if (part == 0) {
		vec3 sky = mix(vec3(0.42, 0.53, 0.6), vec3(0.02, 0.03, 0.045), night);
		ALBEDO = vec3(0.02, 0.028, 0.03);
		EMISSION = sky * (0.08 + flat_on * 0.8) * (1.0 - state.x);
		a = 0.16 + 0.5 * flat_on;
		ROUGHNESS = 0.06;
	} else {
		float out_ = length(UV2);
		float round_ = atan(UV2.y, UV2.x);
		float blades = part == 1 ? 3.0 : 2.0;
		// It seems to turn far slower than it does, as in every film.
		float streak = pow(0.5 + 0.5 * cos((round_ - drive.x * 0.37) * blades), part == 1 ? 3.0 : 14.0);
		vec3 col = mix(vec3(0.05), vec3(0.72, 0.6, 0.2), smoothstep(0.92, 0.94, out_) * (part == 1 ? 1.0 : 0.6));
		ALBEDO = col * (1.0 - 0.9 * night);
		a = (part == 1 ? 0.07 + 0.1 * streak : 0.05 + 0.3 * streak) * (1.0 - smoothstep(0.985, 1.0, out_)) * smoothstep(0.02, 0.12, out_);
		ROUGHNESS = 1.0;
	}
	SPECULAR = part == 0 ? 0.5 : 0.0;
	ALPHA = a;
}
