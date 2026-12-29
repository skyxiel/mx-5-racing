class_name Ui
extends RefCounted
## One look for every screen (menus, settings, garage, HUD): colours, font sizes,
## spacing, and small builders so the screens stay short. No logos, no brand colours.
## Font: Barlow, with fixed-width digits; headings and buttons in its narrower, heavier cut.

## Our own plain motorsport style: charcoal, dark grey panels, thin borders, one red-orange accent.
## The Theme itself (all control states) is built in UiStyle.

const BG := Color(0.071, 0.075, 0.084, 0.97)       ## screen backdrop (charcoal)
const BG_SOLID := Color(0.071, 0.075, 0.084)
const PANEL := Color(0.108, 0.114, 0.126, 0.96)
const PANEL_LIGHT := Color(0.133, 0.140, 0.154, 0.98)  ## cards
const BUTTON := Color(0.170, 0.178, 0.196)
const INSET := Color(0.047, 0.050, 0.058)         ## fields, tracks, lists
const LINE := Color(0.240, 0.252, 0.274)          ## thin borders
const LINE_HI := Color(0.560, 0.580, 0.620)       ## border under the pointer
const TEXT := Color(0.950, 0.955, 0.965)
const DIM := Color(0.660, 0.685, 0.730)           ## secondary text (over 4.5:1 on panels and buttons)
const INK := Color(0.075, 0.035, 0.020)           ## text on the accent and on badges
const ACCENT := Color(1.000, 0.375, 0.130)        ## the one accent: primary, selection, focus
const SELECTED_BG := Color(0.235, 0.115, 0.075)   ## fill behind a chosen item
const GOOD := Color(0.30, 0.82, 0.42)             ## faster, valid, throttle
const BAD := Color(0.95, 0.30, 0.38)              ## slower, invalid, errors, brake
const WARN := Color(1.00, 0.860, 0.220)           ## yellow: estimates, cautions
const BEST := Color(0.70, 0.45, 1.00)             ## overall best (sector/lap)
const CLUTCH := Color(0.40, 0.60, 1.00)
const SHIFT_FLASH := Color(0.40, 0.60, 1.00)
const LIGHT_OFF := Color(1, 1, 1, 0.08)
const OUTLINE := Color(0, 0, 0, 0.8)              ## around HUD text over the road
const VEIL := Color(0, 0, 0, 0.55)                ## behind the pause menu and dialogs
const CHIP_EDGE := Color(1, 1, 1, 0.35)           ## rim of a colour sample
const HUD_BG := Color(0.047, 0.050, 0.058)        ## HUD panels; the HUD sets the alpha

## The four text sizes of the menus.
const SIZE_SMALL := 15
const SIZE_BODY := 18
const SIZE_HEADING := 24
const SIZE_DISPLAY := 40

## The spacing scale.
const SPACE_XS := 4
const SPACE_S := 8
const SPACE_M := 16
const SPACE_L := 24
const SPACE_XL := 32
const SPACE_XXL := 48
const PAD := SPACE_M
const SEP := SPACE_S

const RADIUS := 3
const RADIUS_CARD := 4
const FADE := 0.12                                 ## screen changes and hover [s]

static var _theme: Theme
static var _head: Font


## The shared Theme (built once).
static func theme() -> Theme:
	if _theme == null:
		_theme = UiStyle.build()
	return _theme


## Headings, buttons and the big numbers on the driving displays.
static func head_font() -> Font:
	if _head == null:
		_head = UiStyle.head_font()
	return _head


## False when the player asked for no motion (or outside the game).
static func motion_ok() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var game := tree.root.get_node_or_null("Game") if tree != null else null
	if game == null or game.settings == null:
		return false
	return not bool(game.settings.get_value("ui", "reduce_motion"))


static func fade_in(c: CanvasItem) -> void:
	c.modulate.a = 1.0
	if not motion_ok():
		return
	c.modulate.a = 0.0
	c.create_tween().tween_property(c, "modulate:a", 1.0, FADE)


## A short brightening when the pointer arrives.
static func hover_fade(b: BaseButton) -> void:
	b.mouse_entered.connect(func() -> void:
		if b.disabled or not motion_ok():
			return
		b.self_modulate = Color(0.82, 0.82, 0.82)
		b.create_tween().tween_property(b, "self_modulate", Color.WHITE, FADE))


## Any requested size becomes the nearest of the four.
static func text_size(n: int) -> int:
	if n <= 16:
		return SIZE_SMALL
	if n <= 20:
		return SIZE_BODY
	return SIZE_HEADING if n <= 30 else SIZE_DISPLAY


