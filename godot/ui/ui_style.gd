class_name UiStyle
extends RefCounted
## Builds the shared Theme from the colours and sizes in Ui. Every state differs by shape as well as shade:
## hover = bright lower edge, pressed = sunk with a top edge, focus = outer ring, disabled = no fill.

const BODY_FONT := "res://godot/ui/fonts/barlow-latin-400-normal.woff2"   # loaded when used: a fresh copy of the project has no imported fonts yet
const HEAD_FONT := "res://godot/ui/fonts/barlow-semi-condensed-latin-600-normal.woff2"
const MONO_FONT := ["Cascadia Mono", "Consolas", "DejaVu Sans Mono", "monospace"]
const CLEAR := Color(0, 0, 0, 0)


## Barlow (SIL Open Font License, licenses/Barlow-OFL.txt), so the game looks the same on every PC. Text and headings.
static func font() -> Font:
	return _fixed(load(BODY_FONT) as Font)


static func head_font() -> Font:
	return _fixed(load(HEAD_FONT) as Font)


## With fixed-width digits, so a running clock does not shake; a monospace font if the font cannot do that.
static func _fixed(base: Font) -> Font:
	var f := FontVariation.new()
	f.base_font = base
	f.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	return f if digits_fixed(f) else _system(MONO_FONT)


static func digits_fixed(f: Font) -> bool:
	var w := f.get_string_size("0000000000").x
	for d in range(1, 10):
		if absf(f.get_string_size(str(d).repeat(10)).x - w) > 0.5:
			return false
	return true


static func _system(names: Array) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f


## Button-shaped box. Margins are the same in every state so nothing jumps.
static func _button_box(fill: Color, border: Color, top := 1, bottom := 1, sink := 0) -> StyleBoxFlat:
	var s := Ui.box(fill, Ui.RADIUS, Ui.SPACE_M, border)
	s.set_border_width_all(1)
	s.border_width_top = top
	s.border_width_bottom = bottom
	s.content_margin_top = Ui.SPACE_S + sink
	s.content_margin_bottom = Ui.SPACE_S - sink
	return s


static func _ring(color := Ui.ACCENT) -> StyleBoxFlat:
	var s := Ui.box(CLEAR, Ui.RADIUS_CARD, Ui.SPACE_M, color, 2)
	s.set_expand_margin_all(3)
	return s


static func primary(b: Button) -> void:
	var states := {"normal": _button_box(Ui.ACCENT, Ui.ACCENT), "hover": _button_box(Ui.ACCENT.lightened(0.12), Ui.TEXT, 1, 3),
		"pressed": _button_box(Ui.ACCENT.darkened(0.14), Ui.INK, 4, 1, 2), "disabled": _button_box(CLEAR, Ui.LINE),
		"focus": _ring(Ui.TEXT)}
	states["hover_pressed"] = states.pressed
	for k: String in states:
		b.add_theme_stylebox_override(k, states[k])
	for c: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color",
			"icon_normal_color", "icon_hover_color", "icon_focus_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(c, Ui.INK)


## A card that is one big button: the picture and text inside belong to it. chosen = the one in use.
static func tile(b: Button, chosen := false) -> void:
	var fill := Ui.PANEL_LIGHT
	var edge := Ui.ACCENT if chosen else Ui.LINE
	var states := {"normal": Ui.box(fill, Ui.RADIUS_CARD, 0, edge), "hover": Ui.box(fill.lightened(0.05), Ui.RADIUS_CARD, 0, Ui.LINE_HI),
		"pressed": Ui.box(Ui.INSET, Ui.RADIUS_CARD, 0, Ui.LINE_HI), "focus": _ring()}
	states["hover_pressed"] = states.pressed
	for k: String in states:
		b.add_theme_stylebox_override(k, states[k])


