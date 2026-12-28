class_name SpeedTestScreen
extends MenuScreen
## Result of a speed test (SpeedTest / SpeedReport): verdict, table per scene and overall,
## what it ran on; copy as text, run again.

var _result: Dictionary


func _init(result: Dictionary) -> void:
	_result = result


func build() -> void:
	var col := Ui.screen(self, 1700)
	Ui.title(col, "Speed test", "Version %s  ·  %s%s" % [SpeedStats.show(_result.version, "%s"), String(_result.date).replace("T", " "),
		"  ·  SHORT RUN" if bool(_result.short) else ""])
	var fps: Variant = _result.overall.avg_fps
	var low: Variant = _result.overall.low1_fps
	var good := not bool(_result.headless) and low != null and float(low) >= SpeedReport.TARGET_FPS
	var bad := fps != null and float(fps) < SpeedReport.TARGET_FPS / 2.0
	Ui.para(col, String(_result.verdict), 24, Ui.GOOD if good else (Ui.BAD if bad else Ui.WARN))
	var grid := GridContainer.new()
	grid.columns = SpeedReport.COLUMNS.size() + 1
	grid.add_theme_constant_override("h_separation", 26)
	Ui.panel(col).add_child(grid)
	Ui.label(grid, "Scene", 15, Ui.DIM)
	for c: Array in SpeedReport.COLUMNS:
		Ui.label(grid, c[0], 15, Ui.DIM).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var rows: Array = (_result.scenes as Array).duplicate()
	rows.append(_result.overall)
	for row: Dictionary in rows:
		var overall: bool = row.name == _result.overall.name
		Ui.label(grid, String(row.name), 18, Ui.ACCENT if overall else Ui.TEXT).custom_minimum_size.x = 300
		for value: String in SpeedReport.cells(row):
			Ui.label(grid, value, 18, Ui.ACCENT if overall else Ui.TEXT).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for line: String in SpeedReport.machine_lines(_result):
		Ui.para(col, line, 16)
	Ui.para(col, "1 %% low = fps of the slowest 1 %% of frames. Saved with your last %d runs." % SpeedReport.KEEP, 14)
	Ui.spring(col)
	var buttons := Ui.hbox(col)
	_first = Ui.primary(Ui.button(buttons, "Copy results", func() -> void:
		DisplayServer.clipboard_set(SpeedReport.text(_result))
		Game.toast("Results copied"), 240))
	Ui.button(buttons, "Run again", func() -> void: Game.start_speed_test(bool(_result.short)), 200)
	back_button(buttons, "Main menu")


## The test was started from the menu: Back goes there.
func back() -> void:
	Game.goto_main_menu()
