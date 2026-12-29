class_name TrackCanvas
extends Control
## The drawing in the track builder, seen from above, north up. The road is drawn through the points and coloured by its
## height; the strip at the bottom is the same lap from the side.
##   Pad:   left stick moves the pointer, A picks a point up and puts it down (on the road between two points: a new one),
##          X removes, D-pad up / down height, left / right width, LB / RB undo and redo, Y goes to the panel.
##   Mouse: drag a point, click the road for a new one, right click removes, wheel zooms, middle button moves the map.
##   Keys:  arrows height and width, Delete, Ctrl+Z, Ctrl+Y.

signal edited                         ## the track has changed
signal picked                         ## another point is chosen
signal panel_wanted

const REACH := 30.0                   ## [px] how near the pointer has to be
const LOW := Color(0.30, 0.62, 0.66)
const HIGH := Color(0.96, 0.72, 0.36)
const DIRT := Color(0.62, 0.46, 0.31)
const PROFILE_H := 120.0
const KEEP := 100                     ## steps to undo

var track: Dictionary
var shape: Dictionary = {}            ## TrackMaker.Shape of the points now
var chosen := 0
var carrying := false
var _pointer := Vector2.ZERO          ## [px]
var _centre := Vector2.ZERO           ## [m] east, south
var _scale := 1.0                     ## [px/m]
var _placed := false
var _undo: Array = []
var _redo: Array = []
var _last_nudge := ""
var _nudge_ms := 0
var _pan := false
var _before: Dictionary = {}          ## while a point is carried: how it was
var _new_point := false


func _init(t: Dictionary) -> void:
	track = t
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	refresh(false)


func ok() -> bool:
	return (shape.problems as Array).is_empty()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and not _placed and size.x > 100.0:
		_placed = true
		fit()


## The whole track in view, the pointer on the chosen point.
func fit() -> void:
	var line: PackedVector2Array = shape.line
	var r := Rect2(line[0], Vector2.ZERO) if not line.is_empty() else Rect2(at(0), Vector2.ZERO)
	for p in line:
		r = r.expand(p)
	_centre = r.get_center()
	_scale = clampf(minf((size.x - 160) / maxf(r.size.x, 50), (size.y - 160 - PROFILE_H) / maxf(r.size.y, 50)), 0.05, 6.0)
	_centre.y += PROFILE_H * 0.5 / _scale
	_pointer = to_px(at(chosen))
	queue_redraw()


## A point's place, east and south [m].
func at(i: int) -> Vector2:
	return Vector2(track.points[i][0], -track.points[i][1])


func to_px(m: Vector2) -> Vector2:
	return (m - _centre) * _scale + size * 0.5


func to_m(px: Vector2) -> Vector2:
	return (px - size * 0.5) / _scale + _centre


# --------------------------------------------------------------------- changes --

func refresh(tell := true) -> void:
	chosen = clampi(chosen, 0, (track.points as Array).size() - 1)
	shape = MyTracks.shape(track)
	queue_redraw()
	if tell:
		edited.emit()


func _state() -> Dictionary:
	return {"points": (track.points as Array).duplicate(true), "run_off": track.run_off, "chosen": chosen}


## Call before a change.
func remember(state := {}) -> void:
	_undo.append(_state() if state.is_empty() else state)
	if _undo.size() > KEEP:
		_undo.pop_front()
	_redo = []
	_last_nudge = ""


func _restore(s: Dictionary) -> void:
	track.points = (s.points as Array).duplicate(true)
	track.run_off = s.run_off
	chosen = s.chosen
	carrying = false
	refresh()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> void:
	if carrying:
		put_back()
	elif can_undo():
		_redo.append(_state())
		_last_nudge = ""
		_restore(_undo.pop_back())


func redo() -> void:
	if not carrying and can_redo():
		_undo.append(_state())
		_restore(_redo.pop_back())


## Height (2), width (3) or dirt (4) of the chosen point. A run of small steps is one step to undo.
func set_value(what: int, value: float) -> void:
	var p: Array = track.points[chosen]
	value = clampf(value, [0, 0, -100.0, 7.0, 0.0][what], [0, 0, 100.0, 18.0, 1.0][what])
	if is_equal_approx(p[what], value):
		return
	var key := "%d/%d" % [chosen, what]
	if not carrying and (key != _last_nudge or Time.get_ticks_msec() - _nudge_ms > 1500):
		remember()
	_last_nudge = key
	_nudge_ms = Time.get_ticks_msec()
	p[what] = value
	refresh()


