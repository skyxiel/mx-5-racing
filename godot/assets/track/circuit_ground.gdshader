// Ground of a British circuit, the same clean look and greens as Vale (terrain.gdshader). What lies where comes from the
// cover map (tools/track/uk_scenery.py): signed distances in R tarmac, G gravel, B wood, A the mown strip beside the road.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec3 grass_a : source_color = vec3(0.32, 0.43, 0.19);
uniform vec3 grass_b : source_color = vec3(0.40, 0.50, 0.23);
uniform vec3 grass_dry : source_color = vec3(0.56, 0.56, 0.28);
uniform vec3 mown : source_color = vec3(0.375, 0.485, 0.225);
uniform vec3 soil : source_color = vec3(0.45, 0.38, 0.27);
uniform vec3 forest_floor : source_color = vec3(0.20, 0.30, 0.13);
uniform vec3 tarmac : source_color = vec3(0.36, 0.36, 0.38);
uniform vec3 gravel : source_color = vec3(0.76, 0.68, 0.52);
uniform vec3 crop : source_color = vec3(0.66, 0.60, 0.32);
uniform vec3 hedge_col : source_color = vec3(0.20, 0.31, 0.13);
uniform vec3 sea : source_color = vec3(0.20, 0.36, 0.44);
uniform sampler2D cover : hint_default_black, filter_linear, repeat_disable;
uniform vec4 cover_rect = vec4(0.0, 0.0, 1.0, 1.0);     // ISO x, y of the corner and size [m]
uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;     // road_detail.png, as on the road
uniform float sea_level = -10000.0;
uniform float facet = 0.55;
uniform float facet_tint = 0.03;
global uniform float wetness;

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

// Farmland beyond the mapped area: uneven fields with a hedge between them. x = which field, y = metres to its edge.
vec2 fields(vec2 p) {
	p += 18.0 * (vec2(vnoise(p * 0.006), vnoise(p * 0.006 + 50.0)) - 0.5);
	float row = floor(p.y / 170.0);
	float wide = 150.0 + 110.0 * hash(vec2(row, 3.0));
	float x = p.x / wide + hash(vec2(row, 7.0));
	vec2 f = vec2(fract(x) * wide, fract(p.y / 170.0) * 170.0);
	return vec2(hash(vec2(floor(x), row)), min(min(f.x, wide - f.x), min(f.y, 170.0 - f.y)));
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	seed = wp;
}

void fragment() {
	float px = max(length(dFdx(wp.xz)), length(dFdy(wp.xz)));
	vec2 gx = dFdx(wp.xz);                                   // taken here: not allowed inside the branches below
	vec2 gy = dFdy(wp.xz);
	float soft = clamp(0.5 * px, 0.06, 4.0);
	float big = vnoise(wp.xz * 0.011) * 0.65 + vnoise(wp.xz * 0.043 + 31.0) * 0.35;
	vec3 c = mix(grass_a, grass_b, smoothstep(0.25, 0.75, big));
	c = mix(c, grass_dry, 0.55 * smoothstep(0.62, 0.85, vnoise(wp.xz * 0.019 + 77.0)));
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 uv = (vec2(-wp.z, -wp.x) - cover_rect.xy) / cover_rect.zw;
	float edge = min(min(uv.x, uv.y), min(1.0 - uv.x, 1.0 - uv.y));
	float inside = step(0.0, edge);
	vec2 fd = fields(wp.xz);
	float out_there = 1.0 - smoothstep(0.0, 0.05, edge);
	vec3 field = fd.x < 0.45 ? c : (fd.x < 0.70 ? mix(c, crop, 0.75) : (fd.x < 0.85 ? mix(grass_b, mown, 0.7) : mix(c, soil, 0.55)));
	field = mix(field, hedge_col, 1.0 - smoothstep(2.0, 2.6 + px, fd.y));
	c = mix(c, field, out_there);
	c = mix(c, soil, 0.8 * smoothstep(0.14, 0.30, 1.0 - abs(wn.y)));
	vec4 d = (texture(cover, uv) * 255.0 - 128.0) * (8.0 / 127.0);     // metres, positive inside
	float dry = 1.0;
	if (inside > 0.5) {
		c = mix(c, forest_floor, 0.75 * smoothstep(-3.0, 3.0, d.b));
		float strip = smoothstep(-0.4, 0.4, d.a);
		float bands = smoothstep(-0.12, 0.12, sin((wp.x + wp.z) * 0.55)) * clamp(1.5 - px * 0.5, 0.0, 1.0);
		c = mix(c, mown * (0.93 + 0.13 * bands) * (0.95 + 0.10 * big), 0.85 * strip);
		float g = smoothstep(-soft, soft, d.g);
		float rake = 0.5 + 0.5 * sin((wp.x * 0.8 - wp.z) * 7.0);
		float stones = (vnoise(wp.xz * 5.0) - 0.5) * clamp(1.4 - px * 5.0, 0.0, 1.0);
		c = mix(c, gravel * (0.95 + 0.07 * rake * clamp(1.4 - px * 4.0, 0.0, 1.0) + 0.25 * stones), g);
		float t = smoothstep(-soft, soft, d.r);
		if (t > 0.0) {                                       // paddock and run-off: the road's own surface (world_surface.gdshader)
			float stone = textureGrad(detail, wp.xz / 1.7, gx / 1.7, gy / 1.7).b - 0.35;
			float broad = textureGrad(detail, wp.zx / 61.0, gx.yx / 61.0, gy.yx / 61.0).a;
			float mid = textureGrad(detail, vec2(wp.x + wp.z, wp.z - wp.x) / 27.0, vec2(gx.x + gx.y, gx.y - gx.x) / 27.0, vec2(gy.x + gy.y, gy.y - gy.x) / 27.0).a;
			float area = 0.8 * broad + 0.2 * mid;
			float s = 0.03 + 0.02 * px;
			float tone = 1.0 + 0.16 * smoothstep(0.62 - s, 0.62 + s, area) - 0.13 * (1.0 - smoothstep(0.27 - s, 0.27 + s, area));
			tone += 0.08 * (mid - 0.5) + 0.2 * stone * clamp(1.3 - px * 14.0, 0.0, 1.0);
			c = mix(c, tarmac * tone, t);
		}
		dry = 1.0 - 0.6 * t;
	}
	c *= 1.0 + facet_tint * dry * (2.0 * hash(floor(seed.xz * 0.5 + 0.25)) - 1.0);
	float wet_sea = smoothstep(sea_level + 0.6, sea_level + 0.2, wp.y);
	c = mix(c, sea * (0.94 + 0.12 * vnoise(wp.xz * 0.05 + TIME * 0.05)), wet_sea);
	ALBEDO = c * (1.0 - 0.22 * wetness);
	vec3 fn = cross(dFdy(VERTEX), dFdx(VERTEX));
	float fl = length(fn);
	fn = fl > 1e-12 ? fn / fl : NORMAL;
	if (dot(fn, NORMAL) < 0.0) {
		fn = -fn;
	}
	NORMAL = normalize(mix(NORMAL, fn, facet * (1.0 - wet_sea)));
	ROUGHNESS = mix(1.0, 0.35, wet_sea);
}
