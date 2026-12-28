class_name GraphicsPage
extends SettingsPage
## Window, frame rate, anti-aliasing, shadows, render scale and scenery.


func page_title() -> String:
	return "Graphics"


func build() -> void:
	var v := body
	var s := Game.settings
	var apply := func() -> void:
		s.apply_graphics(get_viewport())
		s.apply_scene(get_tree())
	var g := func(k: String) -> Variant: return s.get_value("graphics", k)
	var set_g := func(k: String, x: Variant) -> void:
		s.set_value("graphics", k, x)
		apply.call()
	Ui.section(v, "Screen")
	Ui.option_row(v, "Window mode", [["windowed", "Windowed"], ["borderless", "Borderless fullscreen"], ["fullscreen", "Exclusive fullscreen"]], g.call("window_mode"), func(x: Variant) -> void: set_g.call("window_mode", x))
	Ui.option_row(v, "Window size (windowed)", GameSettings.RESOLUTIONS.map(func(r: String) -> Array: return [r, r.replace("x", " x ")]), g.call("resolution"), func(x: Variant) -> void: set_g.call("resolution", x))
	Ui.option_row(v, "V-sync", [["on", "On"], ["adaptive", "Adaptive"], ["off", "Off"]], g.call("vsync"), func(x: Variant) -> void: set_g.call("vsync", x))
	Ui.option_row(v, "Frame-rate cap", GameSettings.FPS_CAPS.map(func(f: int) -> Array: return [f, "None" if f == 0 else "%d fps" % f]), int(g.call("fps_cap")), func(x: Variant) -> void: set_g.call("fps_cap", x))
	Ui.option_row(v, "Frame-rate counter (%s)" % OS.get_keycode_string(s.key("fps_counter")), FpsCounter.MODES, g.call("fps_counter"), func(x: Variant) -> void: s.set_value("graphics", "fps_counter", x))
	Ui.section(v, "Picture")
	Ui.option_row(v, "Anti-aliasing", [["off", "Off"], ["fxaa", "FXAA (cheap)"], ["msaa2", "MSAA 2x"], ["msaa4", "MSAA 4x"], ["msaa8", "MSAA 8x"], ["taa", "TAA"]], g.call("aa"), func(x: Variant) -> void: set_g.call("aa", x))
	Ui.option_row(v, "Shadow quality", [["off", "Off"], ["low", "Low"], ["medium", "Medium"], ["high", "High"]], g.call("shadows"), func(x: Variant) -> void: set_g.call("shadows", x))
	Ui.slider_row(v, "Render scale (3D)", 0.5, 1.0, 0.05, float(g.call("render_scale")), "%.2f x", func(x: float) -> void: set_g.call("render_scale", x))
	Ui.option_row(v, "Woods and grass (next map load)", [["low", "Low (thin woods, no grass)"], ["medium", "Medium"], ["high", "High"]], g.call("foliage"), func(x: Variant) -> void: s.set_value("graphics", "foliage", x))
	Ui.check_row(v, "Trees and hedges on Vale (next map load)", bool(g.call("scenery")), func(on: bool) -> void: s.set_value("graphics", "scenery", on))
	Ui.section(v, "Speed test")
	var r := Ui.hbox(v, Ui.SPACE_L)
	Ui.button(r, "Run speed test", func() -> void:
		if Game.drive == null:
			_speed_test()
		else:
			screen.confirm("Leave this drive?", "The speed test loads the Vale map again. The lap you are on is lost; saved laps are not.", "Run speed test", _speed_test), 240)
	Ui.para(r, "About a minute. The camera flies four places on Vale with these settings and times every frame.")
	Ui.para(v, "Render scale below 1 uses AMD FSR 1 upscaling. The physics always runs at 240 Hz whatever the frame rate.")


func _speed_test() -> void:
	MenuInput.apply()
	Game.save_settings()
	Game.start_speed_test()
