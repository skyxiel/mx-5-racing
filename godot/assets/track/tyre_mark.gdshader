// Rubber on tarmac and furrows on loose ground (TyreMarks). Pulled towards the camera a little more than the road paint.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled, shadows_disabled;

uniform float depth_pull = 0.0036;

void vertex() {
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(v * (1.0 - depth_pull), 1.0);
}

void fragment() {
	float edge = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ALPHA = COLOR.a * edge;
	ROUGHNESS = 1.0;
}
