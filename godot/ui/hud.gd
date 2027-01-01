class_name Hud
extends CanvasLayer
## Driver HUD. Display only: the scene feeds it the (interpolated) VehicleState,
## the controls, timing and settings.
##
## Layout: bottom centre one strip (shift lights; pedal lines and bars; round dial with
## gear, speed, revs and steering); top left timing (lap, delta to best, sectors,
## best/last, time-trial state, setup badge); top right minimap; bottom right tyres;
## bottom left controls hint;
## centre messages and the end-of-lap panel. F12 debug overlay: the development
## lines (data source banner, camera, controller/surface/lap status, FFB latency,
## map attribution) and optionally the FFB graph.
## Which elements show: Settings > HUD (GameSettings "hud"); units km/h or mph.
## Unit conversion happens HERE and only here: the state is SI (m/s).

const MPS_TO_KMH := 3.6
const LIGHTS := 10
const DELTA_FULL := 1.0             ## [s] the delta bar is full at this difference
## RPM bar full-scale until the scene gives the car's rev limit (set_rev_limit). Display range only.
@export var rpm_display_max: float = 8000.0
## Top-left warning: says where the numbers come from (debug overlay).
@export var banner_text: String = "MOCK DATA - display test, not physics"

var settings: GameSettings = null    ## null: defaults (test scenes)
var rev_limit_rpm := 0.0
var _warn: Label

var speed_label: Label
var gear_label: Label
var rpm_bar: GearDial                ## the round dial; its arc is the revs
var rpm_label: Label
var fuel_label: Label
var lap_label: Label
var sector_label: Label
var last_lap_label: Label
var best_label: Label
var delta_label: Label
var sector_cells: Array[Label] = []
var tt_label: Label
var setup_label: Label
var camera_label: Label
var status_label: Label
var input_box: VBoxContainer
var pedals: PedalTrace
var handbrake_label: Label
var handbrake_fitted := true         ## false: this build has no handbrake torque, so the lever does nothing
var _hb_on := Ui.box(Color(0.75, 0.12, 0.10, 0.95), 3, 4)
var _hb_none := Ui.box(Color(0.25, 0.27, 0.30, 0.95), 3, 4)
var ffb_graph: FfbGraph
var message_label: Label
var minimap: Minimap
var hint_label: Label
var debug_box: VBoxContainer
var _cluster: PanelContainer
var _lights: Array[ColorRect] = []
var _delta_bar: ColorRect            ## grows left (slower) or right (faster) from the middle
var _delta_track: Control
var _sim_time := 0.0
var _timing: PanelContainer
var _in_panel: PanelContainer
var _lap_panel: PanelContainer
var _lap_box: VBoxContainer
var _lap_note: Label                  ## small line at the top: this lap does not count
var _top: Control = null              ## see add_top_widget
var _note_time := 0.0
var _message_time := 0.0
var _hint_time := 0.0
const MESSAGE_SIZE := 38
var tyre_panel: TyrePanel
var weather_panel: WeatherPanel = null
var damage_panel: DamagePanel = null
var own_clock := false:              ## an event keeps its own time: no timing panel
	set(v):
		own_clock = v
		_timing.visible = not v and _hud("timing")
