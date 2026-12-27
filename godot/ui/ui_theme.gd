class_name Ui
extends RefCounted
## One look for every screen (menus, settings, garage, HUD): colours, font sizes,
## spacing, and small builders so the screens stay short. Our own plain style:
## no logos, no brand colours. Font: the system UI font (Segoe UI on Windows),
## falling back to Godot's built-in font.

const BG := Color(0.055, 0.065, 0.085, 0.965)
const PANEL := Color(0.11, 0.13, 0.16, 0.94)
const PANEL_LIGHT := Color(0.13, 0.15, 0.185, 0.98)
const BUTTON := Color(0.185, 0.21, 0.255)
const LINE := Color(0.26, 0.29, 0.34)
const TEXT := Color(0.92, 0.93, 0.95)
const DIM := Color(0.68, 0.72, 0.78)
const ACCENT := Color(0.18, 0.77, 0.71)      ## teal: focus, selection
const GOOD := Color(0.30, 0.82, 0.42)        ## faster, valid
const BAD := Color(0.93, 0.32, 0.30)         ## slower, invalid, errors
const WARN := Color(1.00, 0.68, 0.20)        ## estimates, cautions
const BEST := Color(0.70, 0.45, 1.00)        ## overall best (sector/lap)
const PAD := 16
const SEP := 10

static var _theme: Theme


## The shared Theme (built once).
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Segoe UI", "Arial", "Sans-Serif"])
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	t.default_font = f
	t.default_font_size = 20
	for c: String in ["Label", "Button", "CheckBox", "CheckButton", "OptionButton", "LineEdit", "ItemList", "Tree", "TabContainer", "PopupMenu", "SpinBox"]:
		t.set_color("font_color", c, TEXT)
	t.set_color("font_color", "TabContainer", DIM)
	t.set_color("font_selected_color", "TabContainer", TEXT)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	t.set_color("font_disabled_color", "Button", Color(DIM, 0.5))
	t.set_color("font_hover_color", "Button", TEXT)
	t.set_color("font_focus_color", "Button", TEXT)
	t.set_color("font_pressed_color", "Button", TEXT)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 6, 14))
	t.set_stylebox("panel", "Panel", box(PANEL, 6, 0))
	var btn := box(BUTTON, 6, 14)
	btn.content_margin_top = 8
	btn.content_margin_bottom = 8
	var hov := box(BUTTON.lightened(0.1), 6, 14, ACCENT.darkened(0.3))
	hov.content_margin_top = 8
	hov.content_margin_bottom = 8
	var foc := box(Color(ACCENT, 0.10), 6, 14, ACCENT, 2)
	var prs := box(ACCENT.darkened(0.45), 6, 14, ACCENT)
	prs.content_margin_top = 8
	prs.content_margin_bottom = 8
	var dis := box(Color(BUTTON, 0.35), 6, 14)
	for c: String in ["Button", "OptionButton", "CheckBox", "CheckButton"]:
		t.set_stylebox("normal", c, btn if c in ["Button", "OptionButton"] else StyleBoxEmpty.new())
		t.set_stylebox("hover", c, hov if c in ["Button", "OptionButton"] else box(Color(1, 1, 1, 0.06), 4, 4))
		t.set_stylebox("pressed", c, prs if c in ["Button", "OptionButton"] else StyleBoxEmpty.new())
		t.set_stylebox("focus", c, foc)
		t.set_stylebox("disabled", c, dis if c in ["Button", "OptionButton"] else StyleBoxEmpty.new())
		t.set_stylebox("hover_pressed", c, prs if c in ["Button", "OptionButton"] else box(Color(1, 1, 1, 0.06), 4, 4))
	var le := box(Color(0.05, 0.06, 0.08), 4, 8, LINE)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), 4, 8, ACCENT, 2))
	t.set_stylebox("panel", "TabContainer", box(PANEL, 6, 14))
	t.set_stylebox("tab_selected", "TabContainer", box(PANEL, 4, 14, ACCENT))
	t.set_stylebox("tab_unselected", "TabContainer", box(Color(PANEL, 0.6), 4, 14))
	t.set_stylebox("tab_hovered", "TabContainer", box(PANEL_LIGHT, 4, 14))
	t.set_stylebox("tab_focus", "TabContainer", box(Color(0, 0, 0, 0), 4, 14, ACCENT, 2))
	t.set_stylebox("panel", "ItemList", box(Color(0.05, 0.06, 0.08), 4, 6, LINE))
	t.set_stylebox("focus", "ItemList", box(Color(0, 0, 0, 0), 4, 6, ACCENT, 2))
	t.set_stylebox("selected", "ItemList", box(ACCENT.darkened(0.5), 3, 4))
	t.set_stylebox("selected_focus", "ItemList", box(ACCENT.darkened(0.4), 3, 4))
	t.set_stylebox("panel", "Tree", box(Color(0.05, 0.06, 0.08), 4, 6, LINE))
	t.set_stylebox("focus", "Tree", box(Color(0, 0, 0, 0), 4, 6, ACCENT, 2))
	t.set_stylebox("selected", "Tree", box(ACCENT.darkened(0.5), 2, 2))
	t.set_stylebox("selected_focus", "Tree", box(ACCENT.darkened(0.4), 2, 2))
	t.set_color("font_color", "Tree", TEXT)
	t.set_color("title_button_color", "Tree", DIM)
	t.set_stylebox("title_button_normal", "Tree", box(PANEL_LIGHT, 0, 6))
	t.set_stylebox("panel", "PopupMenu", box(PANEL_LIGHT, 4, 8, LINE))
	t.set_stylebox("hover", "PopupMenu", box(ACCENT.darkened(0.4), 3, 6))
	var bar_bg := box(Color(0.05, 0.06, 0.08, 0.9), 3, 0)
	var bar_fill := box(ACCENT, 3, 0)
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)
	var track := box(Color(0.05, 0.06, 0.08), 3, 0, LINE)
	var fill := box(ACCENT.darkened(0.2), 3, 0)
	var fill_hi := box(ACCENT, 3, 0)
	for sb: StyleBoxFlat in [track, fill, fill_hi]:
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill_hi)
	t.set_icon("checked", "CheckBox", _check_icon(true))
	t.set_icon("unchecked", "CheckBox", _check_icon(false))
	t.set_icon("checked_disabled", "CheckBox", _check_icon(true))
	t.set_icon("unchecked_disabled", "CheckBox", _check_icon(false))
	t.set_constant("h_separation", "CheckBox", 10)
	t.set_constant("separation", "VBoxContainer", SEP)
	t.set_constant("separation", "HBoxContainer", SEP)
	t.set_constant("h_separation", "GridContainer", 14)
	t.set_constant("v_separation", "GridContainer", 8)
	t.set_stylebox("separator", "HSeparator", line_box())
	_theme = t
	return t


