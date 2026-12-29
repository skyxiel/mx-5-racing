class_name LoadingScreen
extends Control
## Full-screen loading view with a progress bar and the current step.
## Game drives it: set_progress(fraction, text) during the load, finish() fades it out.

var _bar: ProgressBar
var _step: Label
var _pct: Label
var _card: Dictionary = {}


func setup(card: Dictionary) -> void:
	_card = card


func _ready() -> void:
	theme = Ui.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Ui.BG_SOLID
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var col := Ui.screen(self, 900, false)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	Ui.label(col, "LOADING", 18, Ui.ACCENT)
	Ui.label(col, String(_card.get("title", "")), 44)
	Ui.para(col, String(_card.get("desc", "")), 17, Ui.DIM)
	if Game.mode == "time_trial" and _card.get("id", "") == "vale":
		Ui.para(col, "Time trial: you start in the yellow start box. Cross the line to start the lap; every lap is saved.", 17, Ui.WARN)
	elif Game.mode == "time_trial":
		Ui.para(col, "Your laps are timed. The clock starts when you cross the start line, and every lap is saved.", 17, Ui.WARN)
	elif Game.mode == "event":
		var type := MotorEvents.type_of(String(MotorEvents.current().type))
		Ui.para(col, "%s: %s" % [type.title, type.text], 17, Ui.WARN)
	elif Game.mode == "touge":
		Ui.para(col, "Two runs against one rival: once you start in front, once behind. The time between you at the finish counts, and the better total wins.", 17, Ui.WARN)
	elif Game.mode == "rally":
		Ui.para(col, "Standing start after a countdown. The arrow at the top shows the next corner, from 1 (very tight) to 6 (nearly straight).", 17, Ui.WARN)
	var sp := Control.new()
	sp.custom_minimum_size.y = 30
	col.add_child(sp)
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 14
	col.add_child(_bar)
	var row := Ui.hbox(col)
	_step = Ui.label(row, "", 16, Ui.DIM)
	_step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pct = Ui.label(row, "", 16, Ui.DIM)
	var tip := Ui.para(col, "Tip: Esc or the wheel's pause button opens the pause menu (teleport, garage, settings). R puts the car back on the nearest road.", 15, Ui.DIM)
	tip.custom_minimum_size.y = 60
	if _card.get("id", "") == "vale":
		Ui.para(col, "Map data: road layout © OpenStreetMap contributors (ODbL 1.0). Heights: contains Environment Agency information © Environment Agency copyright and/or database right 2026 (OGL v3.0).", 13, Ui.DIM)

	elif _card.get("id", "") == "uk_brooklands":
		Ui.para(col, "Track shape from published dimensions, as it was before 1939. Heights: Terrain Tiles by Mapzen; UK data © Environment Agency copyright and/or database right 2015. Not connected with or approved by the Brooklands Museum.", 13, Ui.DIM)

	elif MyTracks.mine(String(_card.get("id", ""))):
		pass                                # nothing on it comes from a map
	elif String(_card.get("id", "")).begins_with("st_"):
		Ui.para(col, "Streets, water and buildings © OpenStreetMap contributors (ODbL 1.0), Overture Maps Foundation. Walls, kerbs, lamps and building looks are our own. Not connected with or approved by any city, venue or event. Heights: see CREDITS.md.", 13, Ui.DIM)
	elif UkCircuits.has(String(_card.get("id", ""))):
		Ui.para(col, "Track shape and corner names © OpenStreetMap contributors (ODbL 1.0). Heights: Terrain Tiles by Mapzen; UK data © Environment Agency copyright and/or database right 2015. Not connected with or approved by the circuit.", 13, Ui.DIM)
	elif UkStages.is_pass(String(_card.get("id", ""))):
		Ui.para(col, "Roads and surroundings © OpenStreetMap contributors (ODbL 1.0), Overture Maps Foundation. Heights: Terrain Tiles by Mapzen, from SRTM and other sources. Not connected with or approved by the road's owner.", 13, Ui.DIM)
	elif UkStages.has(String(_card.get("id", ""))):
		Ui.para(col, "Roads and surroundings © OpenStreetMap contributors (ODbL 1.0), Overture Maps Foundation. Heights: Terrain Tiles by Mapzen; UK data © Environment Agency copyright and/or database right 2015. Not connected with or approved by the venue or its organisers.", 13, Ui.DIM)

func set_progress(f: float, text: String) -> void:
	if _bar == null:
		return
	_bar.value = maxf(_bar.value, f)
	_step.text = text
	_pct.text = "%d %%" % roundi(_bar.value * 100.0)


func finish() -> void:
	set_progress(1.0, "Ready")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	tw.tween_callback(queue_free)