var run_word := ""                    ## shown for "Lap 1" on a rally stage
var _root: Control
var _lap_time_left := 0.0
var _debug := false
var _flash := 0.0


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Ui.theme()
	add_child(root)
	_root = root

	# Bottom centre: instrument cluster.
	_cluster = PanelContainer.new()
	_cluster.add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.84), 10, 14))
	root.add_child(_cluster)
	var cv := Ui.vbox(_cluster, 6)
	var lights := Ui.hbox(cv, 4)
	for k in LIGHTS:
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(0, 10)
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.color = Ui.LIGHT_OFF
		lights.add_child(r)
		_lights.append(r)
	var strip := Ui.hbox(cv, 14)
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	var left := Ui.vbox(strip, 4)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	# Driver inputs as the car receives them (hidden until used).
	_in_panel = PanelContainer.new()
	_in_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_in_panel.visible = false
	left.add_child(_in_panel)
	input_box = Ui.vbox(_in_panel, 4)
	pedals = PedalTrace.new()
	input_box.add_child(pedals)
	handbrake_label = _label(input_box, 15)
	handbrake_label.text = " "
	handbrake_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	handbrake_label.visible = false
	rpm_bar = GearDial.new()
	rpm_bar.max_value = rpm_display_max
	strip.add_child(rpm_bar)
	gear_label = rpm_bar.gear
	speed_label = rpm_bar.speed
	rpm_label = rpm_bar.rpm
	fuel_label = _label(left, 18)
	fuel_label.visible = false
	_cluster.minimum_size_changed.connect(_fit_cluster, CONNECT_DEFERRED)
	_fit_cluster()

	# Top left: timing.
	_timing = PanelContainer.new()
	_timing.add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.66), 8, 14))
	root.add_child(_timing)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	_timing.add_child(tv)
	var lr := HBoxContainer.new()
	tv.add_child(lr)
	lap_label = _label(lr, 30)
	lap_label.custom_minimum_size.x = 280
	delta_label = _label(lr, 30)
	for l: Label in [lap_label, delta_label]:
		l.add_theme_font_override("font", Ui.head_font())
	_delta_track = Control.new()
	_delta_track.custom_minimum_size.y = 6
	_delta_track.visible = false
	tv.add_child(_delta_track)
	var back := ColorRect.new()
	back.color = Color(1, 1, 1, 0.10)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_delta_track.add_child(back)
	_delta_bar = ColorRect.new()
	_delta_track.add_child(_delta_bar)
	var sr := HBoxContainer.new()
	sr.add_theme_constant_override("separation", 6)
	tv.add_child(sr)
	for k in 3:
		var c := _label(sr, 20)
		c.custom_minimum_size = Vector2(116, 0)
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_theme_stylebox_override("normal", Ui.box(Color(Ui.TEXT, 0.06), 3, 4))
		sector_cells.append(c)
	sector_label = _label(tv, 20)
	sector_label.add_theme_color_override("font_color", Ui.DIM)
	last_lap_label = _label(tv, 20)
	best_label = _label(tv, 20)
	best_label.add_theme_color_override("font_color", Ui.BEST)
	tt_label = _label(tv, 20)
	tt_label.add_theme_color_override("font_color", Ui.WARN)
	setup_label = _label(tv, 19)
	setup_label.add_theme_color_override("font_color", Ui.WARN)
	for l: Label in [best_label, tt_label, setup_label]:
		l.visible = false
	_timing.position = Vector2(20, 18)
	_timing.minimum_size_changed.connect(_timing.reset_size, CONNECT_DEFERRED)

	# Top right: minimap.
	minimap = Minimap.new()
	root.add_child(minimap)
	minimap.visible = false
	minimap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	minimap.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)

	# Bottom right: the tyres.
	tyre_panel = TyrePanel.new()
	root.add_child(tyre_panel)
	tyre_panel.visible = false
	tyre_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tyre_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tyre_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16)

	# Bottom left: controls hint.
	hint_label = _label(root, 19)
	hint_label.add_theme_color_override("font_color", Ui.TEXT)
	hint_label.add_theme_stylebox_override("normal", Ui.box(Color(Ui.HUD_BG, 0.72), 8, 14))
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.custom_minimum_size.x = 640  # stays left of the centre cluster
	hint_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)

	# Debug overlay (F12): banner, camera, status, FFB graph.
	debug_box = VBoxContainer.new()
	debug_box.add_theme_constant_override("separation", 2)
	root.add_child(debug_box)
	_warn = _label(debug_box, 20)
	_warn.text = banner_text
	_warn.add_theme_color_override("font_color", Ui.WARN)
	camera_label = _label(debug_box, 18)
	status_label = _label(debug_box, 18)
	for l: Label in [_warn, camera_label, status_label]:
		l.add_theme_constant_override("outline_size", 4)
		l.add_theme_color_override("font_outline_color", Ui.OUTLINE)
	debug_box.position = Vector2(20, 330)

	ffb_graph = FfbGraph.new()
	root.add_child(ffb_graph)
	ffb_graph.visible = false
	ffb_graph.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ffb_graph.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	ffb_graph.position.y += 350   # below the minimap

	# Centre: short messages.
	message_label = Label.new()
	message_label.add_theme_font_override("font", Ui.head_font())
	message_label.add_theme_font_size_override("font_size", MESSAGE_SIZE)
	message_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	message_label.add_theme_constant_override("outline_size", 6)
	message_label.add_theme_color_override("font_outline_color", Ui.OUTLINE)
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(message_label)
	message_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 80)

	# Centre: end-of-lap panel.
	_lap_panel = PanelContainer.new()
	_lap_panel.add_theme_stylebox_override("panel", Ui.box(Color(Ui.HUD_BG, 0.86), 10, 22, Ui.ACCENT.darkened(0.3)))
	root.add_child(_lap_panel)
	_lap_box = VBoxContainer.new()
	_lap_panel.add_child(_lap_box)
	_lap_panel.visible = false

	# Top centre: an invalid lap, in one small line.
	_lap_note = _label(root, 18)
	_lap_note.add_theme_color_override("font_color", Ui.BAD)
	_lap_note.add_theme_stylebox_override("normal", Ui.box(Color(Ui.HUD_BG, 0.72), 6, 8))
	_lap_note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_lap_note.visible = false
	_apply_visibility()