## 22 px check box: outlined square, filled with the accent colour when on.
static func _check_icon(on: bool) -> ImageTexture:
	var n := 22
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			var edge := x < 2 or y < 2 or x >= n - 2 or y >= n - 2
			if edge:
				img.set_pixel(x, y, DIM)
			elif on and x >= 5 and y >= 5 and x < n - 5 and y < n - 5:
				img.set_pixel(x, y, ACCENT)
			else:
				img.set_pixel(x, y, Color(0.05, 0.06, 0.08))
	return ImageTexture.create_from_image(img)


static func box(bg: Color, radius: int, margin: int, border := Color(0, 0, 0, 0), border_w := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin * 0.6
	s.content_margin_bottom = margin * 0.6
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(border_w)
	return s


static func line_box() -> StyleBoxLine:
	var l := StyleBoxLine.new()
	l.color = LINE
	l.thickness = 1
	return l


# ---------------------------------------------------------------- builders --

static func label(parent: Node, text: String, size := 18, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if parent != null:
		parent.add_child(l)
	return l


## Wrapping text block.
static func para(parent: Node, text: String, size := 16, color := DIM) -> Label:
	var l := label(parent, text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 200
	return l


static func title(parent: Node, text: String, sub := "") -> void:
	var row := hbox(parent, 16)
	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(6, 0)
	row.add_child(bar)
	var v := vbox(row, 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label(v, text, 40, TEXT)
	if sub != "":
		para(v, sub, 18, DIM)
	gap(parent, 4)


static func gap(parent: Node, h: float) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


## Empty space that pushes what follows to the end of a row or column.
static func spring(parent: Node) -> void:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


## The one main action of a screen: filled with the accent colour.
static func primary(b: Button) -> Button:
	for st: Array in [["normal", ACCENT.darkened(0.12)], ["hover", ACCENT.lightened(0.08)], ["pressed", ACCENT.darkened(0.35)]]:
		b.add_theme_stylebox_override(st[0], box(st[1], 6, 18))
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), 6, 18, TEXT, 2))
	for c: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color(0.03, 0.07, 0.07))
	return b


