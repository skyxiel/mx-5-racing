class_name CarDesign
extends RefCounted
## A player's own design for a car: up to 16 shapes, texts and numbers laid over the paint, one on top of the other
## (ADR-099). Kept with the car's colours as plain data; livery.gdshader draws it. It does not depend on the car's model:
## places are metres in the car's own frame, so any body drawn with that shader can wear any design.
##   {shape, zone, a, b, w, h, turn, color, text}
##   a, b   the middle. Sides: ahead of the car's middle, and height. Top: ahead, and to the right. Nose and tail: to the
##          reader's right, and height [m]
##   w, h   size [m]; the width of a text follows from its height
##   turn   anticlockwise [deg]

const MOST := 16
const SHAPES := [["text", "Text or number"], ["stripe", "Stripe"], ["slant", "Slanted stripe"], ["circle", "Circle"], ["ring", "Ring"], ["triangle", "Triangle"],
	["arrow", "Arrow"], ["star", "Star"], ["chequers", "Chequers"], ["wedge", "Wedge"]]       ## the order is the shader's
const ZONES := [["sides", "Both sides"], ["left", "Left side"], ["right", "Right side"], ["top", "Top"], ["top_both", "Top, left and right"], ["nose", "Nose"], ["tail", "Tail"]]
const LIMITS := {"sides": [Vector2(-2.1, 2.1), Vector2(0.1, 1.3)], "top": [Vector2(-2.1, 2.1), Vector2(-0.95, 0.95)], "nose": [Vector2(-0.95, 0.95), Vector2(0.1, 1.3)]}
const SIZE := Vector2(0.03, 4.2)
const LIGHT := "#f2f2f0"
const DARK := "#0b0c0e"


static func _index(list: Array, id: Variant) -> int:
	for i in list.size():
		if list[i][0] == id:
			return i
	return -1


## Range of a and of b in a zone.
static func limits(zone: String) -> Array:
	return LIMITS.get({"left": "sides", "right": "sides", "top_both": "top", "tail": "nose"}.get(zone, zone), LIMITS.sides)


## Layers out of a file or a screen, with everything in range and of one type. What makes no sense is left out.
static func clean(layers: Variant) -> Array:
	var out: Array = []
	if not layers is Array:
		return out
	for l: Variant in layers:
		if not l is Dictionary or _index(SHAPES, l.get("shape")) < 0 or _index(ZONES, l.get("zone")) < 0 or out.size() >= MOST:
			continue
		var lim := limits(l.zone)
		var text := DecalText.clean(String(l.get("text", "")))
		var h := _between(_number(l.get("h"), 0.3), SIZE.x, 2.0)
		var c := String(l.get("color", ""))
		out.append({"shape": String(l.shape), "zone": String(l.zone), "a": _between(_number(l.get("a"), 0.0), lim[0].x, lim[0].y), "b": _between(_number(l.get("b"), 0.5), lim[1].x, lim[1].y),
			"w": _between(_number(l.get("w"), 0.3), SIZE.x, SIZE.y), "h": h, "turn": snappedf(wrapf(_number(l.get("turn"), 0.0), -180.0, 180.0), 0.001),
			"color": c if Color.html_is_valid(c) else LIGHT, "text": text})
	return out


static func _number(v: Variant, other: float) -> float:
	return float(v) if (v is float or v is int) and is_finite(float(v)) else other


## Rounded to a millimetre, so that a design read from the file equals the one that was saved.
static func _between(v: float, low: float, high: float) -> float:
	return snappedf(clampf(v, low, high), 0.001)


static func width(l: Dictionary) -> float:
	return minf(float(l.h) * DecalText.aspect(l.text), SIZE.y) if l.shape == "text" else float(l.w)