func _hud(item: String) -> bool:
	if item == "debug":
		return _debug
	if settings != null:
		return settings.hud_on(item)
	return item != "ffb_graph"


## Re-reads which elements are on (call after the settings change).
func _apply_visibility() -> void:
	if settings != null:
		_debug = bool(settings.get_value("hud", "debug"))
	_cluster.visible = _hud("speed") or _hud("rpm") or _hud("inputs")
	_lights[0].get_parent().visible = _hud("rpm")
	rpm_bar.visible = _hud("rpm") or _hud("speed")
	rpm_bar.show_revs = _hud("rpm")
	rpm_bar.show_steer = _hud("inputs")
	rpm_bar.queue_redraw()
	rpm_label.visible = _hud("rpm")
	gear_label.visible = _hud("speed")
	speed_label.visible = _hud("speed")
	_timing.visible = _hud("timing") and not own_clock
	setup_label.visible = _hud("setup") and setup_label.text != ""
	debug_box.visible = _debug
	hint_label.visible = _hud("hint") and hint_label.text != ""
	if weather_panel != null:
		weather_panel.visible = _hud("weather")
		weather_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
		if _hud("minimap"):
			weather_panel.position.y += Minimap.SIZE.y + 10.0
	if minimap != null and settings != null:
		minimap.rotate_with_car = bool(settings.data.get("minimap_rotate", true))


func settings_changed() -> void:
	_apply_visibility()


func toggle_debug() -> void:
	_debug = not _debug
	if settings != null:
		settings.set_value("hud", "debug", _debug)
	_apply_visibility()


func set_rev_limit(rpm: float) -> void:
	rev_limit_rpm = rpm
	rpm_display_max = rpm * 1.05
	rpm_bar.max_value = rpm_display_max
	rpm_bar.red_from = rpm * GameSettings.SHIFT_LIGHT_TOP


## The strip keeps to the bottom middle whatever it shows.
func _fit_cluster() -> void:
	_cluster.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_cluster.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cluster.reset_size()
	_cluster.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 18)


func apply_state(s: VehicleState) -> void:
	_sim_time = s.sim_time
	if settings != null and settings.mph():
		speed_label.text = "%3d mph" % roundi(settings.speed_value(s.speed))
	else:
		speed_label.text = "%3d km/h" % roundi(s.speed * MPS_TO_KMH)
	gear_label.text = gear_text(s.gear)
	rpm_bar.value = s.engine_rpm
	rpm_label.text = "%d rpm" % roundi(s.engine_rpm)
	_shift_lights(s.engine_rpm)
	var lap_name := "Out lap" if s.lap_number <= 0 else "Lap %d" % s.lap_number
	if run_word != "":
		lap_name = run_word
	lap_label.text = "%s   %s" % [lap_name, format_time(s.lap_time)]
	sector_label.text = "S%d     %s" % [s.sector_index + 1, format_time(s.sector_time)]
	last_lap_label.text = "Last  " + (format_time(s.last_lap_time) if s.last_lap_time >= 0.0 else "--:--.---")