## Left panel of the main and pause menus; returns its column.
static func side_menu(root: Control, width := 520.0) -> VBoxContainer:
	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", box(Color(0.045, 0.055, 0.075, 0.96), 0, 56))
	side.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	side.custom_minimum_size.x = width
	root.add_child(side)
	var edge := ColorRect.new()
	edge.color = ACCENT
	edge.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	edge.custom_minimum_size.x = 6
	root.add_child(edge)
	return vbox(side, 10)


## Menu entry: wide, text on the left.
static func menu_button(parent: Node, text: String, cb: Callable) -> Button:
	var b := button(parent, text, cb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 52
	b.add_theme_font_size_override("font_size", 22)
	return b


static func button(parent: Node, text: String, cb: Callable, min_w := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 44)
	b.pressed.connect(cb)
	if parent != null:
		parent.add_child(b)
	return b


static func vbox(parent: Node, sep := SEP) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	if parent != null:
		parent.add_child(v)
	return v


static func hbox(parent: Node, sep := SEP) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	if parent != null:
		parent.add_child(h)
	return h


static func panel(parent: Node, color := PANEL) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color, 8, 20))
	if parent != null:
		parent.add_child(p)
	return p


## A small coloured tag ("ESTIMATE", "CUP-LEGAL"...).
static func tag(parent: Node, text: String, color: Color) -> Label:
	var l := label(parent, " %s " % text, 14, Color(0.05, 0.05, 0.06))
	l.add_theme_stylebox_override("normal", box(color, 3, 4))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return l


## Labelled horizontal slider; returns the slider. on_change(value) is called on every change.
static func slider_row(parent: Node, text: String, lo: float, hi: float, step: float, value: float, fmt: String, on_change: Callable, label_w := 300.0) -> HSlider:
	var row := hbox(parent)
	var l := label(row, text, 17)
	l.custom_minimum_size.x = label_w
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(240, 28)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var v := label(row, "", 17, DIM)
	v.custom_minimum_size.x = 120
	s.value = value
	v.text = fmt % value
	s.value_changed.connect(func(x: float) -> void:
		v.text = fmt % x
		on_change.call(x))
	return s


## Labelled option list; items = [[id, text], ...]. on_pick(id) on change.
static func option_row(parent: Node, text: String, items: Array, current: Variant, on_pick: Callable, label_w := 300.0) -> OptionButton:
	var row := hbox(parent)
	var l := label(row, text, 17)
	l.custom_minimum_size.x = label_w
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(260, 40)
	for k in items.size():
		o.add_item(str(items[k][1]), k)
		o.set_item_metadata(k, items[k][0])
		if items[k][0] == current:
			o.select(k)
	o.item_selected.connect(func(k: int) -> void: on_pick.call(o.get_item_metadata(k)))
	row.add_child(o)
	return o


static func check_row(parent: Node, text: String, on: bool, on_toggle: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.toggled.connect(on_toggle)
	parent.add_child(c)
	return c


## Full-screen dark backdrop with a full-height column, centred sideways; returns the column.
## Every screen starts at the same height, so moving between them does not jump.
static func screen(root: Control, width := 1100.0, dim := true) -> VBoxContainer:
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = theme()
	if dim:
		var bg := ColorRect.new()
		bg.color = BG
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(bg)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 56)
	m.add_theme_constant_override("margin_top", 48)
	m.add_theme_constant_override("margin_bottom", 40)
	root.add_child(m)
	var col := vbox(m, 14)
	col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.custom_minimum_size.x = width
	return col


## Scrollable area that fills the remaining height of a column.
static func scroll(parent: Node, min_h := 420.0) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size.y = min_h
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(sc)
	var v := vbox(sc)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return v


## Seconds -> "m:ss.mmm" ("--:--.---" when negative / unknown).
static func time(t: float) -> String:
	if t < 0.0 or is_nan(t) or is_inf(t):
		return "-:--.---"
	var ms := roundi(t * 1000.0)
	return "%d:%02d.%03d" % [ms / 60000, (ms / 1000) % 60, ms % 1000]


static func delta(d: float) -> String:
	return "%+.3f" % d
