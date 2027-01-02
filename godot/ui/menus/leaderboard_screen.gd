class_name LeaderboardScreen
extends MenuScreen
## The times of one course in order, and the ghosts to race (ADR-170). Press a time to race its ghost: from the menus it goes on
## to getting ready to drive there, while driving it starts with the next lap.

const AGAINST := [["best", "The best in this car"], ["record", "The fastest of all"], ["three", "The three fastest"]]
const MOST := 30
const WIDTHS := [70.0, 300.0, 300.0, 180.0, 150.0, 170.0, 0.0]
const HEADS := ["", "Driver", "Car", "Time", "Behind", "Date", ""]

var _course := ""
var _path := TimeTrial.DEFAULT_PATH
var _car := ""
var _list: VBoxContainer
var _name: LineEdit


func _init(course := "", file_path := TimeTrial.DEFAULT_PATH) -> void:
	_course = course
	_path = file_path


func build() -> void:
	var driving := Game.drive != null
	var col := page("records")
	Ui.title(col, "Leaderboard", Courses.title(_course) if driving else "The best lap of every driver in every car, on this PC. Press one to race its ghost.")
	var top := Ui.hbox(col, 14)
	if not driving:
		_course_pick(top)
	var cars := [["", "All cars"]]
	for k: String in Mx5Car.CAR_KEYS:
		cars.append([k, Game.car_title({"base": k if k != "seven" else "caterham"})])
	_short(Ui.option_row(top, "", cars, _car, func(v: Variant) -> void:
		_car = v
		_fill(), 0.0), 260)
	if driving:
		against_row(top, _course, _race_now)
	Ui.spring(top)
	Ui.label(top, "Your name").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_name = LineEdit.new()
	_name.max_length = 16
	_name.placeholder_text = "You"
	_name.text = Leaderboard.name_now()
	_name.custom_minimum_size = Vector2(220, 40)
	_name.focus_exited.connect(_take_name)
	_name.text_submitted.connect(func(_t: String) -> void: _take_name())
	_name.tooltip_text = "Laps are saved under this name. Change it when someone else drives."
	top.add_child(_name)
	var head := Ui.hbox(col, 0)
	_cells(head, HEADS, [Ui.DIM, Ui.DIM, Ui.DIM, Ui.DIM, Ui.DIM, Ui.DIM, Ui.DIM], Ui.SIZE_SMALL)
	_list = Ui.scroll(col, 380)
	(_list.get_parent() as ScrollContainer).follow_focus = true
	_list.add_theme_constant_override("separation", 4)
	var foot := Ui.hbox(col)
	_first = back_button(foot)
	if not driving:
		Ui.button(foot, "Every lap", func() -> void: Game.push_screen(ResultsScreen.new(_path)), 200)
	_fill()


func _course_pick(top: Node) -> void:
	var items: Array = []
	var newest := 0
	var now := _course
	for c: String in TimeTrial.courses(_path):
		var good := TimeTrial.laps(c, _path).filter(func(l: Dictionary) -> bool: return l.valid)
		if good.is_empty():
			continue
		items.append([c, Courses.title(c)])
		if _course == "" and int(good[-1].get("unix_time", 0)) >= newest:      # opens on the course driven last
			newest = int(good[-1].get("unix_time", 0))
			now = c
	_course = now
	if _course != "" and not items.any(func(i: Array) -> bool: return i[0] == _course):
		items.append([_course, Courses.title(_course)])
	items.sort_custom(func(a: Array, b: Array) -> bool: return String(a[1]).naturalnocasecmp_to(b[1]) < 0)
	var o := Ui.option_row(top, "", items if not items.is_empty() else [["", "No times yet"]], _course, func(v: Variant) -> void:
		_course = v
		_fill(), 0.0)
	_short(o, 460)
	o.disabled = items.is_empty()


static func _short(o: OptionButton, width: float) -> void:
	(o.get_parent().get_child(0) as Control).visible = false
	o.custom_minimum_size.x = width
	o.clip_text = true


