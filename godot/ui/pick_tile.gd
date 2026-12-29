class_name PickTile
extends Button
## A card that is one big button: a picture, facts as small labels, a title and a line under it.
## One press of A picks it, so a controller never has to look for a button inside the card.

var picture: MarginContainer
var facts: HBoxContainer
var body: VBoxContainer


func _init(size_px: Vector2, picture_h: float, chosen := false) -> void:
	custom_minimum_size = size_px
	clip_contents = false
	UiStyle.tile(self, chosen)
	Ui.hover_fade(self)
	var v := Ui.vbox(self, 0)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 1)
	picture = MarginContainer.new()
	picture.custom_minimum_size.y = picture_h
	picture.clip_contents = true
	v.add_child(picture)
	var m := MarginContainer.new()
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 14)
	v.add_child(m)
	body = Ui.vbox(m, 8)
	facts = Ui.hbox(body, 8)


func fact(icon: String, text: String, color := Ui.TEXT) -> void:
	Ui.pill(facts, icon, text, color)


## Small line, large title, optional text.
func words(title: String, sub := "", big := Ui.SIZE_HEADING) -> void:
	Ui.label(body, title, big).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if sub != "":
		Ui.para(body, sub, Ui.SIZE_SMALL)


## Everything inside lets the mouse through to the button.
func _ready() -> void:
	for c: Control in find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
