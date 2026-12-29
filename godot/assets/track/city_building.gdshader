// Fronts of the street circuits' buildings (CityBuildings.cs). A wall is one flat face: windows, shop fronts, balconies and floor lines are
// drawn here, so a whole street costs a few hundred triangles. UV = bays along the wall and floors up it (whole numbers fit the wall),
// UV2 = look and a number 0..1 of the building's own, COLOR.a = its floors / 64.
// Looks: 0 stone, 1 brick, 2 glass, 3 seaside flats, 4 concrete office, 5 shed, 6 plain, 7 warning light, 8 slate top floor, 9 lit sign.
shader_type spatial;

global uniform float night;
global uniform float wetness;

varying flat vec2 look;

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(65536)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

float span(float x, float a, float b, float w) {       // 1 between a and b, with an edge w wide
	return smoothstep(a - w, a + w, x) - smoothstep(b - w, b + w, x);
}

float pane(vec2 f, vec4 r, vec2 w) {
	return span(f.x, r.x, r.y, w.x) * span(f.y, r.z, r.w, w.y);
}

void vertex() {
	look = UV2;
}

void fragment() {
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	int m = int(look.x + 0.5);
	float rough = 0.9, spec = 0.2;
	vec3 glow = vec3(0.0);
	vec2 f = fract(UV), id = floor(UV) + floor(look.y * 977.0);
	vec2 w = max(fwidth(UV) * 0.75, vec2(0.004));
	float floors = COLOR.a * 64.0;
	float far = clamp(max(w.x, w.y) * 2.2 - 0.5, 0.0, 1.0);          // too small to draw: the mean of the pattern instead
	if (m == 7) {
		glow = c * (0.6 + 0.4 * step(0.5, fract(TIME * 0.45 + look.y))) * 4.0 * night;
	} else if (m == 9) {
		glow = c * (0.25 + 2.2 * night);
	} else if (m != 6) {
		float level = floor(UV.y);
		vec4 r = vec4(0.27, 0.73, 0.18, 0.80);
		float share = 0.36;
		if (m == 1) {
			r = vec4(0.30, 0.70, 0.22, 0.74);
		} else if (m == 2) {
			r = vec4(0.04, 0.96, 0.10, 0.94);
			share = 0.42;
		} else if (m == 3) {
			r = vec4(0.14, 0.86, 0.10, 0.76);
			share = 0.46;
		} else if (m == 4) {
			r = vec4(0.05, 0.95, 0.30, 0.80);
			share = 0.34;
		} else if (m == 5) {
			r = vec4(0.18, 0.82, 0.62, 0.84);
			share = 0.12;
		} else if (m == 8) {
			r = vec4(0.32, 0.68, 0.25, 0.85);
			share = 0.30;
		}
		bool shop = abs(level) < 0.5 && (m == 0 || m == 1 || m == 3);
		if (shop) {
			r = vec4(0.07, 0.93, 0.06, 0.70);
			share = 0.62;
		}
		float win = pane(f, r, w);             // on a slope the front goes on below its street door, with windows
		float area = (r.y - r.x) * (r.w - r.z);
		win = mix(win, area, far);
		vec3 wall = c;
		if (m == 0 || m == 1) {                                  // pale surround, a band at every floor, a deeper one over the shops
			float frame = pane(f, r + vec4(-0.06, 0.06, -0.05, 0.07), w) * (1.0 - far);
			wall = mix(wall, vec3(0.72, 0.69, 0.62), (m == 1 ? 0.85 : 0.35) * frame * float(!shop));
			wall *= 1.0 - 0.18 * span(f.y, -0.1, 0.06, w.y) * (1.0 - far);
		} else if (m == 3) {                                     // balconies: a pale slab with a shadow under it, and a rail
			float slab = span(f.y, -0.1, 0.09, w.y) * step(0.5, abs(level)) * (1.0 - far);
			wall = mix(wall, vec3(0.80, 0.79, 0.75), slab);
			wall *= 1.0 - 0.35 * span(f.y, 0.90, 1.1, w.y) * (1.0 - far);
		} else if (m == 5) {
			wall *= 1.0 - 0.14 * step(0.5, fract(UV.x * 9.0)) * (1.0 - clamp(w.x * 12.0, 0.0, 1.0));
		}
		if (shop) {                                              // the board over the shop
			float pick = hash(vec2(floor(UV.x / 2.0) + look.y * 311.0, 5.0));
			vec3 board = pick < 0.25 ? vec3(0.03, 0.10, 0.07) : pick < 0.5 ? vec3(0.16, 0.02, 0.03) : pick < 0.75 ? vec3(0.02, 0.04, 0.12) : vec3(0.05, 0.05, 0.05);
			wall = mix(wall, board, span(f.y, 0.74, 0.92, w.y) * (1.0 - far));
		}
		float own = hash(id + 3.0);
		vec3 glass = mix(vec3(0.030, 0.050, 0.070), vec3(0.075, 0.115, 0.145), own);
		if (m == 2) {
			glass *= 1.5;
		}
		float lit = step(hash(id), share);
		vec3 lamp = own < 0.70 ? vec3(1.0, 0.70, 0.36) : own < 0.90 ? vec3(0.95, 0.88, 0.72) : vec3(0.60, 0.80, 1.0);
		lit = mix(lit, share, far);
		glow = lamp * win * lit * (shop ? 1.5 : 0.85) * (0.55 + 0.45 * own) * night;
		c = mix(wall, glass, win);
		rough = mix(rough, 0.18, win * (1.0 - far));
		spec = mix(spec, 0.6, win);
		glow += c * 0.10 * night * (1.0 - smoothstep(0.0, 4.0, UV.y)) * step(-1.0, UV.y);     // the street's own light on the lower floors
	}
	ALBEDO = c * (1.0 - 0.15 * wetness);
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = glow;
}