## One of a row of tabs made of buttons, drawn like the tabs of the settings.
static func tab_button(b: Button, on: bool) -> void:
	var here := _tab_box(Ui.PANEL, Ui.ACCENT, 3)
	var other := _tab_box(CLEAR, Ui.LINE, 1)
	for k: String in ["normal", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(k, here if on else other)
	b.add_theme_stylebox_override("hover", here if on else _tab_box(Ui.PANEL_LIGHT, Ui.LINE_HI, 2))
	b.add_theme_color_override("font_color", Ui.TEXT if on else Ui.DIM)


## An entry of the side menu: flat, with a bar on its left when it is the page being shown.
static func nav(b: Button, on: bool) -> void:
	var plain := Ui.box(CLEAR, Ui.RADIUS, Ui.SPACE_M)
	var here := Ui.box(Ui.SELECTED_BG, Ui.RADIUS, Ui.SPACE_M, Ui.ACCENT)
	here.set_border_width_all(0)
	here.border_width_left = 3
	var over := Ui.box(Color(1, 1, 1, 0.07), Ui.RADIUS, Ui.SPACE_M)
	var states := {"normal": here if on else plain, "hover": here if on else over, "pressed": over, "hover_pressed": over, "focus": _ring()}
	(states.focus as StyleBoxFlat).set_expand_margin_all(0)
	for k: String in states:
		b.add_theme_stylebox_override(k, states[k])
	b.add_theme_color_override("font_color", Ui.TEXT if on else Ui.DIM)
	for c: String in ["icon_normal_color", "icon_hover_color", "icon_focus_color", "icon_pressed_color"]:
		b.add_theme_color_override(c, Ui.ACCENT if on else Ui.DIM)


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = Ui.SIZE_BODY
	for c: String in ["Button", "TabContainer", "TabBar"]:
		t.set_font("font", c, Ui.head_font())
	for c: String in ["Label", "Button", "CheckBox", "CheckButton", "OptionButton", "LineEdit", "ItemList", "Tree", "PopupMenu", "SpinBox"]:
		t.set_color("font_color", c, Ui.TEXT)
	_buttons(t)
	_checks(t)
	_tabs(t)
	_sliders(t)
	_fields_and_lists(t)
	for c: String in ["VBoxContainer", "HBoxContainer"]:
		t.set_constant("separation", c, Ui.SPACE_S)
	t.set_constant("h_separation", "GridContainer", Ui.SPACE_M)
	t.set_constant("v_separation", "GridContainer", Ui.SPACE_S)
	t.set_stylebox("separator", "HSeparator", Ui.line_box())
	t.set_constant("separation", "HSeparator", Ui.SPACE_XS)
	t.set_stylebox("panel", "PanelContainer", Ui.box(Ui.PANEL, Ui.RADIUS_CARD, Ui.SPACE_M, Ui.LINE))
	t.set_stylebox("panel", "Panel", Ui.box(Ui.PANEL, Ui.RADIUS_CARD, 0, Ui.LINE))
	return t


static func _buttons(t: Theme) -> void:
	for c: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", c, _button_box(Ui.BUTTON, Ui.LINE))
		t.set_stylebox("hover", c, _button_box(Ui.BUTTON.lightened(0.07), Ui.LINE_HI, 1, 3))
		t.set_stylebox("pressed", c, _button_box(Ui.INSET, Ui.LINE_HI, 4, 1, 2))
		t.set_stylebox("hover_pressed", c, _button_box(Ui.INSET, Ui.LINE_HI, 4, 1, 2))
		t.set_stylebox("disabled", c, _button_box(CLEAR, Color(Ui.LINE, 0.6)))
		t.set_stylebox("focus", c, _ring())
		t.set_color("font_disabled_color", c, Color(Ui.DIM, 0.55))
		t.set_color("icon_disabled_color", c, Color(Ui.DIM, 0.55))
		t.set_constant("h_separation", c, Ui.SPACE_S + 2)
		for n: String in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(n, c, Ui.TEXT)


static func _checks(t: Theme) -> void:
	for c: String in ["CheckBox", "CheckButton"]:
		for st: String in ["normal", "pressed", "disabled"]:
			t.set_stylebox(st, c, Ui.box(CLEAR, Ui.RADIUS, Ui.SPACE_S))
		for st: String in ["hover", "hover_pressed"]:
			t.set_stylebox(st, c, Ui.box(Color(1, 1, 1, 0.07), Ui.RADIUS, Ui.SPACE_S, Ui.LINE))
		t.set_stylebox("focus", c, _ring())
		t.set_constant("h_separation", c, Ui.SPACE_S)
		t.set_color("font_disabled_color", c, Color(Ui.DIM, 0.55))
		for n: String in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(n, c, Ui.TEXT)
	t.set_icon("checked", "CheckBox", _check_icon(true, false))
	t.set_icon("unchecked", "CheckBox", _check_icon(false, false))
	t.set_icon("checked_disabled", "CheckBox", _check_icon(true, true))
	t.set_icon("unchecked_disabled", "CheckBox", _check_icon(false, true))


## 22 px check box: outlined square; when on, filled with a dark tick. Disabled = dashed outline.
static func _check_icon(on: bool, off_limits: bool) -> ImageTexture:
	var n := 22
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var edge_col := Color(Ui.DIM, 0.5) if off_limits else Ui.DIM
	var fill := (Color(Ui.DIM, 0.5) if off_limits else Ui.ACCENT) if on else Ui.INSET
	for y in n:
		for x in n:
			var edge := x < 2 or y < 2 or x >= n - 2 or y >= n - 2
			if edge:
				img.set_pixel(x, y, CLEAR if off_limits and ((x + y) / 3) % 2 == 1 else (fill if on else edge_col))
			else:
				img.set_pixel(x, y, fill)
	if on:
		for k in 5:
			img.fill_rect(Rect2i(5 + k, 9 + k, 2, 3), Ui.INK)
		for k in 8:
			img.fill_rect(Rect2i(10 + k, 13 - k, 2, 3), Ui.INK)
	return ImageTexture.create_from_image(img)


static func _tab_box(fill: Color, bar: Color, bar_w: int) -> StyleBoxFlat:
	var s := Ui.box(fill, 0, Ui.SPACE_L)
	s.content_margin_top = Ui.SPACE_S
	s.content_margin_bottom = Ui.SPACE_S
	s.border_color = bar
	s.border_width_bottom = bar_w
	return s


## Tabs: the chosen one has a thick accent bar under it, a hovered one a thin grey one.
static func _tabs(t: Theme) -> void:
	for c: String in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", c, _tab_box(Ui.PANEL, Ui.ACCENT, 3))
		t.set_stylebox("tab_unselected", c, _tab_box(CLEAR, Ui.LINE, 1))
		t.set_stylebox("tab_hovered", c, _tab_box(Ui.PANEL_LIGHT, Ui.LINE_HI, 2))
		t.set_stylebox("tab_disabled", c, _tab_box(CLEAR, CLEAR, 0))
		t.set_stylebox("tab_focus", c, _ring())
		t.set_color("font_unselected_color", c, Ui.DIM)
		t.set_color("font_selected_color", c, Ui.TEXT)
		t.set_color("font_hovered_color", c, Ui.TEXT)
		t.set_color("font_disabled_color", c, Color(Ui.DIM, 0.55))
	t.set_stylebox("panel", "TabContainer", Ui.box(Ui.PANEL, Ui.RADIUS_CARD, Ui.SPACE_L, Ui.LINE))


## Slider handle: an upright bar; wider with an accent rim when hovered or focused, hollow when disabled.
static func _grabber(w: int, fill: Color, rim: Color) -> ImageTexture:
	var img := Image.create(w, 22, false, Image.FORMAT_RGBA8)
	img.fill(rim)
	img.fill_rect(Rect2i(3, 3, w - 6, 16), fill)
	return ImageTexture.create_from_image(img)


static func _sliders(t: Theme) -> void:
	var track := Ui.box(Ui.INSET, Ui.RADIUS, 0, Ui.LINE)
	var fill := Ui.box(Ui.ACCENT.darkened(0.2), Ui.RADIUS, 0)
	var fill_hi := Ui.box(Ui.ACCENT, Ui.RADIUS, 0)
	for sb: StyleBoxFlat in [track, fill, fill_hi]:
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill_hi)
	t.set_icon("grabber", "HSlider", _grabber(10, Ui.TEXT, Ui.TEXT))
	t.set_icon("grabber_highlight", "HSlider", _grabber(14, Ui.TEXT, Ui.ACCENT))
	t.set_icon("grabber_disabled", "HSlider", _grabber(10, CLEAR, Ui.LINE_HI))
	t.set_stylebox("background", "ProgressBar", Ui.box(Ui.INSET, Ui.RADIUS, 0, Ui.LINE))
	t.set_stylebox("fill", "ProgressBar", Ui.box(Ui.ACCENT, Ui.RADIUS, 0))
	for c: String in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", c, Ui.box(Ui.INSET, Ui.RADIUS, 4))
		t.set_stylebox("grabber", c, Ui.box(Ui.LINE, Ui.RADIUS, 4))
		t.set_stylebox("grabber_highlight", c, Ui.box(Ui.LINE_HI, Ui.RADIUS, 4))
		t.set_stylebox("grabber_pressed", c, Ui.box(Ui.TEXT, Ui.RADIUS, 4))


