// What people look like, on foot and through the windows of a car. Their pictures have no
// colours of their own where somebody can choose one: red, green and blue say how much of it
// there is, half as high as it is meant, and the last number what it is a picture of.
uniform sampler2DArray cloth : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray faces : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray cuts : source_color, repeat_disable, filter_linear_mipmap_anisotropic;

// `stuff` is what BodyKit calls it: 0 skin, 1 what is worn above, 2 below, 3 hair, 4 anything
// that has only a colour, 5 shoes, 6 hats. The last number that comes back is how rough it is.
vec4 looks_of(int stuff, vec3 sheet, vec3 tint, vec3 bare, float face, vec3 hair_) {
	if (stuff == 1 || stuff == 2 || stuff == 5) { // clothes: some of it has a colour of its own, some is skin
		vec4 seen = texture(cloth, sheet);
		vec3 dyed = seen.rgb * tint;
		vec3 col = seen.a < 0.5 ? mix(seen.rgb, dyed, seen.a * 2.0) : mix(dyed, seen.rgb * bare, seen.a * 2.0 - 1.0);
		return vec4(col * 2.0, stuff == 5 ? 0.6 : mix(0.92, 0.65, clamp(seen.a * 2.0 - 1.0, 0.0, 1.0)));
	}
	if (stuff == 0 || stuff == 3) { // the head: eyes are as they are, a beard is dyed like the hair on it
		vec4 seen = texture(faces, vec3(sheet.xy, face));
		vec3 plain = seen.rgb * bare;
		vec3 col = seen.a < 0.5 ? mix(seen.rgb, plain, seen.a * 2.0) : mix(plain, seen.rgb * hair_, seen.a * 2.0 - 1.0);
		float rough = mix(0.35, 0.62, min(seen.a * 2.0, 1.0));
		if (stuff == 3 && sheet.z > -0.5) {
			vec4 cut = texture(cuts, sheet);
			col = mix(col, cut.rgb * hair_, cut.a);
			rough = mix(rough, 0.75, cut.a);
		}
		return vec4(col * 2.0, rough);
	}
	if (stuff == 6) { // hats, and what is on a belt
		return vec4(texture(cuts, sheet).rgb * tint * 2.0, 0.8);
	}
	return vec4(tint, 0.45);
}

// A colour as one reads it, as light has it.
vec3 as_light(vec3 c) {
	return c * (c * (c * 0.3053 + 0.6822) + 0.0125);
}
