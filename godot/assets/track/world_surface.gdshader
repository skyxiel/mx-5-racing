// Vale roads, kerbs and paint: the mesh's vertex colour (sRGB) is the base; world-space noise adds soft wear patches
// and fine grain that fades with distance (no shimmer), without UVs or texture files.
// depth_pull moves the surface towards the camera along the view ray (a fraction of its distance), which leaves its
// screen position unchanged. Stacked layers a few cm apart (verge, road, course, paint) then never flicker far away.
shader_type spatial;
render_mode cull_disabled;

uniform float grain_scale = 6.0;        // cycles per metre of the fine grain
uniform float grain_strength = 0.10;
uniform float patch_scale = 0.12;       // cycles per metre of the wear patches
uniform float patch_strength = 0.08;
uniform float roughness_base = 0.88;
uniform float specular_level = 0.2;
uniform float depth_pull = 0.0;
global uniform float wetness;           // 0 dry .. 1 wet (DriveWeather)

global uniform float line_wetness;      // the racing line
uniform bool dry_line = false;          // UV: metres left of the centre, share of the lap
uniform sampler2D line_at : repeat_enable, filter_linear;   // where the line runs, metres left of the centre

uniform int puddles = 0;                 // Puddles.cs; the same ovals the tyres feel, with a ragged edge
uniform sampler2D puddle_at : filter_nearest;
uniform float lap_length = 1.0;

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

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(v * (1.0 - depth_pull), 1.0);
}

void fragment() {
	vec2 q = wp.xz;
	float fw = length(fwidth(q)) * grain_scale;           // grain cells per pixel
	float grain = (vnoise(q * grain_scale) - 0.5) * clamp(1.5 - fw, 0.0, 1.0);
	float patches = smoothstep(0.35, 0.75, 0.7 * vnoise(q * patch_scale) + 0.3 * vnoise(q * patch_scale * 3.7 + 9.0));
	vec3 base = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2))   /* MSAA can extrapolate below 0: NaN */;
	base *= (1.0 + grain_strength * grain) * (1.0 - patch_strength * patches);
	// Wet: darker, and glossy where the water stands (the same patches).
	float wet = wetness;
	if (dry_line) {
		float off = abs(UV.x - texture(line_at, vec2(UV.y, 0.5)).r) + 0.5 * (vnoise(q * 0.6) - 0.5);   // the middle of the edge in RaceLine.Share, crisper and ragged
		float on = 1.0 - smoothstep(1.75, 2.3, off);
		wet = mix(wet, line_wetness, on);
		base *= 1.0 + 1.5 * on * (wetness - line_wetness);      // pale dry tarmac between wet: it would be lost against the rubber on the line
	}
	float film = wet * (0.65 + 0.35 * patches);
	float water = 0.0;                                    // mm
	float fill = clamp((wetness - 0.55) / 0.45, 0.0, 1.0);
	if (puddles > 0 && fill > 0.0) {
		float at = UV.y * lap_length;
		for (int i = 0; i < puddles; i++) {
			vec4 p = texelFetch(puddle_at, ivec2(i, 0), 0);
			float ds = abs(at - p.x);
			ds = min(ds, lap_length - ds) / p.y;
			if (ds < 1.0) {
				float dw = (UV.x - p.z) / p.w;
				water = max(water, fill * texelFetch(puddle_at, ivec2(i, 1), 0).r * (1.0 - ds * ds - dw * dw + 0.35 * (vnoise(q * 0.9) - 0.5)));
			}
		}
	}
	float pool = smoothstep(0.2, 1.4, water);
	film = mix(film, 1.25, pool);
	ALBEDO = base * (1.0 - 0.45 * film);
	ROUGHNESS = clamp(mix(roughness_base - 0.06 * patches, 0.22, film * film), 0.0, 1.0);
	ROUGHNESS = mix(ROUGHNESS, 0.04, pool);
	SPECULAR = mix(specular_level, 0.5, min(film, 1.0));
}
