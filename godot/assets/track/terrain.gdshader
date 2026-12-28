// Vale ground, clean low-poly look: flat facets from screen derivatives, a small green palette with one tint step per
// facet, dry grass and soil on slopes, darker floor under woodland (forest_map, written by ValeScenery).
// Colours are the shader's own; the mesh's vertex colour only carries steepness in alpha-free form (r < g = grass).
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec3 grass_a : source_color = vec3(0.32, 0.43, 0.19);
uniform vec3 grass_b : source_color = vec3(0.40, 0.50, 0.23);
uniform vec3 grass_dry : source_color = vec3(0.56, 0.56, 0.28);
uniform vec3 soil : source_color = vec3(0.45, 0.38, 0.27);
uniform vec3 forest_floor : source_color = vec3(0.20, 0.30, 0.13);
uniform sampler2D forest_map : hint_default_black, filter_linear, repeat_disable;
uniform vec4 forest_rect = vec4(-1000.0, -1000.0, 2000.0, 2000.0);   // world x, z origin and size [m]
uniform sampler2D bloom_map : source_color, hint_default_transparent, filter_linear, repeat_disable;   // flower drifts, pond shores: colour, a = how much (NatureFeatures)
uniform float facet = 0.55;           // 0 smooth normals, 1 fully faceted
uniform float facet_tint = 0.03;
global uniform float wetness;         // 0 dry .. 1 wet (DriveWeather)

varying vec3 wp;
varying flat vec3 seed;

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(65536)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	seed = wp;
}

void fragment() {
	float big = vnoise(wp.xz * 0.011) * 0.65 + vnoise(wp.xz * 0.043 + 31.0) * 0.35;
	vec3 c = mix(grass_a, grass_b, smoothstep(0.25, 0.75, big));
	c = mix(c, grass_dry, 0.55 * smoothstep(0.62, 0.85, vnoise(wp.xz * 0.019 + 77.0)));
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	c = mix(c, soil, 0.8 * smoothstep(0.10, 0.24, 1.0 - abs(wn.y)));
	vec2 fuv = (wp.xz - forest_rect.xy) / forest_rect.zw;
	float inside = step(0.0, min(min(fuv.x, fuv.y), min(1.0 - fuv.x, 1.0 - fuv.y)));   // no smear onto the hills
	c = mix(c, forest_floor, 0.75 * texture(forest_map, fuv).r * inside);
	vec4 bloom = texture(bloom_map, fuv);
	// Speckled like flowers, and faint near the camera, where the real ones stand.
	float speck = mix(smoothstep(0.45, 0.75, vnoise(wp.xz * 2.3)), 0.6, smoothstep(60.0, 160.0, -VERTEX.z));
	c = mix(c, bloom.rgb, bloom.a * inside * mix(0.2, 1.3 * speck, smoothstep(10.0, 45.0, -VERTEX.z)));
	c *= 1.0 + facet_tint * (2.0 * hash(floor(seed.xz * 0.5 + 0.25)) - 1.0);
	ALBEDO = c * (1.0 - 0.22 * wetness);
	vec3 fn = cross(dFdy(VERTEX), dFdx(VERTEX));
	float fl = length(fn);
	fn = fl > 1e-12 ? fn / fl : NORMAL;     // a zero-area pixel footprint would give NaN and a glowing dot
	if (dot(fn, NORMAL) < 0.0) {
		fn = -fn;
	}
	NORMAL = normalize(mix(NORMAL, fn, facet));
	ROUGHNESS = 1.0;
}
