// Ground of a street circuit (TerrainBuilder, "city"). The cover map (tools/track/build_street_circuits.py) holds signed distances:
// R streets, G holes (water, and where the road runs in a trench), B parks, A paving. Holes are not drawn: city_water lies below.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec3 paving : source_color = vec3(0.62, 0.60, 0.57);
uniform vec3 street : source_color = vec3(0.33, 0.33, 0.36);
uniform vec3 grass_a : source_color = vec3(0.38, 0.49, 0.20);
uniform vec3 grass_b : source_color = vec3(0.51, 0.59, 0.25);
uniform vec3 far_town : source_color = vec3(0.50, 0.50, 0.49);
uniform vec3 far_hill : source_color = vec3(0.45, 0.50, 0.33);
uniform sampler2D cover : hint_default_black, filter_linear, repeat_disable;
uniform vec4 cover_rect = vec4(0.0, 0.0, 1.0, 1.0);     // ISO x, y of the corner and size [m]
uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float sea_level = -10000.0;
global uniform float wetness;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = wp.xz;
	float px = max(length(dFdx(q)), length(dFdy(q)));
	vec4 soft = texture(detail, q / 61.0);
	vec2 uv = (vec2(-q.y, -q.x) - cover_rect.xy) / cover_rect.zw;
	vec2 rim = min(uv, 1.0 - uv);
	vec3 c = mix(far_town, far_hill, smoothstep(sea_level + 60.0, sea_level + 160.0, wp.y)) * (0.94 + 0.12 * soft.a);
	if (min(rim.x, rim.y) > 0.0) {
		vec4 d = (texture(cover, uv) * 255.0 - 128.0) * (8.0 / 127.0);
		if (d.g > 0.0) {
			discard;
		}
		float s = clamp(0.5 * px, 0.06, 3.0);
		vec2 slab = abs(fract(q / 3.0) - 0.5) * 3.0;       // paving slabs, close by only
		float joint = smoothstep(1.46, 1.49, max(slab.x, slab.y)) * clamp(1.0 - px * 12.0, 0.0, 1.0);
		c = paving * (0.95 + 0.10 * soft.a) * (1.0 - 0.16 * joint);
		c = mix(c, street * (0.92 + 0.16 * soft.a), smoothstep(-s, s, d.r));
		c = mix(c, mix(grass_a, grass_b, smoothstep(0.3, 0.7, soft.a)), smoothstep(-s, s, d.b));
	}
	ALBEDO = c * (1.0 - 0.25 * wetness);
	ROUGHNESS = mix(1.0, 0.4, wetness * 0.6);
}