static func box(bg: Color, radius: int, margin: int, border := Color(0, 0, 0, 0), border_w := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	# Panels and controls share the small corner; large radii are round colour chips.
	s.set_corner_radius_all(mini(radius, RADIUS_CARD) if radius < 12 else radius)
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

static func label(parent: Node, text: String, size := SIZE_BODY, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", text_size(size))
	l.add_theme_color_override("font_color", color)
	if text_size(size) >= SIZE_HEADING:
		l.add_theme_font_override("font", head_font())
	if parent != null:
		parent.add_child(l)
	return l


## A small rounded label with an icon: one fact about a car, a track or the weather.
static func pill(parent: Node, icon: String, text: String, color := TEXT) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := box(Color(color, 0.12), 14, 10)
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := hbox(p, 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon != "":
		UiIcons.add(h, icon, color, 16)
	label(h, text, SIZE_SMALL, color)
	parent.add_child(p)
	return p


## A button with an icon in front of its text.
static func icon_button(parent: Node, icon: String, text: String, cb: Callable, min_w := 0.0) -> Button:
	var b := button(parent, text, cb, min_w)
	b.icon = UiIcons.tex(icon, 22)
	return b


## Wrapping text block.
static func para(parent: Node, text: String, size := SIZE_SMALL, color := DIM) -> Label:
	var l := label(parent, text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 200
	return l


static func title(parent: Node, text: String, sub := "") -> void:
	var row := hbox(parent, SPACE_M)
	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(4, 0)
	row.add_child(bar)
	var v := vbox(row, 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label(v, text, SIZE_DISPLAY, TEXT)
	if sub != "":
		para(v, sub, SIZE_BODY, DIM)
	gap(parent, SPACE_XS)


## Section header: heading with a thin rule to its right.
static func section(parent: Node, text: String) -> Label:
	gap(parent, SPACE_XS)
	var row := hbox(parent, SPACE_M)
	row.custom_minimum_size.y = SPACE_XL
	var l := label(row, text, SIZE_HEADING)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rule := HSeparator.new()
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(rule)
	return l


## Small caption over a value, for information panels.
static func stat(parent: Node, caption: String, value: String, color := TEXT) -> VBoxContainer:
	var v := vbox(parent, SPACE_XS)
	label(v, caption, SIZE_SMALL, DIM)
	label(v, value, SIZE_HEADING, color)
	return v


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
	UiStyle.primary(b)
	return b


## Left panel of the main and pause menus; returns its column.
static func side_menu(root: Control, width := 500.0) -> VBoxContainer:
	var side := PanelContainer.new()
	var sb := box(Color(BG_SOLID, 0.95), 0, SPACE_XXL)
	sb.border_color = LINE
	sb.border_width_right = 1
	side.add_theme_stylebox_override("panel", sb)
	side.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	side.custom_minimum_size.x = width
	root.add_child(side)
	return vbox(side, SPACE_S)


## Menu entry: wide, text on the left.
static func menu_button(parent: Node, text: String, cb: Callable) -> Button:
	var b := button(parent, text, cb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = SPACE_XXL
	return b


static func button(parent: Node, text: String, cb: Callable, min_w := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 44)
	b.pressed.connect(cb)
	hover_fade(b)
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
	p.add_theme_stylebox_override("panel", box(color, RADIUS_CARD, SPACE_M, LINE))
	if parent != null:
		parent.add_child(p)
	return p


## A raised, bordered block for one item or one group of facts.
static func card(parent: Node) -> PanelContainer:
	return panel(parent, PANEL_LIGHT)


## One line of a table: cells side by side over a thin rule. Returns the cell row.
static func row(parent: Node) -> HBoxContainer:
	var p := PanelContainer.new()
	var sb := box(Color(0, 0, 0, 0), 0, SPACE_S)
	sb.border_color = LINE
	sb.border_width_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	return hbox(p, SPACE_M)


## A small badge ("ESTIMATED", "FITTED"...).
static func tag(parent: Node, text: String, color: Color) -> Label:
	var l := label(parent, " %s " % text, SIZE_SMALL, INK if color.get_luminance() > 0.4 else TEXT)
	l.add_theme_stylebox_override("normal", box(color, RADIUS, SPACE_XS))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return l


## Labelled horizontal slider; returns the slider. on_change(value) is called on every change.
static func slider_row(parent: Node, text: String, lo: float, hi: float, step: float, value: float, fmt: String, on_change: Callable, label_w := 300.0) -> HSlider:
	var row := hbox(parent)
	var l := label(row, text)
	l.custom_minimum_size.x = label_w
	var s := slider()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(240, 28)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var v := label(row, "", SIZE_BODY, DIM)
	v.custom_minimum_size.x = 120
	s.value = value
	v.text = fmt % value
	s.value_changed.connect(func(x: float) -> void:
		v.text = fmt % x
		on_change.call(x))
	return s


## A slider with a ring while it has the keyboard or pad focus.
static func slider() -> HSlider:
	var s := HSlider.new()
	var ring := box(Color(0, 0, 0, 0), RADIUS, 0, ACCENT, 2)
	s.draw.connect(func() -> void:
		if s.has_focus():
			s.draw_style_box(ring, Rect2(Vector2.ZERO, s.size).grow(3)))
	s.focus_entered.connect(s.queue_redraw)
	s.focus_exited.connect(s.queue_redraw)
	return s


## Labelled option list; items = [[id, text], ...]. on_pick(id) on change.
static func option_row(parent: Node, text: String, items: Array, current: Variant, on_pick: Callable, label_w := 300.0) -> OptionButton:
	var row := hbox(parent)
	var l := label(row, text)
	l.custom_minimum_size.x = label_w
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(260, 40)
	for k in items.size():
		o.add_item(str(items[k][1]), k)
		o.set_item_metadata(k, items[k][0])
		if items[k][0] == current:
			o.select(k)
	o.item_selected.connect(func(k: int) -> void: on_pick.call(o.get_item_metadata(k)))
	hover_fade(o)
	row.add_child(o)
	return o


static func check_row(parent: Node, text: String, on: bool, on_toggle: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.toggled.connect(on_toggle)
	c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	hover_fade(c)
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
