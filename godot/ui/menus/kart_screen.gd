class_name KartScreen
extends SessionScreen
## Go-karts: which kart, which track, and a race against karts of the same kind or laps against the clock. The car used
## before is kept and comes back when another kind of driving is opened.

const EVENTS := [["race", "Race other karts"], ["time_trial", "Laps against the clock"]]
const RIVAL_KARTS := [[1, "1"], [3, "3"], [5, "5"], [7, "7"], [9, "9"], [11, "11"], [15, "15"]]


func _init() -> void:
	super._init("kart")


func build() -> void:
	take()
	super.build()


func rows_for_mode(col: Node, _place: Dictionary) -> void:
	var on := Game.car_key_of(Game.garage_selection)
	var karts := Ui.hbox(Ui.card(col), Ui.SPACE_M)
	for id: String in Mx5Car.KARTS:
		var b := Ui.icon_button(karts, "kart", "%s: %s" % [Game.CAR_TITLES[id], ABOUT[id]], func() -> void: _take("kart_" + id))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = on == id
	var race := String(Game.settings.get_value("kart", "event")) == "race"
	var row := Ui.hbox(Ui.card(col), Ui.SPACE_L)
	var rows := [["What to do", EVENTS, "event"]]
	if race:
		rows.append_array([["Laps", LAPS, "laps"], ["Other karts", RIVAL_KARTS, "rivals"], ["How good they are", Array(RaceSession.RaceGridScript.Levels()), "level"], ["Your place on the grid", STARTS, "start"]])
	for r: Array in rows:
		var v := Ui.vbox(row, Ui.SPACE_XS)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Ui.label(v, r[0], Ui.SIZE_SMALL, Ui.DIM)
		var o := Ui.option_row(v, "", r[1], Game.settings.get_value("kart", r[2]), func(x: Variant) -> void:
			Game.settings.set_value("kart", r[2], x)
			if r[2] == "event":
				on_return.call_deferred()
				focus_first.call_deferred(), 0.0)
		o.custom_minimum_size.x = 0
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(o.get_parent().get_child(0) as Control).visible = false


const ABOUT := {"sr5": "50 mph, 9 hp, four-stroke", "dmax": "70 mph, 23 hp, two-stroke"}


static func is_kart(sel: Dictionary) -> bool:
	return Game.car_key_of(sel) in Mx5Car.KARTS


## Puts the kart used last in use, if the car in use is not one, and remembers that car.
static func take() -> void:
	if not Game.garage_ok or is_kart(Game.garage_selection):
		return
	var before := JSON.stringify(Game.garage_selection)
	if Game.use_preset("kart_" + String(Game.settings.get_value("kart", "kart"))) == "":
		Game.settings.set_value("kart", "before", before)


## The car from before the karts comes back. Nothing happens when a kart was chosen anywhere else.
static func give_back() -> void:
	var before := String(Game.settings.get_value("kart", "before"))
	if before == "":
		return
	Game.settings.set_value("kart", "before", "")
	var sel: Variant = JSON.parse_string(before)
	if is_kart(Game.garage_selection) and sel is Dictionary:
		Game.settings.set_value("kart", "kart", Game.car_key_of(Game.garage_selection))
		if Game.keep_unsaved_car() == "":
			Game.set_garage_selection(sel)


## What the race needs to know (RaceSession.pick_setup).
static func race() -> Dictionary:
	var s := {"cars": "same"}
	for k: String in ["laps", "rivals", "level", "start"]:
		s[k] = Game.settings.get_value("kart", k)
	return s
