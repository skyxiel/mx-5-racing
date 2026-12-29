class_name TougeResults
extends MenuScreen
## After a touge battle: who won, both runs, and what next.

var result: Dictionary             ## from TougeSession.go_on


func _init(r: Dictionary) -> void:
	result = r


func build() -> void:
	var col := Ui.screen(self, 1000)
	var who := String(Touge.rival(result.rival).name)
	var title: String = {1: "You beat %s", -1: "%s wins", 0: "Dead heat with %s"}[int(result.verdict)] % who
	Ui.title(col, title, String(UkStages.card(result.road).title))
	var v := Ui.vbox(Ui.card(col), Ui.SPACE_S)
	var sum := 0.0
	for k in (result.gaps as Array).size():
		var g := float(result.gaps[k])
		sum += g
		_line(v, "Run %d, you started %s" % [k + 1, "in front" if bool(result.lead_first) == (k == 0) else "behind"], g, Ui.SIZE_BODY)
	_line(v, "Together", sum, Ui.SIZE_HEADING)
	Ui.para(col, "The time between the two cars at the finish counts, up to %d s a run, with penalties for contact." % int(Touge.data().cap_s), Ui.SIZE_BODY)
	var r := Touge.record(result.road, result.rival)
	if not r.is_empty():
		Ui.label(col, "Against %s here: %d of %d won" % [who, int(r.won), int(r.driven)], Ui.SIZE_BODY, Ui.DIM)
	Ui.spring(col)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	_first = Ui.primary(Ui.button(foot, "Again", Game.restart_session, 200))
	Ui.button(foot, "Another rival or road", back, 300)
	Ui.button(foot, "Main menu", Game.goto_main_menu, 200)


static func _line(v: Node, text: String, gap: float, size_: int) -> void:
	var h := Ui.hbox(v, Ui.SPACE_L)
	Ui.label(h, text, size_).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.label(h, Touge.signed(gap), size_, Ui.GOOD if gap >= 0.0 else Ui.WARN)


func back() -> void:
	Game.goto_main_menu([TougeScreen])
