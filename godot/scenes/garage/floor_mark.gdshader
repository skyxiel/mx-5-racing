shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
// A soft dark patch or a rounded outline on the floor under a car.
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 0.6);
uniform vec2 half_size = vec2(0.9, 2.0);     // the car's half width and length [m]
uniform float outline = 0.0;                 // 0 = patch, 1 = outline
varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	vec2 q = abs(at) - half_size + vec2(0.35);
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.35;
	float patch_a = 1.0 - smoothstep(-0.45, 0.25, d);
	float line_a = 1.0 - smoothstep(0.025, 0.045, abs(d - 0.12));
	ALBEDO = tint.rgb;
	ALPHA = tint.a * mix(patch_a, line_a, outline);
}
