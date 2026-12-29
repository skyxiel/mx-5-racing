class_name DecalText
extends RefCounted
## The words and numbers of all player designs in one small picture (one byte per pixel), shared by every car.
## livery.gdshader reads them from it. Made without a viewport, so it also works in tests without a screen.

const FONT := "res://godot/ui/fonts/barlow-semi-condensed-latin-600-normal.woff2"
const ROW := 128                         ## height of a line [px]
const PX := 150                          ## font size; the capitals are about 105 px high
const WIDTH := 1024
const GAP := 8
const MOST_ROWS := 24

static var texture: ImageTexture
static var _img: Image
static var _where := {}                  ## text -> Rect2i
static var _at := Vector2i.ZERO


## Where a text is in the picture, as shares of it (x, y, w, h). An empty or unknown text has no size.
static func rect(text: String) -> Rect2:
	var t := clean(text)
	if t == "":
		return Rect2()
	if not _where.has(t):
		_add(t)
	return Rect2(Vector2((_where[t] as Rect2i).position) / Vector2(_img.get_size()), Vector2((_where[t] as Rect2i).size) / Vector2(_img.get_size()))


## Width of a text for a height of 1.
static func aspect(text: String) -> float:
	if clean(text) == "":
		return 1.0
	rect(text)
	var s: Vector2i = (_where[clean(text)] as Rect2i).size
	return float(s.x) / s.y


static func clean(text: String) -> String:
	return text.strip_edges().to_upper().left(16)


static func _add(t: String) -> void:
	var line := _line(t)
	if _img == null:
		_img = Image.create(WIDTH, ROW * 4, true, Image.FORMAT_L8)
	if _at.x + line.get_width() > WIDTH:
		_at = Vector2i(0, _at.y + ROW)
	if _at.y + ROW > _img.get_height():
		if _img.get_height() >= ROW * MOST_ROWS:        # full of texts tried out and dropped: begin again, cars ask anew
			_where.clear()
			_at = Vector2i.ZERO
			_img = Image.create(WIDTH, ROW * 4, true, Image.FORMAT_L8)
		else:
			var more := Image.create(WIDTH, _img.get_height() + ROW * 4, true, Image.FORMAT_L8)
			more.blit_rect(_img, Rect2i(Vector2i.ZERO, _img.get_size()), Vector2i.ZERO)
			_img = more
	_img.blit_rect(line, Rect2i(Vector2i.ZERO, line.get_size()), _at)
	_where[t] = Rect2i(_at, line.get_size())
	_at.x += line.get_width() + GAP
	_img.generate_mipmaps()
	if texture == null:
		texture = ImageTexture.create_from_image(_img)
	else:
		texture.set_image(_img)


## One text, cut to its edges, at most as wide as the picture.
static func _line(t: String) -> Image:
	var f := load(FONT) as FontFile
	var size := Vector2i(PX, 0)
	var out := Image.create(WIDTH * 2, ROW * 2, false, Image.FORMAT_L8)
	var x := 8.0
	var used := Rect2i()
	for c in t:
		var g := f.get_glyph_index(PX, c.unicode_at(0), 0)
		f.render_glyph(0, size, g)
		var page := f.get_glyph_texture_idx(0, size, g)
		if page >= 0:
			var src := f.get_texture_image(0, size, page)
			var uv := f.get_glyph_uv_rect(0, size, g)
			var cut := src.get_region(Rect2i(uv.position, uv.size))
			var o := f.get_glyph_offset(0, size, g)
			for py in cut.get_height():
				for px in cut.get_width():
					var a := cut.get_pixel(px, py).a
					if a > 0.0:
						var at := Vector2i(roundi(x + o.x) + px, 170 + roundi(o.y) + py)
						if Rect2i(Vector2i.ZERO, out.get_size()).has_point(at):
							out.set_pixelv(at, Color(a, a, a))
							used = Rect2i(at, Vector2i.ONE) if used.size == Vector2i.ZERO else used.expand(at).expand(at + Vector2i.ONE)
		x += f.get_glyph_advance(0, PX, g).x
	if used.size == Vector2i.ZERO:
		used = Rect2i(0, 0, 32, ROW)
	var cut_out := out.get_region(used)
	var w := mini(roundi(float(used.size.x) * (ROW - 4) / used.size.y), WIDTH - 4)
	cut_out.resize(w, ROW - 4, Image.INTERPOLATE_LANCZOS)
	return cut_out
