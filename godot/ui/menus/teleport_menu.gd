class_name TeleportMenu
extends MenuScreen
## Named places on the current map (Vale: garage, time-trial start, bowl, pad, each route's start).


func build() -> void:
	var col := Ui.screen(self, 620)
	Ui.title(col, "Teleport", "The car is placed at rest, facing along the road. A timed lap in progress is ended (invalid).")
	var list := Ui.scroll(col, 520)
	var d: Node = Game.drive
	for t: Dictionary in d.teleport_targets():
		var b := Ui.button(list, String(t.title), func() -> void:
			Game.close_pause()
			d.teleport(String(t.id)))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if _first == null:
			_first = b
	back_button(col)
