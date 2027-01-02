class_name ResultsScreen
extends MenuScreen
## Time-trial records from user://time_trials.json (TimeTrial read API): per course the
## best lap, best sectors and theoretical best, and every lap with date, setup and
## valid/invalid reason. A lap can be deleted (asks twice).

const REASONS := {"reset": "reset", "missed_sector": "missed sector", "off_track": "off track", "cut": "cut part of the stage", "pits": "went through the pits"}

const CARS := [["", "All cars"], ["cup", "Cup race car"], ["road", "Road car"], ["seven", "Caterham Seven"], ["mini", "Mini Cooper S"], ["gti", "Peugeot 205 GTI"], ["escort", "Ford Escort RS1800"], ["evo", "Lancer Evolution VI"], ["s15", "Nissan Silvia S15"],
	["mustang", "Ford Mustang GT"], ["gt3", "Porsche 911 GT3 Cup"], ["single", "Hill climb single-seater"], ["sr5", "Sodi SR5 hire kart"], ["dmax", "DMAX race kart"], ["mx5_na", "Mazda MX-5 NA"], ["mx5_nb", "Mazda MX-5 NB"], ["mx5_nc", "Mazda MX-5 NC"], ["mx5_na94", "Mazda MX-5 NA 1994"], ["mx5_nb01", "Mazda MX-5 NB 2001"], ["mx5_nc09", "Mazda MX-5 NC 2009"], ["mx5_nc13", "Mazda MX-5 NC 2013"],
	["s13", "Nissan Silvia S13"], ["s14", "Nissan Silvia S14"], ["s14k", "Nissan Silvia S14 1996"]]

var _path := TimeTrial.DEFAULT_PATH
var _course := ""
var _car := ""                ## "cup" | "road" | "seven", "" = all cars
var _course_opt: OptionButton
var _summary: VBoxContainer
var _tree: Tree
var _top: Control              ## where up from the first lap goes
var _sort_time := false
var _valid_only := false
var _delete_btn: Button
var _armed_delete := -1
var _names_cache := {}


func _init(file_path := TimeTrial.DEFAULT_PATH) -> void:
	_path = file_path


func build() -> void:
	var col := page("records")
	Ui.title(col, "Every lap", "Every timed lap and rally run driven on this PC.")
	var top := Ui.hbox(col, 14)
	_course_opt = OptionButton.new()
	_course_opt.custom_minimum_size = Vector2(460, 40)
	top.add_child(_course_opt)
	var courses := TimeTrial.courses(_path)
	for c: String in courses:
		_course_opt.add_item(Courses.title(c))
		_course_opt.set_item_metadata(_course_opt.item_count - 1, c)
	if courses.is_empty():
		_course_opt.add_item("No laps yet")
		_course_opt.disabled = true
	else:
		_course = courses[0]
	_course_opt.item_selected.connect(func(i: int) -> void:
		_course = String(_course_opt.get_item_metadata(i))
		_refresh())
	var cars := OptionButton.new()
	cars.custom_minimum_size = Vector2(240, 40)
	top.add_child(cars)
	for c: Array in CARS:
		cars.add_item(c[1])
	_car = Game.car_key_of(Game.garage_selection)
	if _course != "" and not TimeTrial.laps(_course, _path).any(func(l: Dictionary) -> bool: return TimeTrial._is_car(l, _car)):
		_car = ""
	cars.select(CARS.find_custom(func(c: Array) -> bool: return c[0] == _car))
	cars.item_selected.connect(func(i: int) -> void:
		_car = CARS[i][0]
		_refresh())
	Ui.check_row(top, "Sort by lap time", false, func(on: bool) -> void:
		_sort_time = on
		_refresh())
	Ui.check_row(top, "Valid laps only", false, func(on: bool) -> void:
		_valid_only = on
		_refresh())
	_summary = Ui.vbox(col, 4)
	_tree = Tree.new()
	_tree.columns = 9
	_tree.column_titles_visible = true
	_tree.hide_root = true
	_tree.select_mode = Tree.SELECT_ROW
	_tree.custom_minimum_size = Vector2(1200, 400)
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var titles := ["#", "Date", "Lap", "S1", "S2", "S3", "Setup", "Status", "Car"]
	var widths := [50, 220, 120, 110, 110, 110, 300, 220, 170]
	for k in titles.size():
		_tree.set_column_title(k, titles[k])
		_tree.set_column_custom_minimum_width(k, widths[k])
		_tree.set_column_expand(k, k == 6)
	col.add_child(_tree)
	_tree.item_selected.connect(func() -> void:
		_armed_delete = -1
		_delete_btn.text = "Delete selected lap")
	_tree.gui_input.connect(_leave_table)
	_top = cars if courses.is_empty() else _course_opt
	var row := Ui.hbox(col)
	_delete_btn = Ui.button(row, "Delete selected lap", _delete, 240)
	_first = back_button(row)
	if courses.is_empty():
		_first = _first
	_refresh()


func focus_first() -> void:
	if _tree.get_root() != null and _tree.get_root().get_child_count() > 0:
		_tree.grab_focus()
	else:
		super.focus_first()


