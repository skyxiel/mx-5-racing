class_name MainMenu
extends MenuScreen
## Home: the side menu, the car on its turntable (main_menu.tscn), and one press to go on with what was driven last.


func build() -> void:
	SideNav.add(self, "home")
	var area := MarginContainer.new()
	area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	area.offset_left = SideNav.WIDTH
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "top", "right", "bottom"]:
		area.add_theme_constant_override("margin_" + side, Ui.SPACE_XXL)
	add_child(area)
	_update(area)
	var row := Ui.hbox(area, Ui.SPACE_L)
	row.size_flags_vertical = Control.SIZE_SHRINK_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_go_on(row)
	_car(row)


func _ready() -> void:
	super()
	Game.updates.changed.connect(_on_update)


## Only the top menu is drawn again: a screen on top of it does that when it closes.
func _on_update() -> void:
	if is_visible_in_tree():
		on_return()
		focus_first()


## A newer version on GitHub, with the button that gets it.
func _update(area: Node) -> void:
	var u := Game.updates
	if u.found.is_empty():
		return
	var card := Ui.card(area)
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.size_flags_horizontal = Control.SIZE_SHRINK_END
	var h := Ui.hbox(card, Ui.SPACE_L)
	var v := Ui.vbox(h, Ui.SPACE_XS)
	Ui.label(v, "Version %s is ready" % u.found.version, Ui.SIZE_HEADING)
	Ui.label(v, u.problem if u.problem != "" else "The game closes and the launcher updates it. Then press Play.", Ui.SIZE_SMALL, Ui.WARN if u.problem != "" else Ui.DIM)
	var b := Ui.button(h, "Starting..." if u.busy else "Update", u.start, 150)
	b.disabled = u.busy
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER


## Last session: what, where, in which weather, and the button that starts it.
func _go_on(row: Node) -> void:
	var mode := Session.mode()
	var p := Session.find(mode, Session.place(mode))
	var card := Ui.card(row)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = 1.55
	var h := Ui.hbox(card, Ui.SPACE_L)
	var map := MapPreview.new(p.csv, p.course, p.course != "", true)
	map.custom_minimum_size = Vector2(230, 168)
	h.add_child(map)
	var v := Ui.vbox(h, Ui.SPACE_S)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.label(v, "Go on with", Ui.SIZE_SMALL, Ui.DIM)
	Ui.label(v, "%s: %s" % [SessionScreen.TITLES[mode][0], p.title], Ui.SIZE_HEADING)
	var facts := Ui.hbox(v, Ui.SPACE_S)
	Ui.pill(facts, "sun" if Conditions.weather() == "dry" else "drop", Conditions.row(Conditions.weather()).title)
	if mode == "race" or (mode == "kart" and String(Game.settings.get_value("kart", "event")) == "race"):
		Ui.pill(facts, "watch", "%d laps" % int(Game.settings.get_value(mode, "laps")))
		Ui.pill(facts, "people", "%d other %ss" % [int(Game.settings.get_value(mode, "rivals")), "kart" if mode == "kart" else "car"])
	else:
		for f: Array in (p.pills as Array).slice(0, 2):
			Ui.pill(facts, f[0], f[1])
	Ui.spring(v)
	var buttons := Ui.hbox(v, Ui.SPACE_M)
	_first = Ui.primary(Ui.icon_button(buttons, Session.ICONS[mode], Session.START_TEXT[mode], func() -> void: Session.start(mode)))
	_first.custom_minimum_size.y = 52
	Ui.icon_button(buttons, "sliders", "Change it", func() -> void: Game.push_screen(TougeScreen.new() if mode == "touge" else KartScreen.new() if mode == "kart" else SessionScreen.new(mode))).custom_minimum_size.y = 52


func _car(row: Node) -> void:
	var card := Ui.card(row)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := Ui.vbox(card, Ui.SPACE_S)
	Ui.label(v, "Your car", Ui.SIZE_SMALL, Ui.DIM)
	Ui.para(v, Game.setup_name(), Ui.SIZE_HEADING, Ui.TEXT)
	var facts := Ui.hbox(v, Ui.SPACE_S)
	for f: Array in SessionScreen.car_facts(Game.garage_selection):
		Ui.pill(facts, f[0], f[1])
	var n := (Game.garage_selection.get("options", {}) as Dictionary).size()
	if n > 0:
		Ui.pill(facts, "wrench", "%d change%s" % [n, "" if n == 1 else "s"])
	Ui.spring(v)
	var buttons := Ui.hbox(v, Ui.SPACE_M)
	Ui.icon_button(buttons, "car", "Change car", func() -> void: Game.push_screen(CarPicker.new())).custom_minimum_size.y = 52
	Ui.icon_button(buttons, "home", "Garage", Game.open_my_garage).custom_minimum_size.y = 52
	Ui.icon_button(buttons, "bolt", "Upgrade and tune", func() -> void: Game.push_screen(TuneScreen.new())).custom_minimum_size.y = 52


## The car in use, on the pause menu.
static func car_card(parent: Node) -> void:
	var v := Ui.vbox(Ui.card(parent), Ui.SPACE_XS)
	Ui.label(v, "Your car", Ui.SIZE_SMALL, Ui.DIM)
	Ui.para(v, Game.setup_name(), Ui.SIZE_BODY, Ui.TEXT)
	var n := (Game.garage_selection.get("options", {}) as Dictionary).size()
	Ui.para(v, "Standard" if n == 0 else "%d change%s from standard" % [n, "" if n == 1 else "s"])


func on_return() -> void:
	if get_tree().current_scene != null and get_tree().current_scene.has_method("show_car"):
		get_tree().current_scene.show_car()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	build()


func back() -> void:
	pass   # the title screen has nowhere to go back to
