class_name TrackCanvas
extends Control
## The drawing in the track builder: a model to look round (TrackModel), or a plan from above, north up, coloured by height.
## Everything works the same in both. The strip at the bottom is the same lap from the side.
##   Pad:   left stick moves the pointer, A picks a point up and puts it down (on the road between two points: a new one),
##          X removes, D-pad up / down height, left / right width, LB / RB undo and redo, Y goes to the panel.
##          Right stick turns the model (moves the plan), LT / RT zoom, a click on it changes between the two.
##   Mouse: drag a point, click the road for a new one, right click removes, wheel zooms, middle button turns the model; drag empty land to move.
##   Keys:  V changes the view, arrows height and width, Delete, Ctrl+Z, Ctrl+Y.

signal edited                         ## the track has changed
signal picked                         ## another point is chosen
signal panel_wanted
signal view_changed

const REACH := 30.0                   ## [px] how near the pointer has to be
const LOW := Color(0.30, 0.62, 0.66)
const HIGH := Color(0.96, 0.72, 0.36)
const DIRT := Color(0.62, 0.46, 0.31)
const PROFILE_H := 120.0
const KEEP := 100                     ## steps to undo

static var flat := false              ## seen from above; kept from one track to the next

var track: Dictionary
var model: TrackModel
var _yaw := 0.35                      ## [rad] of the model: 0 = looking north
var _pitch := 0.75                    ## [rad] down
var _level := 0.0                     ## [m] height the view turns about
var _turn := false
var _low := 0.0                       ## [m] of the lap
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
	model = TrackModel.new()
	add_child(model)
	refresh(false)


func ok() -> bool:
	return (shape.problems as Array).is_empty()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and size.x > 100.0:
		model.size = Vector2i(size)
		if not _placed:
			_placed = true
			fit()
		_look_again()


## The whole track in view, the pointer on the chosen point.
func fit() -> void:
	var line: PackedVector2Array = shape.line
	var r := Rect2(line[0], Vector2.ZERO) if not line.is_empty() else Rect2(at(0), Vector2.ZERO)
	for p in line:
		r = r.expand(p)
	_centre = r.get_center()
	_scale = clampf(minf((size.x - 160) / maxf(r.size.x, 50), (size.y - 160 - PROFILE_H) / maxf(r.size.y, 50)), 0.05, 6.0)
	if flat:
		_centre.y += PROFILE_H * 0.5 / _scale
	else:                                    # the model is seen at a slant: what is near needs more room
		_scale *= 0.85
		_level = (shape.z as PackedFloat32Array)[0] if not line.is_empty() else 0.0
		_centre += Vector2(sin(_yaw), cos(_yaw)) * PROFILE_H * 0.35 / _scale
	_pointer = px_of(chosen)
	_look_again()


## From above, or as a model.
func set_flat(yes: bool) -> void:
	if flat == yes:
		return
	flat = yes
	_turn = false
	fit()
	view_changed.emit()


func _look_again() -> void:
	queue_redraw()
	if flat or not is_inside_tree():
		return
	var v := _view()
	model.camera.transform = Transform3D(Basis(v[1], v[2], v[3]), v[0])
	model.redraw()


## Of the model's camera: place, right, up, back. At the middle of the picture a metre is _scale pixels.
func _view() -> Array:
	var back := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	return [Vector3(_centre.x, _level, _centre.y) + back * _focal() / _scale, right, back.cross(right), back]


func _focal() -> float:
	return size.y * 0.5 / tan(deg_to_rad(TrackModel.FOV * 0.5))


## A point's place, east and south [m].
func at(i: int) -> Vector2:
	return Vector2(track.points[i][0], -track.points[i][1])


## A drawn point in the picture.
func px_of(i: int) -> Vector2:
	return to_px(at(i), track.points[i][2])


## A lap sample in the picture.
func px_on(i: int) -> Vector2:
	return to_px(shape.line[i], shape.z[i])


## h: height, which the plan from above does not need.
func to_px(m: Vector2, h := 0.0) -> Vector2:
	if flat:
		return (m - _centre) * _scale + size * 0.5
	var v := _view()
	var d: Vector3 = Vector3(m.x, h, m.y) - v[0]
	var deep := -d.dot(v[3])
	if deep < 1.0:                           # behind the camera: far out of the picture
		return Vector2(-1e5, -1e5)
	return size * 0.5 + Vector2(d.dot(v[1]), -d.dot(v[2])) * _focal() / deep


