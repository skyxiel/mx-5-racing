shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A ghost car: one see-through colour, denser towards the edges so that its shape reads on any background.

uniform vec3 tint : source_color = vec3(0.5, 0.8, 1.0);
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float edge = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.6);
	float top = abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
	ALBEDO = tint * (0.55 + 0.35 * top + 0.35 * edge);
	ALPHA = fade * mix(0.42, 0.9, edge);
}