## Gives a paint material the design. Texts are put into the shared picture on the way.
static func show_on(m: ShaderMaterial, layers: Array) -> void:
	m.set_shader_parameter(&"layer_count", layers.size())
	if layers.is_empty():
		return
	for l: Dictionary in layers:             # all first: a new text can make the picture larger, which moves the shares
		if l.shape == "text":
			DecalText.rect(l.text)
	var place := PackedVector4Array()
	var form := PackedVector4Array()
	var color: Array[Color] = []
	var text := PackedVector4Array()
	for i in MOST:
		var l: Dictionary = layers[i] if i < layers.size() else {}
		if l.is_empty() or (l.shape == "text" and l.text == ""):
			place.append(Vector4(99, 99, 0.001, 0.001))
			form.append(Vector4(1, 0, 1, 0))
			color.append(Color.WHITE)
			text.append(Vector4.ZERO)
			continue
		var r := DecalText.rect(l.text) if l.shape == "text" else Rect2()
		place.append(Vector4(l.a, l.b, width(l) * 0.5, float(l.h) * 0.5))
		form.append(Vector4(_index(SHAPES, l.shape), _index(ZONES, l.zone), cos(deg_to_rad(l.turn)), sin(deg_to_rad(l.turn))))
		color.append(Color(l.color))
		text.append(Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
	m.set_shader_parameter(&"layer_place", place)
	m.set_shader_parameter(&"layer_form", form)
	m.set_shader_parameter(&"layer_color", PackedColorArray(color))
	m.set_shader_parameter(&"layer_text", text)
	m.set_shader_parameter(&"text_picture", DecalText.texture)


## A new layer of a shape, somewhere sensible, in a colour that shows on the paint.
static func fresh(shape: String, paint: Color) -> Dictionary:
	var l := {"shape": shape, "zone": "sides", "a": 0.0, "b": 0.52, "w": 0.35, "h": 0.35, "turn": 0.0, "color": DARK if paint.get_luminance() > 0.35 else LIGHT, "text": ""}
	match shape:
		"text": l.merge({"text": "42", "h": 0.26}, true)
		"stripe", "slant", "wedge", "chequers": l.merge({"w": 1.6, "h": 0.12}, true)
	return clean([l])[0]


## Ready-made beginnings, all our own: [title, layers].
static func starters() -> Array:
	var twin := []
	for b: float in [-0.16, 0.16]:
		twin.append({"shape": "stripe", "zone": "top", "a": 0.0, "b": b, "w": 4.2, "h": 0.18, "turn": 90.0, "color": LIGHT})
	return [
		["Empty", []],
		["Twin stripes", twin + [{"shape": "circle", "zone": "sides", "a": 0.0, "b": 0.52, "w": 0.42, "h": 0.42, "color": LIGHT}, {"shape": "text", "zone": "sides", "a": 0.0, "b": 0.52, "h": 0.24, "text": "7", "color": DARK}]],
		["Night runner", [{"shape": "wedge", "zone": "sides", "a": 0.2, "b": 0.36, "w": 3.4, "h": 0.16, "turn": 180.0, "color": "#c4500a"}, {"shape": "wedge", "zone": "sides", "a": 0.4, "b": 0.50, "w": 2.6, "h": 0.06, "turn": 180.0, "color": "#4f8fc0"},
			{"shape": "text", "zone": "sides", "a": 0.0, "b": 0.60, "h": 0.10, "text": "TARNBECK", "color": LIGHT}, {"shape": "text", "zone": "top", "a": 1.15, "b": 0.0, "h": 0.12, "turn": 180.0, "text": "TARNBECK", "color": LIGHT}]],
		["Chequered", [{"shape": "chequers", "zone": "sides", "a": 0.0, "b": 0.30, "w": 3.0, "h": 0.14, "color": LIGHT}, {"shape": "text", "zone": "sides", "a": 0.0, "b": 0.56, "h": 0.24, "text": "42", "color": LIGHT},
			{"shape": "text", "zone": "sides", "a": -1.55, "b": 0.66, "h": 0.05, "text": "PIPKIN", "color": LIGHT}]],
	].map(func(s: Array) -> Array: return [s[0], clean(s[1])])
