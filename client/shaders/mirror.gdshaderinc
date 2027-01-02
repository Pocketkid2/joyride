// What one sees in something that shines: the sky, as sky.gdshader paints it, and the ground.

#ifndef BEAM
#define BEAM
global uniform vec4 beam; // z, w: the color of the sky above and at the horizon, see Looks.sky(); more about it in beams.gdshaderinc
#endif

// A color out of one number.
vec3 color_of(float number) {
	vec3 col = mod(floor(vec3(number / 65536.0, number / 256.0, number)), 256.0) / 255.0;
	return col * (col * (col * 0.305306011 + 0.682171111) + 0.012522878); // as the other colors are added up
}

vec3 around(vec3 way) {
	vec3 low = color_of(beam.w);
	vec3 sky = mix(low, color_of(beam.z), sqrt(max(way.y, 0.0)));
	vec3 ground = low * mix(vec3(0.34, 0.31, 0.27), vec3(0.14, 0.13, 0.12), smoothstep(0.0, -0.6, way.y));
	return mix(ground, sky, smoothstep(-0.04, 0.06, way.y));
}

// How much of that a surface shows which one looks at like this, `flat_on` being the cosine of the angle.
float fresnel(float flat_on) {
	return 0.04 + 0.96 * pow(1.0 - clamp(flat_on, 0.0, 1.0), 5.0);
}