func remove() -> void:
	if (track.points as Array).size() <= 4:
		Game.toast("A track needs at least 4 points.", 3.0, Ui.WARN)
		return
	remember(_before if carrying else {})
	carrying = false
	(track.points as Array).remove_at(chosen)
	chosen = posmod(chosen - 1, (track.points as Array).size())
	refresh()


func start_here() -> void:
	if chosen == 0:
		return
	remember()
	track.points = (track.points as Array).slice(chosen) + (track.points as Array).slice(0, chosen)
	chosen = 0
	refresh()


## The same start line. Dirt belongs to the stretch after a point, so it moves over by one.
func turn_round() -> void:
	remember()
	var old: Array = track.points
	var n := old.size()
	var out: Array = []
	for i in n:
		var p: Array = (old[posmod(-i, n)] as Array).duplicate()
		p[4] = old[posmod(-i - 1, n)][4]
		out.append(p)
	track.points = out
	chosen = posmod(-chosen, n)
	refresh()


## The point under the pointer, or -1.
func point_under() -> int:
	var best := -1
	var near := REACH
	for i in (track.points as Array).size():
		var d := to_px(at(i)).distance_to(_pointer)
		if d < near:
			near = d
			best = i
	return best


## The lap sample under the pointer, or -1.
func road_under() -> int:
	var line: PackedVector2Array = shape.line
	var m := to_m(_pointer)
	var best := -1
	var near := INF
	for i in line.size():
		var d := line[i].distance_squared_to(m)
		if d < near:
			near = d
			best = i
	return best if best >= 0 and sqrt(near) * _scale < maxf(REACH, float(shape.half[best]) * _scale + 6.0) else -1


## Picks up the point under the pointer, or a new one where the pointer is on the road. False: nothing there.
func pick_up() -> bool:
	var before := _state()
	var i := point_under()
	_new_point = i < 0
	if i < 0:
		var s := road_under()
		if s < 0 or (track.points as Array).size() >= 80:
			return false
		i = 0
		for k in (shape.at as PackedInt32Array).size():
			if shape.at[k] <= s:
				i = k
		var m := to_m(_pointer)
		(track.points as Array).insert(i + 1, [m.x, -m.y, snappedf(shape.z[s], 0.5), snappedf(2.0 * float(shape.half[s]), 0.5), track.points[i][4]])
		i += 1
	chosen = i
	_before = before
	carrying = true
	if _new_point:
		refresh()
	else:
		picked.emit()
	queue_redraw()
	return true


func put_down() -> void:
	carrying = false
	if _new_point or _before.points[chosen] != track.points[chosen]:
		remember(_before)
	refresh()


func put_back() -> void:
	_restore(_before)
	_pointer = to_px(at(chosen))


func _move_pointer(to: Vector2) -> void:
	_pointer = to.clamp(Vector2.ZERO, size)
	if carrying:
		var m := to_m(_pointer)
		if at(chosen).distance_to(m) > 0.05:
			track.points[chosen][0] = snappedf(m.x, 0.1)
			track.points[chosen][1] = snappedf(-m.y, 0.1)
			refresh()
	queue_redraw()


# ------------------------------------------------------------------------ input --

func look(dir: Vector2, zoom: float, delta: float) -> void:
	if not has_focus():
		return
	_centre += dir * 900.0 * delta / _scale
	if absf(zoom) > 0.05:
		_zoom(exp(zoom * 1.6 * delta), _pointer)
	if carrying:
		_move_pointer(_pointer)
	queue_redraw()


func _zoom(by: float, about: Vector2) -> void:
	var m := to_m(about)
	_scale = clampf(_scale * by, 0.05, 12.0)
	_centre = m - (about - size * 0.5) / _scale
	queue_redraw()


func _process(delta: float) -> void:
	if not has_focus() or not PadDevice.on_pad or PadDevice.last < 0 or not is_visible_in_tree():
		return
	var v := Vector2(Input.get_joy_axis(PadDevice.last, JOY_AXIS_LEFT_X), Input.get_joy_axis(PadDevice.last, JOY_AXIS_LEFT_Y))
	stick(v, delta)


