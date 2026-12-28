class_name PitScreen
extends MenuScreen
## The car stands in its pit box: fuel to put in, and the way to parts and setup.

var _amount: Label
var _litres := 0.0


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
	if sim != null and sim.HasFuel:
		_litres = sim.FuelL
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
		_show()
		_first = Ui.primary(Ui.menu_button(col, "Refuel and go", func() -> void:
			pit.serve(_litres)
			Game.close_pause()))
	else:
		_first = Ui.primary(Ui.menu_button(col, "Drive on", Game.close_pause))
	if Game.mode != "race":
		Ui.menu_button(col, "Change parts and setup", func() -> void: Game.push_screen(ModsScreen.new("drive")))
	Ui.menu_button(col, "Leave without service", Game.close_pause)
	Ui.spring(col)
	MainMenu.car_card(col)


func _show() -> void:
	var sim: Node = Game.drive.sim
	var add := _litres - float(sim.FuelL)
	_amount.text = "%.0f L   (+%.0f L, %.0f s)" % [_litres, add, maxf(add / sim.RefuelLPerS, PitStop.SERVICE_MIN_S)]


func back() -> void:
	Game.close_pause()
