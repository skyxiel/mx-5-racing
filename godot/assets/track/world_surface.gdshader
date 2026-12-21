// Vale road/terrain surface: the mesh's vertex colour is the base; world-space value noise adds aggregate grain,
// patches (repairs, wear, grass mottling) and large-scale variation, so asphalt reads as asphalt and grass as grass
// without UVs or texture files. High-frequency grain fades with screen-space footprint (no shimmer at distance).
shader_type spatial;
render_mode cull_disabled;

uniform float grain_scale = 6.0;        // cycles per metre of the fine grain
uniform float grain_strength = 0.16;
uniform float patch_scale = 0.35;       // cycles per metre of the patches
uniform float patch_strength = 0.10;
uniform float large_strength = 0.08;    // ~30 m variation
uniform vec3 patch_tint = vec3(1.0);    // multiplies the base where patches are high (e.g. dry grass)
uniform float roughness_base = 0.88;
uniform float specular_level = 0.12;    // low: asphalt/grass must not mirror the sky at grazing angles

varying vec3 wp;

float hash(vec2 p) {   // integer hash: no float-precision streaks at large world coordinates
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

float fbm(vec2 p) {
	float a = 0.5, s = 0.0;
	for (int k = 0; k < 4; k++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = wp.xz;
	float fw = length(fwidth(q)) * grain_scale;           // grain cells per pixel
	float gfade = clamp(1.5 - fw, 0.0, 1.0);
	float grain = (vnoise(q * grain_scale) - 0.5) * gfade;
	float grain2 = (vnoise(q * grain_scale * 3.1 + 7.0) - 0.5) * clamp(1.5 - fw * 3.1, 0.0, 1.0);
	float patches = smoothstep(0.45, 0.75, fbm(q * patch_scale));
	float large = fbm(q * 0.033) - 0.5;
	vec3 base = COLOR.rgb;
	base *= 1.0 + grain_strength * (grain + 0.6 * grain2) + large_strength * large;
	base = mix(base, base * patch_tint, patches);
	base *= 1.0 - patch_strength * patches;
	ALBEDO = clamp(base, 0.0, 1.0);
	ROUGHNESS = clamp(roughness_base - 0.08 * patches + 0.05 * grain, 0.0, 1.0);
	SPECULAR = specular_level;
}
