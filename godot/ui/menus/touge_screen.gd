class_name TougeScreen
extends SessionScreen
## Getting ready for a touge battle: car, pass and weather as in every other mode, then the rival and who starts in front.


func _init() -> void:
	super._init("touge")


func _weather_card(row: Node) -> PickTile:
	var t := super._weather_card(row)
	var w := Conditions.row(Conditions.weather())
	t.picture.add_child(SkyPicture.new(Conditions.weather(), "night"))        # the pass is always driven at night
	t.words("%s, night" % w.title)
	return t


func rows_for_mode(col: Node, place: Dictionary) -> void:
	var now := Touge.rival(String(Game.settings.get_value("touge", "rival")))
	var card := Ui.vbox(Ui.card(col), Ui.SPACE_S)
	var row := Ui.hbox(card, Ui.SPACE_L)
	var rivals: Array = (Touge.data().rivals as Array).map(func(r: Dictionary) -> Array: return [r.id, "%s, %s" % [r.name, String(r.title).to_lower()]])
	for r: Array in [["Your rival", rivals, "rival"], ["Their car", Touge.CARS, "cars"], ["Your first run", Touge.FIRST, "first"]]:
		var v := Ui.vbox(row, Ui.SPACE_XS)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Ui.label(v, r[0], Ui.SIZE_SMALL, Ui.DIM)
		var o := Ui.option_row(v, "", r[1], now.id if r[2] == "rival" else Game.settings.get_value("touge", r[2]), func(x: Variant) -> void:
			Game.settings.set_value("touge", r[2], x)
			if r[2] == "rival":
				_focus = ""
				_show_record(String(place.id)), 0.0)
		o.custom_minimum_size.x = 0
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(o.get_parent().get_child(0) as Control).visible = false
	_record = Ui.label(card, "", Ui.SIZE_BODY, Ui.DIM)
	_show_record(String(place.id))


var _record: Label


func _show_record(road: String) -> void:
	var r := Touge.rival(String(Game.settings.get_value("touge", "rival")))
	var won := Touge.record(road, r.id)
	_record.text = "Two runs, one with each car in front. The better total time between you wins." if won.is_empty() \
		else "Against %s on this road: %d of %d won, best total %s" % [r.name, int(won.won), int(won.driven), Touge.signed(float(won.best))]
