// Trees, bushes, hedges and rocks (ValeScenery, NatureFeatures). Vertex colour (sRGB) times the plant's own tint, which
// arrives as custom data; UV.y = 1 marks bark, which keeps its colour. VERTEX is not touched, so shadows stay cheap.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;   // soft light round the crowns, no black sides

varying vec3 tint;

void vertex() {
	vec3 c = COLOR.rgb * mix(INSTANCE_CUSTOM.rgb, vec3(1.0), UV.y);
	tint = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 1.0;
}