func _fill() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var rows := Leaderboard.rows(_course, _path, _car) if _course != "" else ([] as Array[Dictionary])
	if rows.is_empty():
		Ui.para(_list, "No times here yet. Drive a time trial, a British or street circuit, a rally stage or a hill climb.", Ui.SIZE_BODY)
		return
	for r in rows.slice(0, MOST):
		var b := Ui.button(_list, "", func() -> void: _race(r))
		b.custom_minimum_size.y = 48
		var line := Ui.hbox(b, 0)
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var me: bool = not r.computer and r.driver == (Leaderboard.name_now() if Leaderboard.name_now() != "" else Leaderboard.driver_of({}))
		var main := Ui.BEST if r.place == 1 else (Ui.ACCENT if me else Ui.TEXT)
		var note := "Racing this one" if _is_picked(r) else ("Older physics" if r.older else ("Ghost" if r.ghost else "No ghost saved"))
		_cells(line, ["  –" if r.older else "  %d" % r.place, r.driver, r.title, Ui.time(r.time), "+%.3f" % r.behind if r.place > 1 else "", r.date, note],
			[main, main, Ui.TEXT, main, Ui.DIM, Ui.DIM, Ui.ACCENT if _is_picked(r) else Ui.DIM], Ui.SIZE_BODY)
		if r.place == 1 or _is_picked(r):
			_first = b


static func _cells(line: Node, texts: Array, colours: Array, size: int) -> void:
	for k in texts.size():
		var l := Ui.label(line, String(texts[k]), size, colours[k])
		l.custom_minimum_size.x = WIDTHS[k]
		l.clip_text = WIDTHS[k] > 0.0
		l.size_flags_vertical = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _is_picked(r: Dictionary) -> bool:
	return Leaderboard.picked.get("course", "") == _course and String(Leaderboard.picked.row.id) == String(r.id)


func _race(r: Dictionary) -> void:
	if not r.ghost:
		Game.toast("This lap was driven before ghosts were kept, so there is only its time", 4.0, Ui.WARN)
		return
	if Game.drive != null:
		Leaderboard.picked = {"course": _course, "row": r}
		_race_now()
		return
	var to := Session.of_course(_course)
	if to.is_empty():
		Game.toast("This course belongs to an event. Start it from Events", 4.0, Ui.WARN)
		return
	Leaderboard.picked = {"course": _course, "row": r}
	Session.choose(to[0], to[1])
	Game.settings.set_value("conditions", "weather", to[2])
	Game.push_screen(SessionScreen.new(to[0]))


## While driving: the new choice counts at once.
func _race_now() -> void:
	var laps: LapSession = Game.drive.laps
	if laps.computer != null and laps.computer.shown:
		laps.computer.hide_it()
	if not bool(Game.settings.get_value("gameplay", "ghost")):
		Game.settings.set_value("gameplay", "ghost", true)
	laps.choose_rivals()
	Game.close_pause()


func _take_name() -> void:
	if _name.text.strip_edges() != Leaderboard.name_now():
		Leaderboard.take_name(_name.text)
		_fill.call_deferred()


func _exit_tree() -> void:
	if _name != null and _name.text.strip_edges() != Leaderboard.name_now():
		Leaderboard.take_name(_name.text)


## "Race against" and its choices, for this screen and the one before driving.
static func against_row(parent: Node, course: String, on_change: Callable) -> OptionButton:
	var items := AGAINST.duplicate()
	if Courses.TIME_TRIAL.id != course.get_slice("@", 0) and not UkStages.has(course.get_slice("@", 0).trim_suffix("_v1")) and not Courses.STAGES.any(func(s: Dictionary) -> bool: return s.id == course.get_slice("@", 0)):
		items.append(["computer", "The computer in this car"])
	var now: Variant = Game.settings.get_value("gameplay", "against")
	if Leaderboard.picked.get("course", "") == course:
		now = "picked"
		items.append(["picked", "%s, %s" % [Leaderboard.picked.row.driver, Ui.time(Leaderboard.picked.row.time)]])
	var o := Ui.option_row(parent, "Race against", items, now, func(v: Variant) -> void:
		if v != "picked":
			Leaderboard.picked = {}
			Game.settings.set_value("gameplay", "against", v)
		on_change.call(), 0.0)
	o.custom_minimum_size.x = 300
	(o.get_parent() as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return o


func on_return() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_name = null
	build()