## Shift lights from SHIFT_LIGHT_FROM to SHIFT_LIGHT_TOP of the car's rev limit; all flash at the top.
func _shift_lights(rpm: float) -> void:
	if rev_limit_rpm <= 0.0:
		return
	var lo := GameSettings.SHIFT_LIGHT_FROM * rev_limit_rpm
	var hi := GameSettings.SHIFT_LIGHT_TOP * rev_limit_rpm
	var n := int(clampf((rpm - lo) / (hi - lo), 0.0, 1.0) * LIGHTS + 0.001) if rpm >= lo else 0
	var flash := rpm >= hi and fmod(Time.get_ticks_msec() / 1000.0, 0.16) < 0.08
	for k in LIGHTS:
		var on := k < n
		var col := Ui.GOOD if k < 4 else (Ui.WARN if k < 7 else Ui.BAD)
		if flash:
			col = Ui.SHIFT_FLASH
		_lights[k].color = col if on or flash else Ui.LIGHT_OFF


func set_camera_name(camera_name: String) -> void:
	if camera_label:
		camera_label.text = "Camera: %s   [V / camera button, 1-6]" % camera_name


## Driver inputs (dimensionless, VehicleControls conventions).
func apply_controls(c: VehicleControls) -> void:
	_in_panel.visible = _hud("inputs")
	rpm_bar.steer = c.steering
	if _in_panel.visible:
		pedals.add(_sim_time, c.throttle, c.brake, c.clutch)
	handbrake_label.visible = c.handbrake > 0.02
	if handbrake_label.visible:
		handbrake_label.text = "HANDBRAKE %d%%" % roundi(c.handbrake * 100.0) if handbrake_fitted else "NO HANDBRAKE ON THIS CAR"
		handbrake_label.add_theme_stylebox_override("normal", _hb_on if handbrake_fitted else _hb_none)


## Empty when the tyre model is off: nothing to show then.
func apply_tyres(rows: Array, road_c := 0.0, air_c := 0.0) -> void:
	tyre_panel.visible = _hud("tyres") and not rows.is_empty()
	if damage_panel != null:
		damage_panel.visible = _hud("damage") and damage_panel.damaged
	if tyre_panel.visible:
		tyre_panel.show_tyres(rows)
		tyre_panel.show_ground(road_c, air_c)


## Empty: nothing to show.
func set_fuel(text: String) -> void:
	fuel_label.visible = _hud("fuel") and text != ""
	fuel_label.text = text


## Free text in the debug overlay (controller, surface, lap validity...).
func set_status(text: String) -> void:
	if status_label and _debug:
		status_label.text = text


## Time-trial line: delta to the best lap at this point of the lap (NAN = none),
## sector cells [[time, colour], ...] and the state text.
func set_timing(delta: float, sectors: Array, best: float, state_text: String) -> void:
	var known := _hud("tt") and not is_nan(delta)
	_delta_track.visible = known
	delta_label.text = "%+.2f" % delta if known else ""
	if known:
		var col := Ui.GOOD if delta < 0.0 else Ui.BAD
		_tint(delta_label, col)
		var half := _delta_track.size.x * 0.5
		var w := clampf(absf(delta) / DELTA_FULL, 0.0, 1.0) * half
		_delta_bar.color = col
		_delta_bar.position.x = half if delta < 0.0 else half - w
		_delta_bar.size = Vector2(w, _delta_track.size.y)
	for k in sector_cells.size():
		var c := sector_cells[k]
		c.visible = _hud("tt") and not sectors.is_empty()
		if k < sectors.size():
			var sec: Array = sectors[k]
			c.text = "S%d %s" % [k + 1, "--" if float(sec[0]) <= 0.0 else "%.2f" % float(sec[0])]
			_tint(c, sec[1])
	best_label.text = ("Best  " + format_time(best)) if best > 0.0 else ""
	best_label.visible = best > 0.0
	tt_label.text = state_text
	tt_label.visible = state_text != ""


