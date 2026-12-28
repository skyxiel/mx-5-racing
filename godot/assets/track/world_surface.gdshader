// Roads, kerbs and paint: the mesh's vertex colour (sRGB) is the base. road_detail.png (tools/track/build_road_texture.py),
// laid flat over the world, adds stones close by, clean-edged areas of older and newer surface, and sealed cracks; its
// mipmaps keep it calm in the distance. Where the mesh says how far the road's edges are (UV2) there are also dusty
// edges, square repairs and worn wheel tracks. COLOR.a fades those out at junctions, where roads lie over each other.
// depth_pull moves the surface towards the camera along the view ray (a fraction of its distance), which leaves its
// screen position unchanged. Stacked layers a few cm apart (verge, road, course, paint) then never flicker far away.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform int kind = 0;                   // 0 paint, kerb, verge; 1 tarmac; 2 concrete; 3 dirt
uniform float grain_strength = 0.10;
uniform float patch_strength = 0.08;
uniform float track_strength = 0.0;     // worn wheel tracks of a two-lane road; circuits have their rubber in the mesh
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

// 1 on a line of the given half width [m] where the picture's clouds pass through `level`. px = metres per pixel.
float crack(float cloud, float level, float wide, float px) {
	float metres = abs(cloud - level) / max(fwidth(cloud), 1e-5) * px;
	return (1.0 - smoothstep(wide, wide + max(px, 0.012), metres)) * clamp(wide * 4.0 / px, 0.0, 1.0);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(v * (1.0 - depth_pull), 1.0);
}

void fragment() {
	vec2 q = wp.xz;
	float px = max(length(dFdx(q)), length(dFdy(q)));     // metres per pixel, the long way
	float near = clamp(1.3 - px * 14.0, 0.0, 1.0);
	vec4 stone = texture(detail, q / 1.7);
	float broad = texture(detail, q.yx / 61.0).a;
	float patches = smoothstep(0.35, 0.85, broad);
	vec3 base = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2))   /* MSAA can extrapolate below 0: NaN */;
	float tone = 1.0 + 2.0 * grain_strength * near * (stone.b - 0.35);
	float rough = roughness_base - 0.06 * patches;
	float relief = 0.0;
	if (kind == 0) {
		tone *= 1.0 - patch_strength * patches;
	} else {
		float mid = texture(detail, vec2(q.x + q.y, q.y - q.x) / 27.0).a;
		float soft = 0.03 + 0.25 * fwidth(broad);
		float worn = smoothstep(0.62 - soft, 0.62 + soft, 0.8 * broad + 0.2 * mid);        // clean-edged areas, not a blur
		float fresh = 1.0 - smoothstep(0.27 - soft, 0.27 + soft, 0.8 * broad + 0.2 * mid);
		relief = near * (kind == 3 ? 0.40 : 0.18);
		if (kind == 3) {
			tone *= 1.0 + 0.10 * worn - 0.13 * fresh + 0.16 * (mid - 0.5);
		} else {
			tone *= 1.0 + 0.16 * worn - 0.13 * fresh + 0.08 * (mid - 0.5);
			rough -= 0.10 * fresh;
			float line = 0.0;
			if (kind == 2) {                                  // slabs of 5 m with a dark joint
				vec2 j = abs(fract(q / 5.0) - 0.5) * 5.0;
				float d = 2.5 - max(j.x, j.y);
				line = (1.0 - smoothstep(0.012, 0.024 + px, d)) * clamp(0.10 / px, 0.0, 1.0);
				tone *= 0.96 + 0.08 * hash(floor(q / 5.0));
			} else {
				line = crack(mid, 0.5, 0.016, px) * smoothstep(0.86, 0.90, broad)      /* only in the oldest parts */;
			}
			float width = UV2.x + UV2.y;                      // metres to the left and right edge; 0 = not given
			if (width > 1.0) {
				float lane = COLOR.a;
				float along = UV.y * lap_length;
				float edge = min(UV2.x, UV2.y);
				// Square repairs: at most one per side and 17 m of road.
				vec2 cell = vec2(UV.x > 0.0 ? 1.0 : 0.0, floor(along / 17.0));
				float pick = hash(cell + 40.0);
				if (kind == 1 && pick < 0.22 && lane > 0.0) {
					vec2 half_size = vec2(0.7 + 3.0 * pick, 1.4 + 4.5 * hash(cell + 90.0));
					vec2 at = vec2(abs(UV.x) - (0.25 * width + 0.6 * (hash(cell + 7.0) - 0.5)), fract(along / 17.0) * 17.0 - 8.5);
					vec2 out_by = abs(at) - half_size;
					float d = max(out_by.x, out_by.y);
					float aa = max(px, 0.01);
					float inside = 1.0 - smoothstep(-aa, aa, d);
					tone *= 1.0 - 0.20 * inside * lane;
					rough -= 0.06 * inside * lane;
					line = mix(line, 0.0, inside * lane);
					line = max(line, lane * (1.0 - smoothstep(0.02, 0.02 + aa, abs(d))) * clamp(0.08 / px, 0.0, 1.0));
				}
				// The laying joint down the middle, and wheel tracks each side of it.
				line = max(line, 0.7 * lane * (1.0 - smoothstep(0.012, 0.02 + px, abs(UV.x + 0.03))) * clamp(0.06 / px, 0.0, 1.0));
				float track = abs(abs(abs(UV.x) - 0.25 * width) - 0.78);
				tone *= 1.0 - track_strength * lane * (1.0 - smoothstep(0.12, 0.42, track + 0.15 * (mid - 0.5)));
				// Dust and grit gather at the edge.
				float dust = lane * (1.0 - smoothstep(0.0, 0.12 + 0.5 * px, edge - 0.10 - 0.45 * mid));
				base = mix(base, base * vec3(1.32, 1.24, 1.08), dust);
				rough = mix(rough, 1.0, dust);
			}
			tone *= 1.0 - 0.42 * line;
			rough -= 0.25 * line;
		}
	}
	base *= tone;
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
	ROUGHNESS = clamp(mix(rough, 0.22, film * film), 0.0, 1.0);
	ROUGHNESS = mix(ROUGHNESS, 0.04, pool);
	SPECULAR = mix(specular_level, 0.5, min(film, 1.0));
	if (relief > 0.0) {                                   // the light catches the stones; water fills the gaps between them
		vec2 lean = (stone.rg - 0.5) * relief * (1.0 - 0.7 * min(film, 1.0)) * (1.0 - pool);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(lean.x, 0.0, lean.y, 0.0)).xyz);
	}
}
