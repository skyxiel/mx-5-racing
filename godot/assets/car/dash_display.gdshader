shader_type spatial;
render_mode unshaded, cull_disabled;
// Background of the cockpit display: dark screen, segmented rev bar along the
// top, thin frame. Gear, speed and rpm text are Label3D nodes in front of it.

uniform float revs = 0.0;        // engine speed / rev limit [-]
uniform float aspect = 2.9;

const float SEGMENTS = 20.0;

void fragment() {
	vec3 c = mix(vec3(0.010, 0.014, 0.020), vec3(0.022, 0.030, 0.042), UV.y);
	vec2 b = vec2((UV.x - 0.03) / 0.94, (UV.y - 0.07) / 0.17);
	if (b.x > 0.0 && b.x < 1.0 && b.y > 0.0 && b.y < 1.0) {
		float s = b.x * SEGMENTS;
		float at = (floor(s) + 0.5) / SEGMENTS;
		if (fract(s) > 0.10 && fract(s) < 0.90) {
			vec3 lit = at < 0.70 ? vec3(0.05, 0.75, 0.25) : (at < 0.88 ? vec3(0.95, 0.62, 0.03) : vec3(0.95, 0.06, 0.04));
			c = at <= revs ? lit : lit * 0.07 + vec3(0.012);
			// Shift cue: the whole bar blinks at the limiter.
			if (revs > 0.97 && fract(TIME * 8.0) > 0.5) {
				c = vec3(0.10, 0.35, 1.0);
			}
		}
	}
	vec2 e = min(UV, 1.0 - UV) * vec2(aspect, 1.0);
	if (min(e.x, e.y) < 0.018) {
		c = vec3(0.09, 0.10, 0.12);
	}
	ALBEDO = c;
}
