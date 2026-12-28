class_name DriftSetup
extends MenuScreen
## Drift mode: where, in what, and the best scores so far.

static var place := "vale"


func build() -> void:
	var col := Ui.screen(self, 1500)
	Ui.title(col, "Drift", "Slide for points. More angle, more speed and longer drifts give more; a spin loses the drift you are in.")
	var row := Ui.hbox(col, 40)
	var left := Ui.vbox(row, 10)
	left.custom_minimum_size.x = 640
	var picks: Array = [["vale", "Vale round pad"]] + UkCircuits.drift_places() + UkCircuits.ids().map(func(id: String) -> Array: return [id, String(UkCircuits.card(id).title)])
	Ui.option_row(left, "Where", picks, place, func(v: Variant) -> void:
		place = String(v)
		on_return(), 170)
	Conditions.rows(left, on_return)
	if UkCircuits.own(place).is_empty():
		Conditions.time_rows(left)
	else:
		Ui.para(left, String(UkCircuits.card(place).desc), 18, Ui.TEXT)
	Ui.section(left, "How it works")
	for line: String in ["The clock starts with your first drift: %d seconds." % int(DriftSession.PAD_S if place == "vale" else DriftSession.CIRCUIT_S),
			"Every 2.5 seconds in one drift adds one to the multiplier, and so does swinging to the other side. The most is 6.",
			"Straighten up for a moment and the points are safe. Spin, touch something or leave the tarmac and they are gone.",
			"The cones in the middle: close to them points are worth half as much again." if place == "vale" else ("The striped boxes inside the bends: close to them points are worth half as much again." if place.begins_with("dr_") else "The whole circuit counts: link the corners.")]:
		Ui.para(left, line, 18, Ui.TEXT)
	var right := Ui.vbox(row, 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.section(right, "Your best runs here, %s" % Game.car_title(Game.garage_selection))
	var runs := DriftScores.best(DriftScores.key("vale_pad" if place == "vale" else place, Conditions.weather(), Game.car_key_of(Game.garage_selection)))
	if runs.is_empty():
		Ui.para(right, "None yet.", 18)
	for k in runs.size():
		Ui.label(right, "%d.  %d points, widest %d°, longest %.1f s" % [k + 1, int(runs[k].points), int(runs[k].angle_deg), float(runs[k].longest_s)], 18, Ui.BEST if k == 0 else Ui.TEXT)
	Ui.section(right, "Car")
	Ui.para(right, "Any car slides, but without the big steering angle it spins sooner. Both drift cars have it, with a handbrake and a locking differential.", 18, Ui.TEXT)
	if Game.garage_ok:
		var cars := Ui.hbox(right, 14)
		for c: Array in [["drift_standard", "Use the standard-engine car"], ["drift_starter", "Use the turbo car"]]:
			var b := Ui.button(cars, c[1], func() -> void: _take(c[0]), 280)
			b.disabled = Game.garage.SetupId(Game.garage.Preset(c[0])) == String(Game.garage_info.get("setup_id", ""))
	Ui.spring(col)
	var foot := Ui.hbox(col, 16)
	foot.alignment = BoxContainer.ALIGNMENT_BEGIN
	_first = Ui.primary(Ui.button(foot, "Start", func() -> void: Game.start_drive(place, "drift"), 220))
	back_button(foot)
	Ui.button(foot, "Change car", func() -> void: Game.open_garage("menu"), 180)
	var l := Ui.label(foot, "Car: %s" % Game.setup_name(), 18, Ui.DIM)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _take(id: String) -> void:
	var err := Game.use_preset(id)
	if err != "":
		Game.toast("Not changed: " + err, 4.0, Ui.BAD)
		return
	on_return()


func on_return() -> void:
	for c in get_children():
		c.queue_free()
	build()
	focus_first.call_deferred()
