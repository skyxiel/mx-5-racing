class_name FlagLook
extends RefCounted
## The race flags as pictures and words (ADR-071): one pattern for the screen and for the cloth in the marshals' hands.
## Colours and meanings follow the FIA International Sporting Code, Appendix H. The numbers are RaceFlag in sim/Race/RaceField.Rules.cs.

enum {NONE, GREEN, YELLOW, DOUBLE_YELLOW, WHITE, BLUE, SLIPPERY, BLACK_WHITE, RED, CHEQUERED}

## [title, what it means for the driver]
const WORDS := {
	GREEN: ["Green flag", "Track clear"],
	YELLOW: ["Yellow flag", "Car stopped beside the road ahead"],
	DOUBLE_YELLOW: ["Double yellow", "Car stopped on the road: be ready to stop"],
	WHITE: ["White flag", "Slow car ahead"],
	BLUE: ["Blue flag", "Let the faster car past"],
	SLIPPERY: ["Slippery road", "Less grip than before"],
	BLACK_WHITE: ["Black and white flag", "Last warning: penalties from now on"],
	RED: ["Red flag", "Race stopped: slow down, new start from the grid"],
	CHEQUERED: ["Chequered flag", "Race over"],
}

## p: 0..1 across the cloth from the pole, 0..1 down.
const PATTERN := "
uniform int kind = 1;
vec3 cloth(vec2 p) {
	if (kind == 1) return vec3(0.05, 0.60, 0.22);
	if (kind == 2 || kind == 3) return vec3(0.98, 0.80, 0.05);
	if (kind == 4) return vec3(0.95);
	if (kind == 5) return vec3(0.10, 0.40, 0.90);
	if (kind == 6) return int(floor(p.x * 7.0)) % 2 == 0 ? vec3(0.98, 0.80, 0.05) : vec3(0.85, 0.08, 0.08);
	if (kind == 7) return p.x + p.y < 1.0 ? vec3(0.03) : vec3(0.95);
	if (kind == 8) return vec3(0.85, 0.06, 0.06);
	return (int(floor(p.x * 6.0)) + int(floor(p.y * 4.0))) % 2 == 0 ? vec3(0.03) : vec3(0.95);
}
"
const SCREEN := "shader_type canvas_item;" + PATTERN + "
void fragment() {
	float a = UV.x * 7.0 - TIME * 6.0;
	float y = (UV.y - 0.12 - 0.08 * sin(a) * UV.x) / 0.76;
	COLOR = vec4(cloth(vec2(UV.x, clamp(y, 0.0, 0.999))) * (0.88 + 0.12 * cos(a)), step(0.0, y) * step(y, 1.0));
}
"
const WORLD := "shader_type spatial;
render_mode cull_disabled;" + PATTERN + "
void vertex() {
	VERTEX.z += 0.16 * sin(UV.x * 6.0 - TIME * 8.0) * UV.x;
	VERTEX.y += 0.05 * sin(UV.x * 5.0 - TIME * 7.0) * UV.x;
}
void fragment() {
	ALBEDO = pow(cloth(clamp(UV, 0.0, 0.999)), vec3(2.2));
	ROUGHNESS = 0.9;
}
"

static var _shaders := {}


static func material(code: String, kind: int) -> ShaderMaterial:
	if not _shaders.has(code):
		var s := Shader.new()
		s.code = code
		_shaders[code] = s
	var m := ShaderMaterial.new()
	m.shader = _shaders[code]
	m.set_shader_parameter("kind", kind)
	return m