## The table keeps every arrow and D-pad press for itself; at its edges they go on to the controls around it.
func _leave_table(event: InputEvent) -> void:
	var root := _tree.get_root()
	var now := _tree.get_selected()
	var to: Control = null
	if event.is_action_pressed(&"ui_up", true) and (now == null or now == root.get_first_child()):
		to = _top
	elif event.is_action_pressed(&"ui_down", true) and (root.get_child_count() == 0 or (now != null and now.get_next() == null)):
		to = _delete_btn if not _delete_btn.disabled else _first
	elif event.is_action_pressed(&"ui_right"):
		to = _delete_btn if not _delete_btn.disabled else _first
	elif event.is_action_pressed(&"ui_left"):
		to = _top
	if to != null:
		to.grab_focus()
		_tree.accept_event()


func _setup_name(lap: Dictionary) -> String:
	if String(lap.get("setup_name", "")) != "":
		return String(lap.setup_name)
	var id := String(lap.get("setup_id", "base"))
	if not _names_cache.has(id):
		_names_cache[id] = Game.garage.NameInRecords(id) if Game.garage_ok else id
	return _names_cache[id]


func _car_name(lap: Dictionary) -> String:
	var key := TimeTrial.car_of(String(lap.get("setup_id", "base")))
	return CARS[CARS.find_custom(func(c: Array) -> bool: return c[0] == key)][1]


func _refresh() -> void:
	for c in _summary.get_children():
		c.queue_free()
	_tree.clear()
	var root := _tree.create_item()
	if _course == "":
		Ui.para(_summary, "No times saved yet. Drive a British circuit, the time trial or the rally stage.", 17)
		_delete_btn.disabled = true
		return
	_delete_btn.disabled = false
	var laps: Array = TimeTrial.laps(_course, _path)
	var best := TimeTrial.best_lap(_course, _path, _car)
	var bs := TimeTrial.best_sectors(_course, _path, _car)
	var theo := TimeTrial.theoretical_best(_course, _path, _car)
	var shown := laps.filter(func(l: Dictionary) -> bool: return TimeTrial._is_car(l, _car))
	var valid_n := shown.filter(func(l: Dictionary) -> bool: return bool(l.valid)).size()
	var h := Ui.hbox(_summary, 30)
	_stat(h, "Best lap", Ui.time(float(best.lap_time_s)) if not best.is_empty() else "-", Ui.BEST)
	_stat(h, "Theoretical best", Ui.time(theo), Ui.ACCENT)
	for k in bs.size():
		_stat(h, "Best S%d" % (k + 1), Ui.time(bs[k]), Ui.BEST)
	_stat(h, "Laps", "%d (%d valid)" % [shown.size(), valid_n], Ui.TEXT)
	if not best.is_empty():
		Ui.label(_summary, "Best lap set %s with %s" % [String(best.date).replace("T", " "), _setup_name(best)], 15, Ui.DIM)
	var order: Array = range(laps.size())
	if _sort_time:
		order.sort_custom(func(a: int, b: int) -> bool:
			var la: Dictionary = laps[a]
			var lb: Dictionary = laps[b]
			if bool(la.valid) != bool(lb.valid):
				return bool(la.valid)
			if TimeTrial.is_current(la) != TimeTrial.is_current(lb):
				return TimeTrial.is_current(la)
			return float(la.lap_time_s) < float(lb.lap_time_s))
	else:
		order.reverse()
	for i: int in order:
		var l: Dictionary = laps[i]
		if not TimeTrial._is_car(l, _car) or (_valid_only and not bool(l.valid)):
			continue
		var it := _tree.create_item(root)
		it.set_metadata(0, i)
		it.set_text(0, str(i + 1))
		it.set_text(1, String(l.get("date", "")).replace("T", " "))
		it.set_text(2, Ui.time(float(l.lap_time_s)))
		var secs: Array = l.get("sector_times_s", [])
		for k in 3:
			if k < secs.size():
				it.set_text(3 + k, Ui.time(float(secs[k])))
				if bool(l.valid) and TimeTrial.is_current(l) and k < bs.size() and is_equal_approx(float(secs[k]), bs[k]):
					it.set_custom_color(3 + k, Ui.BEST)
			else:
				it.set_text(3 + k, "-")
		it.set_text(6, _setup_name(l))
		it.set_text(8, _car_name(l))
		if bool(l.valid) and not TimeTrial.is_current(l):
			it.set_text(7, "older physics")
			it.set_custom_color(7, Ui.DIM)
			it.set_custom_color(2, Ui.DIM)
		elif bool(l.valid):
			it.set_text(7, "valid")
			it.set_custom_color(7, Ui.GOOD)
		else:
			it.set_text(7, "invalid: " + REASONS.get(String(l.get("invalid_reason", "")), String(l.get("invalid_reason", ""))))
			it.set_custom_color(7, Ui.BAD)
			it.set_custom_color(2, Ui.DIM)
		if not best.is_empty() and bool(l.valid) and float(l.lap_time_s) == float(best.lap_time_s) and l.get("unix_time") == best.get("unix_time"):
			it.set_custom_color(2, Ui.BEST)


func _stat(parent: Node, title: String, value: String, color: Color) -> void:
	var v := Ui.vbox(parent, 0)
	Ui.label(v, title, 14, Ui.DIM)
	Ui.label(v, value, 26, color)


func _delete() -> void:
	var it := _tree.get_selected()
	if it == null:
		Game.toast("Select a lap first", 2.0, Ui.WARN)
		return
	var i := int(it.get_metadata(0))
	if _armed_delete != i:
		_armed_delete = i
		_delete_btn.text = "Press again to delete lap %d" % (i + 1)
		return
	_armed_delete = -1
	_delete_btn.text = "Delete selected lap"
	if TimeTrial.delete_lap(_course, i, _path):
		Game.toast("Lap %d deleted" % (i + 1))
	_refresh()
