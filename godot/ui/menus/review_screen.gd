class_name ReviewScreen
extends MenuScreen
## Lap review (ADR-180), from the pause menu: every corner of the last time round with the time to find there, a map coloured by it,
## and for the chosen corner the tip, the speeds against the plan, and a button to practise it.

var _coach: CoachSession
var _map: LapMap
var _graph: SpeedGraph
var _head: Label
var _text: Label
var _facts: HBoxContainer
var _practise: Button
var _chosen := 0


func build() -> void:
	_coach = Game.drive.coach
	var col := page("review")
	var plan: float = _coach.line.PlanLapS
	Ui.title(col, "Lap review", "Each corner the last time you drove it, against a good driver in the same car on the same road.")
	var top := Ui.hbox(col, 40)
	var ideal := _coach.ideal_lap()
	var tt: TimeTrial = Game.drive.tt
	if tt != null and tt.best_lap_time > 0.0:
		Ui.stat(top, "Your best lap" if Game.drive.track.closed else "Your best run", Ui.time(tt.best_lap_time), Ui.BEST)
	if ideal > 0.0:
		Ui.stat(top, "Your best corners put together", Ui.time(ideal), Ui.ACCENT)
	Ui.stat(top, "A good driver (estimate)", Ui.time(plan))
	var body := Ui.hbox(col, 24)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list := Ui.scroll(body, 420)
	(list.get_parent() as Control).custom_minimum_size.x = 640
	(list.get_parent() as Control).size_flags_horizontal = Control.SIZE_FILL
	var w := _coach.worst()
	_chosen = w[0][0] if not w.is_empty() else 0
	for k in _coach.corners.size():
		_corner(list, k)
	var right := Ui.vbox(body, 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map = LapMap.new(_coach)
	right.add_child(_map)
	var c := Ui.card(right)
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := Ui.vbox(c, 6)
	_head = Ui.label(v, "", Ui.SIZE_HEADING)
	_text = Ui.para(v, "", 20, Ui.TEXT)
	_text.custom_minimum_size.y = 56
	_facts = Ui.hbox(v, 26)
	_graph = SpeedGraph.new()
	v.add_child(_graph)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	back_button(foot)
	_practise = Ui.button(foot, "Practise this corner", _go, 260)
	_practise.visible = _coach.can_practise()
	Ui.button(foot, "How to get quicker", func() -> void: Game.push_screen(DrivingTips.new()), 240)
	_show(_chosen)


func _corner(list: Node, k: int) -> void:
	var c: Dictionary = _coach.corners[k]
	var r: Dictionary = _coach.last.get(k, {})
	var b := Ui.button(list, "", _press.bind(k))
	b.name = "corner_%d" % k
	b.custom_minimum_size.y = 46
	var row := Ui.hbox(b, 14)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for cell: Array in [["%d" % (k + 1), 34.0, Ui.DIM], [String(c.name), 290.0, Ui.TEXT], ["%.2f s" % float(r.time) if not r.is_empty() else "not driven", 100.0, Ui.DIM],
			[gap_text(r), 130.0, gap_colour(r)]]:
		var l := Ui.label(row, cell[0], 20, cell[2])
		l.custom_minimum_size.x = cell[1]
		l.clip_text = true
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_entered.connect(_show.bind(k))
	b.mouse_entered.connect(_show.bind(k))
	if k == _chosen:
		_first = b


static func gap_text(r: Dictionary) -> String:
	if r.is_empty():
		return ""
	return "good" if float(r.lost) < CoachSession.WORTH_S else "%.2f to find" % float(r.lost)


static func gap_colour(r: Dictionary) -> Color:
	if r.is_empty():
		return Ui.DIM
	var lost := float(r.lost)
	return Ui.GOOD if lost < CoachSession.WORTH_S else (Ui.WARN if lost < 0.4 else Ui.BAD)


## Pressing a corner goes straight to practising it, where that is possible.
func _press(k: int) -> void:
	_show(k)
	if _practise.visible:
		_go()


func _go() -> void:
	var k := _chosen
	Game.close_pause()
	_coach.practise(k)


func _show(k: int) -> void:
	if _head == null:
		return
	_chosen = k
	var c: Dictionary = _coach.corners[k]
	var r: Dictionary = _coach.last.get(k, {})
	_head.text = String(c.name)
	_text.text = CoachSession.tip(r) if not r.is_empty() else "Drive through it once and its tip comes here."
	for x in _facts.get_children():
		x.queue_free()
	if not r.is_empty():
		Ui.stat(_facts, "Your slowest", CoachSession.speed_text(float(r.slowest)))
	Ui.stat(_facts, "Aim for", CoachSession.speed_text(float(c.speed)))
	Ui.stat(_facts, "Gear", str(int(c.gear)))
	if _coach.bests.has(c.name):
		Ui.stat(_facts, "Your best here", "%.2f s" % float(_coach.bests[c.name]), Ui.BEST)
	_graph.show_speeds(_coach.line.Speeds(k))
	_map.chosen = k
	_map.queue_redraw()


## The lap from above, each corner in the colour of the time to find there.
class LapMap extends Control:
	var chosen := 0
	var _of: PackedInt32Array
	var _line: PackedVector2Array
	var _colours: Array[Color] = []

	func _init(coach: CoachSession) -> void:
		custom_minimum_size = Vector2(500, 250)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m: Dictionary = coach.line.Map()
		_line = m.points
		_of = m.corner
		for k in coach.corners.size():
			_colours.append(ReviewScreen.gap_colour(coach.last.get(k, {})))

	func _draw() -> void:
		draw_style_box(Ui.box(Color(0.045, 0.055, 0.075), 6, 0), Rect2(Vector2.ZERO, size))
		if _line.size() < 2:
			return
		var r := Rect2(_line[0], Vector2.ZERO)
		for p in _line:
			r = r.expand(p)
		var s := minf((size.x - 40) / maxf(r.size.x, 1), (size.y - 40) / maxf(r.size.y, 1))
		var pts := Transform2D(0, Vector2(s, s), 0, size * 0.5 - r.get_center() * s) * _line
		var from := 0
		for pass_ in 2:                       # the chosen corner last, on top and wider
			from = 0
			for k in range(1, pts.size()):
				if k < pts.size() - 1 and _of[k] == _of[from]:
					continue
				var c := _of[from]
				if (c == chosen) == (pass_ == 1):
					draw_polyline(pts.slice(from, k + 1), Color(Ui.DIM, 0.6) if c < 0 else _colours[c], 7.0 if pass_ == 1 else 3.0, true)
				from = k


## Speed through a corner: the plan's and the player's.
class SpeedGraph extends Control:
	var _d: Dictionary = {}

	func _init() -> void:
		custom_minimum_size = Vector2(500, 170)
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func show_speeds(d: Dictionary) -> void:
		_d = d
		queue_redraw()

	func _draw() -> void:
		if _d.is_empty():
			return
		var plan: PackedFloat32Array = _d.plan
		var mine: PackedFloat32Array = _d.mine
		var lo := INF
		var hi := 0.0
		for v in plan + mine:
			lo = minf(lo, v)
			hi = maxf(hi, v)
		var box := Rect2(64, 26, size.x - 72, size.y - 34)
		var font := get_theme_default_font()
		for v: float in [lo, hi]:
			var y := remap(v, lo, hi, box.end.y, box.position.y)
			draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), Color(Ui.DIM, 0.3), 1.0)
			draw_string(font, Vector2(0, y + 5), CoachSession.speed_text(v), HORIZONTAL_ALIGNMENT_LEFT, 64, 13, Ui.DIM)
		var x := box.position.x + box.size.x * float(_d.apex)
		draw_line(Vector2(x, box.position.y), Vector2(x, box.end.y), Color(Ui.DIM, 0.4), 1.0)
		for l: Array in [[plan, Ui.DIM, "Aim"], [mine, Ui.ACCENT, "You"]]:
			var v: PackedFloat32Array = l[0]
			if v.size() < 2:
				continue
			var p := PackedVector2Array()
			for k in v.size():
				p.append(Vector2(box.position.x + box.size.x * k / (v.size() - 1), remap(v[k], lo, hi, box.end.y, box.position.y)))
			draw_polyline(p, l[1], 2.5, true)
		draw_string(font, Vector2(box.position.x, 14), "Speed through the corner", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Ui.DIM)
		draw_string(font, Vector2(box.end.x - 110, 14), "Aim", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Ui.DIM)
		draw_string(font, Vector2(box.end.x - 50, 14), "You", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Ui.ACCENT)
