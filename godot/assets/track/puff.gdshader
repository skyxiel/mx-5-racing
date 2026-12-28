// Dust, spray and tyre smoke (WheelEffects): soft round puffs that face the camera and take the light of the day.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled, shadows_disabled, vertex_lighting;

varying float near_fade;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 v = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	near_fade = smoothstep(1.2, 4.0, -v.z);          // nothing blots out the driver's own view
	v += VERTEX * size;
	v += (VIEW_MATRIX * vec4(0.0, 0.40 * size, 0.0, 0.0)).xyz;     // stands on the road instead of being cut off by it
	POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
	VERTEX = v;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = dot(q, q);
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ALPHA = COLOR.a * near_fade * smoothstep(1.0, 0.0, r);
	ROUGHNESS = 1.0;
}
