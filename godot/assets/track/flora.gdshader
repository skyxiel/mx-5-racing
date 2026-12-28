// Small plants of Vale (NatureFeatures): flowers, ferns, reeds, lily pads. They shrink away towards the end of their range
// instead of popping. Vertex colour (sRGB) is the green part; UV.y = 1 marks petals, which take the plant's own colour.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform float reach = 80.0;           // nothing is left of a plant at this distance [m]
uniform float sway = 0.05;            // how far the top moves in the wind [m]

varying vec3 tint;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float size = 1.0 - smoothstep(0.65 * reach, reach, distance(CAMERA_POSITION_WORLD, at));
	VERTEX *= size;
	VERTEX.x += sway * VERTEX.y * sin(TIME * 1.7 + at.x * 0.35 + at.z * 0.21);
	NORMAL = vec3(0.0, 1.0, 0.0);
	tint = pow(max(mix(COLOR.rgb, INSTANCE_CUSTOM.rgb, UV.y), vec3(0.0)), vec3(2.2));
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