## The place on level land of height h under a spot in the picture.
func to_m(px: Vector2, h := NAN) -> Vector2:
	if flat:
		return (px - size * 0.5) / _scale + _centre
	h = _level if is_nan(h) else h
	var v := _view()
	var q := px - size * 0.5
	var ray: Vector3 = v[1] * q.x - v[2] * q.y - v[3] * _focal()
	var far := (h - (v[0] as Vector3).y) / minf(ray.y, -0.02 * _focal())        # near the horizon: no further than this
	var p: Vector3 = v[0] + ray * maxf(far, 0.0)
	return Vector2(p.x, p.z)


# --------------------------------------------------------------------- changes --

func refresh(tell := true) -> void:
	chosen = clampi(chosen, 0, (track.points as Array).size() - 1)
	shape = MyTracks.shape(track)
	_low = Array(shape.z).min() if not (shape.z as PackedFloat32Array).is_empty() else 0.0
	model.show_track(track, shape)
	queue_redraw()
	if tell:
		edited.emit()


func _state() -> Dictionary:
	return {"points": (track.points as Array).duplicate(true), "run_off": track.run_off, "bridge": track.get("bridge", "concrete"), "chosen": chosen}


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
	track.bridge = s.bridge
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


## The crossing nearest the chosen point, or {}.
func crossing() -> Dictionary:
	var best := {}
	var near := INF
	for c: Dictionary in shape.get("crossings", []):
		var d := at(chosen).distance_to(c.at)
		if d < near:
			near = d
			best = c
	return best


## Lifts the road over the other one at the nearest crossing: the stretch of the chosen point goes on top. Where there is a
## bridge already, over and under change places. False: the road does not cross itself.
func bridge() -> bool:
	var c := crossing()
	if c.is_empty() or carrying:
		return false
	var n := (shape.line as PackedVector2Array).size()
	var me: int = shape.at[chosen]
	var far := func(i: int) -> int: return mini(posmod(i - me, n), posmod(me - i, n))
	var over: int = c.over
	var under: int = c.under
	if c.ok or far.call(under) < far.call(over):
		over = c.under
		under = c.over
	remember()
	track.points = MyTracks.with_bridge(track, over, under)
	shape = MyTracks.shape(track)
	var top := 0
	for k in (track.points as Array).size():                     # the highest point at the crossing is the bridge
		if at(k).distance_to(c.at) < 30.0 and (at(top).distance_to(c.at) >= 30.0 or track.points[k][2] > track.points[top][2]):
			top = k
	chosen = top
	refresh()
	return true


## The point under the pointer, or -1.
func point_under() -> int:
	var best := -1
	var near := REACH
	for i in (track.points as Array).size():
		var d := px_of(i).distance_to(_pointer)
		if d < near:
			near = d
			best = i
	return best


## The lap sample under the pointer, or -1.
func road_under() -> int:
	var line: PackedVector2Array = shape.line
	var best := -1
	var near := INF
	for i in line.size():
		var d := px_on(i).distance_squared_to(_pointer)
		if d < near:
			near = d
			best = i
	return best if best >= 0 and sqrt(near) < maxf(REACH, float(shape.half[best]) * _scale + 6.0) else -1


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
		var m := to_m(_pointer, shape.z[s])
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
	_pointer = px_of(chosen)


func _move_pointer(to: Vector2) -> void:
	_pointer = to.clamp(Vector2.ZERO, size)
	if carrying:
		var m := to_m(_pointer, track.points[chosen][2])
		if at(chosen).distance_to(m) > 0.05:
			track.points[chosen][0] = snappedf(m.x, 0.1)
			track.points[chosen][1] = snappedf(-m.y, 0.1)
			refresh()
	queue_redraw()


# ------------------------------------------------------------------------ input --

func look(dir: Vector2, zoom: float, delta: float) -> void:
	if not has_focus():
		return
	if flat:
		_centre += dir * 900.0 * delta / _scale
	else:
		turn(-dir.x * 1.9 * delta, dir.y * 1.2 * delta)
	if absf(zoom) > 0.05:
		_zoom(exp(zoom * 1.6 * delta), _pointer)
	if carrying:
		_move_pointer(_pointer)
	if dir != Vector2.ZERO or absf(zoom) > 0.05:
		_look_again()


## Walks round the model, and up or down.
func turn(round_: float, down: float) -> void:
	_yaw = wrapf(_yaw + round_, -PI, PI)
	_pitch = clampf(_pitch + down, 0.16, 1.5)
	_look_again()


func _zoom(by: float, about: Vector2) -> void:
	var m := to_m(about)
	_scale = clampf(_scale * by, 0.05, 12.0)
	_slide(m - to_m(about))


