class_name PitScreen
extends MenuScreen
## The car stands in its pit box: fuel, new tyres, and the way to parts and setup.

var _amount: Label
var _time: Label
var _litres := 0.0
var _tyres := false


func build() -> void:
	var veil := ColorRect.new()
	veil.color = Ui.VEIL
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var col := Ui.side_menu(self)
	var pit: PitStop = Game.drive.pit
	var sim: Node = Game.drive.sim
	Ui.gap(col, 30)
	Ui.label(col, "Pit stop", 46)
	Ui.label(col, String(Game.drive.track.meta.get("name", "")), 18, Ui.DIM)
	Ui.gap(col, 26)
	var fuel: bool = sim != null and sim.HasFuel
	if fuel:
		Ui.label(col, "Fuel in the tank after the stop", 20)
		_amount = Ui.label(col, "", 30, Ui.ACCENT)
		var s := HSlider.new()
		s.min_value = floorf(sim.FuelL)
		s.max_value = sim.FuelTankL
		s.step = 1.0
		s.custom_minimum_size = Vector2(320, 34)
		s.value_changed.connect(func(v: float) -> void:
			_litres = maxf(v, sim.FuelL)
			_show())
		col.add_child(s)
		s.value = minf(maxf(sim.FuelStartL, sim.FuelL), sim.FuelTankL)
		_litres = maxf(s.value, sim.FuelL)
	if sim != null and sim.TyresWear:
		_tyres = sim.WorstWear() > 0.4
		Ui.check_row(col, "New tyres (%d %% tread left)" % roundi(100.0 * maxf(0.0, 1.0 - sim.WorstWear())), _tyres, func(on: bool) -> void:
			_tyres = on
			_show())
	if fuel or (sim != null and sim.TyresWear):
		_time = Ui.label(col, "", 20, Ui.DIM)
		_show()
		_first = Ui.primary(Ui.menu_button(col, "Do the work and go", func() -> void:
			pit.serve(_litres, _tyres)
			Game.close_pause()))
	else:
		_first = Ui.primary(Ui.menu_button(col, "Drive on", Game.close_pause))
	if Game.mode != "race":
		Ui.menu_button(col, "Change parts and setup", func() -> void: Game.push_screen(ModsScreen.new("drive")))
	Ui.menu_button(col, "Leave without service", Game.close_pause)
	Ui.spring(col)
	MainMenu.car_card(col)


func _show() -> void:
	if _amount != null:
		_amount.text = "%.0f L   (+%.0f L)" % [_litres, _litres - float(Game.drive.sim.FuelL)]
	if _time != null:
		_time.text = "Takes %.0f s" % Game.drive.pit.work_s(_litres, _tyres)


func back() -> void:
	Game.close_pause()
