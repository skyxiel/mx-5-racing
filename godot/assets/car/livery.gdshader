shader_type spatial;
render_mode cull_disabled;
// Our own livery for the procedural MX-5 body (no maker or sponsor marks):
// chosen base colour with race stripes, a rally scheme or nothing.
// Works in the body's object space (X right, Y up, -Z forward, metres).

uniform vec3 base_color : source_color = vec3(0.90, 0.91, 0.93);
uniform vec3 stripe_color : source_color = vec3(0.04, 0.28, 0.52);
uniform vec3 accent_color : source_color = vec3(0.95, 0.42, 0.04);

uniform bool bare_metal = false;   // unpainted aluminium (the Seven)
uniform bool closed_roof = false; // stripes run on over the roof
uniform bool side_band = true;     // colours along the flanks (not on the Seven)
uniform float metallic_paint = 0.35;   // share of metal flake in the paint
uniform int livery = 1;   // 0 plain, 1 race stripes, 2 rally

varying vec3 obj;
varying vec3 onrm;

// 1 inside a..b, with edges as soft as one pixel.
float inside(float v, float a, float b) {
	float w = fwidth(v) * 0.7 + 1e-5;
	return smoothstep(a - w, a + w, v) * (1.0 - smoothstep(b - w, b + w, v));
}

// The MX-5's race livery: matt black below a thin line, and a flash that starts behind each headlamp in blocks, runs over
// the wing crest and thins out along the door; a second one lies on the rear haunch.
vec4 flash(vec3 p) {
	float u = abs(p.x) - (p.y - 0.80);            // grows from the bonnet over the crest and down the flank
	float a = mix(0.675, 0.590, smoothstep(-1.80, -1.20, p.z));
	a = mix(a, 0.905, smoothstep(-1.15, 0.05, p.z));
	a = mix(a, 0.958, smoothstep(0.0, 0.72, p.z));
	float b = mix(0.900, 0.775, smoothstep(-1.80, -1.15, p.z));
	b = mix(b, 0.958, smoothstep(-1.10, 0.10, p.z));
	float front = inside(p.z, -1.90, 0.70) * step(0.50, p.y);
	float gaps = inside(p.z + 0.25 * abs(p.x), -1.375, -1.360) + inside(p.z + 0.25 * abs(p.x), -1.215, -1.202) + inside(p.z + 0.25 * abs(p.x), -1.075, -1.065);
	float white = front * inside(u, a, b) * (1.0 - clamp(gaps, 0.0, 1.0));
	float shade = front * inside(u, b + 0.010, b + 0.010 + 0.014 * smoothstep(0.70, -0.60, p.z));
	float ra = mix(0.800, 0.430, smoothstep(0.92, 1.62, p.z));
	float rb = mix(0.800, 0.690, smoothstep(0.92, 1.62, p.z));
	float rear = inside(p.z, 0.92, 1.74) * step(0.62, p.y);
	float cuts = inside(p.z, 1.500, 1.514) + inside(p.z, 1.610, 1.622);
	white = max(white, rear * inside(u, ra, rb) * (1.0 - clamp(cuts, 0.0, 1.0)));
	shade = max(shade, rear * inside(u, rb + 0.010, rb + 0.020));
	return vec4(vec3(0.0), 1.0) * shade + vec4(white, 0.0, 0.0, 0.0);
}

void vertex() {
	obj = VERTEX;
	onrm = NORMAL;
}

void fragment() {
	vec3 c = base_color;
	float ax = abs(obj.x);
	bool upper = abs(onrm.y) > 0.45 || (obj.z > 1.70 && obj.y > 0.59);     // runs on over the edge of the boot
	bool header = !closed_roof && obj.y > 1.05 && obj.z < 0.30;                          // not on the windscreen frame
	if (livery == 1 && !side_band && upper && !header && ax > 0.06 && ax < 0.16 && obj.y > 0.4) {
		c = stripe_color;
	}
	float rough = 0.22;
	if (side_band && livery == 1) {
		bool pale = dot(base_color, vec3(0.2126, 0.7152, 0.0722)) > 0.45;
		vec4 f = flash(obj);
		c = mix(c, vec3(0.02), f.a);
		c = mix(c, pale ? stripe_color : vec3(0.92), f.r);
		float edge = 0.245 + 0.075 * smoothstep(-1.75, -0.70, obj.z) + 0.05 * smoothstep(0.70, 1.75, obj.z);
		c = mix(c, pale ? stripe_color : vec3(0.92), inside(obj.y, edge + 0.010, edge + 0.018));
		// The lower body, and the frame of the windscreen with the mirrors, in matt black.
		if (obj.y < edge || (obj.y > 0.862 && obj.z < 0.30)) {
			c = vec3(0.022);
			rough = 0.55;
		}
	}
	if (livery == 2) {
		// Two slanted bands over the rear half of the flanks and the tail, blue ahead of orange.
		float slant = obj.z - 0.55 * (obj.y - 0.5);
		if (abs(onrm.y) < 0.75 || obj.z > 0.9) {
			if (slant > 0.36 && slant < 0.66) c = stripe_color;
			if (slant > 0.70 && slant < 0.86) c = accent_color;
		}
		// Matt black bonnet top, so the sun does not glare into the driver's eyes.
		if (abs(onrm.y) > 0.45 && obj.y > 0.55 && obj.z < -0.36 && obj.z > -1.78 && ax < 0.50 - 0.05 * (obj.z + 1.78)) {
			c = vec3(0.025);
			rough = 0.95;
		}
	}
	if (bare_metal) {
		rough = 0.38;
	}
	bool lacquer = rough < 0.3;
	if (lacquer) {
		// Metallic paint under clear lacquer: the colour deepens towards the edges of the car.
		float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		c *= mix(0.62, 1.06, facing);
		rough = 0.36;
	}
	ALBEDO = c;
	METALLIC = bare_metal ? 0.7 : (lacquer ? metallic_paint : 0.0);
	ROUGHNESS = rough;
	SPECULAR = 0.6;
	CLEARCOAT = lacquer ? 1.0 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.04;
}