## Moves the view over the land. Towards the horizon a small step in the picture is a very long way: not further than a few times the middle's.
func _slide(by: Vector2) -> void:
	_centre += by.limit_length(300.0 / _scale)
	_look_again()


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
	if to != inside:
		_slide((to - inside).rotated(0.0 if flat else -_yaw) / _scale)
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
	elif pad != null and pad.pressed and pad.button_index in [JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		accept_event()
		match pad.button_index:
			JOY_BUTTON_RIGHT_STICK: set_flat(not flat)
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
		elif key.keycode == KEY_V:
			set_flat(not flat)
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
		var by := (e as InputEventMouseMotion).relative
		if _turn:
			turn(-by.x * 0.006, by.y * 0.005)
		elif _pan:
			_slide(to_m(e.position - by) - to_m(e.position))
		_move_pointer(e.position)
		return
	accept_event()
	if b.pressed:
		grab_focus()
	match b.button_index:
		MOUSE_BUTTON_WHEEL_UP: _zoom(1.15, e.position)
		MOUSE_BUTTON_WHEEL_DOWN: _zoom(1.0 / 1.15, e.position)
		MOUSE_BUTTON_MIDDLE:
			_turn = b.pressed and not flat
			_pan = b.pressed and flat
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
	if flat:
		_plan()
	else:
		draw_texture_rect(model.get_texture(), Rect2(Vector2.ZERO, size), false)
	for p: Dictionary in shape.problems:
		var q := to_px(p.at, _height_near(p.at))
		draw_circle(q, 26.0, Color(Ui.BAD, 0.25))
		draw_arc(q, 26.0, 0, TAU, 32, Ui.BAD, 3.0, true)
	_marks()


## Height of the road nearest to a place.
func _height_near(m: Vector2) -> float:
	var near := INF
	var h := 0.0
	for i in (shape.line as PackedVector2Array).size():
		var d: float = (shape.line[i] as Vector2).distance_squared_to(m)
		if d < near:
			near = d
			h = shape.z[i]
	return h


func _plan() -> void:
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
		for c: Dictionary in shape.crossings:            # the road on top again, with a dark edge, so that it is seen to be on top
			if c.ok:
				_stretch(line, int(c.over), n)


func _marks() -> void:
	var n := (shape.line as PackedVector2Array).size()
	var under := point_under() if not carrying else -1
	for i in (track.points as Array).size():
		var q := px_of(i)
		var on := i == chosen
		if on and not flat:                  # how high it is above the lowest part of the lap
			draw_line(q, to_px(at(i), minf(_low, track.points[i][2])), Color(Ui.ACCENT, 0.8), 2.0)
		draw_circle(q, 11.0 if on or i == under else 8.0, Ui.INK)
		draw_circle(q, 8.0 if on or i == under else 5.5, Ui.ACCENT if on else (Color.WHITE if i == under else Ui.DIM))
	var font := get_theme_font("font", "Label")
	var c := px_of(chosen)
	draw_string_outline(font, c + Vector2(16, -12), "%+d m, %.1f m wide" % [roundi(track.points[chosen][2]), track.points[chosen][3]], HORIZONTAL_ALIGNMENT_LEFT, -1, Ui.SIZE_BODY, 6, Ui.OUTLINE)
	draw_string(font, c + Vector2(16, -12), "%+d m, %.1f m wide" % [roundi(track.points[chosen][2]), track.points[chosen][3]], HORIZONTAL_ALIGNMENT_LEFT, -1, Ui.SIZE_BODY, Ui.TEXT)
	if has_focus() and PadDevice.on_pad:
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(_pointer + d * 9.0, _pointer + d * 24.0, Ui.INK, 5.0)
			draw_line(_pointer + d * 10.0, _pointer + d * 23.0, Color.WHITE, 2.5)
	_side_view(font, n)


func _stretch(line: PackedVector2Array, mid: int, n: int) -> void:
	var z: PackedFloat32Array = shape.z
	var low := Array(z).min() as float
	var high := Array(z).max() as float
	for side: float in [1.0, -1.0]:
		for i in range(mid - 9, mid + 9):
			var a := line[posmod(i, n)]
			var b := line[posmod(i + 1, n)]
			var t := (b - a).normalized().orthogonal() * side * maxf(float(shape.half[posmod(i, n)]), 3.0 / _scale)
			var q := PackedVector2Array([to_px(a), to_px(b), to_px(b + t), to_px(a + t)])
			draw_colored_polygon(q, _colour(posmod(i, n), low, high))
			draw_line(q[3], q[2], Color.WHITE, 3.0)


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
