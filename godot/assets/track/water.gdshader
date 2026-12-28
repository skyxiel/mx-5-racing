// Still water of the Vale ponds: opaque (nothing behind it is drawn twice), greener where it is shallow, a slow ripple
// that catches the sky. Vertex colour r = depth, 0 at the shore .. 1 deep.
shader_type spatial;

uniform vec3 shallow : source_color = vec3(0.36, 0.42, 0.28);
uniform vec3 deep : source_color = vec3(0.13, 0.25, 0.29);

varying vec3 wp;
varying float depth;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	depth = COLOR.r;
}

void fragment() {
	ALBEDO = mix(shallow, deep, smoothstep(0.05, 0.75, depth));
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	float near = 1.0 - smoothstep(10.0, 50.0, -VERTEX.z);        // no shimmer far away
	vec2 slope = vec2(sin(wp.x * 1.9 + wp.z * 0.7 + TIME * 0.9) + sin(wp.x * 0.8 - wp.z * 2.3 + TIME * 0.7),
			sin(wp.z * 2.1 - wp.x * 0.6 + TIME * 0.8) + sin(wp.z * 0.9 + wp.x * 1.7 - TIME * 1.1)) * 0.009 * near;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(slope.x, 1.0, slope.y)), 0.0)).xyz);
}
