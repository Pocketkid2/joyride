// What opens at the back of a car, by `much`: 6 is the lid of a trunk and 8 a tailgate, which turn about an axis across
// the car at `hinge`, how high and how far back; 7 a door hinged at the side, how far over and how far back; and 9 a door that
// rolls up to the height hinge.x.
void lift(int which, vec2 hinge, float much, inout vec3 at, inout vec3 out_) {
	if (which == 9) {
		at.y = mix(at.y, hinge.x, much * 0.94);
		return;
	}
	float a = much * (which == 7 ? 1.8 * sign(hinge.x) : which == 8 ? 1.62 : 1.22);
	float c = cos(a);
	float s = sin(a);
	if (which == 7) {
		vec2 off = at.xz - hinge;
		at.xz = hinge + vec2(off.x * c + off.y * s, off.y * c - off.x * s);
		out_.xz = vec2(out_.x * c + out_.z * s, out_.z * c - out_.x * s);
	} else {
		vec2 off = at.yz - hinge;
		at.yz = hinge + vec2(off.x * c + off.y * s, off.y * c - off.x * s);
		out_.yz = vec2(out_.y * c + out_.z * s, out_.z * c - out_.y * s);
	}
}

// A door that goes up and out, as sports cars have them: 11 is the left one, 12 the right one. It turns about a line that
// leans inward from the foot of the windshield to the roof.
void wing(int which, vec2 hinge, vec4 doors_, inout vec3 at, inout vec3 out_) {
	float side = sign(hinge.x);
	float a = doors_[which - 11] * 1.12 * side;
	vec3 axis = normalize(vec3(-0.50 * side, 0.62, 0.60));
	vec3 foot = vec3(hinge.x, 0.60, hinge.y);
	float c = cos(a);
	float s = sin(a);
	vec3 off = at - foot;
	at = foot + off * c + cross(axis, off) * s + axis * dot(axis, off) * (1.0 - c);
	out_ = out_ * c + cross(axis, out_) * s + axis * dot(axis, out_) * (1.0 - c);
}