static func _fields_and_lists(t: Theme) -> void:
	t.set_stylebox("normal", "LineEdit", Ui.box(Ui.INSET, Ui.RADIUS, Ui.SPACE_S, Ui.LINE))
	t.set_stylebox("focus", "LineEdit", _ring())
	t.set_color("caret_color", "LineEdit", Ui.ACCENT)
	for c: String in ["ItemList", "Tree"]:
		t.set_stylebox("panel", c, Ui.box(Ui.INSET, Ui.RADIUS_CARD, Ui.SPACE_S, Ui.LINE))
		t.set_stylebox("focus", c, _ring())
		var chosen := Ui.box(Ui.SELECTED_BG, 0, Ui.SPACE_XS)
		chosen.border_color = Ui.ACCENT
		chosen.border_width_left = 3
		t.set_stylebox("selected", c, chosen)
		t.set_stylebox("selected_focus", c, chosen)
		t.set_stylebox("hovered", c, Ui.box(Color(1, 1, 1, 0.05), 0, Ui.SPACE_XS))
	t.set_color("title_button_color", "Tree", Ui.DIM)
	t.set_color("guide_color", "Tree", Color(Ui.LINE, 0.6))
	t.set_constant("draw_guides", "Tree", 1)
	t.set_constant("v_separation", "Tree", Ui.SPACE_S)
	for st: String in ["title_button_normal", "title_button_hover", "title_button_pressed"]:
		t.set_stylebox(st, "Tree", Ui.box(Ui.PANEL_LIGHT, 0, Ui.SPACE_S))
	t.set_stylebox("panel", "PopupMenu", Ui.box(Ui.PANEL_LIGHT, Ui.RADIUS, Ui.SPACE_S, Ui.LINE_HI))
	var over := Ui.box(Ui.SELECTED_BG, 0, Ui.SPACE_S)
	over.border_color = Ui.ACCENT
	over.border_width_left = 3
	t.set_stylebox("hover", "PopupMenu", over)
	t.set_color("font_hover_color", "PopupMenu", Ui.TEXT)
	t.set_color("font_disabled_color", "PopupMenu", Color(Ui.DIM, 0.55))
	t.set_stylebox("panel", "TooltipPanel", Ui.box(Ui.INSET, Ui.RADIUS, Ui.SPACE_S, Ui.LINE_HI))
	t.set_color("font_color", "TooltipLabel", Ui.TEXT)
