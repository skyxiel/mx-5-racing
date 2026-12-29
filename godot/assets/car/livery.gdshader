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

// The player's own design (CarDesign): shapes and texts laid over the paint, worked out per pixel, so they stay sharp and
// need no picture except the shared one with the letters.
const int MOST = 16;
uniform int layer_count = 0;
uniform vec4 layer_place[MOST];                  // middle (2), half size (2) [m]
uniform vec4 layer_form[MOST];                   // shape, zone, cosine and sine of the turn
uniform vec4 layer_color[MOST] : source_color;
uniform vec4 layer_text[MOST];                   // where the text is in the picture
uniform sampler2D text_picture : filter_linear_mipmap, repeat_disable, hint_default_black;
instance uniform float design_on = 1.0;          // 0 on parts that are not where the car's own coordinates say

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

float star(vec2 p) {
	const vec2 k1 = vec2(0.809017, -0.587785);
	const vec2 k2 = vec2(-0.809017, -0.587785);
	p.x = abs(p.x);
	p -= 2.0 * max(dot(k1, p), 0.0) * k1;
	p -= 2.0 * max(dot(k2, p), 0.0) * k2;
	p.x = abs(p.x);
	p.y -= 1.0;
	vec2 ba = 0.45 * vec2(-k1.y, k1.x) - vec2(0.0, 1.0);
	float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, 1.0);
	return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
}

// How much of layer i covers this point, 0..1. px: size of a pixel on the car [m]; n: outwards.
float layer(int i, float px, vec3 n) {
	vec4 at = layer_place[i];
	vec4 form = layer_form[i];
	int zone = int(form.y + 0.5);
	vec2 p;
	bool back = false;                           // read from the other side: the letters turn round, the place does not
	if (zone <= 2) {                             // both sides, left, right: x to the nose, y up
		if (abs(n.x) < 0.30 || (zone == 1 && obj.x > 0.0) || (zone == 2 && obj.x < 0.0)) return 0.0;
		p = vec2(-obj.z - at.x, obj.y - at.y);
		back = obj.x < 0.0;
	} else if (zone <= 4) {                      // top, or top on both sides: x to the right, y to the nose
		if (n.y < 0.15) return 0.0;
		back = zone == 4 && obj.x < 0.0;
		p = vec2((back ? -obj.x : obj.x) - at.y, -obj.z - at.x);
	} else {                                     // nose, tail
		if (zone == 5 ? n.z > -0.30 : n.z < 0.30) return 0.0;
		p = vec2(zone == 5 ? -obj.x : obj.x, obj.y) - at.xy;
	}
	vec2 q = vec2(form.z * p.x + form.w * p.y, -form.w * p.x + form.z * p.y);
	vec2 h = at.zw;
	if (abs(q.x) > h.x + px || abs(q.y) > h.y + px) return 0.0;
	int shape = int(form.x + 0.5);
	if (shape == 0) {                            // text
		vec4 r = layer_text[i];
		if (back) q.x = -q.x;
		vec2 uv = r.xy + r.zw * vec2(0.5 + 0.5 * q.x / h.x, 0.5 - 0.5 * q.y / h.y);
		if (abs(q.x) > h.x || abs(q.y) > h.y) return 0.0;
		float texels = r.w * float(textureSize(text_picture, 0).y) / (2.0 * h.y) * px;
		float a = textureLod(text_picture, uv, max(log2(texels), 0.0)).r;
		float soft = clamp(texels * 0.5, 0.12, 0.5);
		return smoothstep(0.5 - soft, 0.5 + soft, a);
	}
	float least = min(h.x, h.y);
	float d = max(abs(q.x) - h.x, abs(q.y) - h.y);                          // 1 stripe
	if (shape == 2) {                            // slanted stripe
		float lean = min(h.y, h.x * 0.9);
		d = max(abs(q.x - q.y / h.y * lean * 0.5) - (h.x - lean * 0.5), d);
	} else if (shape == 3) {                     // circle
		d = (length(q / h) - 1.0) * least;
	} else if (shape == 4) {                     // ring
		d = (abs(length(q / h) - 0.86) - 0.14) * least;
	} else if (shape == 5) {                     // triangle, points up
		d = max(d, (abs(q.x) / h.x - 0.5 + 0.5 * q.y / h.y) * least);
	} else if (shape == 6) {                     // arrow, points to the right
		d = max(d, abs(q.x + h.x * (abs(q.y) / h.y - 0.5)) - h.x * 0.5);
	} else if (shape == 7) {                     // star
		d = star(q / h) * least;
	} else if (shape == 8) {                     // chequers, two rows and more
		vec2 cell = floor(q / (h.y * 0.5));
		if (mod(cell.x + cell.y, 2.0) > 0.5) return 0.0;
	} else if (shape == 9) {                     // wedge, runs out to the right
		d = max(d, (abs(q.y) / h.y - 0.5 + 0.5 * q.x / h.x) * h.y);
	}
	return 1.0 - smoothstep(-px * 0.5, px * 0.5, d);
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
	bool raw = bare_metal;
	if (layer_count > 0 && design_on > 0.5) {
		float px = max(length(fwidth(obj)) * 0.6, 1e-5);
		vec3 out_n = FRONT_FACING ? onrm : -onrm;      // some panels are built facing inwards
		for (int i = 0; i < layer_count; i++) {
			float a = layer(i, px, out_n);
			if (a > 0.0) {
				c = mix(c, layer_color[i].rgb, a);
				rough = mix(rough, 0.22, a);
				raw = raw && a < 0.5;
			}
		}
	}
	if (raw) {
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
	METALLIC = raw ? 0.7 : (lacquer ? metallic_paint : 0.0);
	ROUGHNESS = rough;
	SPECULAR = 0.6;
	CLEARCOAT = lacquer ? 1.0 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.04;
}
