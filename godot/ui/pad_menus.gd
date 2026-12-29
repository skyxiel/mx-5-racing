class_name PadMenus
extends Node
## What the menus need to be worked with a pad alone, for every screen at once (Game adds one):
##   LB / RB change tabs            screens with a switch_tab(step) function
##   holding a direction repeats    Godot moves the focus once per press
##   the right stick scrolls        or screens with a pad_look(stick, zoom, delta) function decide
##   A on a text box opens the on-screen keyboard
##   the focus is never lost        after a mouse click, or when a screen redraws itself
## and a strip at the bottom that says which button does what. Hides the mouse pointer while a pad is in use.

const MOVES := {&"ui_up": [JOY_BUTTON_DPAD_UP, JOY_AXIS_LEFT_Y, -1.0], &"ui_down": [JOY_BUTTON_DPAD_DOWN, JOY_AXIS_LEFT_Y, 1.0],
	&"ui_left": [JOY_BUTTON_DPAD_LEFT, JOY_AXIS_LEFT_X, -1.0], &"ui_right": [JOY_BUTTON_DPAD_RIGHT, JOY_AXIS_LEFT_X, 1.0]}
const REPEAT_AFTER := 0.45           ## [s]
const REPEAT_EVERY := 0.09           ## [s]
const SCROLL := 1500.0               ## [px/s] at full stick
const STICK_DEAD := 0.2
const FACE := {"A": Color(0.36, 0.72, 0.30), "B": Color(0.85, 0.28, 0.24)}

var _held: StringName = &""
var _held_s := 0.0
var _strip: HBoxContainer
var _shown := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 25
	add_child(layer)
	_strip = HBoxContainer.new()
	_strip.theme = Ui.theme()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.alignment = BoxContainer.ALIGNMENT_CENTER
	_strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_strip.offset_top = -36
	_strip.offset_bottom = -4
	_strip.visible = false
	layer.add_child(_strip)


func _screen() -> Control:
	return Game.top_screen() if Game.loading == null else null


## True while a drop-down list or the on-screen keyboard has the pad.
func _busy() -> bool:
	var o := get_viewport().gui_get_focus_owner() as OptionButton
	return PadKeyboard.open_now() or (o != null and o.get_popup().visible)


func _input(event: InputEvent) -> void:
	if (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 1.5) or event is InputEventMouseButton or event is InputEventKey:
		PadDevice.on_pad = false
		if Input.mouse_mode == Input.MOUSE_MODE_HIDDEN and not event is InputEventKey:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	var top := _screen()
	if top == null:
		return
	if _rescue(top) and MOVES.keys().any(func(a: StringName) -> bool: return event.is_action(a)):
		get_viewport().set_input_as_handled()   # this press only brings the focus back
		return
	if _busy():
		return
	for t: Array in [[&"menu_tab_prev", -1], [&"menu_tab_next", 1]]:
		if InputMap.has_action(t[0]) and event.is_action_pressed(t[0]) and top.has_method("switch_tab"):
			top.switch_tab(t[1])
			get_viewport().set_input_as_handled()
			return
	var edit := get_viewport().gui_get_focus_owner() as LineEdit
	if edit != null and edit.editable and event.is_action_pressed(&"ui_accept"):
		PadKeyboard.open(top, edit)
		get_viewport().set_input_as_handled()


## Puts the focus on the screen when nothing on it has it. True if it had to.
func _rescue(top: Control) -> bool:
	var o := get_viewport().gui_get_focus_owner()
	if o != null and (top.is_ancestor_of(o) or o == top) and o.is_visible_in_tree():
		return false
	if top.has_method("focus_first"):
		top.focus_first()
	o = get_viewport().gui_get_focus_owner()
	if o == null or not top.is_ancestor_of(o):
		for c: Control in top.find_children("*", "Control", true, false):
			if c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not c.is_queued_for_deletion() and not (c is BaseButton and c.disabled):
				c.grab_focus()
				return true
	return true