## Slow near the middle for fine work. At the edge of the picture the map moves instead.
func stick(v: Vector2, delta: float) -> void:
	var push := v.length()
	if push < 0.15:
		return
	var step := v / push * pow(minf((push - 0.15) / 0.85, 1.0), 1.8) * 900.0 * delta
	var to := _pointer + step
	var inside := to.clamp(Vector2(60, 60), size - Vector2(60, 60 + PROFILE_H))
	_centre += (to - inside) / _scale
	_move_pointer(inside)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouse:
		_mouse(e)
		return
	if e is InputEventJoypadMotion:       # the stick is read in _process; it must not move the focus as well
		if ["ui_up", "ui_down", "ui_left", "ui_right"].any(func(a: String) -> bool: return e.is_action(a)):
			accept_event()
		return
	for a: Array in [["ui_up", 2, 1.0], ["ui_down", 2, -1.0], ["ui_right", 3, 0.5], ["ui_left", 3, -0.5]]:
		if e.is_action(a[0]):
			accept_event()
			# A held direction comes back as a plain action; from the stick it means nothing here.
			var held: bool = e is InputEventAction and Input.is_joy_button_pressed(PadDevice.last, PadMenus.MOVES[StringName(a[0])][0])
			if e.is_action_pressed(a[0], true) and (not e is InputEventAction or held):
				_take_hovered()
				set_value(a[1], float(track.points[chosen][a[1]]) + a[2])
			return
	var pad := e as InputEventJoypadButton
	var key := e as InputEventKey
	if e.is_action_pressed(&"ui_accept"):
		accept_event()
		if carrying:
			put_down()
		elif not pick_up():
			Game.toast("Move the pointer onto a point, or onto the road for a new one.", 3.0)
	elif pad != null and pad.pressed and pad.button_index in [JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		accept_event()
		match pad.button_index:
			JOY_BUTTON_X:
				if carrying or _take_hovered():
					remove()
			JOY_BUTTON_Y:
				if carrying:
					put_down()
				panel_wanted.emit()
			JOY_BUTTON_LEFT_SHOULDER: undo()
			JOY_BUTTON_RIGHT_SHOULDER: redo()
	elif key != null and key.pressed:
		if key.keycode == KEY_DELETE:
			remove()
		elif key.ctrl_pressed and key.keycode == KEY_Z:
			undo()
		elif key.ctrl_pressed and key.keycode == KEY_Y:
			redo()
		else:
			return
		accept_event()


## The point under the pointer becomes the chosen one. False: there is none.
func _take_hovered() -> bool:
	var i := point_under()
	if i >= 0 and i != chosen and not carrying:
		chosen = i
		picked.emit()
	return i >= 0


func _mouse(e: InputEventMouse) -> void:
	var b := e as InputEventMouseButton
	if b == null:
		if _pan:
			_centre -= (e as InputEventMouseMotion).relative / _scale
		_move_pointer(e.position)
		return
	accept_event()
	if b.pressed:
		grab_focus()
	match b.button_index:
		MOUSE_BUTTON_WHEEL_UP: _zoom(1.15, e.position)
		MOUSE_BUTTON_WHEEL_DOWN: _zoom(1.0 / 1.15, e.position)
		MOUSE_BUTTON_MIDDLE: _pan = b.pressed
		MOUSE_BUTTON_RIGHT:
			_pointer = e.position
			if b.pressed and _take_hovered():
				remove()
		MOUSE_BUTTON_LEFT:
			_pointer = e.position
			if not b.pressed:
				if carrying:
					put_down()
			elif carrying:
				put_down()
			elif not pick_up():
				_pan = true
			if not b.pressed:
				_pan = false


# --------------------------------------------------------------------- drawing --

func _colour(i: int, low: float, high: float) -> Color:
	return DIRT if shape.dirt[i] else LOW.lerp(HIGH, clampf((float(shape.z[i]) - low) / maxf(high - low, 6.0), 0.0, 1.0))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.20, 0.13))
	var grid := 100.0 if _scale > 0.25 else 500.0
	var a := (to_m(Vector2.ZERO) / grid).ceil() * grid
	var b := to_m(size)
	while a.x < b.x:
		draw_line(Vector2(to_px(a).x, 0), Vector2(to_px(a).x, size.y), Color(1, 1, 1, 0.05))
		a.x += grid
	while a.y < b.y:
		draw_line(Vector2(0, to_px(a).y), Vector2(size.x, to_px(a).y), Color(1, 1, 1, 0.05))
		a.y += grid
	var line: PackedVector2Array = shape.line
	var n := line.size()
	if n > 2:
		_road(line, n)
	for p: Dictionary in shape.problems:
		draw_circle(to_px(p.at), 26.0, Color(Ui.BAD, 0.25))
		draw_arc(to_px(p.at), 26.0, 0, TAU, 32, Ui.BAD, 3.0, true)
	var under := point_under() if not carrying else -1
	for i in (track.points as Array).size():
		var q := to_px(at(i))
		var on := i == chosen
		draw_circle(q, 11.0 if on or i == under else 8.0, Ui.INK)
		draw_circle(q, 8.0 if on or i == under else 5.5, Ui.ACCENT if on else (Color.WHITE if i == under else Ui.DIM))
	var font := get_theme_font("font", "Label")
	var c := to_px(at(chosen))
	draw_string_outline(font, c + Vector2(16, -12), "%+d m, %.1f m wide" % [roundi(track.points[chosen][2]), track.points[chosen][3]], HORIZONTAL_ALIGNMENT_LEFT, -1, Ui.SIZE_BODY, 6, Ui.OUTLINE)
	draw_string(font, c + Vector2(16, -12), "%+d m, %.1f m wide" % [roundi(track.points[chosen][2]), track.points[chosen][3]], HORIZONTAL_ALIGNMENT_LEFT, -1, Ui.SIZE_BODY, Ui.TEXT)
	if has_focus() and PadDevice.on_pad:
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(_pointer + d * 9.0, _pointer + d * 24.0, Ui.INK, 5.0)
			draw_line(_pointer + d * 10.0, _pointer + d * 23.0, Color.WHITE, 2.5)
	_side_view(font, n)


