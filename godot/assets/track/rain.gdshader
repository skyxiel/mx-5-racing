// Rain: each instance's origin is a random point in the unit cube; here it falls and wraps in a box round the camera.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec3 box = vec3(26.0, 14.0, 26.0);         // [m]
uniform vec3 fall = vec3(1.2, -9.0, 0.6);          // [m/s]
uniform vec4 tint : source_color = vec4(0.80, 0.85, 0.92, 0.30);

varying float fade;

void vertex() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 at = mod(MODEL_MATRIX[3].xyz * box + fall * TIME - cam, box) - 0.5 * box;   // relative to the camera
	vec3 along = normalize(fall);
	vec3 side = normalize(cross(along, at + vec3(0.001)));
	float d = length(at);
	// Nothing close by: the car's roof and cabin keep it off the driver.
	fade = smoothstep(2.6, 4.5, d) * (1.0 - smoothstep(9.0, 13.0, d));
	vec3 p = at + side * VERTEX.x * (1.0 + 0.10 * d) - along * VERTEX.y;
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * p, 1.0);
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a * fade * (1.0 - abs(UV.y * 2.0 - 1.0));
}
