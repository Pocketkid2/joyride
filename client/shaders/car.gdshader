shader_type spatial;
// A whole car in one mesh and one call. UV.x says what a face belongs to, UV2 the
// axle a wheel turns about.

global uniform float night;
instance uniform vec3 paint : source_color = vec3(0.6);
instance uniform vec4 drive; // how far the wheels have rolled, steering, brakes, siren
instance uniform vec4 sits; // how far each wheel is up in its arch: front left, right, back left, right
instance uniform vec2 state; // burnt, health

varying flat int part;

void vertex() {
	part = int(UV.x + 0.5);
	if (part == 5) {
		vec3 axle = vec3(sign(VERTEX.x) * abs(UV.y), UV2.y, UV2.x);
		vec3 p = VERTEX - axle;
		float a = drive.x / max(UV2.y, 0.2);
		float c = cos(a);
		float s = sin(a);
		p.yz = vec2(p.y * c - p.z * s, p.y * s + p.z * c);
		NORMAL.yz = vec2(NORMAL.y * c - NORMAL.z * s, NORMAL.y * s + NORMAL.z * c);
		if (UV2.x < 0.0) {
			float t = -drive.y;
			p.xz = vec2(p.x * cos(t) + p.z * sin(t), -p.x * sin(t) + p.z * cos(t));
			NORMAL.xz = vec2(NORMAL.x * cos(t) + NORMAL.z * sin(t), -NORMAL.x * sin(t) + NORMAL.z * cos(t));
		}
		VERTEX = p + axle;
		VERTEX.y += axle.z < 0.0 ? (axle.x < 0.0 ? sits.x : sits.y) : (axle.x < 0.0 ? sits.z : sits.w);
	}
}

void fragment() {
	vec3 col = COLOR.rgb;
	vec3 shine = vec3(0.0);
	float rough = 0.7;
	if (part == 1) {
		col *= paint;
		rough = 0.24;
		// A clear coat that shows the sky at a flat angle.
		float flat_on = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 3.0);
		shine = vec3(0.3, 0.36, 0.4) * flat_on * 0.45 * (1.0 - 0.95 * night);
	} else if (part == 2) {
		rough = 0.08;
		float flat_on = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 2.0);
		shine = vec3(0.3, 0.38, 0.43) * (0.08 + flat_on * 0.6) * (1.0 - 0.95 * night);
	} else if (part == 3) {
		shine = vec3(1.0, 0.93, 0.78) * (0.15 + 2.5 * night);
	} else if (part == 4) {
		shine = vec3(1.0, 0.07, 0.04) * (0.08 + 0.7 * night + 2.4 * drive.z);
	} else if (part == 6 || part == 7) {
		float on = step(0.5, fract(TIME * 2.6 + (part == 6 ? 0.0 : 0.5))) * drive.w;
		shine = (part == 6 ? vec3(1.0, 0.04, 0.03) : vec3(0.05, 0.16, 1.0)) * on * 6.0;
	}
	float soot = clamp(state.x + (1.0 - state.y) * 0.45, 0.0, 1.0);
	ALBEDO = mix(col, vec3(0.018), soot * (part == 2 ? 0.4 : 0.92));
	ROUGHNESS = mix(rough, 0.95, soot);
	METALLIC = part == 1 ? 0.25 : 0.0;
	SPECULAR = 0.5;
	EMISSION = shine * (1.0 - state.x);
}
