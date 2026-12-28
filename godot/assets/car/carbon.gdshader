shader_type spatial;
render_mode cull_disabled;
// Lacquered 2x2 twill carbon: dark weave in object space, so it needs no texture or UVs.

varying vec3 obj;
varying vec3 onrm;

void vertex() {
	obj = VERTEX;
	onrm = NORMAL;
}

void fragment() {
	vec3 n = abs(onrm);
	vec2 p = n.y > n.x && n.y > n.z ? obj.xz : (n.x > n.z ? obj.zy : obj.xy);
	vec2 c = floor(p / 0.0036);
	float over = step(1.5, mod(c.x + c.y, 4.0));
	// The weave fades to its mean where it is finer than a pixel, so it never shimmers.
	float fine = clamp(length(fwidth(p)) / 0.0036, 0.0, 1.0);
	float w = mix(over, 0.5, fine);
	ALBEDO = mix(vec3(0.014), vec3(0.050, 0.052, 0.056), w);
	ROUGHNESS = mix(0.34, 0.24, w);
	METALLIC = 0.25;
	CLEARCOAT = 0.8;
	CLEARCOAT_ROUGHNESS = 0.08;
}
