class_name AiScreen
extends MenuScreen
## The computer drivers: how good they are, and sliders for how they race (AiChoice, ADR-260). Also in the pause menu of a race.

var _says := {}
var _sliders := {}
var _skill_box: VBoxContainer


func build() -> void:
	var col := page("race")
	Ui.title(col, "Computer drivers", "How quick they are, and how they behave around you. Each one still has a character of their own.")
	var row := Ui.hbox(col, 20)
	var left := Ui.vbox(Ui.card(row), Ui.SPACE_M)
	left.custom_minimum_size.x = 620
	Ui.section(left, "How good they are")
	_skill_box = Ui.vbox(left, Ui.SPACE_M)
	_build_skill()
	var right := Ui.vbox(Ui.card(row), Ui.SPACE_M)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.section(right, "How they race")
	var quick := Ui.hbox(right, Ui.SPACE_S)
	for s: Array in AiChoice.SETS:
		Ui.button(quick, s[0], _take.bind(s[1]), 150)
	for m: Array in AiChoice.MANNERS:
		var key := String(m[0])
		_sliders[key] = Ui.slider_row(right, m[1], 0, 100, 5, float(AiChoice.value(key)), "%d", _slide.bind(key), 170)
		_says[key] = Ui.para(right, AiChoice.says(key, float(AiChoice.value(key))))
	Ui.spring(col)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	back_button(foot)
	_first = _sliders.aggression


func _build_skill() -> void:
	for c in _skill_box.get_children():
		_skill_box.remove_child(c)
		c.queue_free()
	var level := String(AiChoice.value("level"))
	var o := Ui.option_row(_skill_box, "Level", AiChoice.levels(), level, _level, 130)
	o.name = "level"
	match level:
		"custom":
			Ui.slider_row(_skill_box, "Skill", 0, 100, 1, float(AiChoice.value("skill")), "%d", func(x: float) -> void: Game.settings.set_value("race", "skill", int(x)), 130)
			Ui.para(_skill_box, "The same number as the one beside each driver in a race. Easy is 27, Medium 54, Hard 76 and Expert 92.")
		"adaptive":
			Ui.option_row(_skill_box, "Challenge", AiChoice.CHALLENGES, AiChoice.value("challenge"), func(v: Variant) -> void: Game.settings.set_value("race", "challenge", v), 130)
			Ui.para(_skill_box, "They start at your skill, and get quicker or slower during the race as you do. Mistakes and crashes are not counted against you.")
		_:
			Ui.para(_skill_box, "A fixed level. With \"Match my pace\" they follow how quick you are instead.")
	Ui.gap(_skill_box, Ui.SPACE_S)
	Ui.stat(_skill_box, "Your skill", str(roundi(AiChoice.skill())) if AiChoice.measured() else "Not known yet", Ui.BEST if AiChoice.measured() else Ui.DIM)
	Ui.para(_skill_box, "Worked out from your pace on clean stretches of road in races." if AiChoice.measured() else "Finish a race and you get a number on the same scale as theirs.")
	if Game.drive != null:
		Ui.para(_skill_box, "A change of level counts from the next race. The sliders on the right work at once.")


func _level(v: Variant) -> void:
	Game.settings.set_value("race", "level", v)
	_build_skill()
	(_skill_box.find_child("level", true, false) as Control).grab_focus.call_deferred()


func _slide(x: float, key: String) -> void:
	Game.settings.set_value("race", key, int(x))
	(_says[key] as Label).text = AiChoice.says(key, x)
	if Game.drive != null and Game.drive.race != null:
		AiChoice.tell(Game.drive.race.grid)


func _take(s: Dictionary) -> void:
	for key: String in s:
		(_sliders[key] as HSlider).value = float(s[key])