## Text colour, set only when it changes: setting it lays the label out again, which is dear once per frame.
static func _tint(l: Label, col: Color) -> void:
	if l.get_theme_color(&"font_color") != col:
		l.add_theme_color_override(&"font_color", col)


## Under the minimap, or in its place when that is off.
func add_weather(w: WeatherPanel) -> void:
	weather_panel = w
	_root.add_child(w)
	w.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_apply_visibility()


## A widget centred at the top, under the short messages' line.
func add_damage(w: DamagePanel) -> void:
	damage_panel = w
	_root.add_child(w)
	w.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 16)


func add_top_widget(w: Control) -> void:
	_root.add_child(w)
	_top = w
	w.grow_horizontal = Control.GROW_DIRECTION_BOTH
	w.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 18)
	message_label.offset_top += 70


func set_setup(text: String) -> void:
	setup_label.text = text
	setup_label.visible = _hud("setup") and text != ""


## Controls hint at the bottom left, shown for `seconds` (<= 0: always).
func show_hint(text: String, seconds := 10.0) -> void:
	hint_label.text = text
	_hint_time = seconds
	hint_label.modulate.a = 1.0


## End-of-lap panel: lines = [[text, size, colour], ...].
func show_lap_panel(lines: Array, seconds := 6.0) -> void:
	for c in _lap_box.get_children():
		c.queue_free()
	for l: Array in lines:
		var lab := _label(_lap_box, roundi(float(l[1]) * 1.35))
		lab.text = String(l[0])
		lab.add_theme_color_override("font_color", l[2])
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lap_panel.visible = true
	_lap_time_left = seconds
	_lap_panel.reset_size()
	_lap_panel.set_anchors_and_offsets_preset.call_deferred(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


## One small line at the top of the screen, below the widget there if one is showing.
func show_lap_note(text: String, seconds := 5.0) -> void:
	_lap_note.text = text
	_lap_note.visible = true
	_note_time = seconds
	_lap_note.reset_size()
	_lap_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 12)
	if _top != null and _top.visible:
		_lap_note.position.y = _top.position.y + _top.size.y + 6.0


static func gear_text(g: int) -> String:
	if g < 0:
		return "R"
	if g == 0:
		return "N"
	return str(g)


## Seconds -> "m:ss.mmm".
static func format_time(t: float) -> String:
	var ms := roundi(t * 1000.0)
	return "%d:%02d.%03d" % [ms / 60000, (ms / 1000) % 60, ms % 1000]


func _label(parent: Node, size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## Replace the data-source warning at run time (drive test: stand-in vs sim physics).
func set_banner(text: String) -> void:
	banner_text = text
	if _warn != null:
		_warn.text = text


## Force-feedback graph: see FfbGraph.show_data. Shown with the debug overlay or the HUD setting.
func apply_ffb(samples: PackedFloat32Array, requested: PackedFloat32Array, cap: float, clip_fraction: float, status: String) -> void:
	ffb_graph.visible = _debug or (settings != null and settings.hud_on("ffb_graph"))
	if ffb_graph.visible:
		ffb_graph.show_data(samples, requested, cap, clip_fraction, status)


## Centre message; seconds <= 0 keeps it until replaced.
func show_message(text: String, seconds: float, size := MESSAGE_SIZE) -> void:
	message_label.add_theme_font_size_override("font_size", size)
	message_label.text = text
	_message_time = seconds


func _process(delta: float) -> void:
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			message_label.text = ""
	if _hint_time > 0.0:
		_hint_time -= delta
		if _hint_time < 1.0:
			hint_label.modulate.a = maxf(_hint_time, 0.0)
	if _note_time > 0.0:
		_note_time -= delta
		if _note_time <= 0.0:
			_lap_note.visible = false
	if _lap_time_left > 0.0:
		_lap_time_left -= delta
		if _lap_time_left <= 0.0:
			_lap_panel.visible = false