func _road(line: PackedVector2Array, n: int) -> void:
	var z: PackedFloat32Array = shape.z
	var low := Array(z).min() as float
	var high := Array(z).max() as float
	var pts := PackedVector2Array()
	var edge := PackedVector2Array()
	var cols := PackedColorArray()
	var dark := PackedColorArray()
	var idx := PackedInt32Array()
	for i in n:
		var t := (line[(i + 1) % n] - line[i - 1]).normalized().orthogonal()
		var w := maxf(float(shape.half[i]) * _scale, 3.0)
		var q := to_px(line[i])
		pts.append_array([q + t * w, q - t * w])
		edge.append_array([q + t * (w + 2.5), q - t * (w + 2.5)])
		var c := _colour(i, low, high)
		cols.append_array([c, c])
		dark.append_array([Ui.INK, Ui.INK])
		var j := (i + 1) % n
		idx.append_array([2 * i, 2 * i + 1, 2 * j, 2 * i + 1, 2 * j + 1, 2 * j])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, edge, dark)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)
	# The start line, and arrows for the way round.
	var ahead := (line[1] - line[n - 1]).normalized()
	var over := ahead.orthogonal() * maxf(float(shape.half[0]) * _scale + 5.0, 9.0)
	draw_line(to_px(line[0]) + over, to_px(line[0]) - over, Color.WHITE, 4.0)
	var every := maxi(int(n / 10.0), 12)
	for i in range(8, n - 4, every):
		var f := (line[(i + 1) % n] - line[i - 1]).normalized() * 7.0
		var q := to_px(line[i])
		draw_polyline([q - f + f.orthogonal(), q + f, q - f - f.orthogonal()], Color(Ui.INK, 0.8), 2.5, true)


## Height round the lap, from the start line, ten times as steep as it is.
func _side_view(font: Font, n: int) -> void:
	var box := Rect2(16, size.y - PROFILE_H - 46, size.x - 32, PROFILE_H)
	draw_style_box(Ui.box(Color(Ui.HUD_BG, 0.82), 4, 0), box)
	draw_string(font, box.position + Vector2(12, 22), "Height round the lap", HORIZONTAL_ALIGNMENT_LEFT, -1, Ui.SIZE_SMALL, Ui.DIM)
	if n < 3:
		return
	var z: PackedFloat32Array = shape.z
	var low := Array(z).min() as float
	var high := Array(z).max() as float
	var tall := maxf(high - low, 10.0)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in range(0, n, maxi(1, n / 400)):
		pts.append(Vector2(box.position.x + 12 + (box.size.x - 24) * i / (n - 1), box.end.y - 14 - (z[i] - low) / tall * (PROFILE_H - 50)))
		cols.append(_colour(i, low, high))
	draw_polyline_colors(pts, cols, 3.0, true)
	for k in (shape.at as PackedInt32Array).size():
		var i: int = shape.at[k]
		draw_circle(Vector2(box.position.x + 12 + (box.size.x - 24) * i / (n - 1), box.end.y - 14 - (z[i] - low) / tall * (PROFILE_H - 50)), 5.0 if k == chosen else 3.0, Ui.ACCENT if k == chosen else Ui.DIM)
