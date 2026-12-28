// Buildings and yard items (BuildingKit): vertex colour (sRGB), and a material code in UV2.y:
// 0 plain, 1 ribbed cladding, 2 brick, 3 dark glass, 4 glass lit after dark, 5 lamp, 6 roller door, 7 reflector.
// UV = metres along and up the face, so the ribs and courses keep their size on every building.
shader_type spatial;

global uniform float night;
global uniform float wetness;

varying flat float code;

float line(float x, float every, float width) {      // 1 on a thin line every so many metres, gone when too far to see
	float d = abs(fract(x / every + 0.5) - 0.5) * every;
	float w = fwidth(x);
	return smoothstep(width + w, width, d) * clamp(1.6 - w / (every * 0.35), 0.0, 1.0);
}

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p) + ivec2(65536)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

void vertex() {
	code = UV2.y;
}

void fragment() {
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float rough = 0.85, spec = 0.25;
	vec3 glow = vec3(0.0);
	int m = int(code + 0.5);
	if (m == 1) {
		c *= 1.0 - 0.30 * line(UV.x, 0.5, 0.035);
		rough = 0.6;
	} else if (m == 2) {
		float row = floor(UV.y / 0.15);
		float fade = clamp(1.6 - fwidth(UV.y) / 0.05, 0.0, 1.0);
		c *= 1.0 + fade * 0.22 * (hash(vec2(floor(UV.x / 0.45 + 0.5 * mod(row, 2.0)), row)) - 0.5);
		c = mix(c, vec3(0.42, 0.40, 0.37), 0.55 * max(line(UV.y, 0.15, 0.010), line(UV.x + 0.225 * mod(row, 2.0), 0.45, 0.010)));
	} else if (m == 3 || m == 4) {
		rough = 0.12;
		spec = 0.7;
		if (m == 4) {
			glow = vec3(1.0, 0.76, 0.45) * 1.3 * night;
		}
	} else if (m == 5) {
		glow = vec3(1.0, 0.86, 0.62) * 5.0 * night;
	} else if (m == 6) {
		c *= 1.0 - 0.35 * line(UV.y, 0.32, 0.03);
		rough = 0.55;
	} else if (m == 7) {
		float d = length(VERTEX);
		glow = c * 2.2 * night * smoothstep(110.0, 15.0, d);   // as if caught by the headlights
	}
	ALBEDO = c * (1.0 - 0.20 * wetness * float(m < 3));
	ROUGHNESS = mix(rough, 0.35, wetness * 0.6);
	SPECULAR = spec;
	EMISSION = glow;
}
