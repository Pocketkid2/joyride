// What people look like, on foot and through the windows of a car. Their pictures have no
// colours of their own where somebody can choose one: red, green and blue say how much of it
// there is, half as high as it is meant, and the last number what it is a picture of.
uniform sampler2DArray cloth : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray faces : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray cuts : source_color, repeat_disable, filter_linear_mipmap_anisotropic;

// What there is of a face on a picture of its own, and of the beard after the last of them: where
// that is on the picture of a whole head. The same is in tools/models/people.gd.
const vec4 FACE_ON = vec4(0.332, 0.130, 0.336, 0.390);
const vec4 BEARD_ON = vec4(0.22, 0.28, 0.56, 0.30);
const float BEARD = 20.0;
const float EACH = 10.0; // as in BodyKit

// `stuff` is what BodyKit calls it: 0 skin, 1 what is worn above, 2 below, 3 hair, 4 anything
// that has only a colour, 5 shoes, 6 hats, 7 eyes. Faces are counted like BodyKit does: men, the
// same with a beard, women. The last number that comes back is how rough it is.
vec4 looks_of(int stuff, vec3 sheet, vec3 tint, vec3 bare, float face, vec3 hair_) {
	if (stuff == 1 || stuff == 2 || stuff == 5) { // clothes: some of it has a colour of its own, some is skin
		vec4 seen = texture(cloth, sheet);
		vec3 dyed = seen.rgb * tint;
		vec3 col = seen.a < 0.5 ? mix(seen.rgb, dyed, seen.a * 2.0) : mix(dyed, seen.rgb * bare, seen.a * 2.0 - 1.0);
		return vec4(col * 2.0, stuff == 5 ? 0.6 : mix(0.92, 0.65, clamp(seen.a * 2.0 - 1.0, 0.0, 1.0)));
	}
	float whose = face > EACH - 0.5 ? face - EACH : face;
	if (stuff == 0 || stuff == 3) { // a head with its hair, and on that the face and a beard
		vec4 cut = texture(cuts, sheet);
		vec3 col = cut.rgb * mix(bare, hair_, cut.a);
		if (stuff == 3) {
			vec4 own = texture(faces, vec3((sheet.xy - FACE_ON.xy) / FACE_ON.zw, whose));
			col = mix(col, own.rgb * bare, own.a * (1.0 - cut.a));
			if (face > EACH - 0.5 && face < EACH * 2.0 - 0.5) {
				vec4 beard = texture(faces, vec3((sheet.xy - BEARD_ON.xy) / BEARD_ON.zw, BEARD));
				beard.a *= 1.0 - cut.a;
				col = mix(col, beard.rgb * hair_, beard.a);
				cut.a += beard.a;
			}
		}
		return vec4(col * 2.0, mix(0.62, 0.75, cut.a));
	}
	if (stuff == 7) { // eyes are as they are, in a corner of the picture of the face
		return vec4(texture(faces, vec3(sheet.xy, whose)).rgb * 2.0, 0.3);
	}
	if (stuff == 6) { // hats, and what is on a belt
		vec4 hat = texture(cuts, sheet); // the last number says how much of it is dyed
		return vec4(hat.rgb * mix(vec3(1.0), tint, hat.a) * 2.0, 0.8);
	}
	return vec4(tint, 0.45);
}

// A colour as one reads it, as light has it.
vec3 as_light(vec3 c) {
	return c * (c * (c * 0.3053 + 0.6822) + 0.0125);
}
