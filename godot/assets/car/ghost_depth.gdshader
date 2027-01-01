shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_disabled, shadows_disabled, fog_disabled;
// First pass of a ghost car: depth only, so that ghost.gdshader then colours its outside alone and not the seats and panels behind.

void fragment() {
	ALPHA = 0.0;
}