func _process(delta: float) -> void:
	PadDevice.poll()
	var top := _screen()
	var on := top != null and PadDevice.on_pad
	if PadDevice.on_pad and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_show_strip(top if on else null)
	if top == null or PadDevice.last < 0:
		_held = &""
		return
	if on and not _busy():
		_rescue(top)
	step_repeat(_direction(PadDevice.last), delta)
	if on and not _busy():
		var look := Vector2(_axis(JOY_AXIS_RIGHT_X), _axis(JOY_AXIS_RIGHT_Y))
		var zoom := Input.get_joy_axis(PadDevice.last, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(PadDevice.last, JOY_AXIS_TRIGGER_LEFT)
		if look != Vector2.ZERO or absf(zoom) > 0.05:
			look_or_scroll(top, look, zoom, delta)


func _axis(a: JoyAxis) -> float:
	var v := Input.get_joy_axis(PadDevice.last, a)
	return 0.0 if absf(v) < STICK_DEAD else signf(v) * (absf(v) - STICK_DEAD) / (1.0 - STICK_DEAD)


## The direction held on this controller's D-pad or left stick, or "". A wheel has no stick.
func _direction(id: int) -> StringName:
	for a: StringName in MOVES:
		if Input.is_joy_button_pressed(id, MOVES[a][0]) or (PadDevice.on_pad and Input.get_joy_axis(id, MOVES[a][1]) * float(MOVES[a][2]) > 0.6):
			return a
	return &""


## Sends the direction again while it is held. Sliders, lists and drop-downs repeat by themselves.
func step_repeat(dir: StringName, delta: float) -> void:
	var o := get_viewport().gui_get_focus_owner()
	if dir != _held or dir == &"" or _busy() or o is Tree or o is ItemList or (o is Slider and dir in [&"ui_left", &"ui_right"]):
		_held = dir
		_held_s = 0.0
		return
	_held_s += delta
	if _held_s < REPEAT_AFTER:
		return
	_held_s -= REPEAT_EVERY
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = dir
		e.pressed = down
		get_viewport().push_input(e)


func look_or_scroll(top: Control, look: Vector2, zoom: float, delta: float) -> void:
	if top.has_method("pad_look"):
		top.pad_look(look, zoom, delta)
		return
	var sc := scroll_area(top)
	if sc != null:
		scroll(sc, look.y, delta)


static func scroll(sc: ScrollContainer, amount: float, delta: float) -> void:
	sc.scroll_vertical += roundi(amount * SCROLL * delta)


## The list the focus is in, else the first one on the screen that is longer than its window.
func scroll_area(top: Control) -> ScrollContainer:
	var n: Node = get_viewport().gui_get_focus_owner()
	while n != null and n != top:
		if n is ScrollContainer and _long(n):
			return n
		n = n.get_parent()
	for sc: ScrollContainer in top.find_children("*", "ScrollContainer", true, false):
		if sc.is_visible_in_tree() and _long(sc):
			return sc
	return null


static func _long(sc: ScrollContainer) -> bool:
	var bar := sc.get_v_scroll_bar()
	return bar.max_value > bar.page + 1.0


# -------------------------------------------------------------- what does what --

func _show_strip(top: Control) -> void:
	_strip.visible = top != null
	if top == null:
		return
	var items: Array = PadKeyboard.HELP if PadKeyboard.open_now() else hints(top)
	var key := str(items)
	if key == _shown:
		return
	_shown = key
	for c in _strip.get_children():
		_strip.remove_child(c)
		c.queue_free()
	for it: Array in items:
		var badge := Ui.tag(_strip, it[0], FACE.get(it[0], Ui.TEXT))
		badge.add_theme_color_override("font_color", Ui.INK)
		var l := Ui.label(_strip, "%s     " % it[1], Ui.SIZE_SMALL, Ui.TEXT)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER


## [[button, what it does], ...] for this screen, with the buttons the player has set.
func hints(top: Control) -> Array:
	if top.has_method("own_hints"):
		return top.own_hints()
	var out: Array = []
	for h: Array in [[&"menu_accept", "Select"], [&"menu_back", "Back"]]:
		if PadDevice.label(h[0]) != "" and not (h[0] == &"menu_back" and top is MainMenu):
			out.append([PadDevice.label(h[0]), h[1]])
	if top.has_method("switch_tab") and PadDevice.label(&"menu_tab_prev") != "" and PadDevice.label(&"menu_tab_next") != "":
		out.append(["%s / %s" % [PadDevice.label(&"menu_tab_prev"), PadDevice.label(&"menu_tab_next")], "Change tab"])
	if top.has_method("pad_look"):
		out.append_array(top.pad_hints())
	elif scroll_area(top) != null:
		out.append(["Right stick", "Scroll"])
	return out
