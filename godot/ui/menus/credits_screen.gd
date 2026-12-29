class_name CreditsScreen
extends MenuScreen
## Credits and data attribution (CREDITS.md is the source).


func build() -> void:
	var col := page("credits", 1200)
	Ui.title(col, "Credits", "A portfolio engineering project. Physics, car model, map and UI are our own work.")
	var body := Ui.scroll(col, 480)
	var text := FileAccess.get_file_as_string(DataPath.at("res://CREDITS.md"))
	if text == "":
		text = "CREDITS.md not found."
	for line: String in text.split("\n"):
		if line.strip_edges() == "":
			continue
		if line.begins_with("#"):
			Ui.label(body, line.lstrip("# "), 22 if line.begins_with("## ") else 26, Ui.TEXT)
		else:
			Ui.para(body, line.lstrip("- "), 16, Ui.DIM)
	Ui.para(body, "Engine: Godot Engine 4.8 (MIT licence). Force feedback: SDL3 (zlib licence). Font: Barlow (SIL Open Font License 1.1).", 16, Ui.DIM)
	Ui.para(body, "No real logos or brand artwork. Car data are from published sources, tagged by status in the parameter database.", 16, Ui.DIM)
	_first = back_button(col)
