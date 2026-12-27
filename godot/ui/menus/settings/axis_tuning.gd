class_name AxisTuning
extends HFlowContainer
## Fine tuning of one wheel, pedal, stick or lever axis. Everything here is read by AxisCalibration.


func _init(b: Dictionary, on_change: Callable) -> void:
	add_theme_constant_override("h_separation", Ui.SPACE_L)
	_slider("Starts at", b, "deadzone", 0.0, 0.3, 0.0, on_change, "Travel that is ignored at the start (dead zone)")
	_slider("Full at", b, "saturation", 0.5, 1.0, 1.0, on_change, "Travel that already counts as fully pressed or full lock")
	_slider("Curve", b, "curve", 0.5, 2.5, 1.0, on_change, "1 = even. Higher = gentler at the start, lower = quicker")
	Ui.check_row(self, "Invert", bool(b.get("invert", false)), func(on: bool) -> void:
		b["invert"] = on
		on_change.call())


func _slider(text: String, b: Dictionary, key: String, lo: float, hi: float, normal: float, on_change: Callable, tip: String) -> void:
	var percent := key != "curve"
	var show := func(x: float) -> String: return "%s %d%%" % [text, roundi(x * 100.0)] if percent else "%s %.2f" % [text, x]
	var r := Ui.hbox(self, Ui.SPACE_S)
	r.tooltip_text = tip
	var s := Ui.slider()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01 if percent else 0.05
	s.value = float(b.get(key, normal))
	s.custom_minimum_size = Vector2(130, 26)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.tooltip_text = tip
	var l := Ui.label(r, show.call(s.value), Ui.SIZE_SMALL, Ui.DIM)
	l.custom_minimum_size.x = 118
	r.add_child(s)
	s.value_changed.connect(func(x: float) -> void:
		b[key] = x
		l.text = show.call(x)
		on_change.call())
