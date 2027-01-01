// The driving line (ADR-180): one strip of fixed size that is laid over the road ahead of the car. Where each of its rows lies and
// what colour it has comes in every frame, so the whole line is one small mesh whatever the length of the track.
// UV: x = -1 left edge .. 1 right edge, y = row number.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

const int ROWS = 160;                    // DrivingLine.Rows
uniform vec4 at[ROWS];                   // xyz = middle of the line, from the node; w = metres along the lap
uniform vec4 look[ROWS];                 // xy = half the width, sideways on the ground; z = pedals, -1 brake .. 1 throttle; w = strength
uniform vec3 go : source_color = vec3(0.10, 0.78, 0.30);
uniform vec3 lift : source_color = vec3(1.0, 0.72, 0.10);
uniform vec3 stop : source_color = vec3(0.95, 0.13, 0.10);
uniform float gap = 4.0;                 // metres from one arrow to the next
uniform float depth_pull = 0.003;        // as in world_surface.gdshader: keeps it off the road far away

varying vec3 tone;
varying float strength;
varying float along;

void vertex() {
	int k = int(UV.y + 0.5);
	vec4 p = at[k];
	vec4 l = look[k];
	VERTEX = p.xyz + vec3(l.x, 0.0, l.y) * UV.x;
	along = p.w;
	tone = l.z < 0.0 ? mix(lift, stop, smoothstep(0.0, 0.45, -l.z)) : mix(lift, go, smoothstep(0.2, 0.8, l.z));
	strength = l.w;
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(v * (1.0 - depth_pull), 1.0);
}

void fragment() {
	// Arrows that point the way to go; far away they run together into a plain line.
	float s = along - 0.7 * (1.0 - abs(UV.x));
	float px = fwidth(s) / gap;
	float f = abs(fract(s / gap) - 0.5) * 2.0;             // 1 in the gap, 0 in the middle of an arrow
	float arrow = 1.0 - smoothstep(0.62 - px, 0.62 + px + 0.02, f);
	arrow = mix(arrow, 0.65, smoothstep(0.25, 0.7, px));
	float edge = fwidth(UV.x);
	arrow *= 1.0 - smoothstep(1.0 - edge, 1.0, abs(UV.x));
	ALBEDO = tone;
	ALPHA = arrow * strength;
}
