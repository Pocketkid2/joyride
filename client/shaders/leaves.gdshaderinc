// Lots of little leaves: from a picture, see PlantKit, or worked out here, and then only
// close by.

uniform float leaves = 1.0; // 0 where the graphics card has better things to do
uniform float real_leaves = 0.0;
uniform sampler2D leaf_picture : filter_linear_mipmap_anisotropic, repeat_enable; // half as light as one on average

float leaf_hash(vec3 p) {
	return fract(sin(dot(p, vec3(41.3, 289.1, 113.7))) * 43758.5);
}

// How light or dark it is at a place on a bush, both in metres; `off` is how far from
// the camera.
float leafy(vec3 at, float off) {
	if (real_leaves > 0.5) { // seen along whichever way the surface looks the most
		vec3 to = abs(cross(dFdx(at), dFdy(at)));
		vec2 uv = to.y > max(to.x, to.z) ? at.xz : (to.x > to.z ? at.zy : at.xy);
		return texture(leaf_picture, uv * vec2(0.09, -0.09)).r * 2.0;
	}
	if (off > 42.0 || leaves < 0.5) {
		return 1.0;
	}
	vec3 i = floor(at);
	vec3 f = fract(at);
	f = f * f * (3.0 - 2.0 * f);
	vec2 e = vec2(0.0, 1.0);
	float low = mix(mix(leaf_hash(i), leaf_hash(i + e.yxx), f.x), mix(leaf_hash(i + e.xyx), leaf_hash(i + e.yyx), f.x), f.y);
	float high = mix(mix(leaf_hash(i + e.xxy), leaf_hash(i + e.yxy), f.x), mix(leaf_hash(i + e.xyy), leaf_hash(i + e.yyy), f.x), f.y);
	return 1.0 + (mix(low, high, f.z) - 0.5) * (1.0 - smoothstep(14.0, 42.0, off));
}
